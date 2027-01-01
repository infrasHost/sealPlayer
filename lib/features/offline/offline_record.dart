import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../../core/emby/models/base_item.dart';
import '../../core/emby/models/media_source_info.dart';
import '../../core/emby/models/media_stream.dart';
import 'offline_paths.dart';

enum DownloadStatus {
  queued,
  downloading,
  reconnecting,
  verifying,
  paused,
  failed,
  completed,
  missing,
}

String downloadId(String serverId, String itemId, String sourceId) => sha256
    .convert(utf8.encode(jsonEncode([serverId, itemId, sourceId])))
    .toString()
    .substring(0, 16);

/// Never persist upstream URLs, paths or opening credentials, including in nested sources.
Object? _snapshot(Object? value) => switch (value) {
  Map map => {
    for (final entry in map.entries)
      if (!const {
        'Path',
        'DirectStreamUrl',
        'TranscodingUrl',
        'DeliveryUrl',
        'OpenToken',
        'LiveStreamId',
      }.contains(entry.key))
        entry.key: _snapshot(entry.value),
  },
  List list => list.map(_snapshot).toList(),
  _ => value,
};

class OfflineRecord {
  const OfflineRecord({
    required this.dir,
    required this.serverId,
    this.nativeId,
    required this.serverName,
    required this.item,
    required this.source,
    required this.video,
    required this.createdAt,
    this.status = DownloadStatus.queued,
    this.withSubtitles = true,
    this.withArtwork = true,
    this.subtitles = const {},
    this.expectedBytes = 0,
    this.bytes = 0,
    this.speed = 0,
    this.etag = '',
    this.error,
    this.completedAt,
    this.localPositionTicks = 0,
    this.localPlayed = false,
    this.isPrivate = false,
    this.progressUpdatedAt,
    this.syncedAt,
  });
  final String dir, serverId, serverName, video, etag;

  /// Emby's server ID. [serverId] is the local account key, including the user.
  final String? nativeId;
  final DateTime createdAt;
  final DateTime? completedAt, progressUpdatedAt, syncedAt;
  final BaseItem item;
  final MediaSourceInfo source;
  final DownloadStatus status;
  final DownloadError? error;
  final bool withSubtitles, withArtwork, localPlayed, isPrivate;
  final int expectedBytes, bytes, speed, localPositionTicks;
  final Map<int, String> subtitles;

  String get id => downloadId(serverId, item.id, source.id);
  int get runTimeTicks => (source.runTimeTicks ?? 0) > 0
      ? source.runTimeTicks!
      : item.runTimeTicks ?? 0;
  String get key => 'downloads.item.$id';
  bool get done =>
      status == DownloadStatus.completed || status == DownloadStatus.missing;
  bool get running =>
      status == DownloadStatus.downloading ||
      status == DownloadStatus.reconnecting ||
      status == DownloadStatus.verifying;
  bool get pending =>
      progressUpdatedAt != null &&
      (syncedAt == null || progressUpdatedAt!.isAfter(syncedAt!));
  double get fraction =>
      expectedBytes <= 0 ? 0 : (bytes / expectedBytes).clamp(0, 1);
  File get movie => File(p.join(dir, video));
  File get part => File('${movie.path}.part');
  File get poster => File(p.join(dir, 'poster.jpg'));
  File get backdrop => File(p.join(dir, 'backdrop.jpg'));
  File get manifest => File(p.join(dir, 'manifest.json'));
  String subtitlePath(int index) =>
      p.joinAll([dir, ...subtitles[index]!.split('/')]);

  factory OfflineRecord.create({
    required String root,
    required String serverId,
    String? nativeId,
    required String serverName,
    required BaseItem item,
    required MediaSourceInfo source,
    bool withSubtitles = true,
    bool withArtwork = true,
    bool isPrivate = false,
  }) {
    final id = downloadId(serverId, item.id, source.id);
    final ext = source.isStrm ? 'mkv' : safeExtension(source.container, 'mkv');
    return OfflineRecord(
      dir: taskDirectory(root, item.displayTitle, id),
      serverId: serverId,
      nativeId: nativeId,
      serverName: serverName,
      item: item,
      source: source,
      video: 'video.$ext',
      createdAt: DateTime.now().toUtc(),
      withSubtitles: withSubtitles,
      withArtwork: withArtwork,
      expectedBytes: source.isStrm ? 0 : source.size ?? 0,
      localPositionTicks: item.userData?.playbackPositionTicks ?? 0,
      localPlayed: item.userData?.played ?? false,
      isPrivate: isPrivate,
    );
  }

  OfflineRecord copyWith({
    String? nativeId,
    BaseItem? item,
    MediaSourceInfo? source,
    DownloadStatus? status,
    DownloadError? error,
    Map<int, String>? subtitles,
    int? bytes,
    int? expectedBytes,
    int? speed,
    String? etag,
    DateTime? completedAt,
    int? localPositionTicks,
    bool? localPlayed,
    bool? isPrivate,
    DateTime? progressUpdatedAt,
    DateTime? syncedAt,
  }) => OfflineRecord(
    dir: dir,
    serverId: serverId,
    nativeId: nativeId ?? this.nativeId,
    serverName: serverName,
    video: video,
    createdAt: createdAt,
    item: item ?? this.item,
    source: source ?? this.source,
    status: status ?? this.status,
    error: status != null ? error : error ?? this.error,
    withSubtitles: withSubtitles,
    withArtwork: withArtwork,
    subtitles: subtitles ?? this.subtitles,
    bytes: bytes ?? this.bytes,
    expectedBytes: expectedBytes ?? this.expectedBytes,
    speed: speed ?? (status == null ? this.speed : 0),
    etag: etag ?? this.etag,
    completedAt: completedAt ?? this.completedAt,
    localPositionTicks: localPositionTicks ?? this.localPositionTicks,
    localPlayed: localPlayed ?? this.localPlayed,
    isPrivate: isPrivate ?? this.isPrivate,
    progressUpdatedAt: progressUpdatedAt ?? this.progressUpdatedAt,
    syncedAt: syncedAt ?? this.syncedAt,
  );

  Map<String, Object?> toJson({bool index = false}) => {
    'version': 1,
    'serverId': serverId,
    'nativeId': ?nativeId,
    'serverName': serverName,
    'createdAt': createdAt.toIso8601String(),
    'completedAt': ?completedAt?.toIso8601String(),
    'video': video,
    'status': status.name,
    'error': ?error?.name,
    'expectedBytes': expectedBytes,
    'bytes': bytes,
    'etag': etag,
    'withSubtitles': withSubtitles,
    'withArtwork': withArtwork,
    'localPlayed': localPlayed,
    'localPositionTicks': localPositionTicks,
    if (isPrivate) 'isPrivate': true,
    'progressUpdatedAt': ?progressUpdatedAt?.toIso8601String(),
    'syncedAt': ?syncedAt?.toIso8601String(),
    if (index) ...{
      'dir': dir,
      'item': {
        'Id': item.id,
        'Name': item.name,
        'Type': ?item.type,
        'ProductionYear': ?item.productionYear,
        'SeriesId': ?item.seriesId,
        'SeriesName': ?item.seriesName,
        'SeasonId': ?item.seasonId,
        'ParentIndexNumber': ?item.parentIndexNumber,
        'IndexNumber': ?item.indexNumber,
        'RunTimeTicks': ?item.runTimeTicks,
        if (item.providerIds.isNotEmpty) 'ProviderIds': item.providerIds,
      },
      'source': {
        'Id': source.id,
        'Container': ?source.container,
        'Name': ?source.name,
        'RunTimeTicks': ?source.runTimeTicks,
        'Size': ?source.size,
      },
    } else ...{
      'item': _snapshot({...item.toJson(), if (!withArtwork) 'Chapters': []}),
      'source': _snapshot(source.toJson()),
      'subtitles': [
        for (final stream in source.subtitleStreams)
          if (subtitles.containsKey(stream.index))
            {
              'stream': _snapshot(stream.toJson()),
              'path': subtitles[stream.index],
            },
      ],
    },
  };

  factory OfflineRecord.decode(String json, {String? directory}) {
    final data = jsonDecode(json) as Map<String, dynamic>;
    DateTime? date(String key) => DateTime.tryParse(data[key] ?? '');
    final video = data['video'] as String;
    final subs = <int, String>{};
    if (data['version'] != 1 ||
        !RegExp(r'^video\.[a-z0-9]{1,8}$').hasMatch(video)) {
      throw const FormatException('Invalid video');
    }
    for (final sub in data['subtitles'] ?? []) {
      final stream = MediaStream.fromJson(sub['stream']);
      final path = sub['path'] as String;
      if (!RegExp(
        r'^subtitles/sub_[0-9]+_[a-zA-Z0-9_-]{1,12}\.[a-z0-9]{1,8}$',
      ).hasMatch(path)) {
        throw const FormatException('Invalid subtitle');
      }
      subs[stream.index] = path;
    }
    final record = OfflineRecord(
      dir: directory ?? data['dir'],
      serverId: data['serverId'],
      nativeId: data['nativeId'] as String?,
      serverName: data['serverName'],
      item: BaseItem.fromJson(data['item']),
      source: MediaSourceInfo.fromJson(data['source']),
      video: video,
      createdAt: date('createdAt')!,
      completedAt: date('completedAt'),
      status: DownloadStatus.values.byName(data['status']),
      error: data['error'] == null
          ? null
          : DownloadError.values.byName(data['error']),
      expectedBytes: data['expectedBytes'],
      bytes: data['bytes'],
      etag: data['etag'],
      withSubtitles: data['withSubtitles'],
      withArtwork: data['withArtwork'],
      subtitles: subs,
      localPlayed: data['localPlayed'],
      localPositionTicks: data['localPositionTicks'],
      isPrivate: data['isPrivate'] == true,
      progressUpdatedAt: date('progressUpdatedAt'),
      syncedAt: date('syncedAt'),
    );
    if (!validDownloadPath(record.dir) ||
        !p.basename(record.dir).endsWith('_${record.id}')) {
      throw const FormatException('Wrong task directory');
    }
    return record;
  }

  Future<void> save() async {
    await Directory(dir).create(recursive: true);
    final tmp = File('${manifest.path}.tmp');
    if (await FileSystemEntity.isLink(dir) ||
        await FileSystemEntity.isLink(tmp.path)) {
      throw DownloadError.disk;
    }
    await tmp.writeAsString(jsonEncode(toJson()), flush: true);
    await tmp.rename(manifest.path);
  }

  Future<OfflineRecord> load() async {
    final record = OfflineRecord.decode(
      await manifest.readAsString(),
      directory: dir,
    );
    if (record.id != id || record.video != video) {
      throw const FormatException('Unexpected manifest');
    }
    return record;
  }

  /// A completed index entry may outlive a removable drive or a replaced file.
  Future<bool> readable() async {
    if (status != DownloadStatus.completed) return false;
    try {
      if (await FileSystemEntity.isLink(dir) ||
          await FileSystemEntity.isLink(manifest.path) ||
          await FileSystemEntity.isLink(movie.path)) {
        return false;
      }
      final saved = await load();
      if (saved.createdAt != createdAt ||
          saved.isPrivate != isPrivate ||
          saved.runTimeTicks != runTimeTicks ||
          saved.nativeId != null && saved.nativeId != nativeId) {
        return false;
      }
      final file = await movie.open();
      try {
        final length = await file.length();
        return length > 0 &&
            (expectedBytes <= 0 || length == expectedBytes) &&
            await file.readByte() >= 0;
      } finally {
        await file.close();
      }
    } on Object {
      return false;
    }
  }

  Future<OfflineRecord> reconcile() async {
    final length = await movie.exists() ? await movie.length() : 0;
    if (length > 0 && (expectedBytes <= 0 || length == expectedBytes)) {
      return copyWith(status: DownloadStatus.completed, bytes: length);
    }
    if (done) return copyWith(status: DownloadStatus.missing);
    return copyWith(
      status: running || status == DownloadStatus.queued
          ? DownloadStatus.paused
          : null,
      bytes: await part.exists() ? await part.length() : 0,
    );
  }
}
