// Phase-one feasibility probe, not a production relay. One pre-authorized synthetic MP4 per run.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:sealplayer2/core/emby/emby_auth.dart';
import 'package:sealplayer2/core/net/tls_endpoint.dart';

Future<void> main(List<String> args) async {
  if (args.length == 1 && args.single == '--self-check') {
    final a = Uri.parse('https://127.0.0.1:8000');
    if (!matchesTlsEndpoint(a, a.resolve('/media')) ||
        matchesTlsEndpoint(a, a.replace(port: 8001)) ||
        matchesTlsEndpoint(a, a.replace(scheme: 'http'))) {
      throw StateError('origin guard');
    }
    stdout.writeln('origin guard OK');
    return;
  }
  final guard = await Process.run(
    '${Platform.environment['SystemRoot']}\\System32\\WindowsPowerShell\\v1.0\\powershell.exe',
    [
      '-NoProfile',
      '-NonInteractive',
      '-Command',
      r'''$ErrorActionPreference='Stop'; if ((Get-CimInstance Win32_ComputerSystem).Model -notmatch 'VMware|Virtual Machine|VirtualBox|KVM|QEMU') {exit 1}; if (@(Get-NetAdapter | Where-Object Status -eq 'Up').Count) {exit 2}''',
    ],
  );
  if (guard.exitCode != 0) {
    stdout.writeln('guard-refused');
    exitCode = 2;
    return;
  }
  final j =
      jsonDecode(await utf8.decoder.bind(stdin).join()) as Map<String, dynamic>;
  final uri = Uri.parse(j['start'] as String),
      server = Uri.parse(j['server'] as String);
  final targets = (j['targets'] as List).cast<String>().map(Uri.parse).toSet();
  if (!targets.contains(uri) ||
      targets.any(
        (u) =>
            u.scheme != 'https' ||
            u.host != '127.0.0.1' ||
            u.userInfo.isNotEmpty ||
            u.hasQuery ||
            u.hasFragment,
      )) {
    throw StateError('invalid fixture');
  }
  final context = SecurityContext(withTrustedRoots: false);
  if (j['trustForeign'] == true) {
    context.setTrustedCertificates(j['foreignCA'] as String);
  }
  final net = j['exception'] == true
      ? serverHttpClient(server, context: context)
      : HttpClient(context: context);
  final proxy = Uri.parse(j['proxy'] as String);
  if (proxy.scheme != 'http' ||
      proxy.host != '127.0.0.1' ||
      !RegExp(r'^probe:[a-f0-9]+$').hasMatch(proxy.userInfo)) {
    throw StateError('proxy guard');
  }
  net.findProxy = (_) => 'PROXY ${proxy.userInfo}@127.0.0.1:${proxy.port}';
  net.connectionTimeout = const Duration(seconds: 4);
  final auth = EmbyCredentials(
    deviceId: 'fixture',
    version: 'probe',
    userId: 'fixture',
    token: j['marker'] as String,
  );
  // No user-supplied URL at this listener. The native reader receives only a temporary resource handle.
  final local = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final rng = Random.secure();
  final path =
      '/${List.generate(24, (_) => rng.nextInt(256).toRadixString(16).padLeft(2, '0')).join()}.mp4';
  stdout.writeln('handle http://127.0.0.1:${local.port}$path');
  var busy = false;
  try {
    await for (final req in local) {
      if (busy || req.method != 'GET' || req.uri.toString() != path) {
        req.response.statusCode = 404;
        await req.response.close();
        continue;
      }
      busy = true;
      var target = uri;
      try {
        for (var n = 0; ; n++) {
          if (n > 3 || !targets.contains(target)) {
            throw StateError('target guard');
          }
          final r = await net.getUrl(target);
          r.followRedirects = false;
          if (matchesTlsEndpoint(server, target)) {
            r.headers.set('X-Emby-Token', auth.token);
            r.headers.set('X-Emby-Authorization', auth.authorizationHeader);
          }
          final response = await r.close().timeout(const Duration(seconds: 5));
          if (response.isRedirect) {
            final location = response.headers.value(HttpHeaders.locationHeader);
            if (location == null) throw StateError('missing location');
            await response.drain<void>();
            target = target.resolve(location);
            continue;
          }
          if (response.statusCode != 200 ||
              response.contentLength <= 0 ||
              response.contentLength > 100000) {
            throw StateError('invalid fixture media');
          }
          final sink = <int>[];
          await for (final chunk in response.timeout(
            const Duration(seconds: 5),
          )) {
            sink.addAll(chunk);
            if (sink.length > 100000) throw StateError('oversize fixture');
          }
          if (sink.length != response.contentLength) {
            throw StateError('partial fixture');
          }
          req.response.headers.contentType = ContentType('video', 'mp4');
          req.response.contentLength = sink.length;
          req.response.add(sink);
          stdout.writeln('fetched');
          break;
        }
      } on HandshakeException {
        req.response.statusCode = 502;
        stdout.writeln('tls-refused');
      } catch (_) {
        req.response.statusCode = 502;
        stdout.writeln('read-error');
      }
      await req.response.close();
      break;
    }
  } finally {
    await local.close(force: true);
    net.close(force: true);
  }
}
