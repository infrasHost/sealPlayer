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
      _available = min(rate / 10, _available + rate * (now - _last) / 1e6);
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
    source.isHls ||
    source.container?.toLowerCase() == 'm3u8' ||
    (source.path ?? '').toLowerCase().endsWith('.m3u8');

void _checkHeader(List<int> bytes) {
  final head = utf8
      .decode(bytes, allowMalformed: true)
      .trimLeft()
      .toLowerCase();
  if (head.startsWith('#extm3u')) throw DownloadError.unsupported;
  if (head.isEmpty ||
      head.startsWith('<!doctype') ||
      head.startsWith('<html') ||
      head.startsWith('{') ||
      head.startsWith('[')) {
    throw DownloadError.invalid;
  }
}

class OfflineDownloader {
  OfflineDownloader(
    this.client,
    this.record, {
    required this.disk,
    required this.budget,
    required this.onChange,
    this.strmDirect = false,
  });
  final EmbyClient client;
  OfflineRecord record;
  final DiskProbe disk;
  final DownloadBudget budget;
  final void Function(OfflineRecord) onChange;
  final bool strmDirect;
  late final Dio _dio = businessDio(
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
  void cancel() {
    if (!_stopped.isCompleted) _stopped.complete();
    _request.cancel();
  }

  void _check() {
    if (_request.isCancelled) throw _request.cancelError!;
  }

  void _update(OfflineRecord value) {
    record = value;
    onChange(value);
  }

  Future<OfflineRecord> run() async {
    final changes = coreChanges.listen((_) {
      _request.cancel();
    });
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
            if (_stopped.isCompleted) {
              return record.copyWith(status: DownloadStatus.paused);
            }
          } while (!coreReady);
        }
        _request = CancelToken();
        _update(record.copyWith(status: DownloadStatus.downloading));
        try {
          await _attempt();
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
          if (error is DownloadError || error is FileSystemException) rethrow;
          if (++attempts > 3) rethrow;
        }
      }
      return record.copyWith(
        status: DownloadStatus.paused,
        bytes: await record.part.exists() ? await record.part.length() : 0,
      );
    } finally {
      await changes.cancel();
      _dio.close(force: true);
    }
  }

  Future<void> _attempt() async {
    final itemId = record.item.id;
    final response = await client.getPlaybackInfo(
      itemId,
      PlaybackInfoRequest(
        userId: client.credentials.userId,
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
    final expected = source.isStrm
        ? record.expectedBytes
        : source.size ?? record.expectedBytes;
    _update(record.copyWith(source: source, expectedBytes: expected));
    final offset = await record.part.exists() ? await record.part.length() : 0;
    final space = await disk(record.dir);
    final issue = space.check(expected, existing: offset);
    if (issue != null) throw issue;
    _check();
    if (expected <= 0 || offset != expected) {
      final urls = [
        if (strmDirect &&
            source.isStrm &&
            (source.directStreamUrl?.isNotEmpty ?? false))
          client.buildStreamUrl(itemId, source),
        client.buildStreamUrl(itemId, source, forceStatic: true),
      ];
      for (final (i, url) in urls.indexed) {
        try {
          await _transfer(url, space);
          break;
        } on Object catch (e) {
          if (i == urls.length - 1 ||
              e is FileSystemException ||
              e == DownloadError.space ||
              e == DownloadError.fat32) {
            rethrow;
          }
          _check();
          AppLog.error('Offline direct stream unavailable', e);
        }
      }
    }
    _update(
      record.copyWith(
        status: DownloadStatus.verifying,
        bytes: await record.part.length(),
      ),
    );
    if (record.expectedBytes > 0 && record.bytes != record.expectedBytes) {
      if (record.bytes > record.expectedBytes) await record.part.delete();
      throw DownloadError.size;
    }
    final handle = await record.part.open();
    try {
      _checkHeader(await handle.read(1024));
    } finally {
      await handle.close();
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

  Future<void> _transfer(String url, DiskSpace space) async {
    final part = record.part;
    var offset = await part.exists() ? await part.length() : 0;
    final response = await _get(url, offset: offset);
    final code = response.statusCode;
    final stream = response.data!.stream;
    final headers = response.headers;
    final tag = headers.value('etag') ?? '';
    int total = record.expectedBytes;
    try {
      if (code == 416) {
        if (await part.exists()) await part.delete();
        throw const HttpException('Range expired');
      }
      if (code != 200 && code != 206) {
        throw const HttpException('Stream unavailable');
      }
      final mime =
          headers
              .value('content-type')
              ?.split(';')
              .first
              .trim()
              .toLowerCase() ??
          '';
      if (mime.contains('mpegurl')) throw DownloadError.unsupported;
      if (mime.contains('html') || mime.contains('json')) {
        throw DownloadError.invalid;
      }
      if (code == 206) {
        final range = RegExp(
          r'^bytes (\d+)-(\d+)/(\d+)$',
        ).firstMatch(headers.value('content-range') ?? '');
        if (range == null ||
            int.parse(range[1]!) != offset ||
            int.parse(range[2]!) >= int.parse(range[3]!) ||
            (record.etag.isNotEmpty && tag.isNotEmpty && record.etag != tag)) {
          if (await part.exists()) await part.delete();
          throw const HttpException('Range changed');
        }
        final length = int.parse(range[3]!);
        if (total > 0 && total != length) throw DownloadError.size;
        total = length;
      } else {
        offset = 0;
        if (total <= 0) {
          total = int.tryParse(headers.value('content-length') ?? '') ?? 0;
        }
      }
      final issue = space.check(total, existing: offset);
      if (issue != null) throw issue;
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
    var since = offset;
    try {
      await for (final chunk in stream) {
        _check();
        if (offset < 1024 && head.length == offset) {
          head.addAll(chunk.take(1024 - head.length));
          if (head.length >= 16) _checkHeader(head);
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
    } finally {
      try {
        await handle.flush();
      } finally {
        await handle.close();
      }
    }
  }

  Future<bool> _asset(String url, File file) async {
    try {
      final response = await _get(url);
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response.data!.stream) {
        _check();
        if (response.statusCode != 200 ||
            bytes.length + chunk.length > 32 << 20) {
          throw DownloadError.invalid;
        }
        await budget.take(chunk.length, _request);
        bytes.add(chunk);
      }
      if (bytes.isEmpty) throw DownloadError.invalid;
      await file.parent.create(recursive: true);
      if (await FileSystemEntity.isLink(file.parent.path) ||
          await FileSystemEntity.isLink(file.path)) {
        throw DownloadError.disk;
      }
      await file.writeAsBytes(bytes.takeBytes());
      return true;
    } catch (error) {
      _check();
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
        final url = client.buildSubtitleUrl(
          item.id,
          source.id,
          sub,
          format: ext,
        );
        if (await _asset(url, File(p.join(record.dir, 'subtitles', name)))) {
          paths[sub.index] = 'subtitles/$name';
        }
      }
      _update(record.copyWith(subtitles: paths));
    }
    if (record.withArtwork) {
      await _asset(
        client.imageUrl(item.seriesId ?? item.id, 'Primary', maxWidth: 500),
        record.poster,
      );
      await _asset(
        client.imageUrl(
          item.parentBackdropItemId ?? item.seriesId ?? item.id,
          'Backdrop',
          maxWidth: 1600,
        ),
        record.backdrop,
      );
    }
  }
}
