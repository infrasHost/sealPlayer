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

  Future<CoreProcess> _trial(NetworkProfile candidate, int epoch) async {
    _check(epoch);
    final CoreProcess c;
    try {
      c = await _start(candidate);
    } on FormatException {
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

  Future<NetworkFeed> _download(String address, NetworkMode? via) async {
    if (!validSubscriptionUrl(address) ||
        (via != null &&
            via != NetworkMode.direct &&
            via != NetworkMode.system)) {
      throw const SubscriptionFailure._('address');
    }
    final epoch = _epoch;
    final c = via == null ? _core! : await _trial(NetworkProfile(via), epoch);
    final http = _maintenance(c)..autoUncompress = false;
    try {
      Future<NetworkFeed> fetch() async {
        var u = Uri.parse(address);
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
          final NodeImport data;
          try {
            data = importNodes(utf8.decode(bytes));
          } on NoUsableNodes {
            throw const SubscriptionFailure._('nodes');
          } on FormatException {
            throw const SubscriptionFailure._('document');
          }
          _check(epoch);
          return NetworkFeed(
            address,
            data.nodes,
            groups: data.groups,
            skipped: data.skipped,
            updated: DateTime.now().millisecondsSinceEpoch,
          );
        }
        throw const SubscriptionFailure._('redirect');
      }

      return await fetch().timeout(const Duration(seconds: 25));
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

  Future<int> _probeNode(CoreProcess c) async {
    final http = _maintenance(c), clock = Stopwatch()..start();
    try {
      Future<void> check() async {
        final req = await http.getUrl(probeTarget);
        req.followRedirects = false;
        final r = await req.close();
        if (r.statusCode != 204) throw StateError('probe failed');
        await r.drain<void>();
      }

      await check().timeout(const Duration(seconds: 6));
      return clock.elapsedMilliseconds;
    } on Object {
      throw const _ProbeFailed('probe');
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
    if (!f.nodes.any((n) => n['name'] == node) ||
        group.isNotEmpty && !(f.groups[group]?.contains(node) ?? false)) {
      throw const FormatException('selection');
    }
    return p.withSettings(
      mode: p.mode == NetworkMode.manual ? NetworkMode.subscription : p.mode,
      address: f.url,
      selected: node,
      group: group,
    );
  }

  Future<int> latency(NetworkFeed f, String node) => _operation(() async {
    final epoch = _epoch,
        c = await _trial(
          _select(
            profile!,
            f,
            node,
            '',
          ).withSettings(mode: NetworkMode.subscription),
          _epoch,
        );
    try {
      final ms = await _probeNode(c);
      _check(epoch);
      return ms;
    } finally {
      await _discard(c);
    }
  });
  Future<void> configure(NetworkProfile p) => _operation(() => _promote(p));
  Future<void> choose(
    NetworkFeed f,
    String node,
    String group, {
    bool Function()? authorized,
  }) => _operation(
    () => _promote(_select(profile!, f, node, group), authorized: authorized),
  );
  Future<void> removeFeed(NetworkFeed f) => _operation(() async {
    final p = profile!;
    if (p.address == f.url && p.uses(NetworkMode.subscription)) {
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
  }) => _operation(() async {
    final p = profile!;
    if (p.catalog.any((f) => f.url == url && f.url != previous?.url)) {
      throw const SubscriptionFailure._('duplicate');
    }
    if (p.catalog.length >= 32 && previous == null) {
      throw const SubscriptionFailure._('full');
    }
    final data = await _download(url, via);
    await _replaceFeed(
      p,
      previous,
      data.edit(label: label.trim(), enabled: previous?.enabled),
      automatic: false,
    );
  });
  Future<void> refreshFeed(
    NetworkFeed f, {
    NetworkMode? rescue,
    bool automatic = false,
  }) => _operation(() async {
    final p = profile!, data = await _download(f.url, rescue);
    await _replaceFeed(
      p,
      f,
      data.edit(label: f.label, enabled: f.enabled),
      automatic: automatic,
    );
  });
  Future<void> _replaceFeed(
    NetworkProfile p,
    NetworkFeed? old,
    NetworkFeed data, {
    required bool automatic,
  }) async {
    final feeds = [
      for (final f in p.catalog)
        if (f.url == old?.url) data else f,
      if (old == null) data,
    ];
    if (old == null || p.address != old.url) {
      await _promote(p.withSettings(feeds: feeds));
      return;
    }
    final group = data.groups[p.group],
        exists = data.nodes.any((n) => n['name'] == p.selected);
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
      } on _ProbeFailed {
        if (!exists) continue;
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
    p.mode.name,
    p.active != null
        ? p.nodes.firstWhere((node) => node['name'] == p.selected)
        : p.address,
    p.emby.name,
    p.others.name,
  ]);
  Future<void> _promote(
    NetworkProfile next, {
    bool deferIfPlaying = false,
    bool force = false,
    bool Function()? authorized,
  }) async {
    final epoch = _epoch, old = profile!, owner = _core!;
    CoreProcess? trial;
    try {
      if (next.missingNode) throw const SubscriptionFailure._('selection');
      if (force || _runtime(old) != _runtime(next)) {
        try {
          trial = await _trial(next, epoch);
        } on SubscriptionFailure catch (e) {
          _check(epoch);
          throw _ProbeFailed(e.code);
        }
        if (!force && next.mode == NetworkMode.subscription)
          await _probeNode(trial);
      }
      _check(epoch);
      if (trial != null && deferIfPlaying && isPlaying()) {
        _deferred = next.address;
        announcement = notice = 'deferred';
        return;
      }
      if (!owner.alive || trial?.alive == false) {
        throw StateError('core unavailable');
      }
      if (authorized?.call() == false) throw StateError('closed');
      final encoded = next.encode();
      NetworkProfile.decode(encoded);
      // Keep recovery/shutdown behind both the write and any rollback. A
      // stream can start, or either core can exit, during the encrypted write.
      Future<bool> persist() async {
        try {
          await saveProfile(encoded);
        } on Object {
          throw const SubscriptionFailure._('save');
        }
        final playing = trial != null && deferIfPlaying && isPlaying();
        if (authorized?.call() == false ||
            playing ||
            epoch != _epoch ||
            !owner.alive ||
            trial?.alive == false) {
          await saveProfile(old.encode());
          _check(epoch);
          if (!playing) throw StateError('core unavailable');
          _deferred = next.address;
          announcement = notice = 'deferred';
          return false;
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
      } finally {
        _saving = null;
      }
      _check(epoch);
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
        // Detach the previous listener before the browser receives its receipt.
        // A new open after that receipt belongs to the new generation.
        final previousPanel = panel;
        ++_panelEpoch;
        panel = null;
        if (authorized != null) await previousPanel?.acknowledgeSelection();
        await previousPanel?.stop();
        await owner.stop();
      }
    } finally {
      if (trial != null) await _discard(trial);
    }
  }

  Future<void> refreshDue() async {
    final p = profile;
    if (p == null ||
        p.hours == 0 ||
        busy ||
        phase != BootPhase.ready ||
        _closing != null) {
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
          profile!.hours == 0) {
        return;
      }
      final f = profile!.catalog.where((f) => f.url == url).firstOrNull;
      if (f == null || !f.enabled) continue;
      final deferred = _deferred == f.url;
      if (deferred && isPlaying()) continue;
      final due = DateTime.fromMillisecondsSinceEpoch(
        f.updated,
      ).add(Duration(hours: p.hours));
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
