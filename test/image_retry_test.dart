import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:file/memory.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer2/core/emby/emby_auth.dart';
import 'package:sealplayer2/core/emby/emby_client.dart';
import 'package:sealplayer2/core/emby/models/base_item.dart';
import 'package:sealplayer2/core/net/network_profile.dart';
import 'package:sealplayer2/core/net/proxy.dart';
import 'package:sealplayer2/core/servers/servers.dart';
import 'package:sealplayer2/core/storage/library_prefs.dart';
import 'package:sealplayer2/core/widgets/image_cache.dart';
import 'package:sealplayer2/core/widgets/media.dart';
import 'package:sealplayer2/core/widgets/media_title.dart';

import 'support/fake_emby.dart';

class _ArtworkCache extends Fake implements BaseCacheManager {
  final requests = <({String url, Map<String, String> headers})>[];
  final removed = <String>[];
  final file = MemoryFileSystem().file('poster.png');

  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
  }) async* {
    requests.add((url: url, headers: headers!));
    if (!file.existsSync()) throw StateError('offline');
    yield FileInfo(file, FileSource.Online, DateTime.now(), url);
  }

  @override
  Future<void> removeFile(String key) async => removed.add(key);
}

Future<void> _seed(WidgetTester tester, String cacheKey, int width) async {
  final image = await tester.runAsync(() => createTestImage());
  final key = await ResizeImage(
    CachedNetworkImageProvider('', cacheKey: cacheKey),
    width: width,
  ).obtainKey(ImageConfiguration.empty);
  tester.binding.imageCache.putIfAbsent(
    key,
    () => OneFrameImageStreamCompleter(Future.value(ImageInfo(image: image!))),
  );
}

void main() {
  test(
    'cancelling an image stream closes the unfinished HTTP response',
    () async {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      publishCore('seal:test@127.0.0.1:${server.port}');
      addTearDown(() => publishCore(null));
      final closed = Completer<void>();
      server.listen((socket) {
        addTearDown(socket.destroy);
        socket.listen((_) {
          socket.write('HTTP/1.1 202 Accepted\r\nContent-Length: 100\r\n\r\nx');
        }, onDone: closed.complete);
      });
      final image = await EmbyImageService().get('http://example.test/cover');
      expect(await image.content.first, 'x'.codeUnits);
      await closed.future.timeout(const Duration(seconds: 3));
    },
  );

  testWidgets('only failed Emby artwork reloads with the latest route', (
    tester,
  ) async {
    final cache = _ArtworkCache();
    final client = EmbyClient(
      serverUrl: 'http://example.test',
      credentials: const EmbyCredentials(
        deviceId: 'test',
        version: '1',
        token: 'first',
      ),
    );
    addTearDown(client.close);
    publishCore('seal:test@127.0.0.1:10001');
    addTearDown(() => publishCore(null));
    await _seed(tester, 'null/ready/Primary/tag/400', 400);

    Future<void> show(EmbyClient current) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            imageCacheManagerProvider.overrideWithValue(cache),
            embyProvider.overrideWithValue(current),
            currentServerProvider.overrideWithValue(null),
            prefImageQuality.provider.overrideWithBuild((_, _) => 'high'),
          ],
          child: const FluentApp(
            home: Row(
              children: [
                Expanded(
                  child: EmbyImage(itemId: 'ready', tag: 'tag'),
                ),
                Expanded(
                  child: EmbyImage(
                    itemId: 'retry',
                    tag: 'tag',
                    fallback: Text('failed'),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      if (cache.file.existsSync()) {
        // The engine decodes image bytes outside the widget test's FakeAsync.
        for (
          var i = 0;
          i < 200 && find.byType(RawImage).evaluate().length < 2;
          i++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 5)),
          );
          await tester.pump();
        }
        expect(find.byType(RawImage), findsNWidgets(2));
      }
      await tester.pumpAndSettle();
    }

    await show(client);
    expect(find.text('failed'), findsOneWidget);
    expect(cache.requests, hasLength(1));
    final ready = tester.element(find.byType(CachedNetworkImage).first);
    const subscription = NetworkProfile(NetworkMode.subscription);
    publishRouteChange(const NetworkProfile(NetworkMode.direct));
    await tester.pumpAndSettle();
    expect(cache.requests, hasLength(1));
    publishRouteChange(subscription);
    await tester.pumpAndSettle();
    expect(cache.requests, hasLength(2));
    publishCore(null);
    await tester.pumpAndSettle();
    expect(cache.requests, hasLength(2));
    publishCore('seal:test@127.0.0.1:10002');
    await tester.pumpAndSettle();
    expect(cache.requests, hasLength(3));

    final updated = EmbyClient(
      serverUrl: 'http://example.test',
      credentials: client.credentials.copyWith(token: 'second'),
      routeOverride: NetworkRoute.direct,
      ignoreCertificateErrors: true,
      proxyPrivate: true,
    );
    addTearDown(updated.close);
    final bytes = await tester.runAsync(() async {
      final image = await createTestImage();
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      return data;
    });
    cache.file.writeAsBytesSync(bytes!.buffer.asUint8List());
    await show(updated);
    expect(cache.requests, hasLength(4));
    expect(
      cache.requests.every((r) => r.url.contains('/Items/retry/')),
      isTrue,
    );
    expect(
      cache.requests.last.headers,
      containsPair(imageRouteOverride, 'direct'),
    );
    expect(cache.requests.last.headers, containsPair(imageProxyPrivate, '1'));
    expect(cache.requests.last.headers, containsPair(imageAllowBadCert, '1'));
    expect(cache.requests.last.headers, containsPair('X-Emby-Token', 'second'));
    expect(cache.removed, List.filled(3, 'null/retry/Primary/tag/400'));
    expect(find.text('failed'), findsNothing);
    expect(tester.element(find.byType(CachedNetworkImage).first), same(ready));
    publishRouteChange(subscription);
    publishCore('seal:test@127.0.0.1:10003');
    await tester.pumpAndSettle();
    expect(cache.requests, hasLength(4));
  });

  testWidgets('a failed title can reuse a logo recovered in another view', (
    tester,
  ) async {
    final cache = _ArtworkCache();
    final client = stubClient(StubHttpAdapter((_) => emptyItems()));
    addTearDown(client.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          imageCacheManagerProvider.overrideWithValue(cache),
          embyProvider.overrideWithValue(client),
          currentServerProvider.overrideWithValue(null),
          prefImageQuality.provider.overrideWithBuild((_, _) => 'high'),
        ],
        child: FluentApp(
          home: MediaTitle(
            item: BaseItem(
              id: 'movie',
              name: 'Film',
              imageTags: const {'Logo': 'tag'},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Film'), findsOneWidget);
    await _seed(tester, 'null/movie/Logo/tag/720', 720);
    await tester.pump();
    publishRouteChange(const NetworkProfile(NetworkMode.subscription));
    await tester.pumpAndSettle();
    expect(find.text('Film'), findsNothing);
    expect(find.byType(RawImage), findsOneWidget);
    expect(cache.requests, hasLength(1));
    expect(cache.removed, isEmpty);
  });
}
