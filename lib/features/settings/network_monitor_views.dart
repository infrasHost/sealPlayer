import 'dart:io';
import 'dart:math';

import 'package:file_selector/file_selector.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/net/network_format.dart';
import '../../core/net/network_monitor.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/smooth_scroll.dart';
import '../../player/playback_logic.dart' show formatPosition;
import '../servers/server_dialog.dart';
import 'settings_widgets.dart';

class ObserveNetwork extends StatefulWidget {
  const ObserveNetwork(
    this.monitor,
    this.builder, {
    super.key,
    this.logs = false,
  });
  final NetworkMonitor monitor;
  final WidgetBuilder builder;
  final bool logs;

  @override
  State<ObserveNetwork> createState() => _ObserveNetworkState();
}

class _ObserveNetworkState extends State<ObserveNetwork> {
  late VoidCallback stop;

  @override
  void initState() {
    super.initState();
    stop = widget.monitor.observe(logs: widget.logs);
  }

  @override
  void didUpdateWidget(ObserveNetwork oldWidget) {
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
  Widget build(BuildContext context) => ObserveNetwork(monitor, (context) {
    final rate = monitor.history.lastOrNull;
    final total = monitor.total;
    return SettingsSection(
      title: AppLocalizations.of(context).netTraffic,
      children: [
        if (!monitor.online || monitor.unavailable)
          Hint(AppLocalizations.of(context).netTrafficError)
        else if (total == null)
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
                    '↓ ${rate == null ? '—' : formatRate(rate.down)}',
                    style: const TextStyle(
                      color: SealColors.success,
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    '↑ ${rate == null ? '—' : formatRate(rate.up)}',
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
                    '${AppLocalizations.of(context).netDownloaded}  ${formatBytes(total.down)}',
                  ),
                  Hint(
                    '${AppLocalizations.of(context).netUploaded}  ${formatBytes(total.up)}',
                  ),
                  Hint(
                    '${AppLocalizations.of(context).netMemory}  ${formatBytes(monitor.memory)}',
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
        if (history.length == 1) {
          canvas.drawCircle(Offset(left, top), 2, pen);
        } else if (index == 0) {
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
        builder: (context) => ServerDialog(
          title: AppLocalizations.of(context).netDisconnectTitle,
          onClose: () => Navigator.pop(context, false),
          content: Text(AppLocalizations.of(context).netDisconnectWarning),
          actions: [
            Button(
              onPressed: () => Navigator.pop(context, false),
              child: Text(AppLocalizations.of(context).cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(AppLocalizations.of(context).netDisconnectConfirm),
            ),
          ],
        ),
      ) ??
      false;

  @override
  Widget build(BuildContext context) {
    final monitor = widget.monitor;
    final categories = {
      '': AppLocalizations.of(context).netAllServices,
      'Emby': 'Emby',
      'Other': AppLocalizations.of(context).netThirdParty,
    };
    return ObserveNetwork(monitor, (context) {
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
            '${AppLocalizations.of(context).netActiveConnections} · ${rows.length} / ${monitor.connections.length}',
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: SealSpace.sm,
            children: [
              TextBox(
                placeholder: AppLocalizations.of(context).netSearchConnections,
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
                    onPressed: enabled && rows.isNotEmpty
                        ? () => monitor.disconnect(
                            rows.map((row) => row.id),
                            confirm: _confirm,
                          )
                        : null,
                    child: Text(AppLocalizations.of(context).netDisconnectAll),
                  ),
                ],
              ),
            ],
          ),
          if (monitor.disconnectFailed)
            Hint(AppLocalizations.of(context).netDisconnectError),
          if (!monitor.online || monitor.unavailable)
            Hint(AppLocalizations.of(context).netConnectionsError)
          else if (monitor.total == null)
            const ProgressBar()
          else if (rows.isEmpty)
            Hint(AppLocalizations.of(context).netConnectionsEmpty)
          else
            _rows(context, rows.length, (context, index) {
              final row = rows[index], speed = rates[row.id];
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
                  speed == null
                      ? '↓ —  ·  ↑ —'
                      : '↓ ${formatRate(speed.down)}  ·  ↑ ${formatRate(speed.up)}',
                  '↓ ${formatBytes(row.down)}  ·  ↑ ${formatBytes(row.up)}  ·  $age',
                ].join('\n'),
                child: Button(
                  onPressed: enabled
                      ? () => monitor.disconnect([row.id])
                      : null,
                  child: Text(AppLocalizations.of(context).netDisconnect),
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
            ? AppLocalizations.of(context).netExported
            : AppLocalizations.of(context).copied,
      );
    } on Object {
      if (mounted) {
        setState(() => _result = AppLocalizations.of(context).netActionFailed);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final monitor = widget.monitor;
    return ObserveNetwork(monitor, (context) {
      final labels = AppLocalizations.of(context);
      final levels = {
        '': labels.netAllLevels,
        'Debug': labels.netDebug,
        'Info': labels.netInfo,
        'Warning': labels.netWarning,
        'Error': labels.netLogError,
      };
      final filtered = monitor.logs
          .where(
            (row) =>
                (_level.isEmpty || row.level == _level) &&
                row.message.toLowerCase().contains(_query),
          )
          .toList();
      final rows = _newest ? filtered.reversed.toList() : filtered;
      final paused = monitor.paused;
      return SettingsSection(
        title: '${AppLocalizations.of(context).netLiveLogs} · ${rows.length}',
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: SealSpace.sm,
            children: [
              TextBox(
                placeholder: AppLocalizations.of(context).netSearchLogs,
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
                      for (final level in levels.entries)
                        ComboBoxItem(
                          value: level.key,
                          child: Text(level.value),
                        ),
                    ],
                    onChanged: (value) => setState(() => _level = value ?? ''),
                  ),
                  Button(
                    onPressed: monitor.online && monitor.logLevel != 'silent'
                        ? () => monitor.pauseLogs(!paused)
                        : null,
                    child: Text(paused ? labels.netResume : labels.playerPause),
                  ),
                  if (monitor.logError)
                    Button(
                      onPressed: () => monitor.pauseLogs(false),
                      child: Text(labels.retry),
                    ),
                  Button(
                    onPressed: () => setState(() => _newest = !_newest),
                    child: Text(
                      _newest
                          ? AppLocalizations.of(context).netNewest
                          : AppLocalizations.of(context).netOldest,
                    ),
                  ),
                  Button(
                    onPressed: rows.isEmpty
                        ? null
                        : () => _share(rows, export: false),
                    child: Text(AppLocalizations.of(context).copy),
                  ),
                  Button(
                    onPressed: rows.isEmpty
                        ? null
                        : () => _share(rows, export: true),
                    child: Text(AppLocalizations.of(context).netExport),
                  ),
                  Button(
                    onPressed: monitor.logs.isEmpty ? null : monitor.clearLogs,
                    child: Text(AppLocalizations.of(context).clear),
                  ),
                ],
              ),
              if (_result case final result?) Hint(result),
            ],
          ),
          Hint(AppLocalizations.of(context).netLogHint),
          if (monitor.logLevel == 'silent')
            Hint(AppLocalizations.of(context).netLogsDisabled)
          else if (!monitor.online || monitor.logError)
            Hint(AppLocalizations.of(context).netLogsOffline),
          if (rows.isEmpty)
            Hint(AppLocalizations.of(context).netLogsEmpty)
          else
            _rows(context, rows.length, (context, index) {
              final row = rows[index];
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: SealSpace.sm),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: SealSpace.xs,
                  children: [
                    Hint('${row.time}   ·   ${levels[row.level] ?? row.level}'),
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
