import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;

import '../../core/emby/emby_client.dart';
import '../../core/emby/models/models.dart';
import '../../core/log/app_log.dart';
import '../../core/net/business_http.dart';
import '../../core/net/network_profile.dart';
import '../../core/net/proxy.dart';
import 'offline_paths.dart';
import 'offline_record.dart';

/// A shared token bucket for all slots, with at most 100 ms of burst credit.
class DownloadBudget {
  DownloadBudget(this.bytesPerSecond);
  final int Function() bytesPerSecond;
  final _clock = Stopwatch()..start();
  int _last = 0;
  double _available = 0;
  Future<void> take(int bytes, CancelToken token) async {
    while (bytes > 0) {
      if (token.isCancelled) throw token.cancelError!;
      final rate = bytesPerSecond();
      if (rate <= 0) return;
      final now = _clock.elapsedMicroseconds;
      _available = min(
        max(1.0, rate / 10),
        _available + rate * (now - _last) / 1e6,
      );
      _last = now;
      final used = min(bytes, _available.floor());
      bytes -= used;
      _available -= used;
      if (bytes > 0) {
        await Future<void>.delayed(
          Duration(milliseconds: (1000 * bytes / rate).ceil().clamp(1, 50)),
        );
      }
    }
  }
}

bool unsupportedSource(MediaSourceInfo source) =>
    (source.isHls &&
        !source.supportsDirectPlay &&
        !source.supportsDirectStream) ||
    (source.liveStreamId?.isNotEmpty ?? false) ||
    source.container?.toLowerCase() == 'm3u8' ||
    RegExp(
      r'\.m3u8(?:[?#]|$)',
      caseSensitive: false,
    ).hasMatch(source.path ?? '');

void _checkMime(Headers headers) {
  final mime =
      headers.value('content-type')?.split(';').first.toLowerCase() ?? '';
  if (mime.contains('mpegurl')) throw DownloadError.unsupported;
  if (mime.contains('html') || mime.contains('json')) {
    throw DownloadError.invalid;
  }
}

void _checkHeader(List<int> bytes, {bool videoStart = true}) {
  final head = utf8
      .decode(bytes, allowMalformed: true)
      .trimLeft()
      .toLowerCase();
  if (head.startsWith('#extm3u')) throw DownloadError.unsupported;
  if (bytes.isEmpty ||
      head.startsWith('<!doctype') ||
      head.startsWith('<html') ||
      head.startsWith('<head>') ||
      head.startsWith('<body') ||
      head.startsWith('<error>') ||
      head.startsWith('{"') ||
      (videoStart &&
          (head.isEmpty ||
              head.startsWith('<?xml') ||
              head.startsWith('{') ||
              head.startsWith('[')))) {
    throw DownloadError.invalid;
  }
}

class OfflineDownloader {
  OfflineDownloader(
    this._readAccount,
    this.record, {
    required this.disk,
    required this.budget,
    required this.onChange,
  });
  final ({EmbyClient client, bool strmDirect}) Function() _readAccount;
  OfflineRecord record;
  final DiskProbe disk;
  final DownloadBudget budget;
  final void Function(OfflineRecord) onChange;
  // Keep URLs, credentials and transport settings together for one attempt.
  late ({EmbyClient client, bool strmDirect}) _account;
  EmbyClient get client => _account.client;
  late Dio _dio;
  Dio _openDio() => businessDio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 30),
      responseType: ResponseType.stream,
      validateStatus: (_) => true,
    ),
    server: Uri.parse(client.serverUrl),
    proxyPrivate: client.proxyPrivate,
    routeOverride: client.routeOverride,
    allowBadCert: client.ignoreCertificateErrors,
  );
  var _request = CancelToken();
  final _stopped = Completer<void>();
  void reconnect() => _request.cancel();

  void cancel() {
    if (!_stopped.isCompleted) _stopped.complete();
    _request.cancel();
  }

  void _check() {
    if (_request.isCancelled) throw _request.cancelError!;
  }

  // Stopping a Dio stream listener alone leaves the upstream body running.
  void _abortResponse() {
    _check();
    _request.cancel();
    _request = CancelToken();
  }

  void _update(OfflineRecord value) {
    record = value;
    onChange(value);
  }

  Future<OfflineRecord> run() async {
    final changes = coreChanges.listen((_) => reconnect());
    try {
      if (record.item.type == 'TvChannel' || unsupportedSource(record.source)) {
        throw DownloadError.unsupported;
      }
      await Directory(record.dir).create(recursive: true);
      if (await FileSystemEntity.isLink(record.dir) ||
          await FileSystemEntity.isLink(record.part.path)) {
        throw DownloadError.disk;
      }
      var attempts = 0;
      download:
      while (!_stopped.isCompleted) {
        if (!coreReady || attempts > 0 || _request.isCancelled) {
          _update(record.copyWith(status: DownloadStatus.reconnecting));
          do {
            await Future.any([
              _stopped.future,
              Future<void>.delayed(
                Duration(milliseconds: 250 << min(attempts, 4)),
              ),
            ]);
            if (_stopped.isCompleted) break download;
          } while (!coreReady);
        }
        _account = _readAccount();
        _request = CancelToken();
        _dio = _openDio();
        final routes = routeChanges.listen((profile) {
          if (profile.serverMode(client.routeOverride) ==
              NetworkMode.subscription) {
            reconnect();
          }
        });
        try {
          _update(record.copyWith(status: DownloadStatus.downloading));
          await _attempt(retrying: attempts > 0);
          _check();
          await record.part.rename(record.movie.path);
          return record.copyWith(
            status: DownloadStatus.completed,
            completedAt: DateTime.now().toUtc(),
          );
        } on Object catch (error) {
          if (_stopped.isCompleted) break;
          if (_request.isCancelled || !coreReady) {
            attempts = 0;
            continue;
          }
          if (error is FileSystemException ||
              (error is DownloadError && error != DownloadError.size)) {
            rethrow;
          }
          if (++attempts > 3) rethrow;
          _abortResponse();
        } finally {
          _dio.close(force: true);
          await routes.cancel();
        }
      }
      return record.copyWith(
        status: DownloadStatus.paused,
        bytes: await record.part.exists() ? await record.part.length() : 0,
      );
    } finally {
      await changes.cancel();
    }
  }

  Future<void> _attempt({required bool retrying}) async {
    final itemId = record.item.id;
    final response = await client.getPlaybackInfo(
      itemId,
      PlaybackInfoRequest(
        userId: client.credentials.userId,
        mediaSourceId: record.source.id,
        deviceProfile: DeviceProfile.libmpvDefault(),
        isPlayback: false,
        autoOpenLiveStream: false,
      ),
      cancelToken: _request,
    );
    final source = response.mediaSources
        .where((s) => s.id == record.source.id)
        .firstOrNull;
    if (source == null) throw DownloadError.source;
    if (unsupportedSource(source)) throw DownloadError.unsupported;
    final size = source.isStrm ? 0 : source.size ?? 0;
    var offset = await record.part.exists() ? await record.part.length() : 0;
    if (size > 0 &&
        record.expectedBytes > 0 &&
        size != record.expectedBytes &&
        offset > 0) {
      await record.part.delete();
      offset = 0;
    }
    // PlaybackInfo may omit the size supplied by the item detail. STRM sizes
    // describe the pointer, so only reuse a prior transfer's size on resume.
    final expected = size > 0 || (source.isStrm && offset == 0)
        ? size
        : record.expectedBytes;
    _update(
      record.copyWith(
        source: MediaSourceInfo.fromJson({
          ...source.toJson(),
          if (source.name?.isNotEmpty != true) 'Name': ?record.source.name,
          if ((source.runTimeTicks ?? 0) <= 0)
            'RunTimeTicks': ?record.source.runTimeTicks,
        }),
        expectedBytes: expected,
        bytes: offset,
        etag: offset == 0 ? '' : record.etag,
      ),
    );
    var space = await disk(record.dir);
    final issue = space.check(expected, existing: offset);
    if (issue != null) throw issue;
    _check();
    if (expected <= 0 || offset != expected) {
      final routes = [
        if (_account.strmDirect &&
            source.isStrm &&
            (source.directStreamUrl?.isNotEmpty ?? false))
          false,
        true,
      ];
      for (final forceStatic in routes) {
        try {
          final url = client.buildStreamUrl(
            itemId,
            source,
            forceStatic: forceStatic,
          );
          while (await _transfer(url, size, space)) {
            space = await disk(record.dir);
          }
          break;
        } on Object catch (e) {
          if (forceStatic ||
              (!retrying && e is EmbyApiException && e.statusCode != null) ||
              e is FileSystemException ||
              e == DownloadError.disk ||
              e == DownloadError.space ||
              e == DownloadError.fat32) {
            rethrow;
          }
          _abortResponse();
          space = await disk(record.dir);
          AppLog.error('Offline direct stream unavailable', e);
        }
      }
    }
    final length = await record.part.length();
    _update(
      record.copyWith(
        status: DownloadStatus.verifying,
        bytes: length,
        expectedBytes: record.expectedBytes > 0 ? record.expectedBytes : length,
      ),
    );
    if (record.expectedBytes > 0 && record.bytes != record.expectedBytes) {
      if (record.bytes > record.expectedBytes) await record.part.delete();
      throw DownloadError.size;
    }
    try {
      final handle = await record.part.open();
      try {
        _checkHeader(await handle.read(1024));
      } finally {
        await handle.close();
      }
    } on DownloadError {
      await record.part.delete();
      rethrow;
    }
    await _attachments();
    await record.save();
  }

  Future<Response<ResponseBody>> _get(String url, {int offset = 0}) =>
      _dio.get<ResponseBody>(
        url,
        cancelToken: _request,
        options: Options(
          headers: {
            if (sameHttpOrigin(Uri.parse(client.serverUrl), Uri.parse(url)))
              ...client.imageHeaders,
            'Accept-Encoding': 'identity',
            if (offset > 0) ...{
              'Range': 'bytes=$offset-',
              if (record.etag.isNotEmpty) 'If-Range': record.etag,
            },
          },
        ),
      );

  // A CDN can cap the range. Return true when another range is needed.
  Future<bool> _transfer(String url, int size, DiskSpace space) async {
    final part = record.part;
    final existing = await part.exists() ? await part.length() : 0;
    var offset = existing;
    final response = await _get(url, offset: offset);
    final code = response.statusCode;
    final stream = response.data!.stream;
    final headers = response.headers;
    final previous = record;
    final tag = headers.value('etag') ?? (code == 206 ? record.etag : '');
    Future<void> discardPrefix() async {
      if (existing > 0) await part.delete();
      _update(record.copyWith(bytes: 0, expectedBytes: size, etag: ''));
    }

    int total = size;
    int end = 0;
    try {
      if (code == 403 || code == 410 || code == 416) {
        if (code == 416) await discardPrefix();
        throw EmbyApiException('Stream expired', statusCode: code);
      }
      if (code != 200 && code != 206) {
        throw const HttpException('Stream unavailable');
      }
      _checkMime(headers);
      final length = int.tryParse(headers.value('content-length') ?? '');
      if (code == 206) {
        final range = RegExp(
          r'^bytes (\d+)-(\d+)/(\d+)$',
          caseSensitive: false,
        ).firstMatch(headers.value('content-range') ?? '');
        end = int.parse(range?[2] ?? '0') + 1;
        total = int.parse(range?[3] ?? '0');
        if (range == null ||
            int.parse(range[1]!) != offset ||
            end <= offset ||
            end > total ||
            (length != null && length != end - offset) ||
            (record.expectedBytes > 0 && total != record.expectedBytes) ||
            (record.etag.isNotEmpty && record.etag != tag)) {
          await discardPrefix();
          throw const HttpException('Range changed');
        }
      } else {
        offset = 0;
        if (total <= 0) {
          final changed = record.etag.isNotEmpty && tag != record.etag;
          total = changed || record.expectedBytes <= 0
              ? length ?? 0
              : record.expectedBytes;
        }
        end = total;
      }
      if (total > 0 && record.expectedBytes == 0) {
        space = await disk(record.dir);
      }
      final issue = space.check(total, existing: existing);
      if (issue != null) throw issue;
      // Never associate a replacement ETag with the old file during a pause.
      if (offset == 0 && existing > 0) await part.delete();
      _update(
        record.copyWith(
          bytes: offset,
          expectedBytes: total,
          etag: tag.startsWith('W/') ? '' : tag,
        ),
      );
      await record.save();
      _check();
    } catch (_) {
      await stream.listen(null, onError: (_) {}).cancel();
      rethrow;
    }
    final handle = await part.open(
      mode: offset == 0 ? FileMode.write : FileMode.append,
    );
    final watch = Stopwatch()..start();
    final head = <int>[];
    final start = offset;
    var since = offset;
    var checkedAt = offset;
    try {
      await for (final chunk in stream) {
        _check();
        if (head.length < 1024) {
          head.addAll(chunk.take(1024 - head.length));
          if (head.length >= 16) _checkHeader(head, videoStart: start == 0);
        }
        final next = offset + chunk.length;
        if (end > 0 && next > end) throw DownloadError.size;
        if (total <= 0) {
          // Fresh probes include this prefix and the manager's peer reservations.
          if (offset == start || offset - checkedAt >= 4 << 20) {
            space = await disk(record.dir);
            checkedAt = offset;
          }
          final issue = space.check(next, existing: checkedAt);
          if (issue != null) throw issue;
        }
        await budget.take(chunk.length, _request);
        await handle.writeFrom(chunk);
        offset += chunk.length;
        if (watch.elapsedMilliseconds >= 300) {
          _update(
            record.copyWith(
              bytes: offset,
              speed: ((offset - since) * 1000 / watch.elapsedMilliseconds)
                  .round(),
            ),
          );
          since = offset;
          watch.reset();
        }
      }
      _check();
      _checkHeader(head, videoStart: start == 0);
    } on DownloadError catch (error) {
      if (error != DownloadError.space && error != DownloadError.fat32) {
        await handle.truncate(start);
        _update(
          previous.copyWith(
            bytes: start,
            expectedBytes: start == 0 ? size : previous.expectedBytes,
            etag: start == 0 ? '' : previous.etag,
          ),
        );
      }
      rethrow;
    } finally {
      try {
        await handle.flush();
      } finally {
        await handle.close();
      }
    }
    if (end > 0 && offset != end) throw DownloadError.size;
    return offset < total;
  }

  Future<bool> _asset(String Function() url, File file) async {
    try {
      final response = await _get(url());
      if (response.statusCode != 200) throw DownloadError.invalid;
      _checkMime(response.headers);
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response.data!.stream) {
        _check();
        if (bytes.length + chunk.length > 32 << 20) {
          throw DownloadError.invalid;
        }
        await budget.take(chunk.length, _request);
        bytes.add(chunk);
      }
      final data = bytes.takeBytes();
      _checkHeader(data.take(1024).toList(), videoStart: false);
      final issue = (await disk(record.dir)).check(data.length);
      if (issue != null) throw issue;
      await file.parent.create(recursive: true);
      if (await FileSystemEntity.isLink(file.parent.path) ||
          await FileSystemEntity.isLink(file.path)) {
        throw DownloadError.disk;
      }
      await file.writeAsBytes(data);
      return true;
    } catch (error) {
      _abortResponse();
      AppLog.error('Optional offline resource skipped', error);
      return false;
    }
  }

  Future<void> _attachments() async {
    final item = record.item, source = record.source;
    if (record.withSubtitles) {
      final paths = <int, String>{};
      for (final sub in source.subtitleStreams.where(
        (s) => s.isExternal && s.index >= 0,
      )) {
        final lang = safeName(
          sub.language ?? 'und',
          limit: 12,
        ).replaceAll(RegExp('[^a-zA-Z0-9_-]'), '_');
        final ext = safeExtension(sub.codec, 'srt');
        final name = 'sub_${sub.index}_$lang.$ext';
        if (await _asset(
          () => client.buildSubtitleUrl(item.id, source.id, sub, format: ext),
          File(p.join(record.dir, 'subtitles', name)),
        )) {
          paths[sub.index] = 'subtitles/$name';
        }
      }
      _update(record.copyWith(subtitles: paths));
    }
    if (record.withArtwork) {
      await _asset(
        () =>
            client.imageUrl(item.seriesId ?? item.id, 'Primary', maxWidth: 500),
        record.poster,
      );
      await _asset(
        () => client.imageUrl(
          item.parentBackdropItemId ?? item.seriesId ?? item.id,
          'Backdrop',
          maxWidth: 1600,
        ),
        record.backdrop,
      );
    }
  }
}
