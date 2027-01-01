import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/net/business_http.dart';
import '../../core/servers/servers.dart' show appVersion;
import '../../core/storage/windows_paths.dart';
import 'update_windows.dart';

const _repository = 'infrasHost/sealPlayer';
const repositoryUrl = 'https://github.com/$_repository';
const releasesUrl = '$repositoryUrl/releases';
const _timeout = Duration(seconds: 10);

typedef AvailableUpdate = ({String version, String url, UpdateAsset? asset});

final storeUpdatesProvider = Provider((ref) => packageLocalCache != null);
final installModeProvider = Provider((ref) => detectInstallMode());

UpdateAsset? _asset(
  String tag,
  String version,
  Object? assets,
  InstallMode? mode,
) {
  if (mode == null || assets is! List || version.contains('+')) return null;
  final suffix = mode == InstallMode.portable ? '.zip' : '-setup.exe';
  final name = 'SealPlayer-$version-windows-x64$suffix';
  final matches = assets.whereType<Map>().where((item) => item['name'] == name);
  if (matches.length != 1) return null;
  if (matches.single
      case {
        'browser_download_url': final String url,
        'size': final int size,
        'digest': final String digest,
      }
      when url == '$releasesUrl/download/$tag/$name' &&
          size > 0 &&
          size <= 1 << 30 &&
          RegExp(r'^sha256:[a-f0-9]{64}$').hasMatch(digest)) {
    return (
      version: version,
      url: url,
      size: size,
      hash: digest.substring(7),
      mode: mode,
    );
  }
  return null;
}

final releaseDioProvider = Provider((ref) {
  final dio = businessDio(
    BaseOptions(
      baseUrl: 'https://api.github.com/repos/$_repository/releases/',
      headers: {
        'Accept': 'application/vnd.github+json',
        'User-Agent': 'SealPlayer/$appVersion',
      },
      connectTimeout: _timeout,
      receiveTimeout: _timeout,
      followRedirects: false,
      receiveDataWhenStatusError: false,
      validateStatus: (status) => status == 200,
    ),
    allowRedirect: (uri) =>
        uri.scheme == 'https' &&
        uri.port == 443 &&
        const {
          'github.com',
          'release-assets.githubusercontent.com',
          'objects.githubusercontent.com',
        }.contains(uri.host),
  );
  ref.onDispose(() => dio.close(force: true));
  return dio;
});

final availableUpdateProvider = FutureProvider<AvailableUpdate?>((ref) async {
  final release = await _release(ref);
  if (release == null || !isNewerRelease(release.version, appVersion)) {
    return null;
  }
  return (version: release.version, url: release.url, asset: release.asset);
}, retry: (_, _) => null);

final currentReleaseProvider = FutureProvider<({String body, String url})?>((
  ref,
) async {
  final release = await _release(ref, tag: 'v$appVersion');
  if (release == null) return null;
  return (body: release.body, url: release.url);
}, retry: (_, _) => null);

Future<({String version, String url, String body, UpdateAsset? asset})?>
_release(Ref ref, {String? tag}) async {
  if (ref.watch(storeUpdatesProvider)) return null;
  final dio = ref.watch(releaseDioProvider);
  final cancel = CancelToken();
  final unregister = ref.onDispose(cancel.cancel);
  final Response<Map<String, dynamic>> response;
  try {
    response = await dio
        .get<Map<String, dynamic>>(
          tag == null ? 'latest' : 'tags/$tag',
          cancelToken: cancel,
        )
        .timeout(_timeout);
  } on TimeoutException {
    cancel.cancel();
    rethrow;
  } on DioException catch (error) {
    if (tag != null && error.response?.statusCode == 404) return null;
    rethrow;
  } finally {
    unregister();
  }

  final data = response.data;
  if (data case {
    'tag_name': final String name,
    'html_url': final String url,
    'draft': final bool draft,
    'prerelease': final bool prerelease,
  }) {
    if (draft || prerelease) return null;
    final body = data['body'] ?? '';
    if (body is! String ||
        (tag != null && name != tag) ||
        (url != '$releasesUrl/tag/$name' &&
            url != '$releasesUrl/tag/${Uri.encodeComponent(name)}')) {
      throw const FormatException('Invalid GitHub release');
    }
    final version = name.startsWith('v') ? name.substring(1) : name;
    return (
      version: version,
      url: url,
      body: body,
      asset: tag == null && ref.mounted
          ? _asset(name, version, data['assets'], ref.read(installModeProvider))
          : null,
    );
  }
  throw const FormatException('Invalid GitHub release');
}

final _semver = RegExp(
  r'^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)'
  r'(?:-([0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*))?'
  r'(?:\+[0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*)?$',
);

RegExpMatch _parseVersion(String version) {
  final match = _semver.firstMatch(version);
  if (match == null ||
      match[4]?.split('.').any(RegExp(r'^0\d+$').hasMatch) == true) {
    throw const FormatException('Invalid release version');
  }
  return match;
}

@visibleForTesting
bool isNewerRelease(String version, String installed) {
  final latest = _parseVersion(version);
  if (latest[4] != null) return false;
  final current = _parseVersion(installed);
  for (var i = 1; i <= 3; i++) {
    final order = BigInt.parse(latest[i]!).compareTo(BigInt.parse(current[i]!));
    if (order != 0) return order > 0;
  }
  // A stable release supersedes the same core version's prerelease.
  return current[4] != null;
}
