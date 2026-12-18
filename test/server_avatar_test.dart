import 'package:cached_network_image/cached_network_image.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer2/core/servers/servers.dart';
import 'package:sealplayer2/features/servers/server_avatar.dart';

import 'support/fake_emby.dart';

void main() {
  testWidgets(
    'an avatar uses only the selected account and its own cached image',
    (tester) async {
      const serverRoutes = [
        ServerRoute(name: '', url: 'https://b.test:8080/emby'),
      ];
      const server = Server(
        id: 'server:user',
        name: 'Media',
        username: 'user',
        userId: 'user',
        primaryImageTag: 'photo',
        productName: 'Emby Server',
        routes: serverRoutes,
      );
      const other = Server(
        id: 'server:other',
        name: 'Media',
        username: 'other',
        userId: 'other',
        routes: serverRoutes,
      );
      final key = await ResizeImage(
        CachedNetworkImageProvider('', cacheKey: 'server:user/avatar/photo'),
        width: 96,
      ).obtainKey(ImageConfiguration.empty);
      final image = await tester.runAsync(
        () => createTestImage(width: 96, height: 96),
      );
      tester.binding.imageCache.putIfAbsent(
        key,
        () => OneFrameImageStreamCompleter(
          Future.value(ImageInfo(image: image!)),
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            initialTokensProvider.overrideWithValue({server.id: 'test-token'}),
            accountClientProvider.overrideWith((ref, id) {
              expect(id, server.id);
              return stubClient(
                StubHttpAdapter((_) => {}),
                server: server.url,
                token: 'test-token',
                userId: server.userId,
              );
            }),
          ],
          child: const FluentApp(
            home: Row(
              children: [
                ServerAvatar(server: other, size: 32),
                ServerAvatar(server: server, size: 32),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byIcon(FluentIcons.server), findsOneWidget);
      final network = tester.widget<CachedNetworkImage>(
        find.byType(CachedNetworkImage),
      );
      expect(
        network.imageUrl,
        startsWith('https://b.test:8080/emby/Users/user/Images/Primary?'),
      );
      expect(network.imageUrl, isNot(contains('test-token')));
      expect(network.httpHeaders?['X-Emby-Token'], 'test-token');
      expect(network.cacheKey, 'server:user/avatar/photo');
    },
  );
}
