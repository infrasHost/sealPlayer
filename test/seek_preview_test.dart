import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer2/core/emby/models/base_item.dart';
import 'package:sealplayer2/player/seek_preview.dart';

import 'support/fake_emby.dart';

Uint8List bif() {
  final file = Uint8List(96)..setAll(0, [137, 66, 73, 70, 13, 10, 26, 10]);
  final data = ByteData.sublistView(file)..setUint32(12, 2, Endian.little);
  for (final (i, value) in [0, 88, 5, 92, 0xffffffff, 96].indexed) {
    data.setUint32(64 + i * 4, value, Endian.little);
  }
  file.setAll(88, [255, 216, 1, 2, 255, 216, 3, 4]);
  return file;
}

class _Images extends StubHttpAdapter {
  _Images(this.mode) : super((_) => {});
  final String mode;
  bool rejectedReadClosed = false;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    if (mode == 'thumbnail' || mode == 'oversized range') {
      if (options.path.endsWith('.bif')) {
        if (mode == 'oversized range') {
          return ResponseBody.fromBytes(
            Uint8List(65537),
            206,
            onClose: () => rejectedReadClosed = true,
          );
        }
        return ResponseBody.fromBytes(
          [0],
          200,
          onClose: () => rejectedReadClosed = true,
          headers: {
            'content-length': ['31000000'],
          },
        );
      }
      if (options.path.endsWith('/ThumbnailSet')) {
        return ResponseBody.fromString(
          '{"Thumbnails":[{"PositionTicks":0},{"PositionTicks":50000000,"ImageTag":"tag"}]}',
          200,
        );
      }
      return ResponseBody.fromBytes([255, 216, 3, 4], 200);
    }
    if (mode == 'unavailable') return ResponseBody.fromString('missing', 404);
    if (mode == 'tile') return ResponseBody.fromBytes([255, 216, 1, 2], 200);
    if (mode == 'partial') {
      final range = options.headers['Range'];
      return ResponseBody.fromBytes(
        range == 'bytes=0-65535' ? bif().sublist(0, 88) : bif().sublist(92),
        206,
      );
    }
    return ResponseBody.fromBytes(bif(), 200);
  }
}

void main() {
  final item = BaseItem.fromJson({
    'Id': 'video',
    'Trickplay': {
      'v1': {
        '320': {
          'Width': 320,
          'TileWidth': 4,
          'TileHeight': 2,
          'ThumbnailCount': 26,
          'Interval': 1000,
        },
      },
    },
  });
  test(
    'a new preview client replaces the closed one and retries failed tiles',
    () async {
      final unavailable = _Images('unavailable');
      final first = stubClient(unavailable);
      final preview = SeekPreview(first, item, 'v1');
      expect(await preview.frame(0), isNull);
      first.close();
      final tiles = _Images('tile');
      final next = stubClient(tiles, token: 'updated');
      addTearDown(next.close);
      preview.updateClient(next);
      expect((await preview.frame(0))!.bytes, [255, 216, 1, 2]);
      expect(tiles.requests.single.headers['X-Emby-Token'], 'updated');
    },
  );

  test('BIF timestamps, sentinel and frame offsets are bounds checked', () {
    final index = BifIndex(bif());
    expect(index.range(4999), (start: 88, end: 91));
    expect(index.range(5000), (start: 92, end: 95));
    expect(index.range(999999), (start: 92, end: 95));
    for (final file in [
      Uint8List(3),
      bif()..[0] = 0,
      bif()..[76] = 86,
      bif()..[80] = 0,
    ]) {
      expect(() => BifIndex(file), throwsFormatException);
    }
  });
  test(
    'Trickplay chooses the right sheet and cell, clamps and reuses a sheet',
    () async {
      final adapter = _Images('tile');
      final preview = SeekPreview(stubClient(adapter), item, 'v1');
      final frame = (await preview.frame(14500))!;
      expect(
        (frame.column, frame.row, frame.columns, frame.rows),
        (2, 1, 4, 2),
      );
      expect((await preview.frame(15000))!.column, 3);
      expect(adapter.requests.single.path, '/Videos/video/TrickPlay/320/1.jpg');
      expect(adapter.requests.single.queryParameters['mediaSourceId'], 'v1');
      expect(adapter.requests.single.headers['X-Emby-Token'], 'token-1');
      expect((await preview.frame(30000))!.column, 1);
      expect(adapter.requests.last.path, '/Videos/video/TrickPlay/320/3.jpg');
      expect(trickplayPosition(item.trickplay, 'v2', 0), isNull);
      expect(
        trickplayPosition({'a-b': item.trickplay['v1']}, 'AB', 1000)!.column,
        1,
      );
    },
  );
  test(
    'BIF supports ranged and full responses without repeating a frame request',
    () async {
      for (final mode in ['partial', 'full']) {
        final adapter = _Images(mode);
        final preview = SeekPreview(stubClient(adapter), item, 'v2');
        expect((await preview.frame(5000))!.bytes, [255, 216, 3, 4]);
        expect((await preview.frame(7000))!.bytes, [255, 216, 3, 4]);
        expect(adapter.requests.first.path, '/Videos/video/index.bif');
        expect(adapter.requests.length, mode == 'partial' ? 2 : 1);
        if (mode == 'partial') {
          expect(adapter.requests.last.headers['Range'], 'bytes=92-95');
        }
      }
    },
  );
  for (final mode in ['thumbnail', 'oversized range']) {
    test(
      'aborts oversized BIF before reusing Emby thumbnails ($mode)',
      () async {
        final adapter = _Images(mode);
        final preview = SeekPreview(stubClient(adapter), item, 'v2');
        expect((await preview.frame(6400))!.bytes, [255, 216, 3, 4]);
        expect(adapter.rejectedReadClosed, isTrue);
        expect((await preview.frame(8000))!.bytes, [255, 216, 3, 4]);
        expect(adapter.requests, hasLength(3));
        final last = adapter.requests.last;
        expect(last.path, '/Items/video/Images/Thumbnail');
        expect(last.queryParameters['PositionTicks'], 50000000);
        expect(last.queryParameters['Tag'], 'tag');
        expect(last.queryParameters['MediaSourceId'], 'v2');
      },
    );
  }
  test(
    'missing tiles and BIF silently fall back to time without further requests',
    () async {
      final adapter = _Images('unavailable');
      final preview = SeekPreview(stubClient(adapter), item, 'v1');
      expect(await preview.frame(0), isNull);
      expect(await preview.frame(1000), isNull);
      expect(adapter.requests, hasLength(3));
    },
  );
}
