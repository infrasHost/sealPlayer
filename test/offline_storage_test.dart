import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sealplayer2/core/emby/models/base_item.dart';
import 'package:sealplayer2/core/emby/models/models.dart';
import 'package:sealplayer2/features/backup/backup.dart';
import 'package:sealplayer2/features/offline/offline_paths.dart';
import 'package:sealplayer2/features/offline/offline_record.dart';

void main() {
  test('Windows names remain one component even after truncation', () {
    for (final name in [
      'con',
      'aux.txt',
      'PRN.',
      'nul',
      'lPt9',
      'com1.mp4',
      ' COM3 .srt ',
    ]) {
      expect(safeName(name), startsWith('_'));
    }
    expect(safeName('conifer', limit: 3), '_co');
    expect(safeName('  hello... '), 'hello_');
    expect(safeName('  hello. '), 'hello');
    expect(safeName('a😀', limit: 2), 'a');
    final root = Directory.systemTemp.path;
    for (final name in [
      '..',
      '../..\\',
      r'C:\..\NUL',
      '<>:"/\\|?*\x1f',
      '😀' * 250,
    ]) {
      final dir = taskDirectory(root, name, '123456789abcdef0');
      expect(p.dirname(dir), root);
      expect(
        p.basename(dir),
        isNot(matches(RegExp(r'[<>:"/\\|?*\x00-\x1f]|\.\.'))),
      );
      expect(dir.length, lessThan(196));
    }
    expect(
      () => taskDirectory(root, 'title', '../escape'),
      throwsFormatException,
    );
    expect(
      () => taskDirectory(
        p.join(root, '..', 'escape'),
        'title',
        '123456789abcdef0',
      ),
      throwsFormatException,
    );
    expect(
      () => taskDirectory(p.join(root, 'X' * 200), 'title', '123456789abcdef0'),
      throwsFormatException,
    );
  });
  test(
    'manifest round trips snapshots but omits expiring URLs, validates paths and detects missing files',
    () async {
      final root = await Directory.systemTemp.createTemp();
      addTearDown(() => root.delete(recursive: true));
      final source = MediaSourceInfo(
        id: 's',
        container: 'mkv',
        runTimeTicks: 50000000,
        path: 'secret',
        directStreamUrl: 'secret',
        mediaStreams: [
          MediaStream(
            index: 2,
            type: MediaStreamType.subtitle,
            isExternal: true,
            isDefault: true,
            isForced: true,
            language: 'en',
            deliveryUrl: 'secret',
          ),
        ],
      );
      final row =
          OfflineRecord.create(
            root: root.path,
            serverId: 'a',
            nativeId: 'origin',
            serverName: 'A',
            item: BaseItem(
              id: 'i',
              name: 'movie',
              productionYear: 2025,
              mediaSources: [source],
              chapters: [
                const ChapterInfo(startPositionTicks: 10, name: 'intro'),
              ],
            ),
            source: source,
          ).copyWith(
            status: DownloadStatus.completed,
            subtitles: {2: 'subtitles/sub_2_en.srt'},
            localPositionTicks: 55,
            progressUpdatedAt: DateTime.now().toUtc(),
          );
      await row.save();
      final contents = await row.manifest.readAsString();
      expect(contents, isNot(contains('secret')));
      final index = OfflineRecord.decode(jsonEncode(row.toJson(index: true)));
      final saved = await index.load();
      for (final copy in [index, saved]) {
        expect(copy.nativeId, 'origin');
        expect(copy.serverId, 'a');
        expect(copy.item.productionYear, 2025);
        expect(copy.runTimeTicks, 50000000);
      }
      expect(saved.subtitles, row.subtitles);
      expect(saved.source.subtitleStreams.single.isForced, isTrue);
      expect(saved.item.chapters.single.name, 'intro');
      expect(saved.pending, isTrue);
      expect(saved.localPositionTicks, 55);
      expect((await saved.reconcile()).status, DownloadStatus.missing);
      await row.movie.writeAsBytes([1, 2]);
      expect((await saved.reconcile()).status, DownloadStatus.completed);
      for (final file in ['video.mkv', row.subtitles[2]!]) {
        expect(
          () => OfflineRecord.decode(
            contents.replaceAll(file, '../escape'),
            directory: row.dir,
          ),
          throwsFormatException,
        );
      }
      await row.movie.rename(row.part.path);
      for (final status in [
        DownloadStatus.downloading,
        DownloadStatus.verifying,
        DownloadStatus.reconnecting,
        DownloadStatus.queued,
      ]) {
        final restored = await row.copyWith(status: status).reconcile();
        expect(restored.status, DownloadStatus.paused);
        expect(restored.bytes, 2);
      }
    },
  );
  test(
    'disk policy checks remaining bytes, largest file on FAT32 and real Windows volume',
    () async {
      const disk = DiskSpace(512 << 20, fat32: true);
      expect(disk.check(1), DownloadError.space);
      expect(disk.check(1, existing: 1), isNull);
      expect(disk.check(4 << 30), DownloadError.fat32);
      expect(disk.check(4 << 30, largest: 1 << 30), DownloadError.space);
      if (Platform.isWindows) {
        expect((await diskSpace(Directory.systemTemp.path)).free, isPositive);
      }
    },
  );
  test('machine-only download data stays out of backups', () {
    for (final key in [
      prefDownloadDir.key,
      'downloads.item.abc',
      'offline.sync.123',
    ]) {
      expect(isSetting(key), isFalse);
    }
    expect(isSetting(prefDownloadSubtitles.key), isTrue);
  });
}
