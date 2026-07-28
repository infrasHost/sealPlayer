import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:sealplayer/app/build_info.dart';

void main() {
  test('formats semantic version, build number and short commit', () {
    final info = AppBuildInfo.fromPackageInfo(
      PackageInfo(
        appName: 'SealPlayer',
        packageName: 'sealplayer',
        version: '1.2.3',
        buildNumber: '45',
      ),
      gitCommit: '0123456789abcdef0123456789abcdef01234567',
    );

    expect(info.displayLabel, 'v1.2.3+45 · 01234567');
  });

  test('retains dirty marker on local builds', () {
    expect(
      AppBuildInfo.normalizeGitCommit('ABCDEF123456-dirty'),
      'abcdef12-dirty',
    );
  });

  test('uses unknown for invalid commit metadata', () {
    expect(AppBuildInfo.normalizeGitCommit('not-a-hash'), 'unknown');
  });
}
