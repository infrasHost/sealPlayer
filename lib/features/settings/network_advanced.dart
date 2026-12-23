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

  @override
  void initState() {
    super.initState();
    boot.monitor.addListener(_monitorChanged);
  }

  @override
  void didUpdateWidget(NetworkAdvanced oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.boot != boot) {
      oldWidget.boot.monitor.removeListener(_monitorChanged);
      boot.monitor.addListener(_monitorChanged);
      _updated = boot.geo.updated();
    }
  }

  @override
  void dispose() {
    boot.monitor.removeListener(_monitorChanged);
    super.dispose();
  }

  void _monitorChanged() {
    if (mounted) setState(() {});
  }

  void _warn(String message) {
    setState(() => _feedback = message);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final banner = _banner.currentContext;
      if (banner != null) Scrollable.ensureVisible(banner);
    });
  }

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
    final labels = AppLocalizations.of(context);
    final profile = boot.profile;
    if (profile == null) return Hint(labels.netStarting);
    final monitor = boot.monitor;
    final started = boot.startedAt;
    Future<void> editProbe() async {
      final result = await showDialog<({String url, int timeout})>(
        context: context,
        builder: (_) => NetworkTestDialog(profile: profile),
      );
      if (!mounted || result == null || boot.busy) return;
      final current = boot.profile;
      if (current == null) return;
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
          title: labels.netManageCore,
          children: [
            SettingsRow(
              label: 'mihomo · $coreVersion',
              hint: started == null
                  ? labels.netStopped
                  : '${labels.netRunningSince} ${stamp(started)}',
              child: Button(
                onPressed: boot.busy
                    ? null
                    : () => _run(boot.restartCore, restart: true),
                child: Text(labels.netRestart),
              ),
            ),
          ],
        ),
        SettingsSection(
          title: labels.netConfiguration,
          children: [
            _switch(
              'IPv6',
              labels.netIpv6Hint,
              profile.ipv6,
              (value) => profile.withSettings(ipv6: value),
            ),
            _switch(
              labels.netDns,
              labels.netDnsHint,
              profile.dns,
              (value) => profile.withSettings(dns: value),
            ),
            Hint(labels.netRestartHint),
          ],
        ),
        SettingsSection(
          title: labels.netLatencyTests,
          children: [
            SettingsRow(
              label: labels.netTestOptions,
              hint:
                  '${Uri.parse(profile.probeUrl).host} · ${profile.timeout} ms',
              controlWidth: 160,
              child: Button(
                onPressed: boot.busy ? null : editProbe,
                child: Text(labels.netTestSettings),
              ),
            ),
            _pick(
              labels.netConcurrent,
              profile.parallelism,
              {for (var count = 1; count <= 12; count++) count: '$count'},
              (value) => _run(
                () => boot.configure(profile.withSettings(parallelism: value)),
              ),
            ),
          ],
        ),
        SettingsSection(
          title: labels.netLogging,
          children: [
            _pick(labels.netLogLevel, monitor.logLevel, {
              'debug': labels.netDebug,
              'info': labels.netInfo,
              'warning': labels.netWarning,
              'error': labels.netLogError,
              'silent': labels.netNever,
            }, (value) => _saveLog(level: value)),
            _pick(
              labels.netLogLimit,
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
              hint: labels.netLogRetention,
            ),
          ],
        ),
        SettingsSection(
          title: labels.netGeoData,
          children: [
            FutureBuilder<DateTime?>(
              future: _updated,
              builder: (context, snapshot) {
                final updated = snapshot.data;
                return SettingsRow(
                  label: 'GeoIP · GeoSite',
                  hint: updated == null
                      ? labels.netGeoBundled
                      : '${labels.netUpdated} ${stamp(updated)}',
                  controlWidth: 160,
                  child: Button(
                    onPressed: boot.busy
                        ? null
                        : () => _run(() async {
                            await boot.updateGeo();
                            if (mounted) {
                              setState(() => _updated = boot.geo.updated());
                            }
                          }, restart: profile.ruleMode),
                    child: Text(labels.netUpdateNow),
                  ),
                );
              },
            ),
            Hint(labels.netGeoHint),
          ],
        ),
      ],
    );
  }
}
