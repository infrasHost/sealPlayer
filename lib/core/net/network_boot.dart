import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_ce/hive.dart';
import 'package:path/path.dart' as path;

import 'core_process.dart';
import 'local_panel.dart';
import 'panel_assets.dart';
import 'network_profile.dart';
import 'network_monitor.dart';
import 'network_geo.dart';
import 'proxy.dart';
import 'setup_nodes.dart';
import 'subscription_policy.dart';

part 'network_subscriptions.dart';

enum BootPhase { loading, setup, starting, ready, failed }

final networkBootProvider = Provider<NetworkBoot?>((ref) => null);

/// One owner outside the router. No business providers are mounted during setup or recovery.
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
  Future<void> updateGeo() => _operation(() async {
    if (isPlaying()) throw const SubscriptionFailure._('playing');
    final epoch = _epoch;
    final http = _maintenance(_core!);
    try {
      await geo.update(http);
    } finally {
      http.close(force: true);
    }
    _check(epoch);
    if (profile!.ruleMode) await _promote(profile!, force: true);
  });
  bool get systemOff => _windows?.server.isEmpty == true;
  bool get systemUnavailable {
    try {
      systemExit(_windows);
      return false;
    } on FormatException {
      return true;
    }
  }

  LocalPanel? panel;
  int _panelEpoch = 0;
  bool get panelEnabled => box.get('mihomo.panel.enabled') == true;
  bool panelOpening = false, panelFailed = false;
  Future<void> enablePanel(bool enabled) async {
    if (!enabled) await stopPanel();
    await box.put('mihomo.panel.enabled', enabled);
    _changed();
  }

  Future<void> stopPanel() async {
    ++_panelEpoch;
    final old = panel;
    panel = null;
    await old?.stop();
    _changed();
  }

  Future<void> openPanel({
    File? bundle,
    Future<void> Function(Uri)? launchBrowser,
  }) async {
    if (!panelEnabled ||
        panelOpening ||
        phase != BootPhase.ready ||
        _closing != null) {
      return;
    }
    panelOpening = true;
    panelFailed = false;
    _changed();
    await stopPanel();
    final epoch = _panelEpoch, owner = _core, p = profile!;
    bool valid() =>
        epoch == _panelEpoch &&
        panelEnabled &&
        _closing == null &&
        owner != null &&
        owner.alive &&
        identical(owner, _core) &&
        phase == BootPhase.ready;
    try {
      final assets = await PanelAssets.load(
        bundle ??
            File(
              path.join(
                path.dirname(Platform.resolvedExecutable),
                'metacubexd',
                'ui.tgz',
              ),
            ),
      );
      if (!valid()) return;
      final f = p.mode == NetworkMode.subscription
          ? p.catalog.firstWhere((f) => f.url == p.address)
          : null;
      late LocalPanel session;
      bool authorized() => valid() && session.active && identical(profile, p);
      session = await LocalPanel.start(
        assets: assets,
        core: owner!,
        nodes: [for (final n in f?.nodes ?? []) n['name'] as String],
        selected: p.selected,
        select: (name) async {
          if (!authorized() || f == null) throw StateError('closed');
          await choose(
            f,
            name,
            (f.groups[p.group]?.contains(name) ?? false) ? p.group : '',
            authorized: authorized,
          );
        },
        measure: (name) async {
          if (!authorized() || f == null) throw StateError('closed');
          return latency(f, name);
        },
        onChange: () {
          if (identical(panel, session) && !session.active) panel = null;
          _changed();
        },
      );
      if (!valid()) {
        await session.stop();
        return;
      }
      panel = session;
      _changed();
      final uri = Uri.parse('${session.origin}/');
      if (launchBrowser != null) {
        await launchBrowser(uri);
      } else {
        final result = await Process.run(
          path.join(
            Platform.environment['SystemRoot']!,
            'System32',
            'rundll32.exe',
          ),
          ['url.dll,FileProtocolHandler', uri.toString()],
        );
        if (result.exitCode != 0) throw StateError('browser unavailable');
      }
    } on Object {
      if (epoch == _panelEpoch) {
        panelFailed = true;
        await stopPanel();
      }
    } finally {
      panelOpening = false;
      _changed();
    }
  }

  bool busy = false;
  final delays = <String, int>{};
  final measuring = <String>{};
  String notice = '';
  String announcement = '';
  void dismissAnnouncement() {
    announcement = '';
    _changed();
  }

  final _attemptTimes = <String, DateTime>{};
  String? _deferred;
  NetworkFeed? imported;
  @visibleForTesting
  Uri get probeTarget => Uri.parse(profile?.probeUrl ?? defaultProbe);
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
  Future<void>? _closing;
  Future<CoreProcess> _start(NetworkProfile candidate) async {
    final start = launch(candidate);
    _starting.add(start);
    try {
      return await start;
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
  void _state(BootPhase p, [String error = '']) {
    phase = p;
    issue = error;
    notifyListeners();
  }

  Future<void> load() async {
    if (_closing != null) return;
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

  Future<CoreProcess> launch(NetworkProfile p) async {
    final windows = systemProxy();
    final core = await CoreProcess.start(
      p,
      Directory(path.join(directory.path, 'network')),
      windows,
    );
    _appliedSystem[core] = windows;
    return core;
  }

  Future<void> _drop() async {
    publishCore(null);
    monitor.attach(null);
    startedAt = null;
    await stopPanel();
    final c = _core;
    _core = null;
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

  Future<void> _shutdown() async {
    ++_epoch;
    _timer?.cancel();
    _systemTimer?.cancel();
    await Future.wait(_trials.toList().map((c) => c.stop()));
    final pending = _starting.toList();
    await _drop();
    monitor.dispose();
    for (final start in pending) {
      try {
        await (await start).stop();
      } on Object {
        /* Failed start owns its cleanup. */
      }
    }
  }

  Future<String> checkNetwork(String service) async {
    final owner = _core;
    if (owner == null || !owner.alive) throw StateError('offline');
    final url = switch (service) {
      'IP' => 'https://api.ipify.org/',
      'GitHub' => 'https://github.com/',
      'Trakt' => 'https://trakt.tv/',
      'Cloudflare' => defaultProbe,
      _ => throw ArgumentError('Unknown service'),
    };
    final http = _maintenance(owner);
    final watch = Stopwatch()..start();
    Future<String> test() async {
      final req = await http.getUrl(Uri.parse(url));
      req.followRedirects = false;
      final response = await req.close();
      if (!identical(_core, owner)) throw StateError('offline');
      if (service != 'IP') {
        return response.statusCode < 400
            ? '${watch.elapsedMilliseconds} ms'
            : 'HTTP ${response.statusCode}';
      }
      if (response.statusCode != 200) throw const FormatException();
      final bytes = <int>[];
      await for (final block in response) {
        if (bytes.length + block.length > 64) throw const FormatException();
        bytes.addAll(block);
      }
      return InternetAddress(ascii.decode(bytes).trim()).address;
    }

    try {
      return await test().timeout(const Duration(seconds: 8));
    } finally {
      http.close(force: true);
    }
  }

  Future<void> edit() async {
    if (_closing != null) return;
    final epoch = ++_epoch;
    final error = issue;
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
      c = await _start(candidate);
      if (epoch != _epoch) {
        await c.stop();
        return;
      }
      _core = c;
      if (!c.alive) throw StateError('core exited');
      if (save) {
        if (candidate.uses(NetworkMode.subscription)) {
          await _probeNode(c, candidate);
          if (epoch != _epoch) return;
        }
        try {
          await (_saving = saveProfile(candidate.encode()));
        } on Object {
          throw const SubscriptionFailure._('save');
        } finally {
          _saving = null;
        }
      }
      if (epoch != _epoch) return;
      // Idempotent on restart if the previous process stopped just after the secure write.
      const legacy = [
        'proxy.mode',
        'proxy.address',
        'proxy.emby',
        'proxy.others',
      ];
      if (legacy.any(box.containsKey)) await box.deleteAll(legacy);
      if (epoch != _epoch) return;
      if (!c.alive) throw StateError('core exited');
      profile = candidate;
      publishCore(c.authority);
      _state(BootPhase.ready);
      _watch(c);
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

  void _watch(CoreProcess c) {
    startedAt = DateTime.now();
    monitor.attach(c);
    delays.clear();
    measuring.clear();
    _windows = _appliedSystem[c];
    _systemTimer ??= Timer.periodic(const Duration(seconds: 5), (_) async {
      if (busy ||
          phase != BootPhase.ready ||
          isPlaying() ||
          _closing != null ||
          _windows == systemProxy()) {
        return;
      }
      try {
        await _operation(
          () => _promote(profile!, force: true, deferIfPlaying: true),
        );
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
      imported = await _download(address, via);
      return imported!.nodes;
    } finally {
      busy = false;
    }
  }
}
