/// Runtime build identity sourced from package metadata and compile-time Git
/// metadata.
library;

import 'package:package_info_plus/package_info_plus.dart';

class AppBuildInfo {
  const AppBuildInfo({
    required this.version,
    required this.buildNumber,
    required this.gitCommit,
  });

  static const embeddedGitCommit = String.fromEnvironment(
    'SEALPLAYER_GIT_COMMIT',
    defaultValue: 'dev',
  );

  final String version;
  final String buildNumber;
  final String gitCommit;

  String get versionWithBuild =>
      buildNumber.isEmpty ? version : '$version+$buildNumber';

  String get displayLabel => 'v$versionWithBuild · $gitCommit';

  static Future<AppBuildInfo> load() async {
    final package = await PackageInfo.fromPlatform();
    return AppBuildInfo.fromPackageInfo(package);
  }

  factory AppBuildInfo.fromPackageInfo(
    PackageInfo package, {
    String gitCommit = embeddedGitCommit,
  }) {
    final version = package.version.trim();
    return AppBuildInfo(
      version: version.isEmpty ? '0.0.0' : version,
      buildNumber: package.buildNumber.trim(),
      gitCommit: normalizeGitCommit(gitCommit),
    );
  }

  static String normalizeGitCommit(String value) {
    final normalized = value.trim().toLowerCase();
    if (normalized == 'dev' || normalized == 'unknown') return normalized;

    final match = RegExp(r'^[0-9a-f]{7,40}(?:-dirty)?$').firstMatch(normalized);
    if (match == null) return 'unknown';

    final dirty = normalized.endsWith('-dirty');
    final hash = dirty
        ? normalized.substring(0, normalized.length - '-dirty'.length)
        : normalized;
    final shortHash = hash.length > 8 ? hash.substring(0, 8) : hash;
    return dirty ? '$shortHash-dirty' : shortHash;
  }
}
