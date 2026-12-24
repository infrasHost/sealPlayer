import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer2/core/servers/servers.dart' show appVersion;
import 'package:sealplayer2/features/settings/about_releases.dart';
import 'package:sealplayer2/features/settings/update_windows.dart';

import 'support/fake_emby.dart';

const _tag = 'v$appVersion';
const _api = 'https://api.github.com/repos/infrasHost/sealPlayer/releases';

Map<String, Object?> _release(String tag) => {
  'tag_name': tag,
  'html_url': '$releasesUrl/tag/$tag',
  'draft': false,
  'prerelease': false,
};

void main() {
  test('compares numeric SemVer components and ignores build metadata', () {
    expect(isNewerRelease('10.0.0', '9.99.99'), isTrue);
    expect(isNewerRelease('2.10.0+1', '2.9.99+23'), isTrue);
    expect(isNewerRelease('2.0.11', '2.0.9'), isTrue);
    expect(isNewerRelease('2.0.11+99', '2.0.11+1'), isFalse);
    expect(isNewerRelease('2.9.99', '2.10.0'), isFalse);
    expect(isNewerRelease('3.0.0-rc.2+1', '2.0.0'), isFalse);
    expect(isNewerRelease('3.0.0', '3.0.0-rc.2'), isTrue);
    for (final bad in ['one', '1.2', '1.02.3', '1.2.3-01', '1.2.3+a..b']) {
      expect(() => isNewerRelease(bad, '1.0.0'), throwsFormatException);
    }
  });

  late ProviderContainer container;
  late StubHttpAdapter adapter;
  late StubResponse respond;
  setUp(() {
    container = ProviderContainer.test();
    adapter = StubHttpAdapter((request) => respond(request));
    container.read(releaseDioProvider).httpClientAdapter = adapter;
  });

  for (final mode in InstallMode.values) {
    test('selects one verified GitHub asset for $mode', () async {
      final scope = ProviderContainer.test(
        overrides: [installModeProvider.overrideWithValue(mode)],
      );
      scope.read(releaseDioProvider).httpClientAdapter = adapter;
      Map<String, Object> asset(String suffix) {
        final name = 'SealPlayer-99.0.0-windows-x64$suffix';
        return {
          'name': name,
          'browser_download_url': '$releasesUrl/download/v99.0.0/$name',
          'size': 10,
          'digest': 'sha256:${'a' * 64}',
        };
      }

      final setup = asset('-setup.exe'), zip = asset('.zip');
      final selected = mode == InstallMode.portable ? zip : setup;
      Future<UpdateAsset?> check(List<Map<String, Object>> assets) async {
        respond = (_) => {..._release('v99.0.0'), 'assets': assets};
        return (await scope.refresh(availableUpdateProvider.future))!.asset;
      }

      final update = await check([setup, zip]);
      expect(update?.mode, mode);
      expect(update?.url, selected['browser_download_url']);
      expect(update?.hash, 'a' * 64);
      expect(await check([selected, selected]), isNull);
      for (final change in [
        {'name': 'unexpected.exe'},
        {'browser_download_url': 'https://example.org/update'},
        {'size': 0},
        {'digest': 'sha256:abc'},
      ]) {
        expect(
          await check([
            {...selected, ...change},
          ]),
          isNull,
        );
      }
    });
  }

  test('makes anonymous requests on demand and caches independently', () async {
    const notes = '## 更新内容\n\n- Fix';
    respond = (request) => request.path == 'latest'
        ? _release('v99.0.0+1')
        : {..._release(_tag), 'body': notes};
    expect(adapter.requests, isEmpty);
    final update = await container.read(availableUpdateProvider.future);
    expect(update, (
      version: '99.0.0+1',
      url: '$releasesUrl/tag/v99.0.0+1',
      asset: null,
    ));
    expect(await container.read(availableUpdateProvider.future), update);
    expect(adapter.requests.single.uri.toString(), '$_api/latest');
    final current = await container.read(currentReleaseProvider.future);
    expect(current, (body: notes, url: '$releasesUrl/tag/$_tag'));
    expect(adapter.requests.last.uri.toString(), '$_api/tags/$_tag');
    container.invalidate(availableUpdateProvider);
    respond = (_) => _release(_tag);
    expect(await container.read(availableUpdateProvider.future), isNull);
    expect(await container.read(currentReleaseProvider.future), current);
    expect(adapter.requests, hasLength(3));
    for (final request in adapter.requests) {
      expect(request.method, 'GET');
      expect(request.headers['User-Agent'], 'SealPlayer/$appVersion');
      expect(request.headers['Authorization'], isNull);
    }
  });

  test('ignores drafts, prereleases and metadata-only changes', () async {
    for (final release in [
      {..._release('v99.0.0'), 'draft': true},
      {..._release('v99.0.0'), 'prerelease': true},
      _release('v99.0.0-beta.1'),
      _release('$_tag+123'),
    ]) {
      respond = (_) => release;
      expect(await container.refresh(availableUpdateProvider.future), isNull);
    }
  });

  test(
    'keeps the link for empty notes and distinguishes a missing tag',
    () async {
      for (final body in [null, '']) {
        respond = (_) => {..._release(_tag), 'body': body};
        expect(await container.refresh(currentReleaseProvider.future), (
          body: '',
          url: '$releasesUrl/tag/$_tag',
        ));
      }
      respond = (_) => (404, 'missing');
      expect(await container.refresh(currentReleaseProvider.future), isNull);
      await expectLater(
        container.read(availableUpdateProvider.future),
        throwsA(isA<DioException>()),
      );
    },
  );

  test('surfaces HTTP and network failures without retries', () async {
    for (final status in [403, 429, 500, null]) {
      respond = (_) {
        if (status == null) throw const SocketException('offline');
        return (status, 'error');
      };
      for (final provider in [
        availableUpdateProvider,
        currentReleaseProvider,
      ]) {
        await expectLater(
          container.refresh(provider.future),
          throwsA(isA<DioException>()),
        );
        expect(container.read(provider).hasError, isTrue);
      }
    }
    expect(adapter.requests, hasLength(8));
  });

  test('rejects malformed releases and mismatched tags', () async {
    respond = (_) => ['not a release'];
    await expectLater(
      container.read(availableUpdateProvider.future),
      throwsA(isA<DioException>()),
    );
    for (final bad in [
      {},
      _release('v99.0'),
      {..._release(_tag), 'html_url': 'https://example.org/'},
      {..._release(_tag), 'draft': 'false'},
      {..._release(_tag), 'body': 1},
    ]) {
      respond = (_) => bad;
      await expectLater(
        container.refresh(availableUpdateProvider.future),
        throwsFormatException,
      );
    }
    respond = (_) => _release('v0.0.0');
    await expectLater(
      container.read(currentReleaseProvider.future),
      throwsFormatException,
    );
  });

  testWidgets('invalidating a pending check cancels only that request', (
    tester,
  ) async {
    final stalled = Completer<Object?>();
    respond = (_) => stalled.future;
    container.read(availableUpdateProvider);
    final current = container.read(currentReleaseProvider.future);
    await tester.pump(Duration.zero);
    respond = (_) => _release(_tag);
    final check = container.refresh(availableUpdateProvider.future);
    expect(adapter.requests.first.cancelToken!.isCancelled, isTrue);
    expect(adapter.requests.last.cancelToken!.isCancelled, isFalse);
    stalled.complete({..._release(_tag), 'body': 'notes'});
    await tester.pump(Duration.zero);
    expect(await check, isNull);
    expect((await current)?.body, 'notes');
  });

  testWidgets('the ten-second deadline cancels a stalled request', (
    tester,
  ) async {
    final stalled = Completer<Object?>();
    respond = (_) => stalled.future;
    final check = expectLater(
      container.read(availableUpdateProvider.future),
      throwsA(isA<TimeoutException>()),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 10));
    await check;
    expect(adapter.requests.single.cancelToken!.isCancelled, isTrue);
    stalled.complete(null);
  });
}
