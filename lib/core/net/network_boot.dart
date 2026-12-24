import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_ce/hive.dart';
import 'package:path/path.dart' as path;

import 'core_process.dart';
import 'network_profile.dart';
import 'network_monitor.dart';
import 'network_geo.dart';
import 'proxy.dart';
import 'setup_nodes.dart';
import 'subscription_policy.dart';

part 'network_subscriptions.dart';

enum BootPhase { loading, setup, starting, ready, failed }

final networkBootProvider = Provider<NetworkBoot?>((ref) => null);

/// Owns the network service across setup, routing and in-app recovery.
class NetworkBoot extends ChangeNotifier {
  NetworkBoot(
    this.box,
    this.readProfile,
    this.saveProfile,
    this.directory, {
    this.isPlaying = _idle,
  }) {
    if (box.get('mihomo.logLevel') case final String level) {
      monitor.logLevel = level;
    }
    if (box.get('mihomo.logLimit') case final int limit) {
      monitor.logLimit = limit;
    }
  }
  final monitor = NetworkMonitor();
  DateTime? startedAt;
  static bool _idle() => false;
  final bool Function() isPlaying;
  final _trials = <CoreProcess>{};
  Timer? _timer, _systemTimer;
  final _appliedSystem = Expando<WindowsProxy>();
  WindowsProxy? _windows;
  NetworkGeo get geo =>
      NetworkGeo(Directory(path.join(directory.path, 'network')));
  Future<void> restartCore() =>
      _operation(() => _promote(profile!, force: true));
  void clearNotice() {
    if (notice.isEmpty) return;
    notice = '';
    _changed();
  }

  Future<void> updateGeo() => _operation(() async {
    if (profile!.ruleMode && isPlaying()) {
      throw const SubscriptionFailure._('playing');
    }
    final epoch = _epoch;
    final http = _maintenance(_core!);
    try {
      await geo.update(
        http,
        validate: (hashes, publish) async {
          _check(epoch);
          if (profile!.ruleMode) {
            if (isPlaying()) throw const SubscriptionFailure._('playing');
            await _promote(
              profile!,
              force: true,
              geoHashes: hashes,
              publishGeo: publish,
            );
          } else {
            publish();
          }
        },
      );
    } finally {
      http.close(force: true);
    }
  });
  WindowsProxy? readSystem() => systemProxy(refresh: true);
  WindowsProxy? get _observed =>
      phase == BootPhase.setup ? readSystem() : _windows;
  WindowsProxy? get systemProxyState => _observed;
  // Windows can change during playback while the running core keeps its route.
  WindowsProxy? get appliedSystemProxy =>
      _core == null ? _observed : _appliedSystem[_core!];
  bool get systemOff => _observed?.server.trim().isEmpty == true;
  bool get systemUnavailable {
    try {
      systemExit(_observed);
      return false;
    } on FormatException {
      return true;
    }
  }

  bool _warningDismissed = false;
  bool get _usesSystem =>
      profile!.uses(NetworkMode.system) ||
      serverOverrides(NetworkRoute.system).isNotEmpty;
  bool get systemWarning =>
      phase == BootPhase.ready &&
      !_warningDismissed &&
      systemUnavailable &&
      _usesSystem;

  void serverRoutesChanged() {
    if (_closing != null) return;
    _warningDismissed = false;
    _changed();
  }

  void dismissSystemWarning() {
    _warningDismissed = true;
    _changed();
  }

  bool busy = false;
  Map<String, String> _liveGroups = const {};
  Map<String, String> get liveGroups => _liveGroups;
  int _groupReaders = 0, _groupEpoch = 0;
  bool _readingGroups = false, _groupsDirty = false;
  Timer? _groupTimer;

  List<String> resolveExitChain([String? target]) {
    final feed = profile?.active;
    final path = <String>{};
    String? name = target ?? profile?.selected;
    while (name != null && name.isNotEmpty && path.add(name)) {
      final group = feed?.policy?.proxyGroups
          .where((item) => item['name'] == name)
          .firstOrNull;
      if (group == null) break;
      // The controller starts each manual group on its first configured member.
      final members = group['proxies'] as List;
      final selected = _liveGroups[name] ?? feed?.selections[name];
      if (selected != null && selected.isNotEmpty) {
        name = selected;
      } else if (group['type'] == 'select') {
        name = members.firstOrNull as String?;
      } else {
        break;
      }
    }
    return path.toList();
  }

  String? get effectiveLeafNode {
    final last = resolveExitChain().lastOrNull;
    if (profile?.active?.policy?.proxyGroups.any((g) => g['name'] == last) ==
        true) {
      return null;
    }
    return last;
  }

  String get exitLabel {
    final selected = profile?.selected ?? '';
    final leaf = effectiveLeafNode;
    return leaf == null || leaf == selected ? selected : '$selected → $leaf';
  }

  VoidCallback observeGroups() {
    if (++_groupReaders == 1) _syncGroupPolling();
    return () {
      if (--_groupReaders == 0) {
        _groupTimer?.cancel();
        _groupTimer = null;
      }
    };
  }

  bool get _canReadGroups =>
      _closing == null &&
      phase == BootPhase.ready &&
      _core?.alive == true &&
      profile?.active?.policy?.proxyGroups.isNotEmpty == true;

  void _resetGroups() {
    ++_groupEpoch;
    _groupTimer?.cancel();
    _groupTimer = null;
    _groupsDirty = false;
    _liveGroups = const {};
  }

  void _syncGroupPolling({bool force = false}) {
    if (!_canReadGroups) return;
    if (_groupReaders > 0) {
      _groupTimer ??= Timer.periodic(const Duration(seconds: 5), (_) {
        if (!busy && !_readingGroups) unawaited(_readGroups());
      });
    }
    if (force || !busy && !_readingGroups) unawaited(_readGroups());
  }

  Future<Map<String, String>> groupStatus() async =>
      await _core?.groupStatus() ?? const {};

  Future<void> _readGroups() async {
    if (_readingGroups) {
      _groupsDirty = true;
      return;
    }
    _readingGroups = true;
    try {
      do {
        _groupsDirty = false;
        final epoch = _groupEpoch;
        try {
          final snapshot = await groupStatus();
          if (epoch == _groupEpoch &&
              _canReadGroups &&
              !mapEquals(snapshot, _liveGroups)) {
            _liveGroups = Map.unmodifiable(snapshot);
            _changed();
          }
        } on Object {
          // A transient controller error leaves the last good sample intact.
        }
      } while (_groupsDirty && _canReadGroups);
    } finally {
      _readingGroups = false;
    }
  }

  final delays = <String, int>{};
  final _measurements = <String, Completer<void>>{};
  Iterable<String> get measuring => _measurements.keys;
  final _measureQueue = <String>{};
  int _workers = 0;
  Future<void>? _systemRefresh;
  String notice = '';
  String announcement = '';
  void dismissAnnouncement() {
    announcement = '';
    _changed();
  }

  final _attemptTimes = <String, DateTime>{};
  String? _deferred;
  NetworkFeed? imported;
  NetworkMode setupVia = NetworkMode.direct;
  @visibleForTesting
  Uri get probeTarget => Uri.parse(defaultProbe);
  final Box<Object?> box;
  final Future<String?> Function() readProfile;
  final Future<void> Function(String) saveProfile;
  final Directory directory;
  BootPhase phase = BootPhase.loading;
  NetworkProfile? profile;
  NetworkProfile? _attempted;
  bool _attemptNeedsSave = false;
  Future<void> retry() => apply(_attempted!, save: _attemptNeedsSave);
  String issue = '';
  CoreProcess? _core;
  Future<void>? _saving;
  final _starting = <Future<CoreProcess>>{};
  final _shutdownSignal = StreamController<void>.broadcast(sync: true);
  @protected
  Stream<void> get shutdownSignal => _shutdownSignal.stream;
  Future<void>? _closing;
  Future<CoreProcess> _start(
    NetworkProfile candidate, {
    Map<String, String>? geoHashes,
  }) async {
    final windows = _windows = readSystem();
    final start = geoHashes == null
        ? launch(candidate)
        : launchWithGeo(candidate, geoHashes);
    _starting.add(start);
    try {
      final core = await start;
      _appliedSystem[core] = windows;
      return core;
    } on TimeoutException {
      throw const SubscriptionFailure._('coreTimeout');
    } finally {
      _starting.remove(start);
    }
  }

  void _changed() => notifyListeners();
  int _epoch = 0;
  bool _retried = false;
  // Only use known legacy values. A malformed backup cannot turn an unknown mode into DIRECT.
  bool get migrated =>
      box.containsKey('servers') ||
      const [
        'proxy.mode',
        'proxy.address',
        'proxy.emby',
        'proxy.others',
      ].any(box.containsKey);
  NetworkProfile get initial =>
      (phase == BootPhase.setup ? _attempted : null) ??
      profile ??
      NetworkProfile(
        switch (box.get('proxy.mode')) {
          'system' => NetworkMode.system,
          'manual' => NetworkMode.manual,
          'direct' => NetworkMode.direct,
          _ => migrated ? NetworkMode.system : NetworkMode.direct,
        },
        address: switch (box.get('proxy.address')) {
          String value => value,
          _ => '',
        },
        emby: legacyRoute(box.get('proxy.emby') != false),
        others: legacyRoute(box.get('proxy.others') != false),
      );

  List<String> serverOverrides(NetworkRoute route) {
    final raw = box.get('servers');
    if (raw == null) return const [];
    if (raw is! String) return const ['…'];
    try {
      final servers = jsonDecode(raw);
      if (servers is! List) return const ['…'];
      return [
        for (final server in servers.whereType<Map>())
          if (server['routeOverride'] == route.name)
            [server['alias'], server['name']]
                    .whereType<String>()
                    .where((value) => value.trim().isNotEmpty)
                    .firstOrNull ??
                'Emby',
      ];
    } on FormatException {
      return const ['…'];
    }
  }

  bool _needsProbe(NetworkProfile candidate) =>
      candidate.active != null &&
      (candidate.uses(NetworkMode.subscription) ||
          serverOverrides(NetworkRoute.subscription).isNotEmpty);

  void _state(BootPhase p, [String error = '']) {
    phase = p;
    issue = error;
    if (p == BootPhase.ready) {
      _syncGroupPolling(force: true);
    } else {
      _resetGroups();
    }
    notifyListeners();
  }

  Future<void> load() async {
    if (_closing != null) return;
    _attempted = null;
    imported = null;
    setupVia = NetworkMode.direct;
    final epoch = ++_epoch;
    NetworkProfile? saved;
    try {
      final raw = await readProfile();
      if (raw != null) saved = NetworkProfile.decode(raw);
    } on Object {
      if (epoch == _epoch) _state(BootPhase.setup, 'profile');
      return;
    }
    if (epoch != _epoch) return;
    if (saved == null) {
      _state(BootPhase.setup);
      return;
    }
    profile = saved;
    await apply(saved, save: false);
  }

  Future<CoreProcess> launch(NetworkProfile p) => launchWithGeo(p, null);

  Future<CoreProcess> launchWithGeo(
    NetworkProfile p,
    Map<String, String>? hashes,
  ) {
    return CoreProcess.start(
      p,
      Directory(path.join(directory.path, 'network')),
      _windows,
      geoHashes: hashes,
      shutdown: shutdownSignal,
    );
  }

  Future<void> _drop() async {
    final hadStatus =
        _liveGroups.isNotEmpty || measuring.isNotEmpty || delays.isNotEmpty;
    _resetGroups();
    _resetMeasurements();
    publishCore(null);
    monitor.attach(null);
    startedAt = null;
    final c = _core;
    _core = null;
    if (hadStatus) _changed();
    await c?.stop();
    // Do not start a second save (or a restored scope) while a previous write is in flight.
    final saving = _saving;
    if (saving != null) {
      try {
        await saving;
      } on Object {
        /* Reported by the apply that owns the write. */
      }
    }
  }

  Future<void> shutdown() => _closing ??= _shutdown();

  /// Stop the running core before opening setup. Keep this scope usable if
  /// CreateProcess fails, including its monitor and startup cancellation signal.
  Future<void> launchUpdate(Future<void> Function() launch) async {
    if (_closing != null ||
        busy ||
        _starting.isNotEmpty ||
        _trials.isNotEmpty ||
        phase == BootPhase.starting) {
      throw StateError('Network busy');
    }
    final previous = profile;
    if (_core == null || previous == null) return launch();
    ++_epoch;
    _state(BootPhase.starting);
    try {
      await _drop();
      await launch();
    } catch (_) {
      await apply(previous, save: false);
      rethrow;
    }
  }

  Future<void> _shutdown() async {
    ++_epoch;
    _timer?.cancel();
    _systemTimer?.cancel();
    unawaited(_shutdownSignal.close());
    final pending = _starting.toList();
    await Future.wait([_drop(), ..._trials.toList().map((c) => c.stop())]);
    monitor.dispose();
    for (final start in pending) {
      try {
        await (await start).stop();
      } on Object {
        /* Failed start owns its cleanup. */
      }
    }
  }

  Record get checkRoute {
    final current = profile;
    final selections = current?.active?.selections.entries.toList() ?? [];
    selections.sort((a, b) => a.key.compareTo(b.key));
    return (
      this,
      startedAt,
      current?.mode,
      current?.address,
      current?.selected,
      current?.ruleMode,
      jsonEncode(Map.fromEntries(selections)),
      current?.probeUrl,
      current?.timeout,
      current?.emby,
      current?.others,
      appliedSystemProxy,
      effectiveLeafNode,
    );
  }

  Future<int> probeCurrentLatency() async {
    final current = profile;
    if (current == null) throw StateError('offline');
    return _checkUrl(
      current.probeUrl,
      Duration(milliseconds: current.timeout),
      (response, elapsed) async {
        if (response.statusCode >= 400) {
          throw const HttpException('probe failed');
        }
        return elapsed;
      },
    );
  }

  Future<String> checkNetwork(String service) async {
    final url = switch (service) {
      'IP' => 'https://api.ipify.org/',
      'GitHub' => 'https://github.com/',
      'Trakt' => 'https://trakt.tv/',
      'Cloudflare' => defaultProbe,
      _ => throw ArgumentError('Unknown service'),
    };
    return _checkUrl(url, const Duration(seconds: 8), (
      response,
      elapsed,
    ) async {
      if (service != 'IP') {
        return response.statusCode < 400
            ? '$elapsed ms'
            : 'HTTP ${response.statusCode}';
      }
      if (response.statusCode != 200) throw const FormatException();
      final bytes = <int>[];
      await for (final block in response) {
        if (bytes.length + block.length > 64) throw const FormatException();
        bytes.addAll(block);
      }
      return InternetAddress(ascii.decode(bytes).trim()).address;
    }, thirdParty: true);
  }

  Future<T> _checkUrl<T>(
    String url,
    Duration timeout,
    Future<T> Function(HttpClientResponse, int) read, {
    bool thirdParty = false,
  }) async {
    final owner = _core;
    if (owner == null || !owner.alive) throw StateError('offline');
    final http = thirdParty
        ? fixedProxyClient(owner.authority)
        : _maintenance(owner);
    final watch = Stopwatch()..start();
    Future<T> test() async {
      final req = await http.getUrl(Uri.parse(url));
      req.followRedirects = false;
      final response = await req.close();
      if (!identical(_core, owner) || !owner.alive) throw StateError('offline');
      return read(response, watch.elapsedMilliseconds);
    }

    try {
      return await test().timeout(timeout);
    } finally {
      http.close(force: true);
    }
  }

  Future<void> edit() async {
    if (_closing != null) return;
    final epoch = ++_epoch;
    final error = issue;
    imported = null;
    _state(BootPhase.starting);
    await _drop();
    if (epoch == _epoch) _state(BootPhase.setup, error == 'geo' ? error : '');
  }

  Future<void> apply(
    NetworkProfile candidate, {
    bool save = true,
    bool recovering = false,
  }) async {
    final epoch = ++_epoch;
    if (_closing != null) return;
    _attempted = candidate;
    _attemptNeedsSave = save;
    if (!recovering) _retried = false;
    _state(BootPhase.starting);
    await _drop();
    if (epoch != _epoch) return;
    CoreProcess? c;
    try {
      final manual = candidate.mode == NetworkMode.manual;
      candidate = candidate.migrateManual();
      if (candidate.missingNode) throw const SubscriptionFailure._('selection');
      final encoded = save ? candidate.encode() : null;
      if (encoded != null) NetworkProfile.decode(encoded);
      c = await _start(candidate);
      if (epoch != _epoch) {
        await c.stop();
        return;
      }
      _core = c;
      if (!c.alive) throw StateError('core exited');
      if (encoded != null) {
        if (!manual && _needsProbe(candidate)) {
          await _probeNode(c, candidate);
          if (epoch != _epoch) return;
        }
        try {
          await (_saving = saveProfile(encoded));
        } on Object {
          throw const SubscriptionFailure._('save');
        } finally {
          _saving = null;
        }
      }
      if (epoch != _epoch) return;
      // Idempotent on restart if the previous process stopped just after the secure write.
      const legacy = [
        'mihomo.panel.enabled',
        'proxy.mode',
        'proxy.address',
        'proxy.emby',
        'proxy.others',
      ];
      if (legacy.any(box.containsKey)) await box.deleteAll(legacy);
      if (epoch != _epoch) return;
      if (!c.alive) throw StateError('core exited');
      profile = candidate;
      imported = null;
      setupVia = NetworkMode.direct;
      publishCore(c.authority);
      _watch(c);
      _state(BootPhase.ready);
    } on Object catch (e) {
      if (epoch == _epoch) {
        await _drop();
        if (epoch == _epoch) {
          _state(
            BootPhase.failed,
            e is SubscriptionFailure
                ? e.code
                : e is FormatException
                ? e.message == 'geo'
                      ? 'geo'
                      : 'system'
                : 'core',
          );
        }
      } else {
        await c?.stop();
      }
    }
  }

  Future<void> refreshSystem({bool forServer = false}) async {
    final owner = _core;
    if (owner == null || phase != BootPhase.ready || _closing != null) return;
    if (_systemRefresh case final pending?) return pending;
    final latest = readSystem();
    if (_windows != latest) {
      _windows = latest;
      _warningDismissed = false;
      _changed();
    }
    if (_appliedSystem[owner] == latest || (!forServer && !_usesSystem)) return;
    if (!forServer && (busy || isPlaying())) return;
    // Multiple route probes can discover the same Windows change in one turn.
    // Publish the flight before the operation notifies listeners about busy.
    final done = Completer<void>();
    _systemRefresh = done.future;
    done.complete(_operation(() => _promote(profile!, force: true)));
    try {
      await done.future;
    } finally {
      _systemRefresh = null;
    }
  }

  void _watch(CoreProcess c) {
    _resetGroups();
    _resetMeasurements();
    startedAt = DateTime.now();
    monitor.attach(c);
    _windows = _appliedSystem[c];
    if (!systemUnavailable || !_usesSystem) _warningDismissed = false;
    _systemTimer ??= Timer.periodic(const Duration(seconds: 5), (_) async {
      try {
        await refreshSystem();
      } on Object {
        return;
      }
    });
    _timer ??= Timer.periodic(
      const Duration(minutes: 1),
      (_) => unawaited(refreshDue()),
    );
    unawaited(
      c.exited.then((_) async {
        if (!identical(c, _core) || _closing != null) return;
        publishCore(null);
        if (!_retried) {
          _retried = true;
          await apply(profile!, save: false, recovering: true);
        } else {
          await _drop();
          if (_closing == null) _state(BootPhase.failed, 'core');
        }
      }),
    );
  }

  Future<List<Map<String, Object?>>> fetchNodes(
    String address,
    NetworkMode via,
  ) async {
    if (phase != BootPhase.setup || busy || _closing != null) {
      throw StateError('not in setup');
    }
    busy = true;
    try {
      imported = await _download(
        address,
        via,
        previous: initial.catalog
            .where((feed) => feed.url == address)
            .firstOrNull,
      );
      return imported!.nodes;
    } finally {
      busy = false;
    }
  }
}
