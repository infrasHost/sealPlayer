import 'package:fluent_ui/fluent_ui.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/net/network_boot.dart';
import '../../core/net/network_profile.dart';
import '../../core/theme/tokens.dart';
import '../servers/server_dialog.dart';
import 'network_feeds.dart';
import 'settings_widgets.dart';

class NetworkProxies extends StatelessWidget {
  const NetworkProxies({
    super.key,
    required this.boot,
    required this.onFeeds,
    this.preview,
    this.onPreview,
  });
  final NetworkBoot boot;
  final VoidCallback onFeeds;
  final NetworkFeed? preview;
  final ValueChanged<NetworkFeed>? onPreview;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: boot,
    builder: (context, _) {
      final labels = AppLocalizations.of(context), profile = boot.profile;
      if (profile == null) return Hint(labels.netError);
      final active = profile.active;
      final feed = active ?? preview ?? profile.catalog.firstOrNull;
      if (feed == null) {
        return SettingsSection(
          children: [
            Hint(labels.netEmpty),
            Button(onPressed: onFeeds, child: Text(labels.netSources)),
          ],
        );
      }
      return _Proxies(
        key: ObjectKey(active == null ? feed : feed.policy ?? feed.nodes),
        boot: boot,
        profile: profile,
        feed: feed,
        onFeeds: onFeeds,
        preview: active == null
            ? FeedPreview(
                boot: boot,
                feed: feed,
                onFeeds: onFeeds,
                onPreview: onPreview,
              )
            : null,
      );
    },
  );
}

enum _Sort { original, name, delay }

class _Proxies extends StatefulWidget {
  const _Proxies({
    required super.key,
    required this.boot,
    required this.profile,
    required this.feed,
    required this.onFeeds,
    required this.preview,
  });
  final NetworkBoot boot;
  final NetworkProfile profile;
  final NetworkFeed feed;
  final VoidCallback onFeeds;
  final FeedPreview? preview;

  @override
  State<_Proxies> createState() => _ProxiesState();
}

class _ProxiesState extends State<_Proxies> {
  NetworkBoot get boot => widget.boot;
  NetworkFeed get feed => widget.feed;
  NetworkProfile get profile => widget.profile;
  final search = TextEditingController();
  late final nodes = {
    for (final node in feed.nodes) node['name'] as String: node,
  };
  late final groups = {
    for (final group
        in feed.policy?.proxyGroups ?? const <Map<String, Object?>>[])
      group['name'] as String: group,
  };
  late final members = <String, List<String>>{
    '': nodes.keys.toList(),
    if (groups.isEmpty) ...feed.groups,
    for (final entry in groups.entries)
      entry.key: (entry.value['proxies'] as List).cast<String>(),
  };
  static const _batchSize = 48;
  static const _expandAllBudget = 192;
  String get initialGroup {
    if (!live) return '';
    if (profile.ruleMode) return groups.keys.firstOrNull ?? '';
    return groups.containsKey(profile.selected) ? profile.selected : '';
  }

  late final expanded = <String, int>{initialGroup: _batchSize};
  _Sort sort = _Sort.original;
  bool get live => widget.preview == null;
  bool get idle => live && !boot.busy && boot.measuring.isEmpty;
  VoidCallback? stopObservingGroups;

  @override
  void initState() {
    super.initState();
    if (live && groups.isNotEmpty) {
      stopObservingGroups = boot.observeGroups();
    }
  }

  @override
  void didUpdateWidget(_Proxies oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.boot != boot) {
      stopObservingGroups?.call();
      stopObservingGroups = live && groups.isNotEmpty
          ? boot.observeGroups()
          : null;
    }
    if (profile.ruleMode != oldWidget.profile.ruleMode) {
      filter(search.text);
    }
  }

  @override
  void dispose() {
    stopObservingGroups?.call();
    search.dispose();
    super.dispose();
  }

  Future<void> run(Future<void> Function() action) async {
    try {
      await action();
    } on Object {
      return;
    }
  }

  Future<void> editTest() async {
    final settings = await showDialog<({String url, int timeout})>(
      context: context,
      builder: (_) => NetworkTestDialog(profile: profile),
    );
    if (settings == null || !mounted || !idle) return;
    await run(
      () => boot.configure(
        profile.withSettings(probeUrl: settings.url, timeout: settings.timeout),
      ),
    );
  }

  String typeName(String type) => switch (type) {
    'select' => AppLocalizations.of(context).netManualSelect,
    'url-test' => AppLocalizations.of(context).netAutoTest,
    'fallback' => AppLocalizations.of(context).netFallback,
    'load-balance' => AppLocalizations.of(context).netBalance,
    _ => type.toUpperCase(),
  };

  String? active(String group) {
    if (!live) return null;
    if (!groups.containsKey(group)) {
      return profile.ruleMode
          ? null
          : boot.effectiveLeafNode ?? profile.selected;
    }
    final selected = feed.selections[group];
    return boot.liveGroups[group] ??
        (selected != null && members[group]!.contains(selected)
            ? selected
            : null) ??
        (groups[group]!['type'] == 'select'
            ? members[group]!.firstOrNull
            : null);
  }

  List<String> filtered(String group) {
    final query = search.text.trim().toLowerCase();
    if (query.isEmpty || group.toLowerCase().contains(query)) {
      return members[group]!;
    }
    return members[group]!
        .where((name) => name.toLowerCase().contains(query))
        .toList();
  }

  String delayNode(String name) {
    if (!live || !groups.containsKey(name)) return name;
    return boot.resolveExitChain(name).lastOrNull ?? name;
  }

  void filter(String value) => setState(() {
    final first = value.trim().isEmpty
        ? initialGroup
        : [
            initialGroup,
            ...members.keys.skip(1),
            '',
          ].where((group) => filtered(group).isNotEmpty).firstOrNull;
    expanded.clear();
    if (first != null) expanded[first] = _batchSize;
  });

  @override
  Widget build(BuildContext context) {
    final labels = AppLocalizations.of(context);
    final rules = feed.policy?.rules.length ?? 0;
    final visible = {for (final group in members.keys) group: filtered(group)}
      ..removeWhere((_, names) => names.isEmpty);
    Widget mode(bool ruleMode, String label) {
      final selected = profile.ruleMode == ruleMode;
      return Semantics(
        selected: selected,
        child: selected
            ? DecoratedBox(
                decoration: const ShapeDecoration(
                  shape: StadiumBorder(),
                  color: SealColors.textPrimary,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: SealSpace.lg,
                    vertical: SealSpace.sm,
                  ),
                  child: Text(
                    label,
                    style: const TextStyle(
                      color: SealColors.backgroundDeep,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              )
            : Button(
                onPressed: !idle || ruleMode && rules == 0
                    ? null
                    : () => run(
                        () => boot.configure(
                          profile.withSettings(ruleMode: ruleMode),
                        ),
                      ),
                child: Text(label),
              ),
      );
    }

    return SettingsColumn(
      children: [
        SettingsSection(
          children: [
            widget.preview ??
                SettingsRow(
                  label: feed.label.isNotEmpty
                      ? feed.label
                      : labels.netSubscription,
                  hint: profile.ruleMode
                      ? AppLocalizations.of(context).netRulesEnabled(rules)
                      : labels.netGlobalProxy(boot.exitLabel),
                  child: Wrap(
                    spacing: SealSpace.sm,
                    runSpacing: SealSpace.sm,
                    children: [
                      mode(true, AppLocalizations.of(context).netRule),
                      mode(false, AppLocalizations.of(context).netGlobal),
                      _action(
                        labels.netSources,
                        FluentIcons.link,
                        widget.onFeeds,
                      ),
                    ],
                  ),
                ),
            if (live && rules == 0)
              Hint(AppLocalizations.of(context).netGlobalOnly),
            LayoutBuilder(
              builder: (context, box) {
                final field = TextBox(
                  controller: search,
                  placeholder: AppLocalizations.of(context).netSearchNodes,
                  onChanged: filter,
                  suffix: search.text.isEmpty
                      ? null
                      : _action(
                          AppLocalizations.of(context).clearSearch,
                          FluentIcons.clear,
                          () {
                            search.clear();
                            filter('');
                          },
                        ),
                );
                final tools = Wrap(
                  spacing: SealSpace.sm,
                  runSpacing: SealSpace.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SettingsCombo<_Sort>(
                      value: sort,
                      onChanged: (value) =>
                          setState(() => sort = value ?? _Sort.original),
                      items: [
                        ComboBoxItem(
                          value: _Sort.original,
                          child: Text(
                            AppLocalizations.of(context).netFeedOrder,
                          ),
                        ),
                        ComboBoxItem(
                          value: _Sort.name,
                          child: Text(AppLocalizations.of(context).netSortName),
                        ),
                        if (live)
                          ComboBoxItem(
                            value: _Sort.delay,
                            child: Text(
                              AppLocalizations.of(context).netSortLatency,
                            ),
                          ),
                      ],
                    ),
                    if (live)
                      Button(
                        onPressed: idle
                            ? () => run(() => boot.measure(nodes.keys))
                            : null,
                        child: Text(AppLocalizations.of(context).netTestAll),
                      ),
                    if (live)
                      _action(
                        AppLocalizations.of(context).netTestSettings,
                        FluentIcons.settings,
                        idle ? editTest : null,
                      ),
                    _action(
                      AppLocalizations.of(context).netExpandAll,
                      FluentIcons.expand_all,
                      visible.keys.every(expanded.containsKey)
                          ? null
                          : () => setState(() {
                              final limit = (_expandAllBudget ~/ visible.length)
                                  .clamp(1, _batchSize);
                              for (final group in visible.keys) {
                                expanded[group] ??= limit;
                              }
                            }),
                    ),
                    _action(
                      AppLocalizations.of(context).netCollapseAll,
                      FluentIcons.collapse_all,
                      expanded.isEmpty ? null : () => setState(expanded.clear),
                    ),
                  ],
                );
                return box.maxWidth <
                        MediaQuery.textScalerOf(context).scale(700)
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: SealSpace.sm,
                        children: [field, tools],
                      )
                    : Row(
                        spacing: SealSpace.sm,
                        children: [
                          Expanded(child: field),
                          tools,
                        ],
                      );
              },
            ),
            if (live && boot.measuring.isNotEmpty)
              Hint(
                AppLocalizations.of(context).netTesting(boot.measuring.length),
              ),
          ],
        ),
        SettingsSection(
          children: [
            if (visible.isEmpty) Hint(labels.netNoMatches),
            for (final entry in visible.entries)
              if (entry.key.isNotEmpty) groupPanel(entry.key, entry.value),
            if (visible[''] case final all?) groupPanel('', all),
          ],
        ),
      ],
    );
  }

  Widget groupPanel(String name, List<String> visible) {
    final group = groups[name], selected = active(name), limit = expanded[name];
    final title = name.isEmpty ? AppLocalizations.of(context).netAll : name;
    final type = group == null ? null : typeName(group['type'] as String);
    final global =
        live && group != null && !profile.ruleMode && name == profile.selected;
    void toggle() => setState(() {
      if (limit == null) {
        expanded[name] = _batchSize;
      } else {
        expanded.remove(name);
      }
    });
    final info = [
      ?type,
      '${visible.length}',
      if (selected != null && members[name]!.contains(selected)) selected,
    ].join('  ·  ');
    final leaves = name.isEmpty
        ? nodes.keys
        : feed.policy?.groups[name] ?? feed.groups[name] ?? const <String>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: SealSpace.sm,
      children: [
        Row(
          spacing: SealSpace.xs,
          children: [
            Tooltip(
              message: title,
              child: IconButton(
                key: ValueKey(('group-toggle', name)),
                icon: Icon(
                  limit != null
                      ? FluentIcons.chevron_down
                      : FluentIcons.chevron_right,
                  size: 12,
                ),
                onPressed: toggle,
              ),
            ),
            Expanded(
              child: Semantics(
                selected: global,
                child: Button(
                  style: _surface,
                  onPressed:
                      !live || group == null || profile.ruleMode || global
                      ? toggle
                      : !idle
                      ? null
                      : () {
                          if (limit == null) {
                            setState(() => expanded[name] = _batchSize);
                          }
                          run(() => boot.choose(feed, name, ''));
                        },
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: SealSpace.xs,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 16,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Tooltip(
                        message: info,
                        child: Text(
                          info,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            color: SealColors.textSecondary,
                          ),
                        ),
                      ),
                      if (global)
                        exitBadge(
                          AppLocalizations.of(context).netCurrentGlobal,
                        ),
                    ],
                  ),
                ),
              ),
            ),
            if (live && group != null && !profile.ruleMode)
              _action(
                global
                    ? AppLocalizations.of(context).netCurrentGlobal
                    : AppLocalizations.of(context).netSetGlobal,
                global ? FluentIcons.check_mark : FluentIcons.globe,
                idle && !global
                    ? () => run(() => boot.choose(feed, name, ''))
                    : null,
              ),
            if (live && leaves.isNotEmpty)
              _action(
                AppLocalizations.of(context).netTestGroup(title),
                FluentIcons.speed_high,
                idle ? () => run(() => boot.measure(leaves)) : null,
              ),
          ],
        ),
        if (limit != null) ...[
          grid(name, visible, selected, limit),
          if (limit < visible.length)
            Align(
              child: Button(
                onPressed: () =>
                    setState(() => expanded[name] = limit + _batchSize),
                child: Text(
                  AppLocalizations.of(
                    context,
                  ).netShowMore(visible.length - limit),
                ),
              ),
            ),
        ],
      ],
    );
  }

  Widget grid(String group, List<String> visible, String? selected, int limit) {
    final ordered = sort == _Sort.original ? visible : visible.toList();
    int delay(String name) {
      final value = boot.delays[delayNode(name)];
      return value == null || value < 0 ? 1 << 30 : value;
    }

    if (sort != _Sort.original) {
      ordered.sort((left, right) {
        if (sort == _Sort.delay) {
          final result = delay(left).compareTo(delay(right));
          if (result != 0) return result;
        }
        return left.toLowerCase().compareTo(right.toLowerCase());
      });
    }
    final manual = groups[group]?['type'] == 'select';
    final canPick = manual || !groups.containsKey(group) && !profile.ruleMode;
    return LayoutBuilder(
      builder: (context, box) {
        const gap = SealSpace.sm;
        final columns = ((box.maxWidth + gap) ~/ 218).clamp(1, 6);
        final width = (box.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final name in ordered.take(limit))
              SizedBox(
                key: ValueKey((group, name)),
                width: width,
                child: nodeTile(
                  name,
                  selected == name,
                  globalExitLabel:
                      live &&
                          !profile.ruleMode &&
                          group.isEmpty &&
                          profile.selected == name
                      ? AppLocalizations.of(context).netCurrentGlobal
                      : null,
                  choose:
                      !canPick ||
                          !idle ||
                          selected == name &&
                              !profile.ruleMode &&
                              (manual
                                  ? profile.selected == group
                                  : profile.selected == name)
                      ? null
                      : () => run(
                          () => manual
                              ? boot.selectGroup(group, name)
                              : boot.choose(feed, name, group),
                        ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget exitBadge(String label) => DecoratedBox(
    decoration: BoxDecoration(
      color: SealColors.glassSelected,
      border: Border.all(color: SealColors.glassBorder),
      borderRadius: BorderRadius.circular(SealRadius.sm),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: SealSpace.sm,
        vertical: SealSpace.xs,
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: SealColors.textSecondary,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );

  Widget nodeTile(
    String name,
    bool selected, {
    String? globalExitLabel,
    VoidCallback? choose,
  }) {
    final type = nodes[name]?['type'] ?? groups[name]?['type'];
    final measuredName = delayNode(name);
    final measuring = live && boot.measuring.contains(measuredName);
    final delay = live ? boot.delays[measuredName] : null;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: SealSpace.xs,
      children: [
        Row(
          spacing: SealSpace.xs,
          children: [
            if (selected)
              const Icon(
                FluentIcons.check_mark,
                size: 12,
                color: SealColors.accent,
              ),
            Expanded(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  color: SealColors.textPrimary,
                ),
              ),
            ),
          ],
        ),
        Wrap(
          spacing: SealSpace.xs,
          runSpacing: SealSpace.xs,
          children: [
            if (type is String) _badge(typeName(type)),
            if (globalExitLabel != null) exitBadge(globalExitLabel),
            if (feed.policy?.udpNodes.contains(name) ?? false)
              Tooltip(
                message: AppLocalizations.of(context).netUdpHint,
                child: _badge('UDP'),
              ),
            if (measuring)
              _badge('…')
            else if (delay != null)
              _badge(
                delay < 0
                    ? AppLocalizations.of(context).netTestFailed
                    : '$delay ms',
                delay < 0 ? SealColors.textSecondary : SealColors.success,
              ),
          ],
        ),
      ],
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(SealRadius.md),
        color: selected ? SealColors.glassHover : SealColors.glassTint,
        border: Border.all(
          color: selected ? SealColors.accentMuted : settingsHairline,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              selected: selected,
              child: Tooltip(
                message: name,
                child: choose == null
                    ? Padding(
                        padding: const EdgeInsets.all(SealSpace.sm),
                        child: content,
                      )
                    : Button(
                        style: _surface,
                        onPressed: choose,
                        child: content,
                      ),
              ),
            ),
          ),
          if (live && type != null)
            _action(
              '${AppLocalizations.of(context).netLatency} · $name',
              FluentIcons.lightning_bolt,
              idle ? () => run(() => boot.measure([name])) : null,
            ),
        ],
      ),
    );
  }
}

final _surface = ButtonStyle(
  shape: WidgetStatePropertyAll(
    RoundedRectangleBorder(borderRadius: BorderRadius.circular(SealRadius.md)),
  ),
  padding: const WidgetStatePropertyAll(EdgeInsets.all(SealSpace.sm)),
  backgroundColor: WidgetStateProperty.resolveWith(
    (states) => states.isPressed
        ? SealColors.glassSelected
        : states.isHovered
        ? SealColors.glassHover
        : Colors.transparent,
  ),
);

Widget _action(String label, IconData icon, VoidCallback? action) => Tooltip(
  message: label,
  child: IconButton(icon: Icon(icon, size: 16), onPressed: action),
);

Widget _badge(String value, [Color color = SealColors.textSecondary]) =>
    DecoratedBox(
      decoration: BoxDecoration(
        color: SealColors.divider,
        borderRadius: BorderRadius.circular(SealRadius.sm),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: SealSpace.xs,
          vertical: 1,
        ),
        child: Text(value, style: TextStyle(fontSize: 12, color: color)),
      ),
    );

class NetworkTestDialog extends StatefulWidget {
  const NetworkTestDialog({super.key, required this.profile});
  final NetworkProfile profile;
  @override
  State<NetworkTestDialog> createState() => _TestDialogState();
}

class _TestDialogState extends State<NetworkTestDialog> {
  late final url = TextEditingController(text: widget.profile.probeUrl);
  late final timeout = TextEditingController(
    text: widget.profile.timeout.toString(),
  );

  @override
  void dispose() {
    url.dispose();
    timeout.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final labels = AppLocalizations.of(context);
    final address = url.text.trim(),
        ms = int.tryParse(timeout.text.trim()) ?? 0;
    final valid = validSubscriptionUrl(address) && ms >= 1000 && ms <= 30000;
    void save() => Navigator.pop(context, (url: address, timeout: ms));
    return ServerDialog(
      title: AppLocalizations.of(context).netTestSettings,
      onClose: () => Navigator.pop(context),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: SealSpace.md,
        children: [
          InfoLabel(
            label: AppLocalizations.of(context).netTestUrl,
            child: TextBox(controller: url, onChanged: (_) => setState(() {})),
          ),
          InfoLabel(
            label: AppLocalizations.of(context).netTestTimeout,
            child: TextBox(
              controller: timeout,
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(() {}),
              onSubmitted: valid ? (_) => save() : null,
            ),
          ),
        ],
      ),
      actions: [
        Button(
          onPressed: () => Navigator.pop(context),
          child: Text(labels.cancel),
        ),
        FilledButton(
          onPressed: valid ? save : null,
          child: Text(labels.netSave),
        ),
      ],
    );
  }
}
