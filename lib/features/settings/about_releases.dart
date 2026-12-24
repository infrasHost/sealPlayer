import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/net/business_http.dart';
import '../../core/servers/servers.dart' show appVersion;

const _repository = 'infrasHost/sealPlayer';
const repositoryUrl = 'https://github.com/$_repository';
const releasesUrl = '$repositoryUrl/releases';
const _timeout = Duration(seconds: 10);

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
  );
  ref.onDispose(() => dio.close(force: true));
  return dio;
});

final availableUpdateProvider = FutureProvider<({String version, String url})?>(
  (ref) async {
    final release = await _release(ref);
    if (release == null || !isNewerRelease(release.version, appVersion)) {
      return null;
    }
    return (version: release.version, url: release.url);
  },
  retry: (_, _) => null,
);

final currentReleaseProvider = FutureProvider<({String body, String url})?>((
  ref,
) async {
  final release = await _release(ref, tag: 'v$appVersion');
  if (release == null) return null;
  return (body: release.body, url: release.url);
}, retry: (_, _) => null);

Future<({String version, String url, String body})?> _release(
  Ref ref, {
  String? tag,
}) async {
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
    return (version: version, url: url, body: body);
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
