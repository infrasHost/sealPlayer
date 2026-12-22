import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/core/emby/models/base_item.dart';
import 'package:sealplayer2/core/emby/models/media_source_info.dart';
import 'package:sealplayer2/core/net/proxy.dart';
import 'package:sealplayer2/core/servers/servers.dart';
import 'package:sealplayer2/core/storage/app_storage.dart';
import 'package:sealplayer2/features/offline/offline_manager.dart';
import 'package:sealplayer2/features/offline/offline_record.dart';
import 'support/fake_emby.dart';

void main() {
  for (final newer in [false, true]) {
    test(
      'restart, retry and deduplicate progress with newer remote = $newer',
      () async {
        final root = await Directory.systemTemp.createTemp();
        final box = await Hive.openBox<Object?>('offline', path: root.path);
        final row = OfflineRecord.create(
          root: root.path,
          serverId: 'a',
          serverName: 'A',
          item: BaseItem(id: 'x', name: 'X'),
          source: MediaSourceInfo(id: 's'),
        ).copyWith(status: DownloadStatus.completed, bytes: 1);
        await row.save();
        await row.movie.writeAsBytes([1]);
        await box.put(row.key, jsonEncode(row.toJson(index: true)));
        var tries = 0, posts = 0;
        final client = stubClient(
          StubHttpAdapter((req) {
            if (req.method == 'GET') {
              if (++tries == 1) return (503, {});
              return {
                'Id': 'x',
                'Name': 'X',
                'UserData': {
                  'LastPlayedDate': newer
                      ? '2100-01-01T00:00:00Z'
                      : '2000-01-01T00:00:00Z',
                },
              };
            }
            expect(req.data['PositionTicks'], 1234);
            posts++;
            return {};
          }),
        );
        ProviderContainer open() => ProviderContainer(
          overrides: [
            stateBoxProvider.overrideWithValue(box),
            accountClientProvider('a').overrideWithValue(client),
          ],
        );
        var container = open();
        addTearDown(() async {
          container.dispose();
          client.close();
          publishCore(null);
          await box.close();
          await root.delete(recursive: true);
        });
        var manager = container.read(offlineProvider.notifier);
        await manager.ready;
        await manager.progress(row.id, 1234, false);
        container.dispose();
        container = open();
        manager = container.read(offlineProvider.notifier);
        await manager.ready;
        await manager.sync();
        expect(container.read(offlineProvider)[row.id]!.pending, isTrue);
        publishCore('seal:test@127.0.0.1:4555');
        await manager.sync();
        expect((await row.load()).pending, isTrue);
        await Future.wait([manager.sync(), manager.sync()]);
        await manager.sync();
        expect(tries, 2);
        expect(posts, newer ? 0 : 1);
        expect((await row.load()).pending, isFalse);
        expect(container.read(offlineProvider)[row.id]!.pending, isFalse);
        await row.movie.delete();
        await manager.checkFiles();
        expect(
          container.read(offlineProvider)[row.id]!.status,
          DownloadStatus.missing,
        );
        await manager.remove(row.id);
        expect(box.containsKey(row.key), isFalse);
      },
    );
  }
}
