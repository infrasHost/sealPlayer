import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:ffi/ffi.dart';
import 'package:path/path.dart' as p;

import 'core_http.dart';
import 'core_job.dart';
import 'network_profile.dart';

const coreDigest =
    '5494cbf262129911f44f66ce43aea144036a4076fd2eb15d4f7eec5afe673ef8';
String _nonce() {
  final rng = Random.secure();
  return List.generate(
    24,
    (_) => rng.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

// Do not send either credential to a port until Windows confirms the listening PID and address.
bool _ownsPorts(int pid, int data, int control) {
  final read = DynamicLibrary.open('iphlpapi.dll')
      .lookupFunction<
        Uint32 Function(
          Pointer<Void>,
          Pointer<Uint32>,
          Int32,
          Uint32,
          Int32,
          Uint32,
        ),
        int Function(Pointer<Void>, Pointer<Uint32>, int, int, int, int)
      >('GetExtendedTcpTable');
  final size = calloc<Uint32>();
  try {
    if (read(nullptr, size, 0, 2, 3, 0) != 122 ||
        size.value < 4 ||
        size.value > 16 * 1024 * 1024) {
      return false;
    }
    final capacity = size.value;
    final table = calloc<Uint32>((capacity + 3) ~/ 4);
    try {
      if (read(table.cast(), size, 0, 2, 3, 0) != 0) return false;
      final found = <int>{};
      final n = table[0];
      if (4 + n * 24 > capacity) return false;
      for (var i = 0; i < n; i++) {
        final b = 1 + i * 6;
        final raw = table[b + 2];
        final port = ((raw & 255) << 8) | ((raw >> 8) & 255);
        if (port != data && port != control) continue;
        if (table[b + 1] != 0x0100007f || table[b + 5] != pid) return false;
        found.add(port);
      }
      return found.length == 2;
    } finally {
      calloc.free(table);
    }
  } finally {
    calloc.free(size);
  }
}

// This client is only used by checked internal endpoints or with an explicitly fixed proxy.
class _LocalHttp extends HttpOverrides {
  HttpClient client() => super.createHttpClient(null);
}

/// Scope the authenticated inbound identity, never the socket destination.
String scopedAuthority(
  String authority, {
  required bool emby,
  bool proxyPrivate = false,
  NetworkRoute routeOverride = NetworkRoute.inherit,
}) => emby
    ? authority.replaceFirst(
        RegExp('^seal:'),
        '${embyUser(routeOverride, proxyPrivate)}:',
      )
    : authority;

HttpClient fixedProxyClient(String authority) =>
    routeCoreHttp(_LocalHttp().client(), () => authority, null)
      ..connectionTimeout = const Duration(seconds: 6);

class CoreProcess {
  CoreProcess._(
    this._process,
    this._job,
    this._home,
    this.port,
    this._auth,
    this._control,
    this._secret,
  ) {
    unawaited(_process.exitCode.then((_) => _alive = false));
  }
  final Process _process;
  final CoreJob _job;
  final Directory _home;
  final int port;
  final String _auth, _secret;
  final int _control;
  // Only these two controller operations are available to the dashboard.
  // Never return raw metadata or a controller address/bearer to the caller.
  Future<
    ({
      List<({String id, String category, int up, int down, String start})> rows,
      int up,
      int down,
      int memory,
    })
  >
  panelConnections() async {
    final data = await _panelControl();
    int number(Object? n) => n is int && n >= 0 ? n : 0;
    final rows =
        <({String id, String category, int up, int down, String start})>[];
    for (final row in (data['connections'] as List? ?? const []).take(4096)) {
      if (row is! Map || row['metadata'] is! Map) continue;
      final user = row['metadata']['inboundUser'];
      if (user != 'seal' && !(user is String && user.startsWith('emby'))) continue;
      final id = row['id'];
      if (id is! String || !_connectionId.hasMatch(id)) continue;
      final start = DateTime.tryParse(
        row['start'] is String ? row['start'] : '',
      );
      if (start == null) continue;
      rows.add((
        id: id,
        category: user == 'seal' ? 'Other' : 'Emby',
        up: number(row['upload']),
        down: number(row['download']),
        start: start.toUtc().toIso8601String(),
      ));
    }
    return (
      rows: rows,
      up: number(data['uploadTotal']),
      down: number(data['downloadTotal']),
      memory: number(data['memory']),
    );
  }

  static final _connectionId = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );
  Future<void> disconnectPanelConnection(String id) async {
    if (!_connectionId.hasMatch(id)) throw const FormatException('connection');
    await _panelControl(id: id);
  }

  Future<Map> _panelControl({String? id}) async {
    if (!alive || !_ownsPorts(_job.pid, port, _control)) {
      throw StateError('offline');
    }
    final client = _LocalHttp().client()
      ..connectionTimeout = const Duration(seconds: 2)
      ..findProxy = (_) => 'DIRECT';
    try {
      Future<Map> request() async {
        final req = await client.openUrl(
          id == null ? 'GET' : 'DELETE',
          Uri.http(
            '127.0.0.1:$_control',
            id == null ? '/connections' : '/connections/$id',
          ),
        );
        if (!alive || !_ownsPorts(_job.pid, port, _control)) {
          throw StateError('offline');
        }
        req.followRedirects = false;
        req.headers.set('Authorization', 'Bearer $_secret');
        final r = await req.close();
        if (r.statusCode < 200 || r.statusCode >= 300) {
          throw StateError('controller unavailable');
        }
        final bytes = <int>[];
        await for (final chunk in r) {
          if (bytes.length + chunk.length > 4 * 1024 * 1024) {
            throw StateError('snapshot too large');
          }
          bytes.addAll(chunk);
        }
        return id == null ? jsonDecode(utf8.decode(bytes)) as Map : const {};
      }

      return await request().timeout(const Duration(seconds: 3));
    } finally {
      client.close(force: true);
    }
  }

  bool _alive = true;
  bool get alive => _alive;
  String get authority => 'seal:$_auth@127.0.0.1:$port';
  Future<int> get exited => _process.exitCode;
  Future<void>? _stopping;
  Future<void> stop() => _stopping ??= _close();
  Future<void> _close() async {
    _alive = false;
    _job.close();
    await _process.exitCode;
    try {
      await _home.delete(recursive: true);
    } on FileSystemException {
      /* Handles may still be closing. No plaintext configuration was written. */
    }
  }

  static Future<CoreProcess> start(
    NetworkProfile profile,
    Directory parent,
    ({String server, String bypass})? windows, {
    File? executable,
  }) async {
    final file =
        executable ??
        File(
          p.join(
            p.dirname(Platform.resolvedExecutable),
            'mihomo',
            'mihomo.exe',
          ),
        );
    if (!await file.exists() ||
        (await sha256.bind(file.openRead()).first).toString() != coreDigest) {
      throw StateError('core unavailable');
    }
    await parent.create(recursive: true);
    final sys = p.join(Platform.environment['SystemRoot']!, 'System32');
    final identity = await Process.run(
      p.join(sys, 'whoami.exe'),
      ['/user', '/fo', 'csv', '/nh'],
      stdoutEncoding: null,
      stderrEncoding: null,
    );
    // Account names follow the console code page; the SID itself is always ASCII.
    final sid = RegExp(
      r'S-1-[0-9-]+',
    ).firstMatch(latin1.decode(identity.stdout as List<int>))?.group(0);
    if (identity.exitCode != 0 || sid == null) {
      throw StateError('private directory unavailable');
    }
    for (var attempt = 0; attempt < 3; attempt++) {
      final home = await parent.createTemp('session-');
      Process? child;
      CoreJob? job;
      bool returned = false;
      try {
        final acl = await Process.run(
          p.join(sys, 'icacls.exe'),
          [home.path, '/inheritance:r', '/grant:r', '*$sid:(OI)(CI)F'],
          stdoutEncoding: null,
          stderrEncoding: null,
        );
        if (acl.exitCode != 0) {
          throw StateError('private directory unavailable');
        }
        final s1 = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
        late int port, ctl;
        try {
          port = s1.port;
          final s2 = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
          ctl = s2.port;
          await s2.close();
        } finally {
          await s1.close();
        }
        final pw = _nonce(), secret = _nonce();
        final config = coreConfig(
          profile,
          dataPort: port,
          controlPort: ctl,
          password: pw,
          secret: secret,
          windows: windows,
        );
        // Explicit allowlist: no inherited proxy/CLASH/MIHOMO or TLS overrides.
        final env = {
          for (final e in Platform.environment.entries)
            if ({
              'SYSTEMROOT',
              'WINDIR',
              'SYSTEMDRIVE',
              'COMSPEC',
              'TEMP',
              'TMP',
            }.contains(e.key.toUpperCase()))
              e.key: e.value,
        };
        child = await Process.start(
          file.path,
          ['-d', home.path, '-f', '-'],
          environment: env,
          includeParentEnvironment: false,
          workingDirectory: home.path,
        );
        unawaited(child.stdout.drain<void>());
        unawaited(child.stderr.drain<void>());
        job = CoreJob.attach(child.pid, expectExecutable: file.absolute.path);
        bool dead = false;
        unawaited(child.exitCode.then((_) => dead = true));
        child.stdin.add(utf8.encode(jsonEncode(config)));
        await child.stdin.close();
        for (var n = 0; n < 90 && !dead; n++) {
          if (_ownsPorts(child.pid, port, ctl)) {
            await _probe(port: port, control: ctl, secret: secret, auth: pw);
            if (dead || !_ownsPorts(child.pid, port, ctl)) break;
            returned = true;
            return CoreProcess._(child, job, home, port, pw, ctl, secret);
          }
          await Future<void>.delayed(const Duration(milliseconds: 75));
        }
      } finally {
        if (!returned) {
          job?.close();
          if (child != null) {
            // Once assigned, the job handle identifies the process even after exit.
            if (job == null) child.kill();
            await child.exitCode;
          }
          if (await home.exists()) await home.delete(recursive: true);
        }
      }
    }
    throw StateError('core not ready');
  }

  static Future<void> _probe({
    required int port,
    required int control,
    required String secret,
    required String auth,
  }) async {
    final http = _LocalHttp().client()
      ..connectionTimeout = const Duration(seconds: 2)
      ..findProxy = (_) => 'DIRECT';
    final ping = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final path = '/${_nonce()}';
    var hits = 0;
    ping.listen((r) {
      if (r.uri.path == path && r.method == 'GET') {
        hits++;
        r.response.statusCode = 204;
      } else {
        r.response.statusCode = 404;
      }
      unawaited(r.response.close());
    });
    try {
      Future<int> get(Uri u, {String? bearer}) async {
        final req = await http.getUrl(u);
        req.followRedirects = false;
        if (bearer != null) req.headers.set('Authorization', 'Bearer $bearer');
        final res = await req.close().timeout(const Duration(seconds: 3));
        await res.drain<void>().timeout(const Duration(seconds: 3));
        return res.statusCode;
      }

      final ver = Uri.http('127.0.0.1:$control', '/version');
      if (await get(ver) != 401 || await get(ver, bearer: secret) != 200) {
        throw StateError('control authentication');
      }
      final dest = Uri.http('127.0.0.1:${ping.port}', path);
      http.findProxy = (_) => 'PROXY 127.0.0.1:$port';
      if (await get(dest) != 407 || hits != 0) {
        throw StateError('proxy authentication');
      }
      http.findProxy = (_) => 'PROXY seal:$auth@127.0.0.1:$port';
      if (await get(dest) != 204 || hits != 1) {
        throw StateError('proxy readiness');
      }
    } finally {
      http.close(force: true);
      await ping.close(force: true);
    }
  }
}
