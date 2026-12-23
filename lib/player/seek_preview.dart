import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../core/emby/emby_client.dart';
import '../core/emby/models/base_item.dart';
import '../core/emby/ticks.dart';

typedef PreviewFrame = ({
  Uint8List bytes,
  int column,
  int row,
  int columns,
  int rows,
});

class BifIndex {
  BifIndex(Uint8List bytes) : data = ByteData.sublistView(bytes) {
    if (bytes.length < indexSize(bytes)) throw const FormatException();
    count = _read(12);
    multiplier = _read(16) == 0 ? 1000 : _read(16);
    var previous = 0;
    for (var i = 0; i <= count; i++) {
      final offset = _read(68 + i * 8);
      if (offset < 64 + 8 * (count + 1) ||
          offset <= previous ||
          i > 0 &&
              (_read(64 + 8 * i) <= _read(56 + 8 * i) ||
                  offset - previous > 2 << 20)) {
        throw const FormatException();
      }
      previous = offset;
    }
    if (_read(64 + count * 8) != 0xffffffff) throw const FormatException();
  }
  final ByteData data;
  late final int count, multiplier;
  int _read(int offset) => data.getUint32(offset, Endian.little);

  static int indexSize(Uint8List bytes) {
    final header = ByteData.sublistView(bytes);
    if (bytes.length < 64 ||
        header.getUint32(0) != 0x89424946 ||
        header.getUint32(4) != 0x0d0a1a0a ||
        header.getUint32(8) != 0) {
      throw const FormatException();
    }
    final count = header.getUint32(12, Endian.little);
    if (count == 0 || count > 100000) throw const FormatException();
    return 64 + 8 * (count + 1);
  }

  ({int start, int end}) range(int milliseconds) {
    var low = 0, high = count;
    while (low + 1 < high) {
      final mid = (low + high) ~/ 2;
      if (_read(64 + mid * 8) * multiplier <= milliseconds) {
        low = mid;
      } else {
        high = mid;
      }
    }
    return (start: _read(68 + low * 8), end: _read(76 + low * 8) - 1);
  }
}

typedef TilePosition = ({
  int width,
  int index,
  int columns,
  int rows,
  int column,
  int row,
});

TilePosition? trickplayPosition(
  Map<String, dynamic> manifest,
  String source,
  int milliseconds,
) {
  // A media source can use a compact GUID while the manifest uses hyphens.
  final id = source.replaceAll('-', '').toLowerCase();
  final sizes =
      manifest[source] ??
      manifest.entries
          .where((e) => e.key.replaceAll('-', '').toLowerCase() == id)
          .firstOrNull
          ?.value ??
      manifest;
  if (sizes is! Map) return null;
  TilePosition? best;
  for (final entry in sizes.entries) {
    final info = entry.value;
    if (info is! Map) continue;
    final width = int.tryParse('${info['Width'] ?? entry.key}');
    final columns = info['TileWidth'], rows = info['TileHeight'];
    final interval = info['Interval'], count = info['ThumbnailCount'];
    if (width == null ||
        width <= 0 ||
        width > 2048 ||
        columns is! int ||
        rows is! int ||
        columns < 1 ||
        rows < 1 ||
        columns > 64 ||
        rows > 64 ||
        interval is! int ||
        interval < 1 ||
        count is! int ||
        count < 1) {
      continue;
    }
    if (best != null && best.width <= width) continue;
    final frame = (milliseconds ~/ interval).clamp(0, count - 1);
    best = (
      width: width,
      index: frame ~/ (columns * rows),
      columns: columns,
      rows: rows,
      column: frame % columns,
      row: frame ~/ columns % rows,
    );
  }
  return best;
}

/// One index and one decoded tile's source bytes per playback. Only read on demand.
class SeekPreview {
  SeekPreview(this.client, this.item, this.source);
  EmbyClient client;
  final BaseItem item;
  final String source;
  String get _id => Uri.encodeComponent(item.id);
  CancelToken? _pending;
  BifIndex? _index;
  Uint8List? _full, _tile, _image;
  int? _tileIndex, _offset;
  bool _skipTiles = false, _skipBif = false;
  List<dynamic>? _thumbnails;

  void updateClient(EmbyClient value) {
    if (identical(client, value)) return;
    cancel();
    client = value;
    _index = null;
    _full = _tile = _image = null;
    _tileIndex = _offset = null;
    _skipTiles = _skipBif = false;
    _thumbnails = null;
  }

  void cancel() => _pending?.cancel();

  Future<PreviewFrame?> frame(int milliseconds) async {
    cancel();
    final token = _pending = CancelToken();
    final tile = _skipTiles
        ? null
        : trickplayPosition(item.trickplay, source, milliseconds);
    if (tile != null) {
      try {
        if (_tileIndex != tile.index) {
          final file = await client.previewBytes(
            '/Videos/$_id/TrickPlay/${tile.width}/${tile.index}.jpg',
            {'mediaSourceId': source},
            token,
          );
          if (token.isCancelled) return null;
          _tile = _jpeg(file.bytes);
          _tileIndex = tile.index;
        }
        return (
          bytes: _tile!,
          columns: tile.columns,
          rows: tile.rows,
          column: tile.column,
          row: tile.row,
        );
      } on Object {
        if (token.isCancelled) return null;
        _skipTiles = true;
      }
    }
    if (_skipBif) return _thumbnail(milliseconds, token);
    try {
      Future<Uint8List> read(int start, int end) async {
        final result = await client.previewBytes(
          '/Videos/$_id/index.bif',
          {'Width': 320, 'MediaSourceId': source},
          token,
          start: start,
          end: end,
        );
        if (token.isCancelled) throw const FormatException();
        if (!result.partial) _full = result.bytes;
        return result.bytes;
      }

      if (_index == null) {
        var header = await read(0, 65535);
        final needed = BifIndex.indexSize(header);
        if (header.length < needed && _full == null) {
          header = await read(0, needed - 1);
        }
        _index = BifIndex(header);
      }
      final range = _index!.range(milliseconds);
      if (_offset != range.start) {
        if (_full == null) {
          final bytes = await read(range.start, range.end);
          if (_full == null) _image = _jpeg(bytes);
        }
        if (_full case final full?) {
          _image = _jpeg(
            Uint8List.sublistView(full, range.start, range.end + 1),
          );
        }
        _offset = range.start;
      }
      return (bytes: _image!, columns: 1, rows: 1, column: 0, row: 0);
    } on Object {
      if (token.isCancelled) return null;
      _skipBif = true;
      _full = null;
      _index = null;
      _offset = null;
      return _thumbnail(milliseconds, token);
    }
  }

  // Some Emby servers only serve whole BIFs. For large files request a single
  // generated thumbnail by its exact server timestamp instead.
  Future<PreviewFrame?> _thumbnail(int milliseconds, CancelToken token) async {
    try {
      if (_thumbnails == null) {
        final result = await client.previewBytes(
          '/Items/$_id/ThumbnailSet',
          {'Width': 320, 'MediaSourceId': source},
          token,
          maxBytes: 2 << 20,
        );
        if (token.isCancelled) return null;
        _thumbnails =
            jsonDecode(utf8.decode(result.bytes))['Thumbnails'] as List;
      }
      final ticks = durationToTicks(Duration(milliseconds: milliseconds));
      final target = _thumbnails!.lastWhere(
        (frame) => frame['PositionTicks'] <= ticks,
        orElse: () => null,
      );
      if (target == null) return null;
      final position = target['PositionTicks'] as int;
      if (_offset != position) {
        final file = await client.previewBytes('/Items/$_id/Images/Thumbnail', {
          'MaxWidth': 320,
          'MediaSourceId': source,
          'PositionTicks': position,
          'Tag': ?target['ImageTag'] as String?,
          'Format': 'jpg',
        }, token);
        if (token.isCancelled) return null;
        _image = _jpeg(file.bytes);
        _offset = position;
      }
      return (bytes: _image!, columns: 1, rows: 1, column: 0, row: 0);
    } on Object {
      if (!token.isCancelled) _thumbnails = const [];
      return null;
    }
  }

  Uint8List _jpeg(Uint8List data) {
    if (data.length < 4 || data[0] != 0xff || data[1] != 0xd8) {
      throw const FormatException();
    }
    return data;
  }
}
