import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart' show CancelToken;

import '../core/emby/emby_auth.dart';
import '../core/net/core_process.dart';
import '../core/net/network_profile.dart';
import '../core/net/tls_endpoint.dart';
import 'hls_manifest.dart';

const _timeout = Duration(seconds: 20);
const _playlistLimit = 2 << 20;
const _subtitleLimit = 16 << 20;
const _invalid = FormatException('Unsupported media resource');

enum _Kind { media, playlist, segment, subtitle }

typedef _Resource = ({Uri uri, _Kind kind});

/// A single upstream response. Closing its client cancels that read without
/// interrupting other ranges, HLS keys or subtitles.
class _Read {
  _Read(this.http, this.url, this.response)
    : chunks = StreamIterator(response.timeout(_timeout));
  final HttpClient http;
  final Uri url;
  final HttpClientResponse response;
  final StreamIterator<List<int>> chunks;
  final prefix = BytesBuilder(copy: false);

  Future<void> peek() async {
    while (prefix.length < 16 && await chunks.moveNext()) {
      prefix.add(chunks.current);
    }
  }

  Stream<List<int>> forward(void Function(int)? onBytes) async* {
    try {
      if (prefix.isNotEmpty) {
        onBytes?.call(prefix.length);
        yield prefix.takeBytes();
      }
      while (await chunks.moveNext()) {
        onBytes?.call(chunks.current.length);
        yield chunks.current;
      }
    } on IOException {
      // A revoked range can finish after the downstream listener was cancelled.
    } on TimeoutException {
      // End the short response so mpv can reconnect.
    } finally {
      await chunks.cancel();
    }
  }

  Future<List<int>> limited(int max) async {
    if (prefix.length > max) throw _invalid;
    final bytes = prefix;
    while (await chunks.moveNext()) {
      final chunk = chunks.current;
      if (chunk.length > max - bytes.length) throw _invalid;
      bytes.add(chunk);
    }
    return bytes.takeBytes();
  }
}

/// Only URLs registered by the session (or by its HLS rewriter) have handles.
/// The same listener is mpv's HTTP proxy: absolute requests to any other
/// authority, including CONNECT, are refused, never forwarded.
class MediaRelay {
  MediaRelay._(
    this._listener,
    this._core,
    this._server,
    this._auth,
    this._allowBadCert,
    this._proxyPrivate,
    this._routeOverride,
  );
  final HttpServer _listener;
  final String _core;
  final Uri _server;
  final EmbyCredentials _auth;
  final bool _allowBadCert, _proxyPrivate;
  final NetworkRoute _routeOverride;
  final _rng = Random.secure();
  final _paths = <String, _Resource>{};
  final _handles = <_Resource, String>{};
  final _clients = <HttpClient>{};
  bool _closed = false;
  _Read? _first;
  void Function(int bytes)? onMediaBytes;
  String _root = '';
  String get root => _root;
  late final String format;
  String get address => 'http://127.0.0.1:${_listener.port}';

  List<String> get loadCommand => [
    'loadfile',
    root,
    'replace',
    '-1',
    'demuxer=lavf,demuxer-lavf-format=$format${format == 'hls' ? ',access-references=yes' : ''}',
  ];

  /// Binding is separate from opening the upstream so the session can revoke
  /// a pending handshake immediately on close or a core change.
  static Future<MediaRelay> bind(
    String core,
    Uri server,
    EmbyCredentials auth, {
    required bool allowBadCert,
    bool proxyPrivate = false,
    NetworkRoute routeOverride = NetworkRoute.inherit,
  }) async {
    final local = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final relay = MediaRelay._(
      local,
      core,
      server,
      auth,
      allowBadCert,
      proxyPrivate,
      routeOverride,
    );
    local.listen(relay._serve);
    return relay;
  }

  Uri _target(Uri u) {
    if (_closed ||
        !{'http', 'https'}.contains(u.scheme) ||
        u.host.isEmpty ||
        u.port < 1 ||
        u.port > 65535 ||
        u.hasFragment ||
        u.authority.contains('@') ||
        u.toString().contains('\\')) {
      throw _invalid;
    }
    // Headers suffice at our origin. Never propagate an echoed application
    // token in a redirect or nested URL. Preserve third-party signatures byte for byte.
    if (_auth.token.isNotEmpty && u.hasQuery) {
      final original = u.query.split('&');
      final kept = original.where((field) {
        final i = field.indexOf('=');
        return i < 0 ||
            Uri.decodeQueryComponent(field.substring(i + 1)) != _auth.token;
      }).toList();
      if (kept.length != original.length) {
        final base = u.toString().split('?').first;
        return Uri.parse(kept.isEmpty ? base : '$base?${kept.join('&')}');
      }
    }
    return u;
  }

  Future<_Read> _open(Uri target, String? range, [CancelToken? cancel]) async {
    for (var hop = 0; hop <= 5; hop++) {
      if (cancel?.isCancelled == true) throw _invalid;
      final u = _target(target);
      final own = sameHttpOrigin(_server, u);
      final http = fixedProxyClient(
        scopedAuthority(
          _core,
          emby: true,
          proxyPrivate: own && _proxyPrivate,
          routeOverride: _routeOverride,
        ),
      )..autoUncompress = false;
      _clients.add(http);
      unawaited(cancel?.whenCancel.then((_) => _release(http)));
      if (_allowBadCert && matchesTlsEndpoint(_server, u)) {
        tlsExceptionOrigin[http] = _server;
      }
      try {
        final req = await http.getUrl(u).timeout(_timeout);
        req.followRedirects = false;
        req.headers.set('Accept-Encoding', 'identity');
        if (range != null) req.headers.set('Range', range);
        if (own) {
          req.headers.set('X-Emby-Authorization', _auth.authorizationHeader);
          if (_auth.isAuthenticated) {
            req.headers.set('X-Emby-Token', _auth.token);
          }
        }
        final r = await req.close().timeout(_timeout);
        if (!r.isRedirect) {
          if ((r.headers.value('content-encoding') ?? 'identity') !=
              'identity') {
            throw _invalid;
          }
          return _Read(http, u, r);
        }
        final next = r.headers.value('location');
        if (next == null) throw _invalid;
        target = u.resolve(next);
        _release(http);
      } catch (_) {
        _release(http);
        rethrow;
      }
    }
    throw _invalid;
  }

  void _release(HttpClient http) {
    if (_clients.remove(http)) http.close(force: true);
  }

  /// Inspect only the beginning of the actual GET, then hand the same stream
  /// to mpv. Explicit demuxer selection prevents a mislabeled redirector or
  /// external playlist from being auto-detected as a native network loader.
  Future<void> prepare(String location) async {
    try {
      final u = _target(Uri.parse(location));
      final first = _first = await _open(u, 'bytes=0-');
      if (_closed || !{200, 206}.contains(first.response.statusCode)) {
        throw _invalid;
      }
      await first.peek();
      format = _format(first.prefix.toBytes());
      _root = _handle(u, format == 'hls' ? _Kind.playlist : _Kind.media);
    } catch (_) {
      await close();
      throw _invalid;
    }
  }

  /// Warm the existing route without keeping an idle media stream open.
  Future<void> warm(String location, CancelToken cancel) async {
    final read = await _open(Uri.parse(location), 'bytes=0-15', cancel);
    _release(read.http);
  }

  /// A separate bounded read through the same route and origin policy as playback.
  Future<({String hash, int size})?> fingerprint([CancelToken? cancel]) async {
    final resource = _paths[Uri.parse(root).path];
    if (resource == null || resource.kind != _Kind.media) return null;
    const limit = 16 << 20;
    final read = await _open(resource.uri, 'bytes=0-${limit - 1}', cancel);
    try {
      final response = read.response;
      if (response.statusCode != HttpStatus.partialContent) return null;
      final range = RegExp(
        r'^bytes 0-(\d+)/(\d+)$',
      ).firstMatch(response.headers.value('content-range') ?? '');
      if (range == null) return null;
      final size = int.parse(range[2]!);
      final length = min(size, limit);
      if (length < 1 || int.parse(range[1]!) != length - 1) return null;
      final bytes = await read.limited(length);
      if (bytes.length != length || _closed) return null;
      final hash = await Isolate.run(() => md5.convert(bytes).toString());
      return (hash: hash, size: size);
    } finally {
      _release(read.http);
    }
  }

  String subtitle(String location) =>
      _handle(_target(Uri.parse(location)), _Kind.subtitle);

  String _handle(Uri url, _Kind kind) {
    final key = (uri: _target(url), kind: kind);
    final existing = _handles[key];
    if (existing != null) return '$address$existing';
    // Bound long-running live sessions. Recently issued handles remain stable
    // across refreshes; evicted segments cannot turn into a different resource.
    if (_paths.length >= 16384) {
      final old = _paths.keys.firstWhere(
        (p) => _paths[p]!.kind == _Kind.segment,
        orElse: () => throw _invalid,
      );
      _handles.remove(_paths.remove(old));
    }
    final nonce = base64Url.encode(List.generate(24, (_) => _rng.nextInt(256)));
    final suffix = RegExp(
      r'\.([a-zA-Z0-9]{1,6})$',
    ).firstMatch(url.path)?.group(1)?.toLowerCase();
    final ext = kind == _Kind.playlist
        ? 'm3u8'
        : kind == _Kind.subtitle &&
              !{'ass', 'ssa', 'vtt', 'srt'}.contains(suffix)
        ? 'srt'
        : suffix ?? 'bin';
    final path = '/$nonce.$ext';
    _paths[path] = key;
    _handles[key] = path;
    return '$address$path';
  }

  Future<void> _serve(HttpRequest req) async {
    final out = req.response;
    HttpClient? active;
    var writing = false;
    try {
      final resource = _paths[req.uri.path];
      if (_closed ||
          resource == null ||
          req.uri.hasQuery ||
          req.uri.hasFragment ||
          req.headers.value('host') != '127.0.0.1:${_listener.port}' ||
          (req.uri.hasScheme && req.uri.origin != address) ||
          req.headers['origin'] != null ||
          !{'GET', 'HEAD'}.contains(req.method)) {
        out.statusCode = 404;
        return;
      }
      final range = req.headers.value('range');
      if (range != null &&
          !RegExp(r'^bytes=(?:\d+-\d*|-\d+)$').hasMatch(range)) {
        out.statusCode = 416;
        return;
      }
      final manifest = resource.kind == _Kind.playlist;
      final sub = resource.kind == _Kind.subtitle;
      final isRoot = '$address${req.uri.path}' == root;
      final first = isRoot ? _first : null;
      if (isRoot) _first = null;
      final _Read read;
      if (first != null && (range == null || range == 'bytes=0-')) {
        read = first;
      } else {
        if (first != null) _release(first.http);
        read = await _open(resource.uri, manifest || sub ? null : range);
      }
      active = read.http;
      // A seek cancels the previous GET even when the origin is still sending.
      unawaited(
        out.done.then<void>(
          (_) => _release(read.http),
          onError: (Object _) => _release(read.http),
        ),
      );
      final r = read.response;
      if (!{200, 206}.contains(r.statusCode)) {
        out.statusCode = r.statusCode == 416 ? 416 : 502;
        final contentRange = r.headers.value('content-range');
        if (out.statusCode == 416 && contentRange != null) {
          out.headers.set('content-range', contentRange);
        }
        return;
      }
      out.headers.set('Cache-Control', 'no-store');
      if (manifest || sub) {
        if (range != null && range != 'bytes=0-') {
          out.statusCode = 416;
          return;
        }
        var bytes = await read.limited(sub ? _subtitleLimit : _playlistLimit);
        if (manifest) {
          final text = rewriteHls(
            utf8.decode(bytes),
            read.url,
            (url, playlist) =>
                _handle(url, playlist ? _Kind.playlist : _Kind.segment),
          );
          bytes = utf8.encode(text);
          out.headers.set('content-type', 'application/vnd.apple.mpegurl');
        } else {
          _checkSubtitle(bytes);
          out.headers.set('content-type', 'text/plain');
        }
        out.contentLength = bytes.length;
        if (req.method == 'GET') out.add(bytes);
      } else {
        out.statusCode = r.statusCode;
        for (final name in ['content-range', 'accept-ranges', 'content-type']) {
          final value = r.headers.value(name);
          if (value != null) out.headers.set(name, value);
        }
        out.contentLength = r.contentLength;
        if (req.method == 'GET') {
          writing = true;
          // HttpResponse can silently discard individual adds after a socket
          // error. A single subscription stops reading when mpv abandons a range.
          await out.addStream(read.forward(onMediaBytes));
        }
      }
    } catch (_) {
      if (!writing) {
        out.statusCode = 502;
        out.contentLength = 0;
      }
    } finally {
      if (active != null) _release(active);
      try {
        await out.close();
      } on Object {
        /* reader cancelled */
      }
    }
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _paths.clear();
    _handles.clear();
    _first = null;
    for (final client in _clients.toList()) {
      _release(client);
    }
    await _listener.close(force: true);
  }
}

String _format(Uint8List b) {
  final s = latin1.decode(b.take(64).toList());
  if (s.startsWith('#EXTM3U') || s.startsWith('\xef\xbb\xbf#EXTM3U')) {
    return 'hls';
  }
  if (s.length >= 8 &&
      {
        'ftyp',
        'moov',
        'mdat',
        'wide',
        'free',
        'styp',
      }.contains(s.substring(4, 8))) {
    return 'mov';
  }
  if (s.startsWith('\x1aE\xdf\xa3')) return 'matroska';
  if (s.startsWith('G') || (s.length > 4 && s[4] == 'G')) return 'mpegts';
  if (s.startsWith('RIFF') && s.length >= 12) {
    if (s.substring(8, 12) == 'AVI ') return 'avi';
    if (s.substring(8, 12) == 'WAVE') return 'wav';
  }
  if (s.startsWith('FLV')) return 'flv';
  if (s.startsWith('\x00\x00\x01\xba')) return 'mpeg';
  if (s.startsWith('0&\xb2u')) return 'asf';
  if (s.startsWith('OggS')) return 'ogg';
  if (s.startsWith('fLaC')) return 'flac';
  if (s.startsWith('ID3') ||
      (b.length > 1 && b[0] == 255 && (b[1] & 224) == 224)) {
    return 'mp3';
  }
  throw _invalid;
}

void _checkSubtitle(List<int> bytes) {
  // Admit text subtitles, not playlists disguised as .srt. Decode just the
  // signature; leave the actual encoding and glyph decoding to libmpv.
  final s = latin1
      .decode(bytes.take(4096).toList())
      .replaceFirst(RegExp('^\xef\xbb\xbf'), '')
      .trimLeft();
  if (s.startsWith('WEBVTT') ||
      s.startsWith('[Script Info]') ||
      RegExp(r'^(?:\d+\s+)?\d{1,3}:\d\d:\d\d[,.]\d{1,3}\s*-->').hasMatch(s)) {
    return;
  }
  throw _invalid;
}
