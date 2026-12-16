import 'package:fluent_ui/fluent_ui.dart';
import 'package:intl/intl.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/net/core_process.dart' show coreVersion;
import '../../core/net/network_boot.dart';
import '../../core/net/network_profile.dart';
import 'network_proxies.dart';
import 'settings_widgets.dart';

class NetworkAdvanced extends StatefulWidget {
  const NetworkAdvanced({super.key, required this.boot});
  final NetworkBoot boot;

  @override
  State<NetworkAdvanced> createState() => _NetworkAdvancedState();
}

class _NetworkAdvancedState extends State<NetworkAdvanced> {
  NetworkBoot get boot => widget.boot;
  late Future<DateTime?> _updated = boot.geo.updated();
  bool _savingLog = false;
  final _banner = GlobalKey();
  String? _feedback;

  void _warn(String message) {
    setState(() => _feedback = message);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final banner = _banner.currentContext;
      if (banner != null) Scrollable.ensureVisible(banner);
    });
  }

  String text(String zh, String en) =>
      Localizations.localeOf(context).languageCode == 'zh' ? zh : en;
  String stamp(DateTime value) =>
      DateFormat('yyyy-MM-dd HH:mm').format(value.toLocal());

  Future<void> _run(
    Future<void> Function() action, {
    bool restart = false,
  }) async {
    if (boot.busy) return;
    if (restart && boot.isPlaying()) {
      _warn(AppLocalizations.of(context).netPlaying);
      return;
    }
    setState(() => _feedback = null);
    try {
      await action();
    } on Object {
      if (mounted && boot.notice.isEmpty) {
        _warn(AppLocalizations.of(context).netFailedKeep);
      }
    }
  }

  Future<void> _saveLog({String? level, int? limit}) async {
    if (_savingLog) return;
    setState(() {
      _savingLog = true;
      _feedback = null;
    });
    final owner = boot;
    try {
      if (level != null) {
        await owner.box.put('mihomo.logLevel', level);
        if (owner.phase == BootPhase.ready) owner.monitor.logLevel = level;
      } else if (limit != null) {
        await owner.box.put('mihomo.logLimit', limit);
        if (owner.phase == BootPhase.ready) owner.monitor.logLimit = limit;
      }
    } on Object {
      if (mounted) _warn(AppLocalizations.of(context).netSubSave);
    } finally {
      if (mounted) setState(() => _savingLog = false);
    }
  }

  Widget _switch(
    String label,
    String hint,
    bool value,
    NetworkProfile Function(bool) profile,
  ) => SettingsRow(
    label: label,
    hint: hint,
    controlWidth: 56,
    keepInline: true,
    child: SettingsSwitch(
      checked: value,
      semanticLabel: label,
      onChanged: boot.busy
          ? null
          : (checked) => _run(
              () => boot.configure(profile(checked == true)),
              restart: true,
            ),
    ),
  );

  Widget _pick<T>(
    String label,
    T value,
    Map<T, String> choices,
    ValueChanged<T> apply, {
    String? hint,
  }) => SettingsRow(
    label: label,
    hint: hint,
    controlWidth: settingsComboWidth,
    child: SettingsCombo<T>(
      value: value,
      items: [
        for (final choice in choices.entries)
          ComboBoxItem(value: choice.key, child: Text(choice.value)),
      ],
      onChanged: boot.busy || _savingLog
          ? null
          : (choice) {
              if (choice != null && choice != value) apply(choice);
            },
    ),
  );

  @override
  Widget build(BuildContext context) {
    final profile = boot.profile!;
    final monitor = boot.monitor;
    final started = boot.startedAt;
    Future<void> editProbe() async {
      final result = await showDialog<({String url, int timeout})>(
        context: context,
        builder: (_) => NetworkTestDialog(profile: profile),
      );
      if (!mounted || result == null || boot.busy || boot.profile == null) {
        return;
      }
      final current = boot.profile!;
      await _run(
        () => boot.configure(
          current.withSettings(probeUrl: result.url, timeout: result.timeout),
        ),
        restart:
            current.probeUrl != result.url &&
            current.active?.policy?.proxyGroups.isNotEmpty == true,
      );
    }

    return SettingsColumn(
      children: [
        if (_feedback case final feedback?)
          InfoBar(
            key: _banner,
            title: Text(feedback),
            severity: InfoBarSeverity.warning,
          ),
        SettingsSection(
          title: text('内核管理', 'Network core'),
          children: [
            SettingsRow(
              label: 'mihomo · $coreVersion',
              hint: started == null
                  ? text('未运行', 'Stopped')
                  : '${text('运行中 · 启动于', 'Running since')} ${stamp(started)}',
              controlWidth: 152,
              child: Button(
                onPressed: boot.busy
                    ? null
                    : () => _run(boot.restartCore, restart: true),
                child: Text(text('重启内核', 'Restart core')),
              ),
            ),
          ],
        ),
        SettingsSection(
          title: text('网络配置', 'Networking'),
          children: [
            _switch(
              'IPv6',
              text(
                '允许内核解析和使用 IPv6 地址。',
                'Allow the core to resolve and use IPv6 addresses.',
              ),
              profile.ipv6,
              (value) => profile.withSettings(ipv6: value),
            ),
            _switch(
              text('内核 DNS', 'Core DNS'),
              text(
                '使用系统 DNS 解析，不开放本地 DNS 端口。',
                'Use system DNS without opening a local DNS port.',
              ),
              profile.dns,
              (value) => profile.withSettings(dns: value),
            ),
            Hint(
              text('修改网络配置会重启内核。', 'Changing these options restarts the core.'),
            ),
          ],
        ),
        SettingsSection(
          title: text('延迟测试', 'Latency checks'),
          children: [
            SettingsRow(
              label: text('测试地址与超时', 'Test URL and timeout'),
              hint:
                  '${Uri.parse(profile.probeUrl).host} · ${profile.timeout} ms',
              controlWidth: 160,
              child: Button(
                onPressed: boot.busy ? null : editProbe,
                child: Text(text('测速设置', 'Test settings')),
              ),
            ),
            _pick(
              text('并发数', 'Concurrent checks'),
              profile.parallelism,
              {for (var count = 1; count <= 12; count++) count: '$count'},
              (value) => _run(
                () => boot.configure(profile.withSettings(parallelism: value)),
              ),
            ),
          ],
        ),
        SettingsSection(
          title: text('日志', 'Logging'),
          children: [
            _pick(
              text('最低采集级别', 'Minimum level'),
              monitor.logLevel,
              {
                'debug': 'Debug',
                'info': 'Info',
                'warning': 'Warning',
                'error': 'Error',
                'silent': text('关闭', 'Off'),
              },
              (value) => _saveLog(level: value),
            ),
            _pick(
              text('保留条数', 'Entries to keep'),
              monitor.logLimit,
              {
                for (final limit in ({
                  100,
                  250,
                  500,
                  1000,
                  2000,
                  monitor.logLimit,
                }.toList()..sort()))
                  limit: '$limit',
              },
              (value) => _saveLog(limit: value),
              hint: text(
                '日志仅保存在内存中，内核重启时清空。',
                'Logs stay in memory and clear on core restart.',
              ),
            ),
          ],
        ),
        SettingsSection(
          title: text('地理数据', 'Geo data'),
          children: [
            FutureBuilder<DateTime?>(
              future: _updated,
              builder: (context, snapshot) {
                final updated = snapshot.data;
                return SettingsRow(
                  label: 'GeoIP · GeoSite',
                  hint: updated == null
                      ? text('尚未下载', 'Not downloaded')
                      : '${text('上次更新', 'Updated')} ${stamp(updated)}',
                  controlWidth: 160,
                  child: Button(
                    onPressed: boot.busy
                        ? null
                        : () => _run(() async {
                            await boot.updateGeo();
                            if (mounted) {
                              setState(() => _updated = boot.geo.updated());
                            }
                          }, restart: true),
                    child: Text(text('立即更新', 'Update now')),
                  ),
                );
              },
            ),
            Hint(
              text(
                '仅在手动更新时从 MetaCubeX 下载。更新完成后会重启内核。',
                'Downloads from MetaCubeX only when requested. The core restarts after updating.',
              ),
            ),
          ],
        ),
      ],
    );
  }
}
