import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';

import 'core_process.dart';
import 'panel_assets.dart';
import 'panel_browser.dart';

/// One loopback listener, one browser document and one short-lived pairing.
/// Callbacks are typed operations; this service cannot relay a controller URL.
class LocalPanel {
  LocalPanel._(
    this._server,
    this._assets,
    this._core,
    this.nodes,
    this.selected,
    this.select,
    this.measure,
    this.onChange,
    this.lifetime,
  );
  final HttpServer _server;
  final PanelAssets _assets;
  final CoreProcess _core;
  final List<String> nodes;
  final String selected;
  final Future<void> Function(String) select;
  final Future<int> Function(String) measure;
  final void Function() onChange;
  final Duration lifetime;
  final _rng = Random.secure();
  String _random() =>
      base64Url.encode(List.generate(24, (_) => _rng.nextInt(256)));
  late String? pairingCode = _rng.nextInt(100000000).toString().padLeft(8, '0');
  String? _key;
  bool _closed = false, _polling = false;
  int _tries = 0, _sequence = 0;
  late final DateTime _until = DateTime.now().add(lifetime);
  late final Timer _expire;
  Timer? _timer;
  final _sockets = <WebSocket, String>{};
  final _anon = <String, String>{};
  final _history = <String, int>{};
  String get origin => 'http://127.0.0.1:${_server.port}';
  bool get active => !_closed && _core.alive && DateTime.now().isBefore(_until);
  late final String _index = utf8.decode(_assets.get('/index.html')!);
  late final String _csp = () {
    final hashes = RegExp(r'<script(?:\s[^>]*)?>([^<]+)</script>')
        .allMatches(_index)
        .map(
          (m) =>
              "'sha256-${base64.encode(sha256.convert(utf8.encode(m[1]!)).bytes)}'",
        )
        .join(' ');
    return "default-src 'none'; script-src 'self' $hashes; style-src 'self' 'unsafe-inline'; font-src 'self'; img-src 'self' data:; connect-src 'self' ws://127.0.0.1:${_server.port}; frame-src 'none'; frame-ancestors 'none'; worker-src 'none'; object-src 'none'; form-action 'none'; base-uri 'none'";
  }();
  static Future<LocalPanel> start({
    required PanelAssets assets,
    required CoreProcess core,
    required List<String> nodes,
    required String selected,
    required Future<void> Function(String) select,
    required Future<int> Function(String) measure,
    required void Function() onChange,
    Duration lifetime = const Duration(minutes: 30),
  }) async {
    final s = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final p = LocalPanel._(
      s,
      assets,
      core,
      List.unmodifiable(nodes),
      selected,
      select,
      measure,
      onChange,
      lifetime,
    );
    p._expire = Timer(lifetime, p.stop);
    s.idleTimeout = const Duration(seconds: 8);
    s.listen(
      p._serve,
      onError: (Object _) {
        unawaited(p.stop());
      },
    );
    return p;
  }

  HttpResponse? _selecting;

  /// A verified node replacement also revokes this listener. Deliver its one
  /// success receipt before closing the request that caused the replacement.
  Future<void> acknowledgeSelection() async {
    final response = _selecting;
    if (response == null || _closed) return;
    _selecting = null;
    try {
      response.statusCode = HttpStatus.noContent;
      await response.close().timeout(const Duration(milliseconds: 500));
    } on Object {
      /* The node was committed even if the tab left. */
    }
  }

  Future<void>? _stopping;
  Future<void> stop() => _stopping ??= _stop();
  Future<void> _stop() async {
    _closed = true;
    _key = null;
    pairingCode = null;
    _expire.cancel();
    _timer?.cancel();
    _anon.clear();
    final sockets = _sockets.keys.toList();
    _sockets.clear();
    for (final ws in sockets) {
      unawaited(ws.close(WebSocketStatus.goingAway).catchError((_) {}));
    }
    await _server.close(force: true);
    onChange();
  }

  static Future<String> _body(HttpRequest r, int limit) async {
    if (r.contentLength > limit) throw const FormatException();
    final bytes = <int>[];
    await for (final chunk in r.timeout(const Duration(seconds: 3))) {
      if (bytes.length + chunk.length > limit) throw const FormatException();
      bytes.addAll(chunk);
    }
    return utf8.decode(bytes);
  }

  String? _alias(String s) {
    final index = nodes.indexOf(s);
    return index < 0 ? null : 'Node ${index + 1}';
  }

  String? _node(String alias) {
    final n = int.tryParse(alias.replaceFirst('Node ', ''));
    return n != null && n > 0 && n <= nodes.length && alias == 'Node $n'
        ? nodes[n - 1]
        : null;
  }

  Map<String, Object?> _proxies() {
    final names = [for (final n in nodes) _alias(n)!];
    return {
      'proxies': {
        for (final n in names)
          n: {
            'name': n,
            'type': 'Proxy',
            'alive': true,
            'history': [
              if (_history[n] != null)
                {
                  'time': DateTime.now().toUtc().toIso8601String(),
                  'delay': _history[n],
                },
            ],
          },
        if (names.isNotEmpty)
          'Seal': {
            'name': 'Seal',
            'type': 'Selector',
            'all': names,
            'now': _alias(selected),
            'history': [],
            'testUrl': 'https://cp.cloudflare.com/generate_204',
          },
        'GLOBAL': {
          'name': 'GLOBAL',
          'type': 'Selector',
          'all': [if (names.isNotEmpty) 'Seal'],
          'now': names.isEmpty ? '' : 'Seal',
          'history': [],
        },
      },
    };
  }

  Future<void> _serve(HttpRequest r) async {
    final out = r.response;
    void deny([int status = 403]) {
      out.statusCode = status;
    }

    void json(Object value) {
      out.headers.contentType = ContentType.json;
      out.write(jsonEncode(value));
    }

    var upgraded = false;
    try {
      out.headers.set('Cache-Control', 'no-store');
      out.headers.set('Referrer-Policy', 'no-referrer');
      out.headers.set('X-Content-Type-Options', 'nosniff');
      out.headers.set('Content-Security-Policy', _csp);
      out.headers.set('Cross-Origin-Resource-Policy', 'same-origin');
      out.headers.set('X-Frame-Options', 'DENY');
      final u = r.uri, path = u.path, m = r.method;
      final sender = r.headers.value('origin');
      if (!active ||
          r.headers.value('host') != '127.0.0.1:${_server.port}' ||
          !r.connectionInfo!.remoteAddress.isLoopback ||
          u.hasAuthority ||
          u.hasFragment ||
          sender != null && sender != origin ||
          r.headers.value('sec-fetch-site') == 'cross-site') {
        deny();
        return;
      }
      if (path == '/pair' && m == 'POST' && !u.hasQuery) {
        if (sender != origin || pairingCode == null || _tries >= 5) {
          deny();
          return;
        }
        _tries++;
        final code = await _body(r, 8);
        if (!active || code != pairingCode) {
          deny();
          return;
        }
        pairingCode = null;
        _key = _random();
        out.headers.contentType = ContentType.text;
        out.write(_key);
        onChange();
        return;
      }
      if (!path.startsWith('/api/')) {
        if (m != 'GET' || u.hasQuery) {
          deny(404);
          return;
        }
        if (path == '/' ||
            const {
              '/overview',
              '/proxies',
              '/connections',
              '/logs',
              '/setup',
            }.contains(path)) {
          out.headers.contentType = ContentType.html;
          out.write(panelLanding);
          return;
        }
        if (path == '/panel.html') {
          out.headers.contentType = ContentType.html;
          out.write(_index);
          return;
        }
        if (path == '/seal.js' || path == '/config.js') {
          out.headers.contentType = ContentType(
            'text',
            'javascript',
            charset: 'utf-8',
          );
          out.write(
            path == '/seal.js'
                ? panelBridge
                : "window.__METACUBEXD_CONFIG__={defaultBackendURL:location.origin+'/api',githubToken:''};",
          );
          return;
        }
        if (!RegExp(
          r'^/(?:_nuxt/[A-Za-z0-9_.-]+\.(?:js|css|woff2|ttf)|favicon\.(?:ico|svg)|(?:apple-touch-icon-180x180|pwa-192x192)\.png)$',
        ).hasMatch(path)) {
          deny(404);
          return;
        }
        final bytes = _assets.get(path);
        if (bytes == null) {
          deny(404);
          return;
        }
        out.headers.set('content-type', switch (path.split('.').last) {
          'js' => 'text/javascript',
          'css' => 'text/css',
          'woff2' => 'font/woff2',
          'ttf' => 'font/ttf',
          'svg' => 'image/svg+xml',
          'png' => 'image/png',
          _ => 'image/x-icon',
        });
        out.add(bytes);
        return;
      }
      final route = path.substring(4);
      final key = _key;
      if (key == null) {
        deny(401);
        return;
      }
      if (WebSocketTransformer.isUpgradeRequest(r)) {
        final protocols = (r.headers.value('sec-websocket-protocol') ?? '')
            .split(',')
            .map((s) => s.trim())
            .toList();
        if (m != 'GET' ||
            sender != origin ||
            protocols.length != 2 ||
            protocols.first != 'seal-panel' ||
            protocols.last != key ||
            !{'/logs', '/connections', '/memory', '/traffic'}.contains(route) ||
            _sockets.length >= 12) {
          deny();
          return;
        }
        if (u.query.isNotEmpty &&
            !(route == '/logs' &&
                RegExp(
                  r'^level=(?:debug|info|warning|error|silent)$',
                ).hasMatch(u.query))) {
          deny();
          return;
        }
        final ws = await WebSocketTransformer.upgrade(
          r,
          protocolSelector: (_) => 'seal-panel',
        );
        upgraded = true;
        if (!active) {
          await ws.close();
          return;
        }
        _sockets[ws] = route;
        ws.pingInterval = const Duration(seconds: 10);
        ws.listen(
          (_) {
            unawaited(ws.close(WebSocketStatus.policyViolation));
          },
          onError: (Object _) => _sockets.remove(ws),
          onDone: () => _sockets.remove(ws),
        );
        if (route == '/logs') {
          ws.add(
            jsonEncode({'type': 'info', 'payload': 'Panel session connected'}),
          );
        }
        _timer ??= Timer.periodic(
          const Duration(seconds: 1),
          (_) => unawaited(_poll()),
        );
        return;
      }
      if (r.headers.value('authorization') != 'Bearer $key' ||
          m != 'GET' && sender != origin) {
        deny(401);
        return;
      }
      if (m == 'GET' && !u.hasQuery) {
        switch (route) {
          case '/version':
            json({'meta': true, 'version': 'mihomo (Seal Player)'});
            return;
          case '/configs':
            json({
              'mode': 'rule',
              'mode-list': ['rule'],
              'log-level': 'info',
              'allow-lan': false,
            });
            return;
          case '/proxies':
            json(_proxies());
            return;
          case '/providers/proxies':
          case '/providers/rules':
            json({'providers': {}});
            return;
          case '/connections':
            json(await _snapshot());
            return;
          case '/rules':
            json({'rules': []});
            return;
        }
      }
      if (m == 'PUT' && route == '/proxies/Seal' && !u.hasQuery) {
        final v = jsonDecode(await _body(r, 96));
        if (v is! Map || v.length != 1 || v['name'] is! String) {
          deny(400);
          return;
        }
        final n = _node(v['name']);
        if (n == null || !active) {
          deny();
          return;
        }
        if (_selecting != null) {
          deny(409);
          return;
        }
        _selecting = out;
        try {
          await select(n);
          if (identical(_selecting, out)) out.statusCode = 204;
        } finally {
          _selecting = null;
        }
        return;
      }
      if (m == 'GET' && RegExp(r'^/proxies/[^/]+/delay$').hasMatch(route)) {
        final n = _node(u.pathSegments[2]), q = u.queryParametersAll;
        if (n == null ||
            q.keys.any((k) => k != 'url' && k != 'timeout') ||
            q.values.any((v) => v.length != 1) ||
            q['url']?.single != 'https://cp.cloudflare.com/generate_204' ||
            q.containsKey('timeout') &&
                !RegExp(r'^\d{1,5}$').hasMatch(q['timeout']!.single)) {
          deny();
          return;
        }
        final ms = await measure(n);
        _history[_alias(n)!] = ms;
        json({'delay': ms});
        return;
      }
      if (m == 'DELETE' &&
          !u.hasQuery &&
          RegExp(r'^/connections/c[0-9]+$').hasMatch(route)) {
        final alias = route.split('/').last,
            id = _anon.entries.where((e) => e.value == alias).firstOrNull?.key;
        if (id == null) {
          deny(404);
          return;
        }
        await _core.disconnectPanelConnection(id);
        out.statusCode = 204;
        return;
      }
      deny(404);
    } on Object {
      if (!upgraded) {
        try {
          deny(400);
        } on Object {
          /* closed */
        }
      }
    } finally {
      if (!upgraded) {
        try {
          await out.close();
        } on Object {
          /* revoked */
        }
      }
    }
  }

  Future<Map<String, Object?>> _snapshot() async {
    final s = await _core.panelConnections();
    if (!active) throw StateError('closed');
    final ids = s.rows.map((r) => r.id).toSet();
    _anon.removeWhere((id, _) => !ids.contains(id));
    return {
      'uploadTotal': s.up,
      'downloadTotal': s.down,
      'memory': s.memory,
      'connections': [
        for (final r in s.rows)
          {
            'id': _anon.putIfAbsent(r.id, () => 'c${++_sequence}'),
            'start': r.start,
            'upload': r.up,
            'download': r.down,
            'chains': [r.category],
            'rule': '',
            'rulePayload': '',
            'metadata': {
              'network': 'tcp',
              'type': 'HTTP',
              'host': r.category,
              'sourceIP': '',
              'destinationIP': '',
              'sourcePort': '',
              'destinationPort': '',
              'process': '',
              'processPath': '',
            },
          },
      ],
    };
  }

  int? _up, _down;
  DateTime? _last;
  Future<void> _poll() async {
    if (!active || _polling || _sockets.isEmpty) return;
    _polling = true;
    try {
      final previous = _anon.values.toSet(),
          s = await _snapshot(),
          current = _anon.values.toSet(),
          now = DateTime.now();
      final up = s['uploadTotal'] as int, down = s['downloadTotal'] as int;
      final ms = _last == null ? 0 : now.difference(_last!).inMilliseconds;
      final rate = {
        'up': ms <= 0 ? 0 : max(0, up - (_up ?? up)) * 1000 ~/ ms,
        'down': ms <= 0 ? 0 : max(0, down - (_down ?? down)) * 1000 ~/ ms,
      };
      _up = up;
      _down = down;
      _last = now;
      for (final e in _sockets.entries.toList()) {
        if (e.value == '/logs') {
          for (final message in [
            if (current.difference(previous).isNotEmpty)
              'Business connection opened',
            if (previous.difference(current).isNotEmpty)
              'Business connection closed',
          ]) {
            e.key.add(jsonEncode({'type': 'info', 'payload': message}));
          }
        } else {
          e.key.add(
            jsonEncode(
              e.value == '/connections'
                  ? s
                  : e.value == '/traffic'
                  ? rate
                  : {'inuse': s['memory'], 'oslimit': 0},
            ),
          );
        }
      }
    } on Object {
      /* A failed sample must never expose a raw controller error. */
    } finally {
      _polling = false;
    }
  }
}
