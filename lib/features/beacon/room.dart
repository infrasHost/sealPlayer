part of 'beacon.dart';

/// One device session. The cursor belongs to the room, whichever transport is active.
class BeaconRoom extends ChangeNotifier {
  BeaconRoom(this._http, this.origin, this.caps, Json entry)
    : credentials = {
        for (final key in [
          'roomId',
          'code',
          'sessionId',
          'sessionToken',
          'expiresAtMs',
        ])
          key: entry[key],
      },
      snapshot = entry['snapshot'] as Json? ?? {} {
    if (!RegExp(
          r'^[A-Za-z0-9_-]+$',
        ).hasMatch(credentials['roomId'] as String) ||
        token.isEmpty ||
        id.isEmpty ||
        code.isEmpty ||
        expires <= 0) {
      throw const BeaconError('invalid_session');
    }
  }

  final Dio _http;
  final String origin;
  final Json caps, credentials;
  Json snapshot;
  String get path => '/rooms/${credentials['roomId']}';
  String get token => credentials['sessionToken'];
  String get id => credentials['sessionId'];
  String get code => credentials['code'];
  int get expires => credentials['expiresAtMs'];
  int get cursor => snapshot['seq'] ?? -1;
  // A metadata refresh can include later progress but never playback requests.
  // Keep consuming the live stream through that snapshot's sequence number.
  int _after = -1;
  int get revision => snapshot['mediaRevision'] ?? 0;
  int get epoch => snapshot['sourceEpoch'] ?? 0;
  Json? get media => snapshot['media'];
  Json? get playback => snapshot['playback'];
  Json? _seekPlayback;
  bool get explicitSeek =>
      playback != null && identical(playback, _seekPlayback);
  String? get source => snapshot['sourceSessionId'];
  bool get publishing => source == id && can('playback.publish');
  String? get policy => snapshot['settings']?['bufferPolicy'];
  String get joinPolicy => snapshot['settings']?['joinPolicy'] ?? 'code';
  bool get locked => snapshot['settings']?['locked'] == true;
  bool get adminLocked => snapshot['adminLocked'] == true;
  List<Json> get devices => (snapshot['sessions'] as List? ?? []).cast<Json>();
  bool can(String permission) =>
      snapshot['permissions']?.contains(permission) == true;
  bool get sourceOnline => devices.any(
    (device) => device['sessionId'] == source && device['online'] == true,
  );
  bool get ready => !closed && !recovering && cursor >= 0;
  bool recovering = false, closed = false, httpOnly = false;
  String transport = '';
  int _reconnects = 0, _downgrades = 0, _upgradeFailures = 0, _retries = 0;
  int _applied = 0, _clockSamples = 0;
  int? _lastDelayMs, _clockRttMs;
  int corrections = 0;
  bool get upgradeFailed => !httpOnly && _upgradeFailed;
  bool _upgradeFailed = false;

  // Only these local counters and timings may leave the diagnostics panel.
  Json get diagnostics => {
    'transport': recovering ? 'reconnecting' : transport,
    'reconnects': _reconnects,
    'retries': _retries,
    'downgrades': _downgrades,
    'upgradeFailures': _upgradeFailures,
    'applied': _applied,
    'lastDelayMs': _lastDelayMs,
    'clockSamples': _clockSamples,
    'clockRttMs': _clockRttMs,
    'corrections': corrections,
  };
  String? error;
  VoidCallback? onExpired;
  Json? request;
  Timer? _requestExpiry;

  void dismissRequest() {
    _requestExpiry?.cancel();
    request = null;
    notifyListeners();
  }

  final _clock = Stopwatch()..start();
  int _offset = DateTime.now().millisecondsSinceEpoch;
  int get now => _offset + _clock.elapsedMilliseconds;
  int? _sampling;
  bool _calibrated = false;
  Timer? _heartbeat, _retry;
  StreamSubscription<void>? _network;
  StreamSubscription<NetworkProfile>? _routes;
  bool _waitingForCore = false;
  WebSocket? _socket;
  HttpClient? _connecting;
  final _pending = <String, Completer<Json?>>{};
  final _stop = CancelToken();
  CancelToken? _poll;
  int _generation = 0;

  Future<Json> call(
    String suffix, {
    String method = 'GET',
    Json? body,
    CancelToken? cancel,
  }) => _api(
    _http,
    origin,
    '$path$suffix',
    token,
    method: method,
    body: body,
    cancel: cancel ?? _stop,
    onRetry: () => _retries++,
  );

  Future<void> refresh() async {
    final generation = _generation;
    final next = await call('/snapshot');
    if (closed || generation != _generation || (next['seq'] as int) < cursor) {
      return;
    }
    if (recovering ||
        next['sourceEpoch'] != epoch ||
        next['mediaRevision'] != revision) {
      request = null;
    }
    snapshot = next;
    notifyListeners();
  }

  Future<Json> _manage(
    String permission,
    String suffix, {
    String method = 'GET',
    Json? body,
  }) async {
    if (!ready) throw const BeaconError('network');
    if (!can(permission)) throw const BeaconError('forbidden');
    try {
      return await call(suffix, method: method, body: body);
    } on BeaconError catch (e) {
      if (e.code == 'invalid_session') _expire();
      if (e.code == 'stale_revision' ||
          e.code == 'forbidden' ||
          e.code == 'locked') {
        await refresh();
      }
      rethrow;
    }
  }

  Future<void> updateSettings({
    bool? locked,
    String? joinPolicy,
    String? password,
  }) async {
    if (password != null) _checkPassword(password);
    await _manage(
      'room.settings',
      '/settings',
      method: 'PATCH',
      body: {
        // The room revision is independent of the media revision used by playback.
        'revision': snapshot['revision'],
        'locked': ?locked,
        'joinPolicy': ?joinPolicy,
        'password': ?password,
      },
    );
    await refresh();
  }

  Future<List<Json>> joinRequests() async {
    final result = await _manage('join.approve', '/join-requests');
    if (!ready || !can('join.approve') || joinPolicy != 'approval') return [];
    final requests = (result['requests'] as List)
        .cast<Json>()
        .where((r) => r['requestId'] is String && r['expiresAtMs'] > now)
        .toList();
    requests.sort(
      (a, b) => (a['expiresAtMs'] as int).compareTo(b['expiresAtMs']),
    );
    return requests;
  }

  Future<void> decideJoin(String requestId, {required bool approved}) async {
    if (approved && (locked || adminLocked)) throw const BeaconError('locked');
    await _manage(
      'join.approve',
      '/join-requests/${Uri.encodeComponent(requestId)}',
      method: 'PUT',
      body: {'approved': approved},
    );
  }

  Future<String> createInvite() async {
    if (locked || adminLocked) throw const BeaconError('locked');
    if (joinPolicy != 'invite') throw const BeaconError('invalid_invite');
    final result = await _manage('member.invite', '/invites', method: 'POST');
    if (!ready || !can('member.invite') || joinPolicy != 'invite') {
      throw const BeaconError('forbidden');
    }
    final secret = result['invite'];
    if (secret is! String || !RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(secret)) {
      throw const BeaconError('invalid_invite');
    }
    final link = '$origin/join/$code#invite=$secret';
    parseInvitation(link, origin);
    return link;
  }

  bool canRemove(String member) {
    final me = snapshot['memberId'];
    if (!can('member.remove') || member == me) return false;
    final members = (snapshot['members'] as List? ?? []).cast<Json>();
    String? role(Object? id) =>
        members.where((m) => m['memberId'] == id).firstOrNull?['role'];
    return role(member) == 'member' ||
        role(member) == 'admin' && role(me) == 'owner';
  }

  Future<void> removeMember(String member) async {
    if (!canRemove(member)) throw const BeaconError('forbidden');
    await _manage(
      'member.remove',
      '/members/${Uri.encodeComponent(member)}',
      method: 'DELETE',
    );
    await refresh();
  }

  Future<void> assign(String device) async {
    await call(
      '/source',
      method: 'PUT',
      body: {'sessionId': device, 'sourceEpoch': epoch},
    );
    await refresh();
  }

  Future<void> write(String type, Json data) async {
    if (!ready) throw const BeaconError('network');
    final key = randomDeviceId();
    final event = {
      'type': type,
      'requestId': key,
      'data': data,
      'sourceEpoch': epoch,
      'mediaRevision': revision,
    };
    final socket = _socket;
    try {
      if (socket != null) {
        final reply = _pending[key] = Completer<Json?>();
        try {
          socket.add(jsonEncode(event));
          final ack = await reply.future.timeout(
            const Duration(seconds: 3),
            onTimeout: () => null,
          );
          if (ack?['type'] == 'ack') return;
          if (ack?['code'] case final String code) throw BeaconError(code);
        } on Object catch (e) {
          if (e is! WebSocketException && e is! StateError) rethrow;
          // The HTTP retry uses the same receipt key even if only the ack was lost.
        } finally {
          _pending.remove(key);
        }
        unawaited(socket.close());
        if (!closed) _retries++;
      }
      if (closed) return;
      await call('/events', method: 'POST', body: event);
    } on BeaconError catch (e) {
      if (e.code == 'invalid_session') _expire();
      if (e.code.startsWith('stale_') || e.code == 'forbidden') await refresh();
      rethrow;
    }
  }

  void connect() {
    if (closed || _network != null) return;
    _network = coreChanges.listen((_) {
      _waitingForCore = !coreReady;
      reconnect();
    });
    _routes = routeChanges.listen((profile) {
      if (!_waitingForCore &&
          profile.resolve(profile.others) == NetworkMode.subscription) {
        reconnect();
      }
    });
    final interval = (caps['heartbeatMs'] as int).clamp(1000, 30000);
    _heartbeat = Timer.periodic(
      Duration(milliseconds: interval),
      (_) => _beat(),
    );
    _start(cursor < 0);
  }

  void reconnect({bool? onlyHttp}) {
    if (closed) return;
    httpOnly = onlyHttp ?? httpOnly;
    _upgradeFailed = false;
    _disconnect();
    if (_waitingForCore) {
      recovering = true;
      transport = '';
      request = null;
      notifyListeners();
      return;
    }
    _start(true);
  }

  void _start(bool recover) {
    recovering = recover;
    _after = cursor;
    request = null;
    transport = '';
    notifyListeners();
    unawaited(_calibrate());
    unawaited(_pollLoop(_generation));
  }

  Future<void> _calibrate() async {
    final generation = _generation;
    if (_sampling == generation || closed) return;
    _sampling = generation;
    var best = 2000;
    var valid = 0;
    try {
      for (var i = 0; i < 3 && !closed; i++) {
        final start = _clock.elapsedMilliseconds;
        final sample = await _api(_http, origin, '/time', '', cancel: _stop);
        if (generation != _generation) return;
        final end = _clock.elapsedMilliseconds;
        final t1 = sample['t1'] as int, t2 = sample['t2'] as int;
        final delay = end - start - (t2 - t1);
        if (t1 > t2 || delay < -1 || delay >= 2000) continue;
        valid++;
        if (delay >= best) continue;
        best = delay.clamp(0, 1999);
        _offset = (t1 - start + t2 - end) ~/ 2;
        _calibrated = true;
      }
    } on Object {
      // Retain the last monotonic estimate while the core restarts.
    } finally {
      if (_sampling == generation) _sampling = null;
      if (!closed && generation == _generation) {
        _clockSamples = valid;
        _clockRttMs = valid == 0 ? null : best;
        notifyListeners();
      }
    }
  }

  Future<void> _beat() async {
    if (_waitingForCore) return;
    unawaited(_calibrate());
    try {
      if (_socket case final WebSocket socket) {
        socket.add('{"type":"heartbeat"}');
      } else {
        await call('/heartbeat', method: 'POST');
      }
    } on Object catch (e) {
      if (e is BeaconError && e.code == 'invalid_session') _expire();
    }
    if (!closed) notifyListeners();
  }

  Future<void> _pollLoop(int generation) async {
    final cancel = _poll = CancelToken();
    bool active() => generation == _generation && !cancel.isCancelled;
    final modes = caps['transports'] as List;
    var wait = modes.contains('http-long-polling')
        ? (caps['maxWaitMs'] as int).clamp(0, 25000)
        : 0;
    var delay = 500;
    while (active()) {
      try {
        if (recovering) {
          _reconnects++;
          await refresh();
          if (!active()) return;
          _after = cursor;
          recovering = false;
          error = null;
        }
        if (transport.isEmpty) {
          transport = wait > 0 ? 'HTTP' : 'HTTP short';
          notifyListeners();
          if (!httpOnly &&
              modes.contains('websocket') &&
              _retry?.isActive != true) {
            unawaited(_upgrade(generation));
          }
        }
        final batch = await call(
          '/events?after=$_after&waitMs=$wait',
          cancel: cancel,
        );
        if (!active()) return;
        final events = batch['events'] as List;
        for (final event in events) {
          if (!_receive(event)) {
            await refresh();
            if (!active()) return;
            if (cursor < _after) throw const BeaconError('cursor_expired');
          }
        }
        delay = 500;
        if (wait == 0 || events.isEmpty) {
          await Future<void>.delayed(
            Duration(milliseconds: wait == 0 ? 650 : 50),
          );
        }
      } on Object catch (e) {
        if (!active()) return;
        if (e is BeaconError && e.code == 'invalid_session') return _expire();
        recovering = true;
        request = null;
        transport = '';
        error = e is BeaconError ? e.code : 'network';
        notifyListeners();
        if (error == 'cursor_expired') continue;
        if (wait > 0) _downgrades++;
        wait = 0;
        await Future<void>.delayed(
          Duration(milliseconds: error == 'rate_limited' ? 60000 : delay),
        );
        delay = (delay * 2).clamp(500, 10000);
      }
    }
  }

  Future<void> _upgrade(int generation) async {
    if (closed ||
        _connecting != null ||
        generation != _generation ||
        recovering) {
      return;
    }
    _retry?.cancel();
    HttpClient? client;
    WebSocket? ws;
    bool current() => generation == _generation && !closed;
    try {
      final url = Uri.parse('$origin/api/v1$path/ws');
      client = _connecting = fixedProxyClient(
        currentCoreAuthority,
        origin: url,
      );
      final target = url.replace(scheme: url.scheme == 'https' ? 'wss' : 'ws');
      ws = await WebSocket.connect(
        target.toString(),
        customClient: client,
        compression: CompressionOptions.compressionOff,
      ).timeout(const Duration(seconds: 5));
      if (!current() || recovering) return;
      ws.pingInterval = const Duration(seconds: 15);
      ws.add(
        jsonEncode({'type': 'hello', 'after': _after, 'sessionToken': token}),
      );
      final helloTimer = Timer(const Duration(seconds: 5), ws.close);
      try {
        await for (final frame in ws) {
          if (!current()) return;
          final event = jsonDecode(frame as String) as Json;
          if (event['type'] == 'room.closed' ||
              event['code'] == 'invalid_session') {
            return _expire();
          }
          if (_socket == null) {
            if (event['type'] != 'hello' ||
                event['sessionId'] != id ||
                recovering ||
                _after > cursor) {
              return;
            }
            helloTimer.cancel();
            _socket = ws;
            _poll?.cancel();
            _upgradeFailed = false;
            transport = 'WebSocket';
            notifyListeners();
          } else if (event['type'] == 'heartbeat') {
            continue;
          } else if (event['type'] == 'ack' || event['type'] == 'error') {
            if (event['requestId'] == null) return;
            _pending.remove(event['requestId'])?.complete(event);
          } else if (!_receive(event)) {
            await refresh();
            if (cursor < _after) return;
          }
        }
      } finally {
        helloTimer.cancel();
      }
    } on Object catch (e) {
      if (current() && e is BeaconError && e.code == 'invalid_session') {
        _expire();
      }
    } finally {
      unawaited(ws?.close());
      client?.close(force: true);
      if (current()) {
        _connecting = null;
        if (_socket != null) {
          _downgrades++;
          _disconnect();
          final next = _generation;
          _retry = Timer(const Duration(seconds: 5), () => _upgrade(next));
          _start(true);
        } else {
          _upgradeFailures++;
          _upgradeFailed = true;
          _retry = Timer(
            const Duration(seconds: 15),
            () => _upgrade(generation),
          );
          notifyListeners();
        }
      }
    }
  }

  bool _receive(Json event) {
    final seq = event['seq'] as int;
    if (seq <= _after) return true;
    if (seq != _after + 1) throw const BeaconError('cursor_expired');
    _after = seq;
    final type = event['type'] as String;
    if (seq <= cursor) {
      if (type != 'playback.request' ||
          event['sourceEpoch'] != epoch ||
          event['mediaRevision'] != revision) {
        return true;
      }
    } else if (type.endsWith('.changed') || event['sourceEpoch'] != epoch) {
      return false;
    }
    final data = event['data'] as Json;
    if (type == 'media.update') {
      snapshot['media'] = data['media'];
      snapshot['mediaRevision'] = event['mediaRevision'];
      snapshot['playback'] = null;
      snapshot['awaitingPlayback'] = false;
      request = null;
      for (final device in devices) {
        device['status'] = '';
        device.remove('bufferingSinceMs');
      }
    } else if (event['mediaRevision'] != revision) {
      return false;
    } else if (type == 'member.status') {
      for (final device in devices.where(
        (d) => d['sessionId'] == event['senderSessionId'],
      )) {
        if (device['status'] == data['status']) continue;
        device['status'] = data['status'];
        device['bufferingSinceMs'] = data['status'] == 'buffering'
            ? event['receivedAtMs']
            : null;
      }
    } else if (type == 'playback.request') {
      final remaining = ((event['receivedAtMs'] as int) + 5000 - now).clamp(
        0,
        5000,
      );
      if (publishing && remaining > 0) {
        request = data;
        _requestExpiry?.cancel();
        _requestExpiry = Timer(
          Duration(milliseconds: remaining),
          dismissRequest,
        );
      }
    } else if (type.startsWith('playback.') && data['stateNo'] is int) {
      if (data['stateNo'] > (playback?['stateNo'] ?? 0)) {
        snapshot['playback'] = data;
        _seekPlayback = type == 'playback.seek' ? data : null;
        snapshot['awaitingPlayback'] = false;
      }
    }
    if (seq > cursor) snapshot['seq'] = seq;
    _applied++;
    if (_calibrated && event['receivedAtMs'] is int) {
      _lastDelayMs = now - (event['receivedAtMs'] as int);
    }
    notifyListeners();
    return true;
  }

  void _disconnect() {
    _generation++;
    _poll?.cancel();
    _retry?.cancel();
    _connecting?.close(force: true);
    _connecting = null;
    unawaited(_socket?.close());
    _socket = null;
    for (final ack in _pending.values) {
      ack.complete(null);
    }
    _pending.clear();
  }

  void _expire() {
    if (!closed) {
      scheduleMicrotask(() {
        if (!closed) onExpired?.call();
      });
    }
  }

  @override
  void dispose() {
    closed = true;
    _stop.cancel();
    _disconnect();
    _heartbeat?.cancel();
    _requestExpiry?.cancel();
    unawaited(_network?.cancel());
    unawaited(_routes?.cancel());
    notifyListeners();
    super.dispose();
  }
}
