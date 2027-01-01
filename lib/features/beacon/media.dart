part of 'beacon.dart';

// Emby interpolates item IDs into both HTTP paths and local subtitle folders.
final _nativeId = RegExp(r'^[A-Za-z0-9_-][A-Za-z0-9_.-]{0,511}$');

Future<String> nativeServerId(EmbyClient client, String? saved) async {
  final info = saved == null ? await client.getPublicSystemInfo() : null;
  final value = saved ?? info?['Id'] ?? info?['ServerId'];
  if (value is! String || !_nativeId.hasMatch(value)) {
    throw const BeaconError('missing_server');
  }
  return value;
}

String roomItem(Json media, String serverId) {
  if (media['serverId'] != serverId) throw const BeaconError('wrong_server');
  final item = media['itemId'];
  if (item is! String || !_nativeId.hasMatch(item)) {
    throw const BeaconError('bad_item');
  }
  return item;
}

Json embyMedia(
  String serverId,
  String itemId,
  String version, {
  double duration = 0,
}) {
  if (!_nativeId.hasMatch(serverId) ||
      !_nativeId.hasMatch(itemId) ||
      !_nativeId.hasMatch(version)) {
    throw const BeaconError('bad_item');
  }
  return {
    'serverId': serverId,
    'itemId': itemId,
    'mediaSourceId': version,
    if (duration > 0 && duration.isFinite)
      'durationMs': (duration * 1000).round(),
  };
}

typedef RoomLaunch = ({
  BeaconRoom room,
  String serverId,
  int revision,
  int? shareEpoch,
});

class VersionMissing implements Exception {
  const VersionMissing(this.wanted, this.versions);
  final String wanted;
  final List<MediaSourceInfo> versions;
}

/// Check the selected account's own permissions and versions before navigating.
Future<MediaSourceInfo> matchEmby(
  EmbyClient client,
  String serverId,
  Json media, {
  String? alternative,
}) async {
  final id = roomItem(media, serverId);
  final item = await client.getItem(id);
  if (item.id != id || item.type == 'TvChannel') {
    throw const BeaconError('bad_item');
  }
  final versions = await client.previewSources(id);
  if (versions.isEmpty) throw const BeaconError('no_media');
  final wanted = alternative ?? media['mediaSourceId'] as String?;
  if (wanted == null) return versions.first;
  final selected = versions.where((v) => v.id == wanted).firstOrNull;
  if (selected == null) throw VersionMissing(wanted, versions);
  if ((selected.runTimeTicks ?? 0) <= 0 && (item.runTimeTicks ?? 0) > 0) {
    return MediaSourceInfo.fromJson({
      ...selected.toJson(),
      'RunTimeTicks': item.runTimeTicks,
    });
  }
  return selected;
}

int positionMs(Json playback, int now) {
  final position = playback['positionMs'] as int;
  final elapsed = now - (playback['sampledAtMs'] as int);
  if (elapsed <= 0 || playback['paused'] || playback['buffering']) {
    return position;
  }
  return position +
      (elapsed * (playback['rate'] as num).clamp(0.01, 100)).round();
}
