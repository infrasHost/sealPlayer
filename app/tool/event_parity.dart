/// 常驻事件对拍工具：改造前录一份基线，改造后自动比对，防止 stdout 事件
/// 的字段/类型漂移。
///
/// 主壳对 `HILLS_MPV_EVENT:` 行解析极宽容——字段写错不会崩、不报错，只会
/// 静默失效。因此需要一个可反复运行的采集/比对工具把「标准答案」固化下来：
///   --record  录基线（唯一写基线文件的模式）
///   --compare 只读基线与本次采集比对
///   --watch   只打印归一化事件流，不读写基线
///
/// 关键约束：对 `process.stdoutLines` 的订阅**绝不能 pause()**。暂停订阅会
/// 让播放器的 stdout 管道写满、窗口未响应（历史 bug）。本工具始终全速消费，
/// 只留前缀匹配的行，stderr 只转发、不入库。
///
/// Usage (cwd = app/):
///   dart run tool/event_parity.dart --record  <sealPlayer-player.exe> <media.mp4>
///   dart run tool/event_parity.dart --compare <sealPlayer-player.exe> <media.mp4>
///   dart run tool/event_parity.dart --watch   <sealPlayer-player.exe> <media.mp4>
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sealplayer/emby/models/media_source_info.dart';
import 'package:sealplayer/player/player_events.dart';
import 'package:sealplayer/player/player_launcher.dart';
import 'package:sealplayer/player/startup_payload.dart';

/// 严格有序比较的事件类型（core）。
const Set<String> kCoreEvents = <String>{
  'start-file',
  'file-loaded',
  'seek',
  'end-file',
  'item-changed',
};

/// 写入 `values` 并做精确比值的语义字段（事件里存在才写）。
const List<String> kSemanticKeys = <String>[
  'event',
  'reason',
  'paused',
  'code',
  'stage',
  'display_kind',
  'play_method',
  'error',
];

// --- 脱敏（规则参考 lib/app/app_logs.dart 的 redactSecrets）-----------------

final RegExp _bearerReg =
    RegExp(r'\bBearer\s+([A-Za-z0-9._~+/=-]+)', caseSensitive: false);
final RegExp _secretReg = RegExp(
  r'\b(api[_-]?key|apikey|access[_-]?token|accesstoken|token|x[_-]?emby[_-]?token|authorization|password|secret)\s*([=:])\s*([^&\s,"]+)',
  caseSensitive: false,
);
final RegExp _identifierReg = RegExp(
  r'\b(PlaySessionId|DeviceId)=([^&\s,"]{5,})',
  caseSensitive: false,
);
final RegExp _urlHostPortReg =
    RegExp(r'(https?://)([^\s/:]+):(\d{2,5})', caseSensitive: false);
final RegExp _bareLocalPortReg = RegExp(
  r'\b(127\.0\.0\.1|localhost|\[::1\]|0\.0\.0\.0):(\d{2,5})\b',
  caseSensitive: false,
);

/// 把字符串值里的 api_key/token 等替换为 `***`，并对 host:port 做占位。
/// 基线里绝不出现真实 token 或本地端口。
String _redact(String value) {
  var out = value.replaceAllMapped(_bearerReg, (m) => 'Bearer ***');
  out = out.replaceAllMapped(
      _secretReg, (m) => '${m.group(1)}${m.group(2)}***');
  out = out.replaceAllMapped(
      _identifierReg, (m) => '${m.group(1)}=${m.group(2)!.substring(0, 4)}...');
  out = out.replaceAllMapped(
      _urlHostPortReg, (m) => '${m.group(1)}<host>:<port>');
  out = out.replaceAllMapped(_bareLocalPortReg, (m) => '<host>:<port>');
  return out;
}

dynamic _redactValue(dynamic value) =>
    value is String ? _redact(value) : value;

/// key 名含 url/token/key/message 的字段先脱敏，再取类型入 shape。
bool _isSensitiveKey(String key) {
  final lower = key.toLowerCase();
  return lower.contains('url') ||
      lower.contains('token') ||
      lower.contains('key') ||
      lower.contains('message');
}

// --- 归一化 ----------------------------------------------------------------

/// 真实 JSON 类型；int 优先于 num（Dart 里 int 也是 num），保证两侧一致。
String _jsonType(dynamic value) {
  if (value == null) return 'null';
  if (value is bool) return 'bool';
  if (value is int) return 'int';
  if (value is num) return 'num';
  if (value is String) return 'string';
  if (value is List<dynamic>) return 'array';
  if (value is Map<String, dynamic>) return 'object';
  return 'object';
}

/// 归一化：shape 为「存在性 + 类型」指纹（key 排序输出），values 只保留
/// 语义字段的脱敏后原值。易变字段（time_pos/speed/...）也进 shape，但值
/// 不写进 values，避免把随运行变化的值固化进基线。
Map<String, dynamic> normalize(Map<String, dynamic> event) {
  final sortedKeys = event.keys.toList()..sort();
  final shape = <String, String>{};
  for (final key in sortedKeys) {
    final raw = event[key];
    final value = _isSensitiveKey(key) ? _redactValue(raw) : raw;
    shape[key] = _jsonType(value);
  }
  final values = <String, dynamic>{};
  for (final key in kSemanticKeys) {
    if (event.containsKey(key)) {
      values[key] = _redactValue(event[key]);
    }
  }
  final eventName = event['event'];
  return <String, dynamic>{
    'event': eventName is String ? eventName : '',
    'shape': shape,
    'values': values,
  };
}

// --- norm 比较辅助 ---------------------------------------------------------

String _eventOf(Map<String, dynamic> norm) {
  final value = norm['event'];
  return value is String ? value : '';
}

List<Map<String, dynamic>> _normList(dynamic value) {
  if (value is! List<dynamic>) return <Map<String, dynamic>>[];
  return value.whereType<Map<String, dynamic>>().toList();
}

Map<String, Map<String, dynamic>> _normMap(dynamic value) {
  final result = <String, Map<String, dynamic>>{};
  if (value is Map<String, dynamic>) {
    value.forEach((key, entry) {
      if (entry is Map<String, dynamic>) result[key] = entry;
    });
  }
  return result;
}

Map<String, String> _stringMap(dynamic value) {
  if (value is! Map<String, dynamic>) return <String, String>{};
  return value.map<String, String>((key, entry) =>
      MapEntry<String, String>(key, entry is String ? entry : '<invalid>'));
}

bool _jsonEqual(dynamic a, dynamic b) {
  if (a is Map<String, dynamic> && b is Map<String, dynamic>) {
    if (a.length != b.length) return false;
    for (final key in a.keys) {
      if (!b.containsKey(key) || !_jsonEqual(a[key], b[key])) return false;
    }
    return true;
  }
  if (a is List<dynamic> && b is List<dynamic>) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_jsonEqual(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}

/// 返回两个 norm 第一个不符的字段名；完全相同返回 null。
/// JSON 只有一种数字类型：`1` 与 `1.5` 对主壳的 `_asDouble` 完全等价。
/// 基线是改造前 Lua 采的，某个 time_pos 恰好是整数；改成 C++ 后同一时刻
/// 读到的可能是小数。只归一化这个子类型差异，字符串/布尔/对象/数组/键
/// 集合的严格比对全部保留（reason 被写成 int 仍会被抓到）。
String _canonicalType(String? type) =>
    (type == 'int' || type == 'num') ? 'number' : (type ?? '<missing>');

String? _normDiff(Map<String, dynamic> a, Map<String, dynamic> b) {
  if (_eventOf(a) != _eventOf(b)) return 'event';
  final shapeA = _stringMap(a['shape']);
  final shapeB = _stringMap(b['shape']);
  final shapeKeys = <String>{...shapeA.keys, ...shapeB.keys}.toList()..sort();
  for (final key in shapeKeys) {
    if (_canonicalType(shapeA[key]) != _canonicalType(shapeB[key])) return key;
  }
  final Map<String, dynamic> valuesA =
      (a['values'] as Map<String, dynamic>?) ?? <String, dynamic>{};
  final Map<String, dynamic> valuesB =
      (b['values'] as Map<String, dynamic>?) ?? <String, dynamic>{};
  final valueKeys = <String>{...valuesA.keys, ...valuesB.keys}.toList()..sort();
  for (final key in valueKeys) {
    if (!_jsonEqual(valuesA[key], valuesB[key])) return key;
  }
  return null;
}

bool _listEquals(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

// --- 采集结果 --------------------------------------------------------------

class _Capture {
  _Capture(this.decoded, this.at);

  /// null 表示该行是 PARSE_ERROR（前缀匹配但 jsonDecode 失败或不是对象）。
  final Map<String, dynamic>? decoded;
  final DateTime at;

  bool get isParseError => decoded == null;

  String get eventName {
    final value = decoded?['event'];
    return value is String ? value : '';
  }
}

class _Recording {
  _Recording(this.lines, this.exitCode, this.timedOut);

  final List<_Capture> lines;
  final int exitCode;
  final bool timedOut;
}

/// 用同一套分类/归一化逻辑把一次采集折叠成基线结构；record 与 compare 都走
/// 这里，保证两侧口径完全一致。
Map<String, dynamic> _buildBaseline(_Recording rec) {
  final core = <Map<String, dynamic>>[];
  final ambient = <String, Map<String, dynamic>>{};
  Map<String, dynamic>? timePos;
  for (final line in rec.lines) {
    final event = line.decoded;
    if (event == null) continue; // PARSE_ERROR 不入库
    final name = line.eventName;
    final norm = normalize(event);
    if (name == 'time-pos') {
      timePos ??= norm; // 只留首个
    } else if (kCoreEvents.contains(name)) {
      core.add(norm);
    } else {
      // 其余全部 ambient：按 event 名聚合，只保留首次出现的 norm，
      // 不比次数/顺序（窗口几何、防抖设置等事件两次运行次数不同）。
      ambient.putIfAbsent(name, () => norm);
    }
  }
  return <String, dynamic>{
    'version': 1,
    'core': core,
    'ambient': ambient,
    'time_pos': timePos,
    'notes':
        'Auto-generated by tool/event_parity.dart --record (redacted snapshot).',
  };
}

// --- 基线文件与写盘自检 ----------------------------------------------------

File _baselineFile() => File(p.join(
      p.dirname(Platform.script.toFilePath()), 'parity', 'live_baseline.jsonl'));

/// 写盘前的硬自检：拒绝任何残留明文令牌或本地 host:port。
void _assertBaselineSafe(String text) {
  for (final match in _secretReg.allMatches(text)) {
    if (match.group(3) != '***') {
      throw StateError('plaintext secret value still present');
    }
  }
  if (_urlHostPortReg.hasMatch(text) || _bareLocalPortReg.hasMatch(text)) {
    throw StateError('local host:port still present');
  }
}

// --- 采集：完整复用 player_playlist_smoke.dart 的 2 集 fake Emby 场景 -------

Future<_Recording> _collect(String playerPath, String mediaPath) async {
  final player = File(playerPath).absolute;
  final media = File(mediaPath).absolute;
  final mediaBytes = await media.readAsBytes();
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final base = 'http://${InternetAddress.loopbackIPv4.address}:${server.port}';

  Map<String, dynamic> episode(String id, int number) => <String, dynamic>{
        'Id': id,
        'Name': 'Episode $number',
        'Type': 'Episode',
        'SeriesId': 'series-1',
        'SeriesName': 'Smoke Show',
        'SeasonId': 'season-1',
        'ParentIndexNumber': 1,
        'IndexNumber': number,
        'RunTimeTicks': 40000000,
        'UserData': <String, dynamic>{'Played': false, 'PlayedPercentage': 0},
        'Chapters': <Object?>[
          <String, dynamic>{'Name': 'Cold open', 'StartPositionTicks': 0},
          <String, dynamic>{
            'Name': 'Title card',
            'StartPositionTicks': 15000000,
          },
          <String, dynamic>{
            'MarkerType': 'IntroStart',
            'StartPositionTicks': 10000000,
          },
          <String, dynamic>{
            'MarkerType': 'IntroEnd',
            'StartPositionTicks': 200000000,
          },
        ],
      };

  Future<void> handle(HttpRequest request) async {
    final path = request.uri.path;
    try {
      if (path == '/clip.mp4') {
        _serveRange(request, mediaBytes);
      } else if (path == '/Shows/series-1/Episodes') {
        _json(request, <String, Object?>{
          'Items': <Object?>[episode('ep-1', 1), episode('ep-2', 2)],
          'TotalRecordCount': 2,
        });
      } else if (path.startsWith('/Items/') &&
          path.endsWith('/PlaybackInfo')) {
        await utf8.decoder.bind(request).join();
        final id = path.split('/')[2];
        _json(request, <String, Object?>{
          'PlaySessionId': 'ps-$id',
          'MediaSources': <Object?>[
            <String, Object?>{
              'Id': 'src-$id',
              'Name': 'smoke',
              'Container': 'mp4',
              'SupportsDirectPlay': true,
              'SupportsDirectStream': true,
              'DirectStreamUrl': '/clip.mp4',
              'RunTimeTicks': 40000000,
              'MediaStreams': <Object?>[],
            },
          ],
        });
      } else {
        request.response.statusCode = HttpStatus.notFound;
      }
    } finally {
      await request.response.close();
    }
  }

  final serverSub = server.listen((request) {
    unawaited(handle(request).catchError((Object error) {
      stderr.writeln('HTTP handler failed: $error');
    }));
  });

  final lines = <_Capture>[];
  PlayerProcess? process;
  StreamSubscription<String>? stdoutSub;
  StreamSubscription<String>? stderrSub;
  var timedOut = false;
  var code = -1;
  try {
    process = await PlayerLauncher(executablePath: player.path).launch(
      StartupPayload(
        playerConfig: PlayerConfig(
          embyServerUrl: base,
          embyUserId: 'smoke-user',
          accessToken: 'smoke-token',
          deviceId: 'sealplayer-event-parity',
          deviceProfile: const <String, dynamic>{
            'MaxStreamingBitrate': 120000000,
          },
          serverRoutes: <Map<String, dynamic>>[
            <String, dynamic>{'id': '', 'name': '', 'url': base},
          ],
          selectedRouteId: '',
        ),
        playbackData: PlaybackData(
          itemId: 'ep-1',
          mediaSourceId: 'src-ep-1',
          mediaSources: <MediaSourceInfo>[
            MediaSourceInfo(
              id: 'src-ep-1',
              name: 'smoke 1080p',
              container: 'mp4',
              supportsDirectPlay: true,
              directStreamUrl: '/clip.mp4',
            ),
            MediaSourceInfo(
              id: 'src-ep-1-alt',
              name: 'smoke 4K',
              container: 'mp4',
              supportsDirectPlay: true,
              directStreamUrl: '/clip.mp4',
            ),
          ],
          title: 'Smoke Show · S01E01 Episode 1',
          item: episode('ep-1', 1),
          episodes: <Map<String, dynamic>>[episode('ep-1', 1)],
        ),
        playbackOptions: <String, dynamic>{
          'hardwareDecode': 'no',
          'rendererPreset': 'compatibility',
          'cacheMegabytes': 16,
          'cacheSeconds': 5,
          'language': 'en_US',
          'introSkipMode': 'showButton',
        },
      ),
    );

    // 绝不 pause() 这个订阅：暂停会让播放器 stdout 管道写满、窗口未响应。
    stdoutSub = process.stdoutLines.listen((line) {
      if (!line.startsWith(kEventPrefix)) return;
      final jsonPart = line.substring(kEventPrefix.length).trim();
      Map<String, dynamic>? decoded;
      try {
        final Object? value = jsonDecode(jsonPart);
        if (value is Map<String, dynamic>) decoded = value;
      } catch (_) {
        // 落到这里即 PARSE_ERROR（decoded 保持 null）。
      }
      lines.add(_Capture(decoded, DateTime.now()));
    });
    stderrSub = process.stderrLines.listen(stderr.writeln);

    final timeoutSeconds =
        int.tryParse(Platform.environment['PARITY_TIMEOUT'] ?? '') ?? 60;
    final timeout = Duration(seconds: timeoutSeconds);
    try {
      code = await process.exitCode.timeout(timeout);
    } on TimeoutException {
      timedOut = true;
      stderr.writeln(
          'PARITY_TIMEOUT: player did not exit within ${timeout.inSeconds}s');
    }
  } finally {
    if (timedOut) process?.kill();
    await stdoutSub?.cancel();
    await stderrSub?.cancel();
    await serverSub.cancel();
    await server.close(force: true);
  }
  return _Recording(lines, code, timedOut);
}

/// Byte-range aware media response（借用 player_smoke.dart 的完整 Range 实现）。
/// 只设置头部/写 body；统一由 handle 的 finally 关闭 response。
void _serveRange(HttpRequest request, List<int> bytes) {
  final response = request.response;
  response.headers
    ..contentType = ContentType('video', 'mp4')
    ..set(HttpHeaders.acceptRangesHeader, 'bytes');
  var start = 0;
  var end = bytes.length - 1;
  final range = request.headers.value(HttpHeaders.rangeHeader);
  final match = range == null
      ? null
      : RegExp(r'^bytes=(\d*)-(\d*)$').firstMatch(range.trim());
  if (match != null) {
    final s = int.tryParse(match.group(1) ?? '');
    final e = int.tryParse(match.group(2) ?? '');
    if (s != null) {
      start = s.clamp(0, bytes.length);
      end = (e ?? end).clamp(0, end);
    } else if (e != null) {
      start = bytes.length - e.clamp(0, bytes.length);
    }
    if (start >= bytes.length || end < start) {
      response.statusCode = HttpStatus.requestedRangeNotSatisfiable;
      response.headers.set(
          HttpHeaders.contentRangeHeader, 'bytes */${bytes.length}');
      response.contentLength = 0;
      return;
    }
    response.statusCode = HttpStatus.partialContent;
    response.headers.set(
        HttpHeaders.contentRangeHeader, 'bytes $start-$end/${bytes.length}');
  }
  final body = bytes.sublist(start, end + 1);
  response.contentLength = body.length;
  if (request.method != 'HEAD') response.add(body);
}

void _json(HttpRequest request, Object body) {
  request.response.headers.contentType = ContentType.json;
  request.response.write(jsonEncode(body));
}

// --- 三种模式 --------------------------------------------------------------

void _usage() {
  stderr.writeln('Usage (cwd = app/):');
  stderr.writeln('  dart run tool/event_parity.dart --record  '
      '<sealPlayer-player.exe> <media.mp4>');
  stderr.writeln('  dart run tool/event_parity.dart --compare '
      '<sealPlayer-player.exe> <media.mp4> [--enforce-rate]');
  stderr.writeln('  dart run tool/event_parity.dart --watch   '
      '<sealPlayer-player.exe> <media.mp4>');
  stderr.writeln('--enforce-rate 只在 100ms 节流上线后（PR3）使用；'
      '改造前 stdout 高频，普通 --compare 不施行行率断言。');
}

/// --watch：只打印归一化事件流，不读写基线，退出码恒为 0。
void _watch(_Recording rec) {
  for (final line in rec.lines) {
    if (line.isParseError) {
      stdout.writeln('PARSE_ERROR');
    } else {
      stdout.writeln(jsonEncode(normalize(line.decoded!)));
    }
  }
  if (rec.timedOut) {
    stderr.writeln('PARITY_TIMEOUT (watch still exits 0)');
  }
}

/// --record：唯一写基线的模式。record 期不施行 time-pos 行率断言（改造前
/// 本就高频）；写盘前对内容做明文令牌/本地端口自检。
Future<void> _record(_Recording rec) async {
  if (rec.timedOut) {
    stdout.writeln('PARITY_FAILED TIMEOUT player did not exit in time');
    exitCode = 1;
    return;
  }
  final parseErrors = rec.lines.where((line) => line.isParseError).length;
  if (parseErrors > 0) {
    stderr.writeln('PARITY_WARN: skipped $parseErrors PARSE_ERROR line(s)');
  }
  final baseline = _buildBaseline(rec);
  final encoded = jsonEncode(baseline);
  try {
    _assertBaselineSafe(encoded);
  } on StateError catch (error) {
    stdout.writeln('PARITY_FAILED BASELINE_WRITE_REJECTED ${error.message}');
    exitCode = 1;
    return;
  }
  final file = _baselineFile();
  await file.parent.create(recursive: true);
  await file.writeAsString('$encoded\n'); // 一行 JSON
  final coreCount = (baseline['core'] as List<dynamic>).length;
  final ambientCount = (baseline['ambient'] as Map<String, dynamic>).length;
  final hasTimePos = baseline['time_pos'] != null;
  stdout.writeln('PARITY_RECORDED core=$coreCount ambient=$ambientCount '
      'time_pos=$hasTimePos parse_errors=$parseErrors -> ${file.path}');
}

/// --compare：只读基线，收集全部失败后一次打印；PARITY_OK 仅当全部通过。
Future<void> _compare(_Recording rec, {required bool enforceRate}) async {
  final failures = <String>[];
  if (rec.timedOut) {
    failures.add('TIMEOUT player did not exit in time');
  }
  final parseErrors = rec.lines.where((line) => line.isParseError).length;
  if (parseErrors > 0) {
    failures.add('PARSE_ERROR count=$parseErrors');
  }

  final file = _baselineFile();
  Map<String, dynamic>? baseline;
  if (await file.exists()) {
    try {
      final Object? decoded = jsonDecode(await file.readAsString());
      if (decoded is Map<String, dynamic> && decoded['version'] == 1) {
        baseline = decoded;
      }
    } catch (_) {
      // 损坏的 JSON 视同基线缺失。
    }
  }
  if (baseline == null) {
    failures.add('BASELINE_MISSING (absent, unreadable or version != 1)');
  } else {
    final now = _buildBaseline(rec);
    _compareCore(failures, baseline, now);
    _compareAmbient(failures, baseline, now);
    _compareTimePos(failures, rec, baseline, now,
        enforceRate: enforceRate);
  }

  if (failures.isEmpty) {
    stdout.writeln('PARITY_OK');
  } else {
    for (final failure in failures) {
      stdout.writeln('PARITY_FAILED $failure');
    }
    exitCode = 1;
  }
}

/// core 逐位置比：先比 event 名序列，再比每个 norm 的 shape/values。
void _compareCore(List<String> failures, Map<String, dynamic> baseline,
    Map<String, dynamic> now) {
  final baseCore = _normList(baseline['core']);
  final nowCore = _normList(now['core']);
  final baseNames = baseCore.map(_eventOf).toList();
  final nowNames = nowCore.map(_eventOf).toList();
  if (nowNames.length < baseNames.length) {
    failures.add('MISSING_EVENT base=[${baseNames.join(',')}] '
        'now=[${nowNames.join(',')}]');
  } else if (nowNames.length > baseNames.length) {
    failures.add('EXTRA_EVENT base=[${baseNames.join(',')}] '
        'now=[${nowNames.join(',')}]');
  } else if (!_listEquals(baseNames, nowNames)) {
    failures.add('ORDER_MISMATCH base=[${baseNames.join(',')}] '
        'now=[${nowNames.join(',')}]');
  } else {
    for (var i = 0; i < baseCore.length; i++) {
      final field = _normDiff(baseCore[i], nowCore[i]);
      if (field != null) {
        failures.add('FIELD_SHAPE_MISMATCH idx=$i '
            'event=${baseNames[i]} field=$field');
      }
    }
  }
}

/// ambient：key 集合相同 + 每个 norm 相同，不比次数/顺序。
void _compareAmbient(List<String> failures, Map<String, dynamic> baseline,
    Map<String, dynamic> now) {
  final baseAmbient = _normMap(baseline['ambient']);
  final nowAmbient = _normMap(now['ambient']);
  final keys = <String>{...baseAmbient.keys, ...nowAmbient.keys}.toList()
    ..sort();
  for (final name in keys) {
    final base = baseAmbient[name];
    final current = nowAmbient[name];
    if (base == null || current == null) {
      failures.add('AMBIENT_MISMATCH event=$name '
          '(${base == null ? 'extra' : 'missing'})');
    } else if (_normDiff(base, current) != null) {
      failures.add('AMBIENT_MISMATCH event=$name');
    }
  }
}

/// time-pos：本次至少 1 行、索引落在播放窗口内、norm 与基线相同。
/// `enforceRate` 只在 PR3 的 100ms 节流上线后开启；改造前 stdout 本就高频，
/// PR1/PR2 用普通 --compare 自检时不能施行行率断言。
void _compareTimePos(List<String> failures, _Recording rec,
    Map<String, dynamic> baseline, Map<String, dynamic> now,
    {required bool enforceRate}) {
  final indices = <int>[];
  for (var i = 0; i < rec.lines.length; i++) {
    if (rec.lines[i].eventName == 'time-pos') indices.add(i);
  }
  final count = indices.length;
  if (count == 0) {
    failures.add('TIMEPOS_MISSING');
    return;
  }
  final baseTp = baseline['time_pos'];
  final nowTp = now['time_pos'];
  if (baseTp is! Map<String, dynamic> ||
      nowTp is! Map<String, dynamic> ||
      _normDiff(baseTp, nowTp) != null) {
    failures.add('TIMEPOS_SHAPE (norm differs from baseline)');
  }
  // 两集连播场景里最后一集是「播完直接退出」，不产生自己的 end-file；
  // 因此播放窗口只能定义为「首个 file-loaded 之后直到采集结束」，不能用
  // lastIndexWhere(end-file)（那样会把第二集的全部 time-pos 误判成窗口外）。
  final firstLoaded =
      rec.lines.indexWhere((line) => line.eventName == 'file-loaded');
  if (firstLoaded < 0) {
    failures.add('TIMEPOS_SHAPE (no file-loaded window)');
    return;
  }
  final outside = indices.where((i) => i <= firstLoaded).toList();
  if (outside.isNotEmpty) {
    failures.add('TIMEPOS_SHAPE (index outside playback window: $outside)');
  }
  if (!enforceRate) return;
  // 墙钟时长 T = 首个 file-loaded → 最后一次采集；预算 = (T/100).ceil()+2。
  // 只有 PR3 的 100ms 节流上线后才启用，否则改造前的高频输出必然误报。
  final tMs = rec.lines.last.at
      .difference(rec.lines[firstLoaded].at)
      .inMilliseconds;
  final budget = (tMs / 100).ceil() + 2;
  if (count > budget) {
    failures.add('TIMEPOS_RATE count=$count budget=$budget');
  }
}

Future<void> main(List<String> args) async {
  final mode = args.isNotEmpty ? args[0] : '';
  final validMode = mode == '--record' ||
      mode == '--compare' ||
      mode == '--watch';
  final enforceRate = args.length == 4 && args[3] == '--enforce-rate';
  final validArgs = (args.length == 3) ||
      (args.length == 4 && mode == '--compare' && enforceRate);
  if (!validMode || !validArgs) {
    _usage();
    exitCode = 64;
    return;
  }
  late final _Recording rec;
  try {
    rec = await _collect(args[1], args[2]);
  } catch (error) {
    stdout.writeln('PARITY_FAILED COLLECTION_ERROR $error');
    exitCode = mode == '--watch' ? 0 : 1;
    return;
  }
  if (mode == '--watch') {
    _watch(rec);
  } else if (mode == '--record') {
    await _record(rec);
  } else {
    await _compare(rec, enforceRate: enforceRate);
  }
}
