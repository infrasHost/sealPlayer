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

class NetworkRules extends ConsumerWidget {
  const NetworkRules({
    super.key,
    required this.boot,
    required this.onOverview,
    required this.onProxies,
    required this.onFeeds,
    this.preview,
    this.onPreview,
  });

  final NetworkBoot boot;
  final VoidCallback onOverview, onProxies, onFeeds;
  final NetworkFeed? preview;
  final ValueChanged<NetworkFeed>? onPreview;

  Future<void> _refresh(BuildContext context, NetworkFeed feed) async {
    try {
      await boot.refreshFeed(feed, confirmReset: context.confirmFeedReset);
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
    final inUse =
        profile.uses(NetworkMode.subscription) ||
        servers.any(
          (server) => server.routeOverride == NetworkRoute.subscription,
        );
    final count = policy?.rules.length ?? 0;
    final sets = policy?.ruleProviders.length ?? 0;
    final status = switch (policy) {
      null when feed == null => labels.netEmpty,
      SubscriptionPolicy(nodesOnly: true) => AppLocalizations.of(
        context,
      ).netRulesUnsupported,
      _ when count == 0 => AppLocalizations.of(context).netNoRules,
      _ when active == null => null,
      _ when !profile.ruleMode => AppLocalizations.of(context).netRulesOff,
      _ when !inUse => AppLocalizations.of(context).netRulesUnused,
      _ => AppLocalizations.of(context).netRulesActive,
    };
    return SettingsColumn(
      children: [
        Wrap(
          spacing: SealSpace.md,
          runSpacing: SealSpace.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Hint(AppLocalizations.of(context).netRulesHint),
            Button(
              onPressed: onOverview,
              child: Text(AppLocalizations.of(context).netGoOverview),
            ),
          ],
        ),
        SettingsSection(
          title: AppLocalizations.of(context).netFeedRules,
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
                        AppLocalizations.of(
                          context,
                        ).netRulesSummary(count, sets),
                      ].join(' · '),
                child: Wrap(
                  spacing: SealSpace.sm,
                  runSpacing: SealSpace.sm,
                  children: [
                    if (feed != null)
                      Button(
                        onPressed: onProxies,
                        child: Text(AppLocalizations.of(context).netProxyMode),
                      ),
                    Button(onPressed: onFeeds, child: Text(labels.netSources)),
                    if (feed != null && !feed.local)
                      Tooltip(
                        message: labels.netRefresh,
                        child: IconButton(
                          icon: const Icon(FluentIcons.refresh, size: 16),
                          onPressed: boot.busy
                              ? null
                              : () => _refresh(context, feed),
                        ),
                      ),
                  ],
                ),
              ),
            if (profile.ruleMode && inUse && count > 0)
              Hint(AppLocalizations.of(context).netMatchHint(profile.selected)),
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
          message: AppLocalizations.of(context).previousPage,
          child: IconButton(
            onPressed: page == 0 ? null : () => changePage(page - 1),
            icon: const Icon(FluentIcons.chevron_left, size: 12),
          ),
        ),
        Text('${page + 1} / $pages'),
        Tooltip(
          message: AppLocalizations.of(context).nextPage,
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
                    child: Text(AppLocalizations.of(context).netFeedRules),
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
                placeholder: AppLocalizations.of(context).netSearchRules,
                onChanged: (_) => setState(() => page = 0),
                suffix: query.isEmpty
                    ? null
                    : Tooltip(
                        message: AppLocalizations.of(context).clearSearch,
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
          Hint(AppLocalizations.of(context).netRulesEmpty)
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
        ? AppLocalizations.of(context).netAllRequests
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
