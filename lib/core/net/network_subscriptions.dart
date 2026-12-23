part of 'network_boot.dart';

/// Only local reason codes and numeric HTTP statuses may reach the UI.
/// Never retain the original exception, URL, response body or node details.
class SubscriptionFailure implements Exception {
  const SubscriptionFailure._(this.code);
  final String code;
}

/// Management requests never borrow a business identity or expose the controller.
extension SubscriptionManagement on NetworkBoot {
  void _check(int epoch) {
    if (_closing != null || epoch != _epoch) throw StateError('cancelled');
  }

  Future<CoreProcess> _trial(
    NetworkProfile candidate,
    int epoch, {
    Map<String, String>? geoHashes,
  }) async {
    _check(epoch);
    final CoreProcess c;
    try {
      c = await _start(candidate, geoHashes: geoHashes);
    } on SubscriptionFailure {
      rethrow;
    } on FormatException catch (error) {
      if (error.message == 'geo') throw const SubscriptionFailure._('geo');
      throw SubscriptionFailure._(
        candidate.mode == NetworkMode.system ? 'system' : 'route',
      );
    } on Object {
      throw const SubscriptionFailure._('route');
    }
    if (epoch != _epoch || _closing != null) {
      await c.stop();
      throw StateError('cancelled');
    }
    _trials.add(c);
    return c;
  }

  Future<void> _discard(CoreProcess c) async {
    try {
      await c.stop();
    } finally {
      _trials.remove(c);
    }
  }

  HttpClient _maintenance(CoreProcess c) =>
      fixedProxyClient(c.authority.replaceFirst('seal:', 'maintenance:'));

  Future<NetworkFeed> _download(
    String address,
    NetworkMode? via, {
    String? localBody,
    NetworkFeed? previous,
  }) async {
    if ((localBody == null && !validSubscriptionUrl(address)) ||
        via == NetworkMode.manual) {
      throw const SubscriptionFailure._('address');
    }
    final epoch = _epoch;
    if (via == NetworkMode.subscription && profile?.active == null) {
      throw const SubscriptionFailure._('selection');
    }
    final c = via == null
        ? _core!
        : await _trial(
            via == NetworkMode.subscription
                ? profile!.withSettings(mode: via)
                : NetworkProfile(via),
            epoch,
          );
    final http = _maintenance(c)..autoUncompress = false;
    try {
      String? usage;
      Future<String> fetch(String source) async {
        var u = Uri.parse(source);
        for (var hop = 0; hop <= 4; hop++) {
          _check(epoch);
          if (!validSubscriptionUrl(u.toString())) {
            throw const SubscriptionFailure._('redirect');
          }
          final req = await http.getUrl(u);
          req.followRedirects = false;
          req.headers.set('accept-encoding', 'gzip');
          final r = await req.close();
          if (r.isRedirect) {
            final loc = r.headers.value('location');
            if (loc == null) throw const SubscriptionFailure._('redirect');
            try {
              u = u.resolve(loc);
            } on FormatException {
              throw const SubscriptionFailure._('redirect');
            }
            await r.listen(null).cancel();
            continue;
          }
          if (r.statusCode != 200) {
            throw SubscriptionFailure._('http:${r.statusCode}');
          }
          const limit = 2 * 1024 * 1024;
          if (r.contentLength > limit) {
            throw const SubscriptionFailure._('size');
          }
          final enc = r.headers.value('content-encoding');
          if (enc != null && enc != 'gzip' && enc != 'identity') {
            throw const SubscriptionFailure._('encoding');
          }
          var wire = 0;
          Stream<List<int>> stream = r.map((chunk) {
            wire += chunk.length;
            if (wire > limit) throw const SubscriptionFailure._('size');
            return chunk;
          });
          if (enc == 'gzip') {
            // Bound each decoder output before the consumer checks the total.
            // A single transport chunk can otherwise inflate far beyond the cap.
            final compressed = stream;
            Stream<List<int>> blocks() async* {
              await for (final chunk in compressed) {
                for (var i = 0; i < chunk.length; i += 1024) {
                  yield chunk.sublist(i, (i + 1024).clamp(i, chunk.length));
                }
              }
            }

            stream = gzip.decoder.bind(blocks());
          }
          final bytes = <int>[];
          await for (final chunk in stream) {
            if (bytes.length + chunk.length > limit) {
              throw const SubscriptionFailure._('size');
            }
            bytes.addAll(chunk);
          }
          if (source == address) {
            usage = r.headers['subscription-userinfo']?.firstOrNull;
          }
          return utf8.decode(bytes);
        }
        throw const SubscriptionFailure._('redirect');
      }

      Future<NetworkFeed> parse() async {
        final body = localBody ?? await fetch(address);
        final SubscriptionPolicy data;
        try {
          data = await readSubscriptionPolicy(
            body,
            fetch: fetch,
            previous: previous,
          );
        } on NoUsableNodes {
          throw const SubscriptionFailure._('nodes');
        } on FormatException {
          throw const SubscriptionFailure._('document');
        }
        _check(epoch);
        final quota = <String, int>{};
        for (final part in (usage ?? '').split(';')) {
          final pair = part.trim().split('=');
          if (pair.length != 2) continue;
          final number = int.tryParse(pair.last.trim());
          if (number != null && number >= 0 && number < 1 << 60) {
            quota[pair.first.trim().toLowerCase()] = number;
          }
        }
        final expire = quota['expire'] ?? 0;
        return NetworkFeed(
          address,
          data.nodes,
          policy: data,
          legacyAliases: data.legacyAliases,
          groups: data.groups,
          skipped: data.skipped,
          usedBytes:
              quota.containsKey('upload') || quota.containsKey('download')
              ? (quota['upload'] ?? 0) + (quota['download'] ?? 0)
              : null,
          totalBytes: quota['total'],
          expires: expire > 0 && expire < 253402300800 ? expire * 1000 : null,
          updated: DateTime.now().millisecondsSinceEpoch,
        );
      }

      return await parse().timeout(const Duration(seconds: 45));
    } on TimeoutException {
      throw const SubscriptionFailure._('timeout');
    } on TlsException {
      throw const SubscriptionFailure._('tls');
    } on SocketException catch (e) {
      throw SubscriptionFailure._(
        e.message == 'core connection timed out' ||
                e.osError?.errorCode == 10060
            ? 'timeout'
            : 'download',
      );
    } on HttpException {
      throw const SubscriptionFailure._('download');
    } on FormatException {
      throw const SubscriptionFailure._('encoding');
    } finally {
      http.close(force: true);
      if (via != null) await _discard(c);
    }
  }

  Future<T> _operation<T>(Future<T> Function() run) async {
    if (busy || phase != BootPhase.ready || _closing != null) {
      throw StateError('offline or busy');
    }
    busy = true;
    notice = '';
    _changed();
    try {
      return await run();
    } on Object catch (error) {
      notice = error is SubscriptionFailure ? error.code : 'failed';
      rethrow;
    } finally {
      busy = false;
      if (_closing == null) _changed();
    }
  }

  Future<void> _probeNode(CoreProcess c, NetworkProfile candidate) async {
    final http = fixedProxyClient(c.authority.replaceFirst('seal:', 'probe:'));
    final target = candidate.probeUrl == defaultProbe
        ? probeTarget
        : Uri.parse(candidate.probeUrl);
    try {
      Future<void> check() async {
        final req = await http.getUrl(target);
        req.followRedirects = false;
        final r = await req.close();
        if (r.statusCode != 204 &&
            (target.toString() == defaultProbe || r.statusCode != 200)) {
          throw StateError('probe failed');
        }
        await r.drain<void>();
      }

      Future<void> run() =>
          check().timeout(Duration(milliseconds: candidate.timeout));
      if (candidate.ruleMode) {
        await c.checkRuleProbe(target, run, profile: candidate);
      } else {
        await run();
      }
    } on Object catch (error) {
      if (error is FormatException && error.message == 'ruleRejected') {
        throw const _ProbeFailed('ruleRejected');
      }
      throw _ProbeFailed(candidate.ruleMode ? 'ruleProbe' : 'probe');
    } finally {
      http.close(force: true);
    }
  }

  NetworkProfile _select(
    NetworkProfile p,
    NetworkFeed f,
    String node,
    String group,
  ) {
    if (!f.contains(node) ||
        group.isNotEmpty && !(f.groups[group]?.contains(node) ?? false)) {
      throw const FormatException('selection');
    }
    return p.withSettings(address: f.url, selected: node, group: group);
  }

  Future<void> configure(NetworkProfile p) => _operation(() => _promote(p));
  Future<void> choose(NetworkFeed feed, String node, String group) =>
      _operation(() => _promote(_select(profile!, feed, node, group)));
  Future<void> activate(NetworkFeed feed, {bool switchToProxy = false}) {
    final next = _select(profile!, feed, feed.initialExit, '');
    return configure(
      switchToProxy ? next.withSettings(mode: NetworkMode.subscription) : next,
    );
  }

  Future<void> selectGroup(String group, String member) => _operation(() async {
    final current = profile!, feed = current.active!;
    final item = feed.policy!.proxyGroups.firstWhere(
      (item) => item['name'] == group && item['type'] == 'select',
    );
    if (!(item['proxies'] as List).contains(member)) {
      throw const SubscriptionFailure._('selection');
    }
    await _promote(
      current.withSettings(
        selected: current.ruleMode ? null : group,
        group: current.ruleMode ? null : '',
        feeds: [
          for (final source in current.catalog)
            if (source.url == feed.url)
              source.edit(selections: {...source.selections, group: member})
            else
              source,
        ],
      ),
    );
  });

  Future<void> measure(Iterable<String> names) async {
    final current = profile, owner = _core;
    final feed = current?.active;
    if (current == null ||
        feed == null ||
        owner == null ||
        !owner.alive ||
        phase != BootPhase.ready ||
        _closing != null) {
      return;
    }
    final requested = <Future<void>>[];
    for (final name in names.toSet().where(feed.contains)) {
      final probe = _measurements.putIfAbsent(name, () {
        _measureQueue.add(name);
        return Completer<void>();
      });
      requested.add(probe.future);
    }
    if (requested.isEmpty) return;
    _pumpMeasurements(owner);
    _changed();
    await Future.wait(requested);
  }

  void _pumpMeasurements(CoreProcess owner) {
    final current = profile!;
    while (_measureQueue.isNotEmpty && _workers < current.parallelism) {
      final name = _measureQueue.first;
      _measureQueue.remove(name);
      _workers++;
      unawaited(_measureOne(owner, current, name, _measurements[name]!));
    }
  }

  Future<void> _measureOne(
    CoreProcess owner,
    NetworkProfile config,
    String name,
    Completer<void> probe,
  ) async {
    var delay = -1;
    try {
      delay = await owner.delay(name, config.probeUrl, config.timeout);
    } on Object {
      // A failed probe is a result for this node only.
    } finally {
      if (identical(owner, _core)) {
        _workers--;
        if (identical(probe, _measurements[name])) {
          if (owner.alive && _closing == null) delays[name] = delay;
          _measurements.remove(name);
          probe.complete();
        }
        if (!owner.alive || _closing != null) {
          _resetMeasurements();
        } else {
          _pumpMeasurements(owner);
          _changed();
        }
      }
    }
  }

  void _resetMeasurements() {
    for (final probe in _measurements.values) {
      probe.complete();
    }
    _measurements.clear();
    _measureQueue.clear();
    _workers = 0;
    delays.clear();
  }

  void _invalidateDelays(
    NetworkProfile old,
    NetworkProfile next,
    Iterable<String> changed,
  ) {
    final affected = changed.toSet();
    final parents = <String, Set<String>>{};
    for (final group in next.active?.policy?.proxyGroups ?? const []) {
      for (final member in group['proxies'] as List) {
        (parents[member as String] ??= {}).add(group['name'] as String);
      }
    }
    final pending = affected.toList();
    while (pending.isNotEmpty) {
      final name = pending.removeLast();
      for (final parent in parents[name] ?? const <String>{}) {
        if (affected.add(parent)) pending.add(parent);
      }
    }
    for (final name in {...affected, old.selected, next.selected}) {
      delays.remove(name);
      _measureQueue.remove(name);
      _measurements.remove(name)?.complete();
    }
  }

  Future<void> importLocal(String body, String label) => _operation(() async {
    final current = profile!;
    if (current.catalog.length >= 32) throw const SubscriptionFailure._('full');
    final data = await _download(
      'local:${DateTime.now().microsecondsSinceEpoch}',
      null,
      localBody: body,
    );
    await _replaceFeed(
      current,
      null,
      data.edit(label: label.trim(), enabled: false),
      automatic: false,
    );
  });
  Future<void> refreshAll({
    Future<bool> Function(List<String>)? confirmReset,
  }) => _operation(() async {
    final epoch = _epoch;
    String? failure;
    final feeds = profile!.catalog.where((item) => !item.local);
    for (final feed in feeds) {
      _check(epoch);
      try {
        await _refreshFeed(feed, confirmReset: confirmReset);
      } on Object catch (error) {
        failure = error is SubscriptionFailure ? error.code : 'failed';
      }
    }
    if (failure != null) notice = failure;
  });

  bool canRemoveFeed(NetworkFeed feed) =>
      profile!.address != feed.url || !_needsProbe(profile!);

  Future<void> removeFeed(NetworkFeed f) => _operation(() async {
    final p = profile!;
    if (!canRemoveFeed(f)) {
      throw StateError('active');
    }
    await _promote(
      p.withSettings(
        feeds: p.catalog.where((e) => e.url != f.url).toList(),
        address: p.address == f.url ? '' : null,
      ),
    );
  });
  Future<void> saveFeed(
    String url,
    String label, {
    NetworkFeed? previous,
    NetworkMode? via,
    int interval = -1,
    Future<bool> Function(List<String>)? confirmReset,
  }) => _operation(() async {
    final p = profile!;
    if (p.catalog.any((f) => f.url == url && f.url != previous?.url)) {
      throw const SubscriptionFailure._('duplicate');
    }
    if (p.catalog.length >= 32 && previous == null) {
      throw const SubscriptionFailure._('full');
    }
    final data = await _download(
      url,
      via,
      previous: previous?.url == url ? previous : null,
    );
    await _replaceFeed(
      p,
      previous,
      data.edit(
        label: label.trim(),
        enabled: previous?.enabled,
        via: via,
        interval: interval,
      ),
      automatic: false,
      confirmReset: confirmReset,
    );
  });
  Future<void> refreshFeed(
    NetworkFeed f, {
    NetworkMode? rescue,
    bool automatic = false,
    Future<bool> Function(List<String>)? confirmReset,
  }) => _operation(
    () => _refreshFeed(
      f,
      rescue: rescue,
      automatic: automatic,
      confirmReset: confirmReset,
    ),
  );

  Future<void> _refreshFeed(
    NetworkFeed f, {
    NetworkMode? rescue,
    bool automatic = false,
    Future<bool> Function(List<String>)? confirmReset,
  }) async {
    if (f.local) return;
    final p = profile!,
        data = await _download(f.url, rescue ?? f.via, previous: f);
    await _replaceFeed(
      p,
      f,
      data.edit(
        label: f.label,
        enabled: f.enabled,
        interval: f.interval,
        via: f.via,
      ),
      automatic: automatic,
      confirmReset: confirmReset,
    );
  }

  Set<String> _activeGroups(NetworkProfile current) {
    final feed = current.active!, policy = feed.policy;
    if (policy == null) return {};
    final groups = {
      for (final group in policy.proxyGroups) group['name']: group,
    };
    final used = <String>{};
    void visit(String name) {
      final group = groups[name];
      if (group == null || !used.add(name)) return;
      final members = (group['proxies'] as List).cast<String>();
      if (group['type'] == 'select') {
        visit(feed.selections[name] ?? members.first);
      } else {
        members.forEach(visit);
      }
    }

    if (current.ruleMode) {
      for (final rule in policy.rules) {
        final fields = rule.split(',');
        if (fields.first == 'MATCH') {
          visit(fields[1]);
          return used;
        }
        visit(fields[2]);
      }
    }
    visit(current.selected);
    return used;
  }

  Future<void> _replaceFeed(
    NetworkProfile p,
    NetworkFeed? old,
    NetworkFeed data, {
    required bool automatic,
    Future<bool> Function(List<String>)? confirmReset,
  }) async {
    if (old != null) {
      if (old.useRules && (data.policy?.rules.isEmpty ?? true)) {
        throw const SubscriptionFailure._('document');
      }
      final selections = {...old.selections};
      for (final entry in old.selections.entries) {
        final group = data.policy?.proxyGroups
            .where(
              (group) =>
                  group['name'] == entry.key && group['type'] == 'select',
            )
            .firstOrNull;
        if (group == null ||
            !(group['proxies'] as List).contains(entry.value)) {
          selections.remove(entry.key);
        }
      }
      if (selections.length != old.selections.length && p.address == old.url) {
        final stale = _activeGroups(p)
            .where(
              (name) =>
                  old.selections.containsKey(name) &&
                  !selections.containsKey(name),
            )
            .toList();
        if (stale.isNotEmpty) {
          final epoch = _epoch;
          if (automatic || confirmReset == null || !await confirmReset(stale)) {
            throw const SubscriptionFailure._('staleSelection');
          }
          _check(epoch);
        }
      }
      data = data.edit(
        lastNode: old.lastNode,
        selections: selections,
        useRules: old.useRules,
      );
    }
    final feeds = [
      for (final f in p.catalog)
        if (f.url == old?.url) data else f,
      if (old == null) data,
    ];
    if (old == null || p.address != old.url) {
      await _promote(p.withSettings(feeds: feeds));
      return;
    }
    final group = data.groups[p.group], exists = data.contains(p.selected);
    if (!exists && (p.group.isEmpty || group == null || group.isEmpty)) {
      throw const SubscriptionFailure._('missing');
    }
    for (final n in exists ? [p.selected] : group!) {
      final g = group != null && group.contains(n) ? p.group : '';
      final next = p.withSettings(
        feeds: feeds,
        address: data.url,
        selected: n,
        group: g,
      );

      try {
        await _promote(next, deferIfPlaying: automatic);
      } on _ProbeFailed catch (error) {
        if (!exists && error.code != 'ruleRejected') continue;
        rethrow;
      }
      if (notice != 'deferred') {
        _deferred = null;
        if (!exists) announcement = notice = 'replaced';
      }
      return;
    }
    throw const SubscriptionFailure._('missing');
  }

  String _runtime(NetworkProfile p) => jsonEncode([
    p.address,
    p.active?.policy?.toJson() ?? p.nodes,
    p.ruleMode,
    p.ipv6,
    p.dns,
    if (p.active?.policy?.proxyGroups.isNotEmpty == true) p.probeUrl,
  ]);

  bool _onlyDropsProxy(NetworkProfile old, NetworkProfile next) {
    if (old.selected != next.selected ||
        old.group != next.group ||
        old.probeUrl != next.probeUrl ||
        old.timeout != next.timeout ||
        !mapEquals(old.active?.selections, next.active?.selections)) {
      return false;
    }
    var removed = false;
    for (final (before, after) in [
      (old.mode, next.mode),
      (old.resolve(old.emby), next.resolve(next.emby)),
      (old.resolve(old.others), next.resolve(next.others)),
    ]) {
      if (before == after) continue;
      if (after == NetworkMode.subscription) return false;
      if (before == NetworkMode.subscription) removed = true;
    }
    return removed;
  }

  Future<void> _promote(
    NetworkProfile next, {
    bool deferIfPlaying = false,
    bool force = false,
    Map<String, String>? geoHashes,
    void Function()? publishGeo,
  }) async {
    final epoch = _epoch, old = profile!, owner = _core!;
    CoreProcess? trial;
    try {
      if (next.missingNode) throw const SubscriptionFailure._('selection');
      if (next.ruleMode && (next.active?.policy?.rules.isEmpty ?? true)) {
        throw const SubscriptionFailure._('document');
      }
      final routeChanged =
          old.mode != next.mode ||
          old.emby != next.emby ||
          old.others != next.others;
      final runtimeChanged = _runtime(old) != _runtime(next);
      if (force || routeChanged || runtimeChanged) {
        if (deferIfPlaying && isPlaying()) {
          _deferred = next.address;
          announcement = notice = 'deferred';
          return;
        }
        if (isPlaying() && !deferIfPlaying) {
          throw const SubscriptionFailure._('playing');
        }
        try {
          trial = await _trial(next, epoch, geoHashes: geoHashes);
        } on SubscriptionFailure catch (e) {
          _check(epoch);
          if (e.code == 'coreTimeout') rethrow;
          throw _ProbeFailed(e.code);
        }
        if (!force &&
            _needsProbe(next) &&
            (runtimeChanged || !_onlyDropsProxy(old, next))) {
          await _probeNode(trial, next);
        }
      }
      _check(epoch);
      if (trial != null && isPlaying()) {
        if (!deferIfPlaying) throw const SubscriptionFailure._('playing');
        _deferred = next.address;
        announcement = notice = 'deferred';
        return;
      }
      if (!owner.alive || trial?.alive == false) {
        throw StateError('core unavailable');
      }
      final encoded = next.encode();
      NetworkProfile.decode(encoded);
      final changes = <String, String>{
        if (trial == null && next.active != null) ...{
          for (final entry in next.active!.selections.entries)
            if (old.active?.selections[entry.key] != entry.value)
              entry.key: entry.value,
          // Install the destination before routing traffic through it.
          if (old.selected != next.selected) 'Seal proxy': next.selected,
        },
      };
      final affectsRoute =
          changes.isNotEmpty &&
          (next.ruleMode ||
              changes.containsKey('Seal proxy') ||
              resolveExitChain().any(changes.containsKey));
      ++_groupEpoch;
      _groupsDirty = false;
      // Keep recovery/shutdown behind both the write and any rollback. A
      // stream can start, or either core can exit, during the encrypted write.
      Future<bool> persist() async {
        try {
          await saveProfile(encoded);
        } on Object {
          throw const SubscriptionFailure._('save');
        }
        final playing = trial != null && isPlaying();
        if (playing ||
            epoch != _epoch ||
            !owner.alive ||
            trial?.alive == false) {
          await saveProfile(old.encode());
          _check(epoch);
          if (!playing) throw StateError('core unavailable');
          if (!deferIfPlaying) throw const SubscriptionFailure._('playing');
          _deferred = next.address;
          announcement = notice = 'deferred';
          return false;
        }
        if (changes.isNotEmpty) {
          final undo = <String, String>{};
          try {
            for (final change in changes.entries) {
              final before = change.key == 'Seal proxy'
                  ? old.selected
                  : resolveExitChain(change.key).elementAtOrNull(1);
              if (before != null) undo[change.key] = before;
              await owner.select(change.key, change.value);
              _check(epoch);
              if (!owner.alive) throw StateError('core unavailable');
            }
          } on Object {
            // A lost PUT response may also mean that the write succeeded.
            var failed = false;
            for (final group in undo.keys.toList().reversed) {
              if (!owner.alive) break;
              try {
                await owner.select(group, undo[group]!);
              } on Object {
                failed = true;
              }
            }
            if (failed) unawaited(owner.stop()); // Recover the saved route.
            await saveProfile(old.encode());
            rethrow;
          }
        }
        return true;
      }

      try {
        final write = persist();
        _saving = write.then<void>(
          (_) {},
          onError: (Object _, StackTrace _) {},
        );
        if (!await write) return;
      } on Object {
        if (epoch == _epoch) _syncGroupPolling(force: true);
        rethrow;
      } finally {
        _saving = null;
      }
      _check(epoch);
      publishGeo?.call();
      profile = next;
      _attempted = next;
      _attemptNeedsSave = false;
      if (trial != null) {
        _core = trial;
        _trials.remove(trial);
        publishCore(trial.authority);
        _retried = false;
        _watch(trial);
        trial = null;
        _syncGroupPolling(force: true);
        _changed();
        await owner.stop();
      } else {
        if (old.probeUrl != next.probeUrl || old.timeout != next.timeout) {
          _invalidateDelays(old, next, {...delays.keys, ...measuring});
        } else if (changes.isNotEmpty) {
          _invalidateDelays(old, next, changes.keys);
        }
        if (changes.isNotEmpty) {
          _liveGroups = Map.unmodifiable({..._liveGroups, ...changes});
          _changed();
        }
        _syncGroupPolling(force: true);
        if (affectsRoute) {
          publishRouteChange(next);
          // Selection is committed. Cleanup failure must not roll it back.
          try {
            await owner.disconnectConnections(changes);
          } on Object {
            // Business listeners can also close their own upstreams.
          }
        }
      }
    } finally {
      if (trial != null) await _discard(trial);
    }
  }

  Future<void> refreshDue() async {
    final p = profile;
    if (p == null || busy || phase != BootPhase.ready || _closing != null) {
      return;
    }
    if (p.catalog.isEmpty || !p.catalog.any((f) => f.enabled)) return;
    try {
      if (!(await NetworkInterface.list()).any(
        (n) => n.addresses.any((a) => !a.isLoopback),
      )) {
        return;
      }
    } on SocketException {
      return;
    }
    final now = DateTime.now();
    for (final url in p.catalog.map((f) => f.url)) {
      if (busy ||
          phase != BootPhase.ready ||
          _closing != null ||
          profile == null) {
        return;
      }
      final f = profile!.catalog.where((f) => f.url == url).firstOrNull;
      if (f == null || !f.enabled || f.local) continue;
      final hours = f.interval < 0 ? p.hours : f.interval;
      if (hours == 0) continue;
      final deferred = _deferred == f.url;
      if (deferred && isPlaying()) continue;
      final due = DateTime.fromMillisecondsSinceEpoch(
        f.updated,
      ).add(Duration(hours: hours));
      if (!deferred && now.isBefore(due)) continue;
      final last = _attemptTimes[f.url];
      if (!deferred &&
          last != null &&
          now.difference(last) < const Duration(minutes: 15)) {
        continue;
      }
      _attemptTimes[f.url] = now;
      try {
        await refreshFeed(f, automatic: true);
      } on Object {
        announcement = notice;
        _changed(); // Continue with the other enabled feeds.
      }
    }
  }
}

class _ProbeFailed extends SubscriptionFailure {
  const _ProbeFailed(super.code) : super._();
}
