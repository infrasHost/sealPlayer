// Searches and downloads subtitles from OpenSubtitles and ASSRT.
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:dio/dio.dart';

import '../../core/emby/models/base_item.dart';
import '../../core/net/business_http.dart';
import '../../core/servers/servers.dart' show appVersion;

enum SubtitleProvider { openSubtitles, assrt }

/// A file inside a search result. [reference] is OpenSubtitles' file id or ASSRT's URL.
typedef SubtitleFile = ({String name, String reference});

class SubtitleResult {
  const SubtitleResult({
    required this.id,
    required this.title,
    this.detail = '',
    this.language = '',
    this.downloads = 0,
    this.files = const [],
  });

  final String id;
  final String title;

  /// The release or video the subtitle was made for.
  final String detail;
  final String language;
  final int downloads;

  /// Empty for ASSRT until [OnlineSubtitles.files] asks for them.
  final List<SubtitleFile> files;
}

/// A problem the user can act on; [message] is shown as is.
class SubtitleException implements Exception {
  const SubtitleException(this.message);
  final String message;

  @override
  String toString() => message;
}

const subtitleExtensions = {'srt', 'ass', 'ssa', 'vtt', 'sub', 'smi', 'sup'};

String _extension(String name) => name.contains('.') ? name.split('.').last.toLowerCase() : '';

/// What to search for by default: the title, with season and episode for an episode.
String subtitleKeyword(BaseItem item) {
  if (item.type != 'Episode' || item.seriesName == null) return item.name;
  String two(int? n) => '${n ?? 0}'.padLeft(2, '0');
  return '${item.seriesName} S${two(item.parentIndexNumber)}E${two(item.indexNumber)}';
}

/// A file name that is safe on Windows.
String safeFileName(String name) {
  final safe = name.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), '_').trim();
  return safe.isEmpty ? 'subtitle.srt' : safe;
}

/// The subtitle files in a download: the file itself, or the subtitle files inside a zip.
/// Throws [SubtitleException] for archives this app cannot open.
List<({String name, Uint8List bytes})> subtitlesIn(String name, Uint8List bytes) {
  switch (_extension(name)) {
    case 'zip':
      return [
        for (final file in ZipDecoder().decodeBytes(bytes).files)
          if (file.isFile && subtitleExtensions.contains(_extension(file.name)))
            (name: file.name.split('/').last, bytes: file.readBytes()!),
      ];
    case 'rar' || '7z':
      throw SubtitleException(_extension(name));
    default:
      return [(name: name, bytes: bytes)];
  }
}

class OnlineSubtitles {
  OnlineSubtitles({required this.openSubtitlesKey, required this.assrtToken, this.openSubtitlesApi = 'https://api.opensubtitles.com/api/v1', this.assrtApi = 'https://api.assrt.net/v1', Dio? dio})
      : _ownsDio = dio == null,
        _dio = dio ??
            businessDio(BaseOptions(
              connectTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(seconds: 30),
              headers: {'Accept': 'application/json', 'User-Agent': 'Seal Player v$appVersion'},
            ));

  final String openSubtitlesKey;
  final String assrtToken;
  final Dio _dio;
  final bool _ownsDio;

  void close() {
    if (_ownsDio) _dio.close(force: true);
  }

  final String openSubtitlesApi, assrtApi;

  bool available(SubtitleProvider provider) =>
      (provider == SubtitleProvider.openSubtitles ? openSubtitlesKey : assrtToken).isNotEmpty;

  /// [language] (an OpenSubtitles code such as `zh-CN`) is ignored by ASSRT, which has no such filter.
  Future<List<SubtitleResult>> search(SubtitleProvider provider, String keyword, {String language = ''}) async {
    if (provider == SubtitleProvider.assrt) {
      final body = await _assrtGet('/sub/search', {'q': keyword, 'cnt': 15});
      return [
        for (final sub in body['sub']?['subs'] as List<dynamic>? ?? const [])
          SubtitleResult(
            id: '${sub['id']}',
            title: '${sub['native_name'] ?? ''}'.isEmpty ? '${sub['title'] ?? ''}' : '${sub['native_name']}',
            detail: '${sub['videoname'] ?? ''}',
            language: '${sub['lang']?['desc'] ?? ''}'.trim(),
            downloads: (sub['down_count'] as num?)?.toInt() ?? 0,
          ),
      ];
    }
    final response = await _dio.get<Map<String, dynamic>>(
      '$openSubtitlesApi/subtitles',
      queryParameters: {'query': keyword, if (language.isNotEmpty) 'languages': language.toLowerCase()},
      options: Options(headers: {'Api-Key': openSubtitlesKey}),
    );
    return [
      for (final entry in response.data?['data'] as List<dynamic>? ?? const [])
        if (entry['attributes'] case final Map<String, dynamic> attributes)
          if ((attributes['files'] as List<dynamic>? ?? const []).isNotEmpty)
            SubtitleResult(
              id: '${entry['id']}',
              title: '${attributes['release'] ?? ''}'.isEmpty
                  ? '${attributes['feature_details']?['title'] ?? ''}'
                  : '${attributes['release']}',
              detail: '${attributes['comments'] ?? ''}',
              language: '${attributes['language'] ?? ''}',
              downloads: (attributes['download_count'] as num?)?.toInt() ?? 0,
              files: [
                for (final file in attributes['files'] as List<dynamic>)
                  (name: '${file['file_name'] ?? ''}', reference: '${file['file_id']}'),
              ],
            ),
    ];
  }

  /// The downloadable files of [result].
  Future<List<SubtitleFile>> files(SubtitleProvider provider, SubtitleResult result) async {
    if (provider == SubtitleProvider.openSubtitles) return result.files;
    final body = await _assrtGet('/sub/detail', {'id': result.id});
    final sub = (body['sub']?['subs'] as List<dynamic>? ?? const []).firstOrNull as Map<String, dynamic>?;
    if (sub == null) return const [];
    final listed = [
      for (final file in sub['filelist'] as List<dynamic>? ?? const [])
        if ('${file['url'] ?? ''}'.isNotEmpty) (name: '${file['f'] ?? ''}', reference: '${file['url']}'),
    ];
    // Not listed file by file: one download, possibly an archive.
    if (listed.isNotEmpty || '${sub['url'] ?? ''}'.isEmpty) return listed;
    return [(name: '${sub['filename'] ?? ''}', reference: '${sub['url']}')];
  }

  /// Downloads [file]; the result is the subtitle files it contains.
  Future<List<({String name, Uint8List bytes})>> download(SubtitleProvider provider, SubtitleFile file) async {
    var name = file.name;
    var url = file.reference;
    if (provider == SubtitleProvider.openSubtitles) {
      final response = await _dio.post<Map<String, dynamic>>(
        '$openSubtitlesApi/download',
        data: {'file_id': int.parse(file.reference)},
        options: Options(headers: {'Api-Key': openSubtitlesKey, 'Content-Type': 'application/json'}),
      );
      url = '${response.data?['link'] ?? ''}';
      if (url.isEmpty) throw SubtitleException('${response.data?['message'] ?? 'no download link'}');
      name = '${response.data?['file_name'] ?? name}';
    }
    final bytes = await _dio.get<List<int>>(url, options: Options(responseType: ResponseType.bytes));
    return subtitlesIn(name.isEmpty ? 'subtitle.srt' : name, Uint8List.fromList(bytes.data ?? const []));
  }

  Future<Map<String, dynamic>> _assrtGet(String path, Map<String, Object> query) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '$assrtApi$path',
      queryParameters: query,
      options: Options(headers: {'Authorization': 'Bearer $assrtToken'}),
    );
    final body = response.data ?? const {};
    if (body['status'] != 0) throw SubtitleException('ASSRT ${body['status']}: ${body['errmsg'] ?? ''}');
    return body;
  }
}

/// Writes a downloaded subtitle into the item's folder and returns its path.
String saveSubtitle(String directory, String itemId, String name, Uint8List bytes) {
  final folder = Directory('$directory${Platform.pathSeparator}$itemId')..createSync(recursive: true);
  final file = File('${folder.path}${Platform.pathSeparator}${safeFileName(name)}')..writeAsBytesSync(bytes);
  return file.path;
}
