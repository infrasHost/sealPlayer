part of 'network_panel.dart';

extension _ProxyView on _NetworkControlsState {
  List<Widget> _proxy() {
    final all = profile.catalog;
    if (all.isEmpty) {
      return [
        Text(l.netEmpty, textAlign: TextAlign.center),
        if (widget.onManageFeeds case final manage?)
          FilledButton(onPressed: manage, child: Text(l.netGoFeeds))
        else
          Hint(l.netPlayerFeeds),
      ];
    }
    final active = profile.active;
    final feed =
        active ?? all.where((f) => f.url == _feedUrl).firstOrNull ?? all.first;
    final rules = feed.policy?.rules.isNotEmpty == true;
    final blocked = disabled || boot.measuring.isNotEmpty;
    return [
      if (active == null) Hint(l.netInactive),
      Row(
        spacing: SealSpace.sm,
        children: [
          Expanded(
            child: _Picker<String>(
              value: feed.url,
              items: {
                for (final (i, f) in all.indexed)
                  f.url: feedTitle(context, f, i),
              },
              onChanged: blocked || all.length == 1
                  ? null
                  : (url) {
                      if (active == null) {
                        _pickFeed(url);
                        return;
                      }
                      _run(
                        () =>
                            boot.activate(all.firstWhere((f) => f.url == url)),
                      );
                    },
            ),
          ),
          if (active != null && !feed.local)
            Tooltip(
              message: l.netRefresh,
              child: IconButton(
                onPressed: blocked
                    ? null
                    : () => _run(
                        () => boot.refreshFeed(
                          feed,
                          confirmReset: context.confirmFeedReset,
                        ),
                      ),
                icon: const Icon(FluentIcons.refresh, size: 15),
              ),
            ),
        ],
      ),
      Text(
        l.netNodeCount(feed.nodes.length),
        style: FluentTheme.of(context).typography.caption,
      ),
      if (!feed.local) ...feedUsage(context, feed),
      if (active == null)
        FilledButton(
          onPressed: blocked
              ? null
              : () => _run(
                  () => boot.activate(feed, switchToProxy: true),
                  pending: NetworkMode.subscription,
                ),
          child: Text(l.netUseFeedNow),
        )
      else ...[
        PanelSegments(
          labels: [l.netRule, l.netGlobal],
          selected: profile.ruleMode ? 0 : 1,
          disabledIndex: rules ? null : 0,
          onChanged: blocked
              ? null
              : (index) {
                  if ((index == 0) != profile.ruleMode) {
                    _run(
                      () => boot.configure(
                        profile.withSettings(ruleMode: index == 0),
                      ),
                    );
                  }
                },
        ),
        if (!rules) Hint(l.netGlobalOnly),
        _Nodes(
          key: ValueKey((
            feed.url,
            feed.nodes,
            profile.ruleMode,
            profile.selected,
          )),
          boot: boot,
          feed: feed,
          live: _preview ? const {} : boot.liveGroups,
          disabled: blocked,
          choose: (group, name, manual) => _run(
            () => manual
                ? boot.selectGroup(group, name)
                : boot.choose(feed, name, group),
          ),
        ),
      ],
    ];
  }
}

class _Nodes extends StatefulWidget {
  const _Nodes({
    super.key,
    required this.boot,
    required this.feed,
    required this.live,
    required this.disabled,
    required this.choose,
  });
  final NetworkBoot boot;
  final NetworkFeed feed;
  final Map<String, String> live;
  final bool disabled;
  final void Function(String group, String name, bool manual) choose;
  @override
  State<_Nodes> createState() => _NodesState();
}

class _NodesState extends State<_Nodes> {
  NetworkProfile get profile => widget.boot.profile!;
  NetworkFeed get feed => widget.feed;
  late final nodes = {for (final n in feed.nodes) n['name'] as String: n};
  late final groups = {
    for (final g in feed.policy?.proxyGroups ?? const <Map<String, Object?>>[])
      g['name'] as String: g,
  };
  late final members = <String, List<String>>{
    if (!profile.ruleMode || groups.isEmpty) '': nodes.keys.toList(),
    if (groups.isEmpty) ...feed.groups,
    for (final entry in groups.entries)
      entry.key: (entry.value['proxies'] as List).cast<String>(),
  };
  late String group = !profile.ruleMode
      ? (groups.containsKey(profile.selected) ? profile.selected : '')
      : members.containsKey(profile.group)
      ? profile.group
      : groups.keys
                .where((name) => groups[name]!['type'] == 'select')
                .firstOrNull ??
            members.keys.first;
  final _search = TextEditingController();
  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final boot = widget.boot;
    final kind = groups[group]?['type'];
    final manual = kind == 'select';
    final choices = members[group]!;
    final selected = manual
        ? widget.live[group] ?? feed.selections[group] ?? choices.firstOrNull
        : kind == null
        ? profile.selected
        : widget.live[group] ?? feed.selections[group];
    final leaves = group.isEmpty
        ? nodes.keys
        : feed.policy?.groups[group] ?? feed.groups[group] ?? const <String>[];
    final canSelect =
        !widget.disabled && (manual || kind == null && !profile.ruleMode);
    final query = _search.text.trim().toLowerCase();
    final visible = query.isEmpty || group.toLowerCase().contains(query)
        ? choices
        : choices.where((n) => n.toLowerCase().contains(query)).toList();
    final title = group.isEmpty ? l.netAll : group;
    final type = switch (kind) {
      'select' => l.netManualSelect,
      'url-test' => l.netAutoTest,
      'fallback' => l.netFallback,
      'load-balance' => l.netBalance,
      _ => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: SealSpace.sm,
      children: [
        if (members.length > 1 || group.isNotEmpty)
          _Picker<String>(
            value: group,
            items: {
              for (final name in members.keys)
                name: name.isEmpty ? l.netAll : name,
            },
            onChanged: (value) => setState(() {
              group = value;
              _search.clear();
            }),
          ),
        if (type != null)
          Row(
            spacing: SealSpace.sm,
            children: [
              Expanded(
                child: Text(
                  [type, ?selected].join(' · '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (!profile.ruleMode && profile.selected == group)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: SealSpace.sm,
                    vertical: SealSpace.xs,
                  ),
                  decoration: BoxDecoration(
                    color: SealColors.glassSelected,
                    borderRadius: BorderRadius.circular(SealRadius.md),
                  ),
                  child: Text(
                    l.netCurrentGlobal,
                    style: FluentTheme.of(context).typography.caption?.copyWith(
                      color: SealColors.textSecondary,
                    ),
                  ),
                ),
              if (!profile.ruleMode && profile.selected != group)
                Tooltip(
                  message: l.netSetGlobal,
                  child: IconButton(
                    onPressed: widget.disabled
                        ? null
                        : () => widget.choose('', group, false),
                    icon: const Icon(FluentIcons.globe, size: 14),
                  ),
                ),
            ],
          ),
        Row(
          spacing: SealSpace.sm,
          children: [
            Expanded(
              child: TextBox(
                controller: _search,
                placeholder: l.netFilter,
                decoration: serverFieldDecoration,
                foregroundDecoration: serverFieldForegroundDecoration,
                onChanged: (_) => setState(() {}),
              ),
            ),
            Tooltip(
              message: l.netTestGroup(title),
              child: IconButton(
                onPressed: widget.disabled || leaves.isEmpty
                    ? null
                    : () => boot.measure(leaves),
                icon: const Icon(FluentIcons.speed_high, size: 16),
              ),
            ),
          ],
        ),
        if (visible.isEmpty)
          Hint(l.netNoMatches)
        else
          SizedBox(
            height: (visible.length * 40.0).clamp(40, 200),
            child: ListView.builder(
              key: ValueKey((group, query)),
              primary: false,
              itemExtent: 40,
              itemCount: visible.length,
              itemBuilder: (context, index) {
                final name = visible[index];
                final active = selected == name;
                final measuredName = groups.containsKey(name)
                    ? boot.resolveExitChain(name).lastOrNull ?? name
                    : name;
                final delay = boot.delays[measuredName];
                final measuring = boot.measuring.contains(measuredName);
                final protocol = nodes[name]?['type']?.toString().toUpperCase();
                final udp = feed.policy?.udpNodes.contains(name) == true;
                final activateGroup =
                    manual && !profile.ruleMode && profile.selected != group;
                return Row(
                  children: [
                    Expanded(
                      child: Tooltip(
                        message: name,
                        child: Semantics(
                          selected: active,
                          child: HoverButton(
                            onPressed: !canSelect || active && !activateGroup
                                ? null
                                : () => widget.choose(group, name, manual),
                            builder: (context, states) => Container(
                              height: 36,
                              padding: const EdgeInsets.symmetric(
                                horizontal: SealSpace.sm,
                              ),
                              decoration: glassRowDecoration(
                                selected: active,
                                states: states,
                              ),
                              child: Row(
                                spacing: SealSpace.xs,
                                children: [
                                  if (active)
                                    const Icon(
                                      FluentIcons.check_mark,
                                      size: 12,
                                    ),
                                  Expanded(
                                    child: Text(
                                      name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  if (active &&
                                      group.isEmpty &&
                                      !profile.ruleMode)
                                    Flexible(
                                      child: Text(
                                        l.netCurrentGlobal,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 10,
                                          color: SealColors.textSecondary,
                                        ),
                                      ),
                                    )
                                  else if (protocol != null &&
                                      MediaQuery.textScalerOf(
                                            context,
                                          ).scale(12) <
                                          16)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(
                                          SealRadius.sm,
                                        ),
                                        color: SealColors.glassHover,
                                      ),
                                      child: Text(
                                        udp
                                            ? l.netUdpBadge(protocol)
                                            : protocol,
                                        style: const TextStyle(
                                          fontSize: 10,
                                          color: SealColors.textSecondary,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (nodes.containsKey(name) || groups.containsKey(name))
                      Tooltip(
                        message: l.netLatency,
                        child: IconButton(
                          onPressed: widget.disabled
                              ? null
                              : () => boot.measure([measuredName]),
                          icon: SizedBox(
                            width: 65,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                measuring
                                    ? '…'
                                    : delay == null
                                    ? '—'
                                    : delay < 0
                                    ? l.netTimedOut
                                    : l.netDelayMs(delay.toString()),
                                style: _digits.copyWith(
                                  fontSize: 12,
                                  color: _delayColor(delay ?? -1),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
      ],
    );
  }
}
