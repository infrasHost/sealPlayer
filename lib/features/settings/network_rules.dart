import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/net/network_boot.dart';
import '../../core/net/network_profile.dart';
import '../../core/net/subscription_policy.dart';
import '../../core/servers/servers.dart';
import '../../core/theme/tokens.dart';
import 'network_feeds.dart';
import 'settings_widgets.dart';

extension on BuildContext {
  String text(String zh, String en) =>
      Localizations.localeOf(this).languageCode == 'zh' ? zh : en;
}

class NetworkRules extends ConsumerWidget {
  const NetworkRules({
    super.key,
    required this.boot,
    required this.onProxies,
    required this.onFeeds,
    this.preview,
    this.onPreview,
  });

  final NetworkBoot boot;
  final VoidCallback onProxies, onFeeds;
  final NetworkFeed? preview;
  final ValueChanged<NetworkFeed>? onPreview;

  Future<void> _refresh(NetworkFeed feed) async {
    try {
      await boot.refreshFeed(feed);
    } on Object {
      return;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final labels = AppLocalizations.of(context), profile = boot.profile;
    if (profile == null) return Hint(labels.netError);
    final active = profile.active;
    final feed = active ?? preview ?? profile.catalog.firstOrNull;
    final policy = feed?.policy;
    final servers = ref.watch(serversProvider);
    final overrides = servers.where(
      (server) =>
          server.routeOverride != NetworkRoute.inherit || server.proxyPrivate,
    );
    final emby = profile.resolve(profile.emby),
        others = profile.resolve(profile.others);
    final inUse =
        emby == NetworkMode.subscription ||
        others == NetworkMode.subscription ||
        servers.any(
          (server) => server.routeOverride == NetworkRoute.subscription,
        );
    final count = policy?.rules.length ?? 0;
    final sets = policy?.ruleProviders.length ?? 0;
    String route(NetworkMode mode) => switch (mode) {
      NetworkMode.direct => labels.netDirect,
      NetworkMode.system when boot.systemUnavailable => context.text(
        '系统代理不可用，已拒绝此类请求',
        'System proxy unavailable · requests blocked',
      ),
      NetworkMode.system when boot.systemOff => labels.netSystemOff,
      NetworkMode.system => labels.netSystem,
      NetworkMode.manual => labels.netManual,
      NetworkMode.subscription when active == null => labels.netNeedNode,
      NetworkMode.subscription when profile.ruleMode => context.text(
        '内置代理 · 按订阅规则分流',
        'Built-in proxy · subscription rules',
      ),
      NetworkMode.subscription =>
        '${labels.netSubscription} · ${profile.selected}',
    };
    Widget row(
      String title,
      NetworkMode mode, {
      String? source,
      bool private = false,
    }) => SettingsRow(
      label: title,
      controlWidth: 0,
      hint: [
        ?source,
        route(mode),
        if (private) context.text('内网地址也使用此出口', 'Includes private addresses'),
      ].join(' → '),
      child: const SizedBox.shrink(),
    );
    final status = switch (policy) {
      null when feed == null => labels.netEmpty,
      SubscriptionPolicy(nodesOnly: true) => context.text(
        '订阅包含不支持的策略，仅导入了节点。',
        'Unsupported policy. Only nodes were imported.',
      ),
      _ when count == 0 => context.text(
        '此订阅不含可用规则。',
        'This subscription has no usable rules.',
      ),
      _ when active == null => null,
      _ when !profile.ruleMode => context.text(
        '已停用 · 当前为全局模式',
        'Inactive · Global mode',
      ),
      _ when !inUse => context.text(
        '已选择规则模式，当前没有业务使用内置代理。',
        'Rule mode is selected. No services use the built-in proxy.',
      ),
      _ => context.text(
        '已启用 · 仅分流使用内置代理的请求',
        'Active · Applies only to requests using the built-in proxy',
      ),
    };
    return SettingsColumn(
      children: [
        SettingsSection(
          title: context.text('应用分流', 'App routing'),
          children: [
            Hint(
              context.text(
                '服务器单独设置优先，其次是 Emby 或第三方服务的设置，最后使用默认出口。',
                'Server overrides take priority, followed by the Emby or other services setting, then the default route.',
              ),
            ),
            for (final server in overrides)
              row(
                server.displayName,
                server.routeOverride == NetworkRoute.inherit
                    ? emby
                    : profile.resolve(server.routeOverride),
                source: server.routeOverride == NetworkRoute.inherit
                    ? labels.netEmbyDefault
                    : labels.netServerExit,
                private: server.proxyPrivate,
              ),
            row(
              labels.proxyEmby,
              emby,
              source: profile.emby == NetworkRoute.inherit
                  ? labels.netInherit
                  : null,
            ),
            row(
              labels.proxyOthers,
              others,
              source: profile.others == NetworkRoute.inherit
                  ? labels.netInherit
                  : null,
            ),
            row(labels.netDefaultExit, profile.mode),
            Hint(
              context.text(
                '本机回环地址始终直连。Emby 内网地址默认直连，可在单个服务器中更改。',
                'Loopback always goes direct. Private Emby addresses go direct unless changed for that server.',
              ),
            ),
          ],
        ),
        SettingsSection(
          title: context.text('订阅规则', 'Subscription rules'),
          children: [
            if (active == null && feed != null) ...[
              FeedPreview(
                boot: boot,
                feed: feed,
                onFeeds: onFeeds,
                onPreview: onPreview,
              ),
              if (status != null) Hint(status),
            ] else
              SettingsRow(
                label: status!,
                hint: feed == null
                    ? null
                    : [
                        if (feed.label.isNotEmpty) feed.label,
                        context.text(
                          '$count 条规则 · $sets 个规则集',
                          'Rules: $count · Rule sets: $sets',
                        ),
                      ].join(' · '),
                child: Wrap(
                  spacing: SealSpace.sm,
                  runSpacing: SealSpace.sm,
                  children: [
                    if (feed != null)
                      Button(
                        onPressed: onProxies,
                        child: Text(context.text('代理模式', 'Proxy mode')),
                      ),
                    Button(onPressed: onFeeds, child: Text(labels.netSources)),
                    if (feed != null && !feed.local)
                      Tooltip(
                        message: labels.netRefresh,
                        child: IconButton(
                          icon: const Icon(FluentIcons.refresh, size: 16),
                          onPressed: boot.busy ? null : () => _refresh(feed),
                        ),
                      ),
                  ],
                ),
              ),
            if (profile.ruleMode && inUse && count > 0)
              Hint(
                context.text(
                  '按订阅顺序匹配，首条命中的规则生效。未命中时使用全局出口 ${profile.selected}。',
                  'The first matching rule wins. Unmatched requests use the global proxy ${profile.selected}.',
                ),
              ),
            if (policy != null && (count > 0 || sets > 0))
              _RulesTable(key: ObjectKey(policy), policy: policy),
          ],
        ),
      ],
    );
  }
}

class _RulesTable extends StatefulWidget {
  const _RulesTable({required super.key, required this.policy});
  final SubscriptionPolicy policy;

  @override
  State<_RulesTable> createState() => _RulesTableState();
}

class _RulesTableState extends State<_RulesTable> {
  static const pageSize = 25;
  final search = TextEditingController();
  String source = '';
  int page = 0;

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  void changePage(int next) {
    setState(() => page = next);
    Scrollable.ensureVisible(context, alignment: 0);
  }

  @override
  Widget build(BuildContext context) {
    final policy = widget.policy, provider = policy.ruleProviders[source];
    final rows = provider == null
        ? policy.rules
        : (provider['payload'] as List).cast<String>();
    final query = search.text.trim().toLowerCase();
    final matching = [
      for (final (index, rule) in rows.indexed)
        if (query.isEmpty || rule.toLowerCase().contains(query)) index,
    ];
    final start = page * pageSize;
    final end = (start + pageSize).clamp(0, matching.length);
    final pages = (matching.length / pageSize).ceil();
    Widget pager() => Wrap(
      spacing: SealSpace.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Tooltip(
          message: context.text('上一页', 'Previous page'),
          child: IconButton(
            onPressed: page == 0 ? null : () => changePage(page - 1),
            icon: const Icon(FluentIcons.chevron_left, size: 12),
          ),
        ),
        Text('${page + 1} / $pages'),
        Tooltip(
          message: context.text('下一页', 'Next page'),
          child: IconButton(
            onPressed: page + 1 >= pages ? null : () => changePage(page + 1),
            icon: const Icon(FluentIcons.chevron_right, size: 12),
          ),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: SealSpace.md,
      children: [
        Wrap(
          spacing: SealSpace.sm,
          runSpacing: SealSpace.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (policy.ruleProviders.isNotEmpty)
              SettingsCombo<String>(
                value: source,
                items: [
                  ComboBoxItem(
                    value: '',
                    child: Text(context.text('订阅规则', 'Subscription rules')),
                  ),
                  for (final name in policy.ruleProviders.keys)
                    ComboBoxItem(
                      value: name,
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (value) => setState(() {
                  source = value ?? '';
                  search.clear();
                  page = 0;
                }),
              ),
            SizedBox(
              width: 290,
              child: TextBox(
                controller: search,
                placeholder: context.text(
                  '搜索类型、内容或目标',
                  'Search type, value or target',
                ),
                onChanged: (_) => setState(() => page = 0),
                suffix: query.isEmpty
                    ? null
                    : Tooltip(
                        message: context.text('清除搜索', 'Clear search'),
                        child: IconButton(
                          icon: const Icon(FluentIcons.clear, size: 12),
                          onPressed: () => setState(() {
                            search.clear();
                            page = 0;
                          }),
                        ),
                      ),
              ),
            ),
          ],
        ),
        if (provider != null) Text('$source · ${provider['behavior']}'),
        if (matching.isEmpty)
          Hint(context.text('未找到匹配的规则。', 'No matching rules.'))
        else ...[
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Hint('${start + 1}–$end / ${matching.length}'),
              if (pages > 1) pager(),
            ],
          ),
          for (final index in matching.getRange(start, end))
            _row(index + 1, rows[index], provider?['behavior'] as String?),
          if (pages > 1)
            Align(alignment: AlignmentDirectional.centerEnd, child: pager()),
        ],
      ],
    );
  }

  Widget _row(int number, String rule, String? behavior) {
    final fields = rule.split(',');
    final literal = behavior == 'domain' || behavior == 'ipcidr';
    final type = literal ? behavior!.toUpperCase() : fields.first;
    final catchAll = type == 'MATCH';
    final value = literal
        ? rule
        : catchAll
        ? context.text('全部请求', 'All requests')
        : fields[1];
    final target = behavior == null ? fields[catchAll ? 1 : 2] : null;
    final noResolve =
        fields.length == (behavior == null ? 4 : 3) &&
        fields.last == 'no-resolve';
    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: settingsHairline)),
      ),
      child: Padding(
        padding: const EdgeInsets.only(top: SealSpace.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: SealSpace.xs,
          children: [
            Text(
              '#$number  ·  $type${noResolve ? '  ·  no-resolve' : ''}',
              style: const TextStyle(
                color: SealColors.textSecondary,
                fontSize: 12,
              ),
            ),
            Wrap(
              spacing: SealSpace.md,
              runSpacing: SealSpace.xs,
              children: [
                Text(value),
                if (target != null)
                  Text(
                    '→ $target',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
