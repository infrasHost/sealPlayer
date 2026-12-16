import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/foundation.dart' show mapEquals;

import '../../core/l10n/app_localizations.dart';
import '../../core/net/network_boot.dart';
import '../../core/net/network_profile.dart';
import '../../core/theme/tokens.dart';
import 'network_feeds.dart';
import 'settings_widgets.dart';

extension on BuildContext {
  String text(String zh, String en) =>
      Localizations.localeOf(this).languageCode == 'zh' ? zh : en;
}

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
  String get initialGroup => profile.ruleMode
      ? groups.keys.firstOrNull ?? ''
      : groups.containsKey(profile.selected)
      ? profile.selected
      : '';
  late final expanded = <String, int>{initialGroup: _batchSize};
  _Sort sort = _Sort.original;
  Map<String, String> current = {};
  Timer? timer;
  bool reading = false;
  bool get live => widget.preview == null;
  bool get idle => live && !boot.busy && boot.measuring.isEmpty;

  @override
  void initState() {
    super.initState();
    if (live && groups.isNotEmpty) {
      unawaited(refresh());
      timer = Timer.periodic(const Duration(seconds: 5), (_) => refresh());
    }
  }

  @override
  void didUpdateWidget(_Proxies oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (profile.ruleMode != oldWidget.profile.ruleMode) {
      filter(search.text);
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    search.dispose();
    super.dispose();
  }

  Future<void> refresh() async {
    if (reading || !idle || groups.isEmpty) return;
    reading = true;
    try {
      final next = await boot.groupStatus();
      if (mounted && next.isNotEmpty && !mapEquals(current, next)) {
        setState(() => current = next);
      }
    } on Object {
      return;
    } finally {
      reading = false;
    }
  }

  Future<void> run(Future<void> Function() action) async {
    try {
      await action();
      if (mounted) await refresh();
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
    'select' => context.text('手动选择', 'Manual'),
    'url-test' => context.text('自动测速', 'Auto test'),
    'fallback' => context.text('故障转移', 'Fallback'),
    'load-balance' => context.text('负载均衡', 'Load balance'),
    _ => type.toUpperCase(),
  };

  String? active(String group) {
    if (!live) return null;
    if (!groups.containsKey(group)) {
      return profile.ruleMode ? null : profile.selected;
    }
    final selected = feed.selections[group];
    if (groups[group]!['type'] == 'select' &&
        selected != null &&
        members[group]!.contains(selected)) {
      return selected;
    }
    return current[group] ??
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
                      ? context.text(
                          '已启用 $rules 条订阅规则',
                          '$rules subscription rules enabled',
                        )
                      : context.text(
                          '全局出口 · ${profile.selected}',
                          'Global proxy · ${profile.selected}',
                        ),
                  child: Wrap(
                    spacing: SealSpace.sm,
                    runSpacing: SealSpace.sm,
                    children: [
                      mode(true, context.text('规则', 'Rule')),
                      mode(false, context.text('全局', 'Global')),
                      _action(
                        labels.netSources,
                        FluentIcons.link,
                        widget.onFeeds,
                      ),
                    ],
                  ),
                ),
            if (live && rules == 0)
              Hint(
                context.text(
                  '当前订阅没有可用的规则，仅支持全局模式。',
                  'No usable rules in this subscription. Only Global mode is available.',
                ),
              ),
            LayoutBuilder(
              builder: (context, box) {
                final wide = box.maxWidth >= 640;
                return Wrap(
                  spacing: SealSpace.sm,
                  runSpacing: SealSpace.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: wide
                          ? box.maxWidth - (live ? 426 : 300)
                          : box.maxWidth,
                      child: TextBox(
                        controller: search,
                        placeholder: context.text(
                          '搜索分组或节点',
                          'Search groups or nodes',
                        ),
                        onChanged: filter,
                        suffix: search.text.isEmpty
                            ? null
                            : _action(
                                context.text('清除搜索', 'Clear search'),
                                FluentIcons.clear,
                                () {
                                  search.clear();
                                  filter('');
                                },
                              ),
                      ),
                    ),
                    SettingsCombo<_Sort>(
                      value: sort,
                      onChanged: (value) =>
                          setState(() => sort = value ?? _Sort.original),
                      items: [
                        ComboBoxItem(
                          value: _Sort.original,
                          child: Text(
                            context.text('订阅顺序', 'Subscription order'),
                          ),
                        ),
                        ComboBoxItem(
                          value: _Sort.name,
                          child: Text(context.text('按名称排序', 'Sort by name')),
                        ),
                        if (live)
                          ComboBoxItem(
                            value: _Sort.delay,
                            child: Text(
                              context.text('按延迟排序', 'Sort by latency'),
                            ),
                          ),
                      ],
                    ),
                    if (live)
                      Button(
                        onPressed: idle
                            ? () => run(() => boot.measure(nodes.keys))
                            : null,
                        child: Text(context.text('全部测速', 'Test all')),
                      ),
                    if (live)
                      _action(
                        context.text('测速设置', 'Test settings'),
                        FluentIcons.settings,
                        idle ? editTest : null,
                      ),
                    _action(
                      context.text('全部展开', 'Expand all'),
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
                      context.text('全部收起', 'Collapse all'),
                      FluentIcons.collapse_all,
                      expanded.isEmpty ? null : () => setState(expanded.clear),
                    ),
                  ],
                );
              },
            ),
            if (live && boot.measuring.isNotEmpty)
              Hint(
                context.text(
                  '正在测速，还剩 ${boot.measuring.length} 个',
                  'Testing · ${boot.measuring.length} remaining',
                ),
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
    final global = !profile.ruleMode && name == profile.selected;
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
            Expanded(
              child: Semantics(
                expanded: limit != null,
                child: Button(
                  style: _surface,
                  onPressed: () => setState(() {
                    if (limit == null) {
                      expanded[name] = _batchSize;
                    } else {
                      expanded.remove(name);
                    }
                  }),
                  child: Row(
                    spacing: SealSpace.md,
                    children: [
                      Icon(
                        limit != null
                            ? FluentIcons.chevron_down
                            : FluentIcons.chevron_right,
                        size: 12,
                      ),
                      Expanded(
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
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (live && group != null && !profile.ruleMode)
              _action(
                global
                    ? context.text('当前全局出口', 'Current global proxy')
                    : context.text('设为全局出口', 'Set as global proxy'),
                global ? FluentIcons.check_mark : FluentIcons.globe,
                idle && !global
                    ? () => run(() => boot.choose(feed, name, ''))
                    : null,
              ),
            if (live && leaves.isNotEmpty)
              _action(
                context.text('分组测速 · $title', 'Test group · $title'),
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
                  context.text(
                    '显示更多（剩余 ${visible.length - limit} 个）',
                    'Show more (${visible.length - limit} remaining)',
                  ),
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
      final value = boot.delays[name];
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
                  !canPick || !idle || selected == name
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

  Widget nodeTile(String name, bool selected, VoidCallback? choose) {
    final type = nodes[name]?['type'] ?? groups[name]?['type'];
    final measuring = live && boot.measuring.contains(name);
    final delay = live ? boot.delays[name] : null;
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
            if (feed.policy?.udpNodes.contains(name) ?? false)
              Tooltip(
                message: context.text(
                  '订阅声明支持 UDP',
                  'UDP reported by subscription',
                ),
                child: _badge('UDP'),
              ),
            if (measuring)
              _badge('…')
            else if (delay != null)
              _badge(
                delay < 0 ? context.text('失败', 'Failed') : '$delay ms',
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
    return ContentDialog(
      title: Text(context.text('测速设置', 'Test settings')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: SealSpace.md,
          children: [
            InfoLabel(
              label: context.text('测试地址（HTTPS）', 'Test URL (HTTPS)'),
              child: TextBox(
                controller: url,
                onChanged: (_) => setState(() {}),
              ),
            ),
            InfoLabel(
              label: context.text(
                '超时（1000–30000 毫秒）',
                'Timeout (1000–30000 ms)',
              ),
              child: TextBox(
                controller: timeout,
                keyboardType: TextInputType.number,
                onChanged: (_) => setState(() {}),
                onSubmitted: valid ? (_) => save() : null,
              ),
            ),
          ],
        ),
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
