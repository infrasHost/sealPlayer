import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer/app/update_checker.dart';

import 'support/fake_emby.dart';

void main() {
  test('normalizes tags and compares semantic versions', () {
    expect(UpdateChecker.normalizeVersion('v1.2.3'), '1.2.3');
    expect(UpdateChecker.normalizeVersion('1.2.3+45'), '1.2.3');
    expect(UpdateChecker.normalizeVersion('V2.0'), '2.0.0');
    expect(UpdateChecker.normalizeVersion('nightly'), isNull);
    expect(UpdateChecker.compareVersions('1.10.0', '1.9.9'), greaterThan(0));
    expect(UpdateChecker.compareVersions('0.1.0', 'v0.1.0+7'), 0);
    expect(UpdateChecker.compareVersions('bogus', '0.0.1'), lessThan(0));
  });

  test('release parsing skips drafts and prereleases', () {
    expect(
      UpdateChecker.parseRelease({'tag_name': 'v0.2.0', 'prerelease': true}),
      isNull,
    );
    final info = UpdateChecker.parseRelease({
      'tag_name': 'v0.2.0',
      'html_url':
          'https://github.com/infrasHost/sealPlayer/releases/tag/v0.2.0',
      'body': 'notes',
      'published_at': '2026-09-01T00:00:00Z',
    })!;
    expect(info.version, '0.2.0');
    expect(info.url, endsWith('/v0.2.0'));
    expect(info.publishedAt, DateTime.utc(2026, 9, 1));
  });

  test('checkForUpdate hits the latest-release endpoint and compares',
      () async {
    final adapter = StubHttpAdapter((request) {
      expect(request.uri.toString(),
          'https://api.github.com/repos/infrasHost/sealPlayer/releases/latest');
      return {'tag_name': 'v0.3.1', 'html_url': 'https://x/rel'};
    });
    final checker = UpdateChecker(dio: Dio()..httpClientAdapter = adapter);
    expect((await checker.checkForUpdate('0.1.0+1'))?.version, '0.3.1');
    expect(await checker.checkForUpdate('0.3.1+9'), isNull);
    expect(await checker.checkForUpdate('1.0.0'), isNull);
  });

  test('network failures resolve to null instead of throwing', () async {
    final dio = Dio()
      ..httpClientAdapter = StubHttpAdapter((_) => throw DioException(
          requestOptions: RequestOptions(),
          type: DioExceptionType.connectionError));
    expect(await UpdateChecker(dio: dio).fetchLatest(), isNull);
  });
}
