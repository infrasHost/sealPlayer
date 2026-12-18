import 'dart:io';
import 'dart:math';

import 'package:file_selector/file_selector.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';

import '../../core/net/network_monitor.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/smooth_scroll.dart';
import '../../player/playback_logic.dart' show formatPosition;
import 'settings_widgets.dart';

extension on BuildContext {
  String text(String zh, String en) =>
      Localizations.localeOf(this).languageCode == 'zh' ? zh : en;
}

String _bytes(int bytes) {
  for (final unit in const {
    'TB': 1 << 40,
    'GB': 1 << 30,
    'MB': 1 << 20,
    'KB': 1 << 10,
  }.entries) {
    if (bytes >= unit.value) {
      return '${(bytes / unit.value).toStringAsFixed(1)} ${unit.key}';
    }
  }
  return '$bytes B';
}

class _Observe extends StatefulWidget {
  const _Observe(this.monitor, this.builder, {this.logs = false});
  final NetworkMonitor monitor;
  final WidgetBuilder builder;
  final bool logs;

  @override
  State<_Observe> createState() => _ObserveState();
}

class _ObserveState extends State<_Observe> {
  late VoidCallback stop;

  @override
  void initState() {
    super.initState();
    stop = widget.monitor.observe(logs: widget.logs);
  }

  @override
  void didUpdateWidget(_Observe oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.monitor != oldWidget.monitor || widget.logs != oldWidget.logs) {
      stop();
      stop = widget.monitor.observe(logs: widget.logs);
    }
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.monitor,
    builder: (context, _) => widget.builder(context),
  );
}

class NetworkTraffic extends StatelessWidget {
  const NetworkTraffic({super.key, required this.monitor});
  final NetworkMonitor monitor;

  @override
  Widget build(BuildContext context) => _Observe(monitor, (context) {
    final rate = monitor.history.lastOrNull;
    final total = monitor.total;
    return SettingsSection(
      title: context.text('网络流量', 'Network traffic'),
      children: [
        if (!monitor.online || monitor.unavailable)
          Hint(context.text('暂时无法读取流量', 'Traffic unavailable'))
        else if (total == null || rate == null)
          const ProgressBar()
        else
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: SealSpace.md,
            children: [
              Wrap(
                spacing: SealSpace.xl,
                runSpacing: SealSpace.sm,
                children: [
                  Text(
                    '↓ ${_bytes(rate.down)}/s',
                    style: const TextStyle(
                      color: SealColors.success,
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    '↑ ${_bytes(rate.up)}/s',
                    style: const TextStyle(
                      color: SealColors.textPrimary,
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              SizedBox(
                height: 88,
                child: CustomPaint(painter: _TrafficChart(monitor.history)),
              ),
              Wrap(
                spacing: SealSpace.lg,
                runSpacing: SealSpace.xs,
                children: [
                  Hint(
                    '${context.text('累计下载', 'Downloaded')}  ${_bytes(total.down)}',
                  ),
                  Hint(
                    '${context.text('累计上传', 'Uploaded')}  ${_bytes(total.up)}',
                  ),
                  Hint(
                    '${context.text('内核内存', 'Memory')}  ${_bytes(monitor.memory)}',
                  ),
                ],
              ),
            ],
          ),
      ],
    );
  });
}

class _TrafficChart extends CustomPainter {
  const _TrafficChart(this.history);
  final List<NetworkRate> history;

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()..color = settingsHairline;
    for (var index = 0; index <= 4; index++) {
      final height = size.height * index / 4;
      canvas.drawLine(Offset(0, height), Offset(size.width, height), pen);
    }
    final peak = history.fold<int>(
      1,
      (value, rate) => max(value, max(rate.down, rate.up)),
    );
    pen
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeJoin = StrokeJoin.round;
    for (final download in [false, true]) {
      pen.color = download ? SealColors.success : SealColors.textPrimary;
      final path = Path();
      for (final (index, rate) in history.indexed) {
        final left = size.width * (60 - history.length + index) / 59;
        final top = size.height * (1 - (download ? rate.down : rate.up) / peak);
        if (index == 0) {
          path.moveTo(left, top);
        } else {
          path.lineTo(left, top);
        }
      }
      canvas.drawPath(path, pen);
    }
  }

  @override
  bool shouldRepaint(_TrafficChart oldDelegate) =>
      history != oldDelegate.history;
}

Widget _rows(BuildContext context, int count, IndexedWidgetBuilder builder) =>
    SizedBox(
      height: (MediaQuery.sizeOf(context).height * .52).clamp(220, 640),
      child: SmoothScroll(
        child: ListView.separated(
          itemCount: count,
          itemBuilder: builder,
          separatorBuilder: (_, _) => const Divider(),
        ),
      ),
    );

class NetworkConnections extends StatefulWidget {
  const NetworkConnections({super.key, required this.monitor});
  final NetworkMonitor monitor;

  @override
  State<NetworkConnections> createState() => _NetworkConnectionsState();
}

class _NetworkConnectionsState extends State<NetworkConnections> {
  String _category = '', _query = '';

  Future<bool> _confirm() async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => ContentDialog(
          title: Text(context.text('断开全部连接？', 'Disconnect all connections?')),
          content: Text(
            context.text(
              '这会中断正在播放的视频和其他网络请求。',
              'This will interrupt playback and other active requests.',
            ),
          ),
          actions: [
            Button(
              onPressed: () => Navigator.pop(context, false),
              child: Text(context.text('取消', 'Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(context.text('确认断开', 'Disconnect all')),
            ),
          ],
        ),
      ) ??
      false;

  @override
  Widget build(BuildContext context) {
    final monitor = widget.monitor;
    final categories = {
      '': context.text('全部服务', 'All services'),
      'Emby': 'Emby',
      'Other': context.text('第三方服务', 'Third-party services'),
    };
    return _Observe(monitor, (context) {
      final rates = monitor.rates;
      final rows = monitor.connections.values
          .where(
            (row) =>
                (_category.isEmpty || row.category == _category) &&
                '${row.host} ${row.rule} ${row.chain}'.toLowerCase().contains(
                  _query,
                ),
          )
          .toList();
      final enabled =
          monitor.online && !monitor.unavailable && !monitor.disconnecting;
      return SettingsSection(
        title:
            '${context.text('活动连接', 'Active connections')} · ${rows.length} / ${monitor.connections.length}',
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: SealSpace.sm,
            children: [
              TextBox(
                placeholder: context.text(
                  '搜索目标、规则或策略链',
                  'Search host, rule or proxy chain',
                ),
                onChanged: (value) =>
                    setState(() => _query = value.trim().toLowerCase()),
              ),
              Wrap(
                spacing: SealSpace.sm,
                runSpacing: SealSpace.sm,
                children: [
                  SettingsCombo<String>(
                    value: _category,
                    items: [
                      for (final category in categories.entries)
                        ComboBoxItem(
                          value: category.key,
                          child: Text(category.value),
                        ),
                    ],
                    onChanged: (value) =>
                        setState(() => _category = value ?? ''),
                  ),
                  Button(
                    onPressed: enabled && monitor.connections.isNotEmpty
                        ? () => monitor.disconnect(
                            monitor.connections.keys,
                            confirm: _confirm,
                          )
                        : null,
                    child: Text(context.text('断开全部连接', 'Disconnect all')),
                  ),
                ],
              ),
            ],
          ),
          if (monitor.disconnectFailed)
            Hint(
              context.text(
                '部分连接未能断开，请重试。',
                'Some connections could not be closed. Try again.',
              ),
            ),
          if (!monitor.online || monitor.unavailable)
            Hint(context.text('暂时无法读取连接', 'Connections unavailable'))
          else if (monitor.total == null)
            const ProgressBar()
          else if (rows.isEmpty)
            Hint(context.text('没有符合条件的连接', 'No matching connections'))
          else
            _rows(context, rows.length, (context, index) {
              final row = rows[index], speed = rates[row.id]!;
              final started = DateTime.tryParse(row.start);
              final age = started == null
                  ? '—'
                  : formatPosition(
                      max(
                        0,
                        DateTime.now().difference(started).inSeconds,
                      ).toDouble(),
                    );
              return SettingsRow(
                key: ValueKey(row.id),
                label: row.host.isEmpty ? '—' : row.host,
                hint: [
                  [categories[row.category], row.rule, row.chain]
                      .whereType<String>()
                      .where((value) => value.isNotEmpty)
                      .join(' · '),
                  '↓ ${_bytes(speed.down)}/s  ·  ↑ ${_bytes(speed.up)}/s',
                  '↓ ${_bytes(row.down)}  ·  ↑ ${_bytes(row.up)}  ·  $age',
                ].join('\n'),
                controlWidth: 108,
                child: Button(
                  onPressed: enabled
                      ? () => monitor.disconnect([row.id])
                      : null,
                  child: Text(context.text('断开连接', 'Disconnect')),
                ),
              );
            }),
        ],
      );
    });
  }
}

class NetworkLogs extends StatefulWidget {
  const NetworkLogs({super.key, required this.monitor});
  final NetworkMonitor monitor;

  @override
  State<NetworkLogs> createState() => _NetworkLogsState();
}

class _NetworkLogsState extends State<NetworkLogs> {
  String _level = '', _query = '';
  bool _newest = true;
  String? _result;

  Future<void> _share(List<NetworkLog> rows, {required bool export}) async {
    final text = rows
        .map((row) => '${row.time} [${row.level}] ${row.message}')
        .join('\n');
    try {
      if (export) {
        final location = await getSaveLocation(
          suggestedName: 'seal-network.log',
          acceptedTypeGroups: const [
            XTypeGroup(label: 'Log', extensions: ['log', 'txt']),
          ],
        );
        if (location == null) return;
        await File(location.path).writeAsString(text, flush: true);
      } else {
        await Clipboard.setData(ClipboardData(text: text));
      }
      if (!mounted) return;
      setState(
        () => _result = export
            ? context.text('已导出', 'Exported')
            : context.text('已复制', 'Copied'),
      );
    } on Object {
      if (mounted) {
        setState(
          () => _result = context.text(
            '操作失败，请重试。',
            'Operation failed. Try again.',
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final monitor = widget.monitor;
    return _Observe(monitor, (context) {
      final filtered = monitor.logs
          .where(
            (row) =>
                (_level.isEmpty || row.level == _level) &&
                row.message.toLowerCase().contains(_query),
          )
          .toList();
      final rows = _newest ? filtered.reversed.toList() : filtered;
      final paused = monitor.paused || monitor.logError;
      return SettingsSection(
        title: '${context.text('实时日志', 'Live logs')} · ${rows.length}',
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: SealSpace.sm,
            children: [
              TextBox(
                placeholder: context.text('搜索日志', 'Search logs'),
                onChanged: (value) =>
                    setState(() => _query = value.trim().toLowerCase()),
              ),
              Wrap(
                spacing: SealSpace.sm,
                runSpacing: SealSpace.sm,
                children: [
                  SettingsCombo<String>(
                    value: _level,
                    items: [
                      for (final level in [
                        '',
                        'Debug',
                        'Info',
                        'Warning',
                        'Error',
                      ])
                        ComboBoxItem(
                          value: level,
                          child: Text(
                            level.isEmpty
                                ? context.text('全部级别', 'All levels')
                                : level,
                          ),
                        ),
                    ],
                    onChanged: (value) => setState(() => _level = value ?? ''),
                  ),
                  Button(
                    onPressed: monitor.online
                        ? () => monitor.pauseLogs(!paused)
                        : null,
                    child: Text(
                      paused
                          ? context.text('继续', 'Resume')
                          : context.text('暂停', 'Pause'),
                    ),
                  ),
                  Button(
                    onPressed: () => setState(() => _newest = !_newest),
                    child: Text(
                      _newest
                          ? context.text('最新在前', 'Newest first')
                          : context.text('最早在前', 'Oldest first'),
                    ),
                  ),
                  Button(
                    onPressed: rows.isEmpty
                        ? null
                        : () => _share(rows, export: false),
                    child: Text(context.text('复制', 'Copy')),
                  ),
                  Button(
                    onPressed: rows.isEmpty
                        ? null
                        : () => _share(rows, export: true),
                    child: Text(context.text('导出', 'Export')),
                  ),
                  Button(
                    onPressed: monitor.logs.isEmpty ? null : monitor.clearLogs,
                    child: Text(context.text('清空', 'Clear')),
                  ),
                ],
              ),
              if (_result case final result?) Hint(result),
            ],
          ),
          Hint(
            context.text(
              '仅在此页采集。复制或导出当前筛选结果，可能包含域名与 IP 地址。',
              'Collected only on this page. Copy and export use filtered entries, which may contain domains and IP addresses.',
            ),
          ),
          if (monitor.logLevel == 'silent')
            Hint(
              context.text(
                '已在高级设置中关闭日志',
                'Logging is disabled in Advanced settings.',
              ),
            )
          else if (!monitor.online || monitor.logError)
            Hint(context.text('日志连接已断开', 'Log stream disconnected')),
          if (rows.isEmpty)
            Hint(context.text('暂无匹配的日志', 'No matching logs'))
          else
            _rows(context, rows.length, (context, index) {
              final row = rows[index];
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: SealSpace.sm),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: SealSpace.xs,
                  children: [
                    Hint('${row.time}   ·   ${row.level}'),
                    SelectableText(row.message),
                  ],
                ),
              );
            }),
        ],
      );
    }, logs: true);
  }
}
