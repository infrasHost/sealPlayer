/// Release update check against the project's GitHub releases (see
/// docs/versioning.md: tags are `vMAJOR.MINOR.PATCH`).
library;

import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';

class UpdateInfo {
  const UpdateInfo({
    required this.version,
    required this.url,
    this.notes = '',
    this.publishedAt,
  });

  /// Normalised `MAJOR.MINOR.PATCH` of the latest release.
  final String version;

  /// Release page to open.
  final String url;
  final String notes;
  final DateTime? publishedAt;
}

class UpdateChecker {
  UpdateChecker({
    this.repository = defaultRepository,
    Dio? dio,
    String httpProxy = '',
  }) : _dio = dio ??
            Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 15),
              responseType: ResponseType.json,
              headers: {
                'Accept': 'application/vnd.github+json',
                'User-Agent': 'SealPlayer',
              },
            )) {
    final adapter = _dio.httpClientAdapter;
    final proxy = httpProxy.trim();
    if (adapter is IOHttpClientAdapter && proxy.isNotEmpty) {
      adapter.createHttpClient = () {
        final client = HttpClient();
        final uri = Uri.tryParse(proxy);
        if (uri != null && uri.host.isNotEmpty) {
          final port = uri.hasPort ? uri.port : 8080;
          client.findProxy = (_) => 'PROXY ${uri.host}:$port';
        }
        return client;
      };
    }
  }

  static const defaultRepository = 'infrasHost/sealPlayer';

  final String repository;
  final Dio _dio;

  Uri get latestReleaseUri =>
      Uri.parse('https://api.github.com/repos/$repository/releases/latest');

  /// The latest published release, or null when the request fails or the
  /// response carries no usable tag. Never throws.
  Future<UpdateInfo?> fetchLatest() async {
    try {
      final response = await _dio.getUri<Map<String, dynamic>>(
        latestReleaseUri,
      );
      final json = response.data;
      if (json == null) return null;
      return parseRelease(json);
    } catch (_) {
      return null;
    }
  }

  /// Latest release when it is newer than [currentVersion]; null otherwise
  /// (including when the check fails).
  Future<UpdateInfo?> checkForUpdate(String currentVersion) async {
    final latest = await fetchLatest();
    if (latest == null) return null;
    return compareVersions(latest.version, currentVersion) > 0 ? latest : null;
  }

  static UpdateInfo? parseRelease(Map<String, dynamic> json) {
    if (json['draft'] == true || json['prerelease'] == true) return null;
    final version = normalizeVersion((json['tag_name'] as String?) ?? '');
    if (version == null) return null;
    final published = json['published_at'] as String?;
    return UpdateInfo(
      version: version,
      url: (json['html_url'] as String?) ??
          'https://github.com/$defaultRepository/releases',
      notes: (json['body'] as String?) ?? '',
      publishedAt: published == null ? null : DateTime.tryParse(published),
    );
  }

  /// `v1.2.3`, `1.2.3+45`, `1.2` → `1.2.3` / `1.2.0`; null when not a version.
  static String? normalizeVersion(String raw) {
    var value = raw.trim();
    if (value.startsWith('v') || value.startsWith('V')) {
      value = value.substring(1);
    }
    final plus = value.indexOf('+');
    if (plus >= 0) value = value.substring(0, plus);
    final match = RegExp(r'^(\d+)(?:\.(\d+))?(?:\.(\d+))?$').firstMatch(value);
    if (match == null) return null;
    final parts = [
      for (var i = 1; i <= 3; i++) int.parse(match.group(i) ?? '0'),
    ];
    return parts.join('.');
  }

  /// Semantic comparison of two versions accepted by [normalizeVersion];
  /// unparsable input compares as `0.0.0`.
  static int compareVersions(String a, String b) {
    List<int> parts(String v) =>
        (normalizeVersion(v) ?? '0.0.0').split('.').map(int.parse).toList();
    final pa = parts(a);
    final pb = parts(b);
    for (var i = 0; i < 3; i++) {
      if (pa[i] != pb[i]) return pa[i].compareTo(pb[i]);
    }
    return 0;
  }
}
