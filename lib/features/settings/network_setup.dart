import 'dart:async';

import '../../core/widgets/glass_menu.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/net/network_boot.dart';
import '../../core/net/network_profile.dart';
import '../../core/storage/pref.dart';
import '../../core/theme/theme.dart';
import '../../core/theme/tokens.dart';
import 'network_notice.dart';

/// Do not construct the router, login or any queue until the network owner admits business traffic.
class NetworkGate extends ConsumerWidget {
  const NetworkGate({super.key, required this.boot, required this.child});
  final NetworkBoot boot;
  final Widget child;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(prefLocale.provider);
    return ListenableBuilder(
      listenable: boot,
      builder: (ctx, _) {
        if (boot.phase == BootPhase.ready) return child;
        return FluentApp(
          debugShowCheckedModeBanner: false,
          theme: sealTheme,
          locale: lang.isEmpty ? null : Locale(lang),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            FluentLocalizations.delegate,
          ],
          home: _GateWindow(boot: boot),
        );
      },
    );
  }
}

class _GateWindow extends StatefulWidget {
  const _GateWindow({required this.boot});
  final NetworkBoot boot;
  @override
  State<_GateWindow> createState() => _GateWindowState();
}

class _GateWindowState extends State<_GateWindow> {
  static const window = MethodChannel('sealplayer/window');
  Future<void> _quit() async {
    await widget.boot.shutdown();
    try {
      await window.invokeMethod<void>('quit');
    } on MissingPluginException {
      /* Widget tests. */
    }
  }

  @override
  void initState() {
    super.initState();
    window.setMethodCallHandler((call) async {
      if (call.method == 'quit' || call.method == 'close') await _quit();
    });
    unawaited(
      window
          .invokeMethod<void>('setCloseHandled', true)
          .catchError((Object _) {}),
    );
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.boot, l = AppLocalizations.of(context);
    return ScaffoldPage(
      content: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(SealSpace.xl),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 500),
            child: switch (b.phase) {
              BootPhase.setup => _SetupForm(boot: b, onQuit: _quit),
              BootPhase.failed => Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: SealSpace.md,
                children: [
                  Text(
                    l.settingsNetwork,
                    style: FluentTheme.of(context).typography.title,
                  ),
                  InfoBar(
                    title: Text(
                      networkNotice(l, b.issue, fallback: l.netError),
                    ),
                    severity: InfoBarSeverity.error,
                  ),
                  Wrap(
                    spacing: SealSpace.sm,
                    children: [
                      FilledButton(onPressed: b.retry, child: Text(l.retry)),
                      Button(onPressed: b.edit, child: Text(l.netEdit)),
                      Button(onPressed: _quit, child: Text(l.close)),
                    ],
                  ),
                ],
              ),
              _ => Column(
                mainAxisSize: MainAxisSize.min,
                spacing: SealSpace.md,
                children: [const ProgressRing(), Text(l.netStarting)],
              ),
            },
          ),
        ),
      ),
    );
  }
}

class _SetupForm extends StatefulWidget {
  const _SetupForm({required this.boot, required this.onQuit});
  final NetworkBoot boot;
  final Future<void> Function() onQuit;
  @override
  State<_SetupForm> createState() => _SetupFormState();
}

class _SetupFormState extends State<_SetupForm> {
  late final previous = widget.boot.initial;
  late NetworkMode mode = previous.mode;
  late final address = TextEditingController(
    text: previous.mode == NetworkMode.subscription ? previous.address : '',
  );
  late final manual = TextEditingController(
    text: previous.mode == NetworkMode.manual ? previous.address : '',
  );
  late List<Map<String, Object?>> nodes = previous.nodes;
  late String selected = previous.selected, group = previous.group;
  late Map<String, List<String>> groups =
      previous.catalog
          .where((f) => f.url == previous.address)
          .firstOrNull
          ?.groups ??
      {};
  late bool emby = previous.emby, others = previous.others;
  var via = NetworkMode.direct;
  bool fetching = false;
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
      final n = await widget.boot.fetchNodes(address.text.trim(), via);
      if (n.isEmpty) throw const FormatException();
      if (mounted) {
        setState(() {
          nodes = n;
          groups = widget.boot.imported!.groups;
          group = '';
          selected = n.first['name'] as String;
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
    final canConfirm =
        !fetching &&
        (mode != NetworkMode.subscription || selected.isNotEmpty) &&
        (mode != NetworkMode.manual || manual.text.trim().isNotEmpty);
    return Container(
      padding: const EdgeInsets.all(SealSpace.xl),
      decoration: BoxDecoration(
        color: SealColors.surface,
        borderRadius: BorderRadius.circular(SealRadius.lg),
        border: Border.all(color: SealColors.divider),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: SealSpace.md,
        children: [
          Text(
            l.netSetupTitle,
            style: FluentTheme.of(context).typography.title,
          ),
          Text(l.netSetupIntro),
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
                  value: NetworkMode.system,
                  content: Text(l.netSystem),
                ),
                RadioButton(
                  value: NetworkMode.subscription,
                  content: Text(l.netSubscription),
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
              child: TextBox(
                controller: manual,
                obscureText: true,
                onChanged: (_) => setState(() {}),
              ),
            ),
          if (mode == NetworkMode.subscription) ...[
            InfoLabel(
              label: l.netUrl,
              child: TextBox(
                controller: address,
                enabled: !fetching,
                obscureText: true,
                onChanged: (_) => setState(() {
                  nodes = [];
                  groups = {};
                  group = '';
                  selected = '';
                  fetchError = null;
                }),
              ),
            ),
            InfoLabel(
              label: l.netBootstrap,
              child: GlassCombo<NetworkMode>(
                value: via,
                onChanged: fetching ? null : (v) => setState(() => via = v!),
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
              onPressed: fetching || !validSubscriptionUrl(address.text.trim())
                  ? null
                  : fetch,
              child: Text(l.netFetch),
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
            if (groups.isNotEmpty)
              InfoLabel(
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
                          child: Text(g.key, overflow: TextOverflow.ellipsis),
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
            if (nodes.isNotEmpty)
              InfoLabel(
                label: l.netChoose,
                child: GlassCombo<String>(
                  isExpanded: true,
                  value: selected,
                  onChanged: fetching
                      ? null
                      : (v) => setState(() => selected = v!),
                  items: [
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
          ],
          if (mode != NetworkMode.direct) ...[
            Checkbox(
              checked: emby,
              onChanged: (v) => setState(() => emby = v!),
              // Fluent 4.x places checkbox content in a non-flexing Row.
              content: Flexible(child: Text(l.proxyEmby)),
            ),
            Checkbox(
              checked: others,
              onChanged: (v) => setState(() => others = v!),
              content: Flexible(child: Text(l.proxyOthers)),
            ),
          ],
          Text(l.netScope),
          Wrap(
            spacing: SealSpace.sm,
            children: [
              FilledButton(
                key: const Key('confirmNetwork'),
                onPressed: !canConfirm
                    ? null
                    : () => b.apply(
                        NetworkProfile(
                          mode,
                          address: mode == NetworkMode.subscription
                              ? address.text.trim()
                              : mode == NetworkMode.manual
                              ? manual.text.trim()
                              : '',
                          feeds: [
                            for (final f in previous.catalog)
                              if (mode != NetworkMode.subscription ||
                                  f.url != address.text.trim())
                                f,
                            if (mode == NetworkMode.subscription)
                              b.imported?.url == address.text.trim()
                                  ? b.imported!
                                  : previous.catalog
                                            .where(
                                              (f) =>
                                                  f.url == address.text.trim(),
                                            )
                                            .firstOrNull ??
                                        NetworkFeed(address.text.trim(), nodes),
                          ],
                          hours: previous.hours,
                          group: mode == NetworkMode.subscription ? group : '',
                          nodes: mode == NetworkMode.subscription ? nodes : [],
                          selected: mode == NetworkMode.subscription
                              ? selected
                              : '',
                          emby: emby,
                          others: others,
                        ),
                      ),
                child: Text(l.netConnect),
              ),
              Button(onPressed: widget.onQuit, child: Text(l.cancel)),
            ],
          ),
        ],
      ),
    );
  }
}
