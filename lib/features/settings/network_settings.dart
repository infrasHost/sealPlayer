import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/net/network_boot.dart';
import '../../core/net/network_profile.dart';
import '../../core/theme/tokens.dart';
import 'network_notice.dart';
import 'settings_widgets.dart';

class NetworkSettings extends ConsumerWidget {
  const NetworkSettings({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final boot = ref.watch(networkBootProvider);
    if (boot == null) return Hint(AppLocalizations.of(context).netError);
    return ListenableBuilder(
      listenable: boot,
      builder: (_, _) => _Controls(boot: boot),
    );
  }
}

class _Controls extends StatefulWidget {
  const _Controls({required this.boot});
  final NetworkBoot boot;
  @override
  State<_Controls> createState() => _ControlsState();
}

class _ControlsState extends State<_Controls> {
  String? source, selected, group, latency;
  String query = '';
  NetworkMode? rescue;
  NetworkBoot get b => widget.boot;
  AppLocalizations get l => AppLocalizations.of(context);
  Future<void> run(Future<void> Function() action) async {
    try {
      await action();
    } on Object {
      /* Owner publishes a redacted result. */
    }
  }

  String modeName(NetworkMode m) => switch (m) {
    NetworkMode.direct => l.netDirect,
    NetworkMode.system => l.netSystem,
    NetworkMode.manual => l.netManual,
    NetworkMode.subscription => l.netSubscription,
  };
  Widget buttons(List<Widget> children) =>
      Wrap(spacing: SealSpace.sm, runSpacing: SealSpace.sm, children: children);
  Widget field(String label, Widget child) => InfoLabel(
    label: label,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: settingsFieldWidth),
      child: child,
    ),
  );
  Widget pick<T>(
    String label,
    T? value,
    Map<T, String> values,
    void Function(T) change,
  ) => field(
    label,
    ComboBox<T>(
      value: value,
      isExpanded: true,
      onChanged: b.busy
          ? null
          : (v) {
              if (v != null) change(v);
            },
      items: [
        for (final e in values.entries)
          ComboBoxItem(
            value: e.key,
            child: Text(e.value, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
      ],
    ),
  );
  Future<void> editor(NetworkFeed? before) async {
    final result =
        await showDialog<({String url, String label, NetworkMode? via})>(
          context: context,
          builder: (_) => _FeedDialog(feed: before),
        );
    if (result == null || !mounted) return;
    await run(() async {
      await b.saveFeed(
        result.url,
        result.label,
        previous: before,
        via: result.via,
      );
      if (mounted) {
        setState(() {
          source = result.url;
          group = null;
          selected = null;
          latency = null;
        });
      }
    });
  }

  Future<void> remove(NetworkFeed f) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => ContentDialog(
        title: Text(l.netDelete),
        content: Text(f.label.isEmpty ? l.netSources : f.label),
        actions: [
          Button(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l.netDelete),
          ),
        ],
      ),
    );
    if (ok == true && mounted) await run(() => b.removeFeed(f));
  }

  @override
  Widget build(BuildContext context) {
    final p = b.profile;
    if (p == null) return Hint(l.netError);
    final all = p.catalog;
    final f =
        all.where((f) => f.url == (source ?? p.address)).firstOrNull ??
        all.firstOrNull;
    final active =
        f != null && p.mode == NetworkMode.subscription && p.address == f.url;
    final currentGroup = group ?? (active ? p.group : '');
    final g = (f?.groups.containsKey(currentGroup) ?? false)
        ? currentGroup
        : '';
    final names =
        (f == null
                ? <String>[]
                : g.isEmpty
                ? f.nodes.map((n) => n['name'] as String)
                : f.groups[g]!)
            .where((s) => s.toLowerCase().contains(query.toLowerCase()))
            .toList();
    final wanted = selected ?? (active ? p.selected : null),
        node = names.contains(wanted) ? wanted : names.firstOrNull;
    final idle = !b.busy;
    return SettingsColumn(
      children: [
        SettingsSection(
          title: l.netRoute,
          children: [
            Text(l.netActive),
            Hint(
              p.mode == NetworkMode.subscription
                  ? '${modeName(p.mode)} · ${p.selected}'
                  : modeName(p.mode),
            ),
            buttons([
              if (p.mode == NetworkMode.manual)
                Button(onPressed: idle ? b.edit : null, child: Text(l.netEdit)),
              for (final m in [NetworkMode.direct, NetworkMode.system])
                Button(
                  onPressed: !idle || p.mode == m
                      ? null
                      : () => run(
                          () =>
                              b.configure(p.withSettings(mode: m, address: '')),
                        ),
                  child: Text(modeName(m)),
                ),
            ]),
            if (p.mode != NetworkMode.direct) ...[
              Checkbox(
                content: Text(l.proxyEmby),
                checked: p.emby,
                onChanged: !idle
                    ? null
                    : (v) => run(() => b.configure(p.withSettings(emby: v))),
              ),
              Checkbox(
                content: Text(l.proxyOthers),
                checked: p.others,
                onChanged: !idle
                    ? null
                    : (v) => run(() => b.configure(p.withSettings(others: v))),
              ),
            ],
            if (b.busy) const ProgressBar(),
            if (b.notice.isNotEmpty)
              InfoBar(
                title: Text(networkNotice(l, b.notice)),
                severity: b.notice == 'replaced' || b.notice == 'deferred'
                    ? InfoBarSeverity.info
                    : InfoBarSeverity.warning,
              ),
          ],
        ),
        SettingsSection(
          title: l.netSources,
          children: [
            if (f == null)
              Hint(l.netEmpty)
            else
              pick(
                l.netSources,
                f.url,
                {
                  for (var i = 0; i < all.length; i++)
                    all[i].url: all[i].label.isEmpty
                        ? '${l.netSources} ${i + 1}'
                        : all[i].label,
                },
                (v) => setState(() {
                  source = v;
                  group = null;
                  selected = null;
                  latency = null;
                  rescue = null;
                }),
              ),
            buttons([
              Button(
                onPressed: idle ? () => editor(null) : null,
                child: Text(l.netAdd),
              ),
              if (f != null) ...[
                Button(
                  onPressed: idle ? () => editor(f) : null,
                  child: Text(l.netEditSource),
                ),
                Button(
                  onPressed: idle && !active ? () => remove(f) : null,
                  child: Text(l.netDelete),
                ),
              ],
            ]),
            if (active) Hint(l.netDeleteHint),
            if (f != null) ...[
              Hint(l.netSummary(f.nodes.length, f.skipped)),
              pick(
                l.netVia,
                rescue?.name ?? 'current',
                {
                  'current': l.netCurrent,
                  'direct': l.netDirect,
                  'system': l.netSystem,
                },
                (v) => setState(
                  () => rescue = v == 'current'
                      ? null
                      : NetworkMode.values.byName(v),
                ),
              ),
              Button(
                onPressed: idle
                    ? () => run(() => b.refreshFeed(f, rescue: rescue))
                    : null,
                child: Text(l.netRefresh),
              ),
              Checkbox(
                content: Text(l.netEnabled),
                checked: f.enabled,
                onChanged: idle
                    ? (v) => run(
                        () => b.configure(
                          p.withSettings(
                            feeds: [
                              for (final e in all)
                                if (e.url == f.url) e.edit(enabled: v) else e,
                            ],
                          ),
                        ),
                      )
                    : null,
              ),
            ],
            pick(
              l.netInterval,
              p.hours,
              {
                for (final h in {0, 1, 6, 12, 24, 48, 168, p.hours})
                  h: h == 0 ? l.netNever : l.netHours(h),
              },
              (v) => run(() => b.configure(p.withSettings(hours: v))),
            ),
            Hint(l.netAutoHint),
          ],
        ),
        if (f != null)
          SettingsSection(
            title: l.netChoose,
            children: [
              pick(
                l.netGroup,
                g,
                {'': l.netAll, for (final g in f.groups.keys) g: g},
                (v) => setState(() {
                  group = v;
                  selected = null;
                  latency = null;
                }),
              ),
              field(
                l.netFilter,
                TextBox(
                  onChanged: (v) => setState(() {
                    query = v;
                    latency = null;
                  }),
                ),
              ),
              if (node == null)
                Hint(l.netNoMatches)
              else ...[
                pick(
                  l.netChoose,
                  node,
                  {for (final n in names) n: n},
                  (n) => setState(() {
                    selected = n;
                    latency = null;
                  }),
                ),
                buttons([
                  FilledButton(
                    onPressed:
                        idle && !(active && p.selected == node && p.group == g)
                        ? () => run(() => b.choose(f, node, g))
                        : null,
                    child: Text(l.netUse),
                  ),
                  Button(
                    onPressed: idle
                        ? () => run(() async {
                            final ms = await b.latency(f, node);
                            if (mounted) setState(() => latency = '$ms ms');
                          })
                        : null,
                    child: Text(l.netLatency),
                  ),
                ]),
                if (latency != null) Text(latency!),
                Hint(l.netProbeHint),
              ],
            ],
          ),
        SettingsSection(
          title: 'MetaCubeXD',
          children: [
            Checkbox(
              checked: b.panelEnabled,
              content: Text(l.panelEnable),
              onChanged: b.panelOpening
                  ? null
                  : (v) => run(() => b.enablePanel(v == true)),
            ),
            Hint(l.panelHint),
            if (b.panelEnabled)
              buttons([
                Button(
                  onPressed: b.panelOpening
                      ? null
                      : () => run(() => b.openPanel()),
                  child: Text(l.panelOpen),
                ),
                if (b.panel != null)
                  Button(onPressed: b.stopPanel, child: Text(l.panelStop)),
              ]),
            if (b.panel?.pairingCode case final String code)
              InfoLabel(label: l.panelCode, child: Text(code)),
            if (b.panel?.active == true && b.panel?.pairingCode == null)
              Hint(l.panelPaired),
            if (b.panelFailed)
              InfoBar(
                title: Text(l.panelError),
                severity: InfoBarSeverity.error,
              ),
          ],
        ),
      ],
    );
  }
}

class _FeedDialog extends StatefulWidget {
  const _FeedDialog({this.feed});
  final NetworkFeed? feed;
  @override
  State<_FeedDialog> createState() => _FeedDialogState();
}

class _FeedDialogState extends State<_FeedDialog> {
  late String url = widget.feed?.url ?? '', label = widget.feed?.label ?? '';
  late final addr = TextEditingController(text: url),
      name = TextEditingController(text: label);
  late String via = widget.feed == null ? 'direct' : 'current';
  @override
  void dispose() {
    addr.dispose();
    name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return ContentDialog(
      title: Text(widget.feed == null ? l.netAdd : l.netEditSource),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: SealSpace.md,
          children: [
            InfoLabel(
              label: l.netSourceLabel,
              child: TextBox(
                controller: name,
                maxLength: 80,
                onChanged: (v) => label = v,
              ),
            ),
            InfoLabel(
              label: l.netUrl,
              child: TextBox(
                controller: addr,
                obscureText: true,
                onChanged: (v) => setState(() => url = v.trim()),
              ),
            ),
            InfoLabel(
              label: l.netVia,
              child: ComboBox<String>(
                value: via,
                isExpanded: true,
                items: [
                  if (widget.feed != null)
                    ComboBoxItem(value: 'current', child: Text(l.netCurrent)),
                  ComboBoxItem(value: 'direct', child: Text(l.netDirect)),
                  ComboBoxItem(value: 'system', child: Text(l.netSystem)),
                ],
                onChanged: (v) => setState(() => via = v!),
              ),
            ),
          ],
        ),
      ),
      actions: [
        Button(onPressed: () => Navigator.pop(context), child: Text(l.cancel)),
        FilledButton(
          onPressed: validSubscriptionUrl(url)
              ? () => Navigator.pop(context, (
                  url: url,
                  label: label,
                  via: via == 'current' ? null : NetworkMode.values.byName(via),
                ))
              : null,
          child: Text(l.netSave),
        ),
      ],
    );
  }
}
