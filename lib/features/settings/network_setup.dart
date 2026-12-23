import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/net/network_boot.dart';
import '../../core/net/network_profile.dart';
import '../../core/servers/servers.dart';
import '../../core/storage/pref.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/glass_menu.dart';
import '../../core/widgets/windows_ime.dart';
import '../../player/playback_session.dart';
import '../offline/offline_manager.dart';
import '../offline/offline_record.dart';
import '../servers/server_dialog.dart';
import '../startup/setup_page.dart';
import '../startup/startup.dart';
import 'network_notice.dart';
import 'network_settings.dart';

Future<void> showNetworkSettingsDialog(BuildContext context) =>
    showDialog<void>(
      context: context,
      builder: (dialog) {
        final labels = AppLocalizations.of(dialog);
        void back() => Navigator.pop(dialog);
        return ServerDialog(
          maxWidth: 1040,
          title: labels.settingsNetwork,
          onClose: back,
          content: const NetworkSettings(),
          actions: [Button(onPressed: back, child: Text(labels.back))],
        );
      },
    );

/// Only an explicit offline choice can enter the library before network startup.
class NetworkGate extends ConsumerStatefulWidget {
  const NetworkGate({super.key, required this.boot, required this.child});
  final NetworkBoot boot;
  final Widget child;
  @override
  ConsumerState<NetworkGate> createState() => _NetworkGateState();
}

class _NetworkGateState extends ConsumerState<NetworkGate> {
  bool _offline = false;
  bool _wasReady = false;
  NetworkBoot get boot => widget.boot;

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(prefLocale.provider);
    final VoidCallback? enter = ref.watch(serversProvider).isEmpty
        ? null
        : () => setState(() => _offline = true);
    return ListenableBuilder(
      listenable: boot,
      builder: (ctx, _) {
        if (boot.phase == BootPhase.ready) {
          _wasReady = true;
          _offline = false;
          return widget.child;
        }
        // Replacing the app during recovery would close the local player and
        // replace the tray handler while downloads wait for a new connection.
        if (_wasReady) {
          _wasReady = false;
          _offline =
              PlaybackSession.active?.offline == true ||
              ref
                  .read(offlineProvider)
                  .values
                  .any(
                    (row) => row.running || row.status == DownloadStatus.queued,
                  );
        }
        if (_offline) return widget.child;
        return StartupWindow(
          locale: lang.isEmpty ? null : Locale(lang),
          setup: boot.phase == BootPhase.setup,
          onClose: boot.shutdown,
          builder: (context, quit) => switch (boot.phase) {
            BootPhase.setup => _SetupForm(
              boot: boot,
              onQuit: quit,
              enter: enter,
            ),
            BootPhase.failed => _failure(context, quit, enter),
            _ => StartupProgress(AppLocalizations.of(context).netStarting),
          },
        );
      },
    );
  }

  Widget _failure(
    BuildContext context,
    Future<void> Function() quit,
    VoidCallback? enter,
  ) {
    final labels = AppLocalizations.of(context);
    final message = boot.issue != 'geo'
        ? networkNotice(labels, boot.issue, fallback: labels.netError)
        : labels.netGeoRecovery;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: SealSpace.md,
      children: [
        Text(
          labels.settingsNetwork,
          style: FluentTheme.of(context).typography.title,
        ),
        InfoBar.error(title: Text(message)),
        Wrap(
          spacing: SealSpace.sm,
          children: [
            FilledButton(onPressed: boot.retry, child: Text(labels.retry)),
            Button(onPressed: boot.edit, child: Text(labels.netEdit)),
            if (enter != null)
              Button(onPressed: enter, child: Text(labels.offlineEnter)),
            Button(onPressed: quit, child: Text(labels.close)),
          ],
        ),
      ],
    );
  }
}

class _SetupForm extends StatefulWidget {
  const _SetupForm({
    required this.boot,
    required this.onQuit,
    required this.enter,
  });
  final VoidCallback? enter;
  final NetworkBoot boot;
  final Future<void> Function() onQuit;
  @override
  State<_SetupForm> createState() => _SetupFormState();
}

class _SetupFormState extends State<_SetupForm> {
  late final previous = widget.boot.initial;
  late NetworkMode mode = previous.mode;
  late final address = TextEditingController(
    text: previous.active != null ? previous.address : '',
  );
  late final manual = TextEditingController(
    text: previous.mode == NetworkMode.manual ? previous.address : '',
  );
  late List<Map<String, Object?>> nodes = previous.nodes;
  late String selected = previous.selected, group = previous.group;
  late Map<String, List<String>> groups = previous.active?.groups ?? {};
  late NetworkRoute emby = previous.emby, others = previous.others;
  bool fetching = false, deactivateFeed = false;
  String? fetchError;
  @override
  void dispose() {
    address.dispose();
    manual.dispose();
    super.dispose();
  }

  Future<void> fetch() async {
    setState(() {
      fetching = true;
      fetchError = null;
    });
    try {
      final n = await widget.boot.fetchNodes(
        address.text.trim(),
        widget.boot.setupVia,
      );
      if (n.isEmpty) throw const FormatException();
      if (mounted) {
        setState(() {
          nodes = n;
          groups = widget.boot.imported!.groups;
          group = '';
          selected = widget.boot.imported!.initialExit;
        });
      }
    } on Object catch (e) {
      if (mounted) {
        setState(
          () => fetchError = e is SubscriptionFailure ? e.code : 'failed',
        );
      }
    } finally {
      if (mounted) setState(() => fetching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context), b = widget.boot;
    final needsNode =
        mode == NetworkMode.subscription ||
        emby == NetworkRoute.subscription ||
        others == NetworkRoute.subscription;
    final usesSystem =
        mode == NetworkMode.system ||
        emby == NetworkRoute.system ||
        others == NetworkRoute.system ||
        (needsNode && b.setupVia == NetworkMode.system) ||
        b.serverOverrides(NetworkRoute.system).isNotEmpty;
    Widget route(
      String title,
      NetworkRoute value,
      ValueChanged<NetworkRoute> changed,
    ) => InfoLabel(
      label: title,
      child: GlassCombo<NetworkRoute>(
        value: value,
        isExpanded: true,
        items: [
          for (final choice in NetworkRoute.values)
            ComboBoxItem(
              value: choice,
              child: Text(switch (choice) {
                NetworkRoute.inherit => l.netInherit,
                NetworkRoute.direct => l.netDirect,
                NetworkRoute.subscription => l.netSubscription,
                NetworkRoute.system => l.netSystem,
              }),
            ),
        ],
        onChanged: fetching ? null : (next) => setState(() => changed(next!)),
      ),
    );
    final canConfirm =
        !fetching &&
        (!needsNode || selected.isNotEmpty && mode != NetworkMode.manual) &&
        (mode != NetworkMode.manual || manual.text.trim().isNotEmpty);
    Widget pair(Widget? first, Widget second) => first == null
        ? second
        : LayoutBuilder(
            builder: (context, size) =>
                size.maxWidth < MediaQuery.textScalerOf(context).scale(14) * 32
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: SealSpace.md,
                    children: [first, second],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    spacing: SealSpace.md,
                    children: [
                      Expanded(child: first),
                      Expanded(child: second),
                    ],
                  ),
          );
    Future<void> confirm() => b.apply(
      previous.withSettings(
        mode: mode,
        ruleMode: b.issue == 'geo' ? false : null,
        address: needsNode
            ? address.text.trim()
            : mode == NetworkMode.manual
            ? manual.text.trim()
            : previous.mode == NetworkMode.manual || deactivateFeed
            ? ''
            : null,
        feeds: [
          for (final feed in previous.catalog)
            if (!needsNode || feed.url != address.text.trim()) feed,
          if (needsNode)
            b.imported?.url == address.text.trim()
                ? b.imported!
                : previous.active!,
        ],
        group: needsNode ? group : null,
        selected: needsNode ? selected : null,
        emby: emby,
        others: others,
      ),
    );
    const hint = TextStyle(color: SealColors.textSecondary);
    return SetupPage(
      actions: [
        Button(onPressed: widget.onQuit, child: Text(l.cancel)),
        FilledButton(
          key: const Key('confirmNetwork'),
          onPressed: canConfirm ? confirm : null,
          child: Text(l.netConnect),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: SealSpace.md,
        children: [
          Text(l.netSetupIntro, style: hint),
          if (widget.enter != null)
            Button(onPressed: widget.enter, child: Text(l.offlineEnter)),
          if (b.issue == 'geo')
            InfoBar(
              title: Text(l.netDisableRules),
              severity: InfoBarSeverity.warning,
            ),
          if (b.issue == 'profile')
            InfoBar(
              title: Text(l.netInvalid),
              severity: InfoBarSeverity.warning,
            ),
          if (b.migrated && b.profile == null) Text(l.netMigrate),
          RadioGroup<NetworkMode>(
            groupValue: mode,
            onChanged: (v) {
              if (!fetching && v != null) setState(() => mode = v);
            },
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: SealSpace.sm,
              children: [
                RadioButton(
                  value: NetworkMode.direct,
                  content: Text(l.netDirect),
                ),
                RadioButton(
                  value: NetworkMode.subscription,
                  content: Text(l.netSubscription),
                ),
                RadioButton(
                  value: NetworkMode.system,
                  content: Text(l.netSystem),
                ),
                if (previous.mode == NetworkMode.manual)
                  RadioButton(
                    value: NetworkMode.manual,
                    content: Text(l.netManual),
                  ),
              ],
            ),
          ),
          if (mode == NetworkMode.manual)
            InfoLabel(
              label: l.proxyAddress,
              child: PasswordImeScope(
                child: PasswordBox(
                  controller: manual,
                  decoration: serverFieldDecoration,
                  foregroundDecoration: serverFieldForegroundDecoration,
                  revealMode: PasswordRevealMode.peekAlways,
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ),
          pair(
            route(l.proxyEmby, emby, (value) => emby = value),
            route(l.proxyOthers, others, (value) => others = value),
          ),
          if (usesSystem && b.systemUnavailable)
            InfoBar.warning(title: Text(l.netWindowsWarning))
          else if (usesSystem && b.systemOff)
            InfoBar.info(title: Text(l.netSystemOff)),
          if (!needsNode && previous.active != null)
            Checkbox(
              key: const Key('deactivateNetworkFeed'),
              checked: deactivateFeed,
              onChanged: (value) => setState(() => deactivateFeed = value!),
              content: Flexible(child: Text(l.netDeactivateHint)),
            ),
          if (needsNode) ...[
            InfoLabel(
              label: l.netUrl,
              child: PasswordImeScope(
                child: PasswordBox(
                  controller: address,
                  decoration: serverFieldDecoration,
                  foregroundDecoration: serverFieldForegroundDecoration,
                  enabled: !fetching,
                  revealMode: PasswordRevealMode.peekAlways,
                  onChanged: (_) => setState(() {
                    nodes = [];
                    groups = {};
                    group = '';
                    selected = '';
                    fetchError = null;
                  }),
                ),
              ),
            ),
            pair(
              InfoLabel(
                label: l.netBootstrap,
                child: GlassCombo<NetworkMode>(
                  isExpanded: true,
                  value: b.setupVia,
                  onChanged: fetching
                      ? null
                      : (value) => setState(() => b.setupVia = value!),
                  items: [
                    ComboBoxItem(
                      value: NetworkMode.direct,
                      child: Text(l.netDirect),
                    ),
                    ComboBoxItem(
                      value: NetworkMode.system,
                      child: Text(l.netSystem),
                    ),
                  ],
                ),
              ),
              Button(
                onPressed:
                    fetching || !validSubscriptionUrl(address.text.trim())
                    ? null
                    : fetch,
                child: Text(l.netFetch),
              ),
            ),
            if (fetching) const ProgressBar(),
            if (fetchError != null)
              InfoBar(
                title: Text(
                  networkNotice(l, fetchError!, fallback: l.netFetchError),
                ),
                severity: InfoBarSeverity.error,
              ),
            if (nodes.isNotEmpty && b.imported != null)
              Text(l.netSummary(nodes.length, b.imported!.skipped)),
            if (nodes.isNotEmpty)
              pair(
                groups.isEmpty
                    ? null
                    : InfoLabel(
                        label: l.netGroup,
                        child: GlassCombo<String>(
                          value: group,
                          isExpanded: true,
                          items: [
                            ComboBoxItem(value: '', child: Text(l.netAll)),
                            for (final g in groups.entries)
                              if (g.value.isNotEmpty)
                                ComboBoxItem(
                                  value: g.key,
                                  child: Text(
                                    g.key,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                          ],
                          onChanged: fetching
                              ? null
                              : (v) => setState(() {
                                  group = v!;
                                  if (group.isNotEmpty &&
                                      !groups[group]!.contains(selected)) {
                                    selected = groups[group]!.first;
                                  }
                                }),
                        ),
                      ),
                InfoLabel(
                  label: l.netChoose,
                  child: GlassCombo<String>(
                    isExpanded: true,
                    value: selected,
                    onChanged: fetching
                        ? null
                        : (v) => setState(() => selected = v!),
                    items: [
                      if (group.isEmpty)
                        for (final item
                            in (b.imported ?? previous.active)
                                    ?.policy
                                    ?.proxyGroups ??
                                const <Map<String, Object?>>[])
                          ComboBoxItem(
                            value: item['name'] as String,
                            child: Text(
                              item['name'] as String,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      for (final n in nodes.where(
                        (n) =>
                            group.isEmpty || groups[group]!.contains(n['name']),
                      ))
                        ComboBoxItem(
                          value: n['name'] as String,
                          child: Text(
                            n['name'] as String,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
          ],
          Text(l.netScope, style: hint),
        ],
      ),
    );
  }
}
