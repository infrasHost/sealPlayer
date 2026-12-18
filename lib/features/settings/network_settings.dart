import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/net/core_process.dart' show coreVersion;
import '../../core/net/network_boot.dart';
import '../../core/net/network_profile.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/content_motion.dart';
import 'network_notice.dart';
import 'network_feeds.dart';
import 'network_proxies.dart';
import 'network_monitor_views.dart';
import 'network_advanced.dart';
import 'network_rules.dart';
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
  Widget pick<T>(
    String label,
    T? value,
    Map<T, String> values,
    void Function(T) change, {
    String? hint,
  }) => SettingsRow(
    label: label,
    hint: hint,
    controlWidth: settingsComboWidth,
    child: SettingsCombo<T>(
      value: value,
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

  int tab = 0;
  String? previewUrl;
  void previewFeed(NetworkFeed feed) => setState(() => previewUrl = feed.url);

  Record? checkRoute;
  var checks = <String, String>{};
  String text(String zh, String en) => l.localeName.startsWith('zh') ? zh : en;
  void select(int index) {
    setState(() => tab = index);
    final scroll = Scrollable.maybeOf(context)?.position;
    if (scroll != null && scroll.hasPixels) scroll.jumpTo(0);
  }

  Future<void> check(String site) async {
    final owner = checks;
    setState(() => checks[site] = '…');
    String? result;
    try {
      result = await b.checkNetwork(site);
    } on Object {
      result = null;
    }
    if (mounted && identical(owner, checks)) {
      setState(() => checks[site] = result ?? text('检测失败', 'Failed'));
    }
  }

  Widget routes(NetworkProfile p) {
    String effective(NetworkMode mode) => switch (mode) {
      NetworkMode.system when b.systemUnavailable => l.netSystemError,
      NetworkMode.system when b.systemOff => l.netSystemOff,
      NetworkMode.subscription when p.ruleMode => text(
        '按订阅规则分流',
        'Subscription rules',
      ),
      NetworkMode.subscription =>
        p.selected.isEmpty ? l.netNeedNode : p.selected,
      _ => modeName(mode),
    };
    final choices = {
      for (final route in NetworkRoute.values)
        route: route == NetworkRoute.inherit
            ? l.netInherit
            : modeName(p.resolve(route)),
    };
    return SettingsSection(
      title: l.netRoute,
      children: [
        pick(
          l.netDefaultExit,
          p.mode,
          {
            NetworkMode.direct: l.netDirect,
            NetworkMode.subscription: l.netSubscription,
            NetworkMode.system: l.netSystem,
          },
          (mode) => run(() => b.configure(p.withSettings(mode: mode))),
          hint: effective(p.mode),
        ),
        pick(
          l.proxyEmby,
          p.emby,
          choices,
          (value) => run(() => b.configure(p.withSettings(emby: value))),
          hint: '${l.proxyEmbyHint} · ${effective(p.resolve(p.emby))}',
        ),
        pick(
          l.proxyOthers,
          p.others,
          choices,
          (value) => run(() => b.configure(p.withSettings(others: value))),
          hint: '${l.proxyOthersHint} · ${effective(p.resolve(p.others))}',
        ),
      ],
    );
  }

  Widget summary(NetworkProfile profile) {
    final feed = profile.active;
    final used = feed?.usedBytes,
        total = feed?.totalBytes,
        expires = feed?.expires;
    String size(int count) => '${(count / (1 << 30)).toStringAsFixed(2)} GB';
    final quota = used != null && total != null && total > 0;
    return SettingsSection(
      title: text('当前订阅', 'Active subscription'),
      children: [
        SettingsRow(
          label: feed == null
              ? (profile.catalog.isEmpty ? l.netEmpty : l.netInactive)
              : feed.label.isNotEmpty
              ? feed.label
              : feed.local
              ? text('本地配置', 'Local profile')
              : Uri.parse(feed.url).host,
          hint: feed == null
              ? null
              : '${feed.nodes.length} ${text('个节点', feed.nodes.length == 1 ? 'node' : 'nodes')} · ${feed.groups.length} ${text('个分组', feed.groups.length == 1 ? 'group' : 'groups')}',
          keepInline: true,
          controlWidth: 126,
          child: Button(onPressed: () => select(2), child: Text(l.netSources)),
        ),
        if (feed != null) ...[
          SettingsSub(
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: SealSpace.sm,
              children: [
                if (quota)
                  ProgressBar(value: (100 * used / total).clamp(0, 100)),
                Hint(
                  [
                    if (quota)
                      '${size(used)} / ${size(total)}'
                    else
                      text('未提供套餐流量', 'Quota unavailable'),
                    if (expires != null)
                      '${text('到期', 'Expires')} ${DateTime.fromMillisecondsSinceEpoch(expires).toString().split(' ').first}',
                  ].join(' · '),
                ),
              ],
            ),
          ),
          SettingsRow(
            label: profile.ruleMode
                ? text('按规则分流', 'Rule mode')
                : profile.selected,
            hint: profile.ruleMode
                ? '${feed.policy?.rules.length ?? 0} ${text('条规则', 'rules')}'
                : text('全局节点或策略组', 'Global node or group'),
            keepInline: true,
            controlWidth: 148,
            child: Wrap(
              spacing: SealSpace.sm,
              children: [
                if (!feed.local)
                  Tooltip(
                    message: l.netRefresh,
                    child: IconButton(
                      icon: const Icon(FluentIcons.refresh),
                      onPressed: b.busy
                          ? null
                          : () => run(
                              () => b.refreshFeed(
                                feed,
                                confirmReset: context.confirmFeedReset,
                              ),
                            ),
                    ),
                  ),
                Button(
                  onPressed: () => select(1),
                  child: Text(text('切换代理', 'Proxies')),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget overview(NetworkProfile profile) {
    final status = SettingsSection(
      title: text('网络检测', 'Network checks'),
      children: [
        Hint(
          text(
            '按需检测默认出口。查询 IP 会访问 api.ipify.org。',
            'Tests use the default route. IP lookup contacts api.ipify.org.',
          ),
        ),
        Wrap(
          spacing: SealSpace.sm,
          runSpacing: SealSpace.sm,
          children: [
            for (final site in ['Cloudflare', 'GitHub', 'Trakt', 'IP'])
              Button(
                onPressed: checks[site] == '…' ? null : () => check(site),
                child: Text([site, ?checks[site]].join(' · ')),
              ),
          ],
        ),
      ],
    );
    final core = SettingsSection(
      title: text('网络内核', 'Network core'),
      children: [
        SettingsRow(
          icon: FluentIcons.globe,
          label: 'mihomo · $coreVersion',
          hint: l.netScope,
          controlWidth: 0,
          child: const SizedBox.shrink(),
        ),
        if (b.startedAt != null)
          Hint(
            '${text('启动时间', 'Started')}  ${b.startedAt.toString().split('.').first}',
          ),
      ],
    );
    return LayoutBuilder(
      builder: (context, box) {
        final left = [routes(profile), NetworkTraffic(monitor: b.monitor)];
        final right = [summary(profile), status, core];
        if (box.maxWidth < 940) {
          return SettingsColumn(
            children: [left.first, right.first, left.last, ...right.skip(1)],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: SealSpace.lg,
          children: [
            Expanded(flex: 6, child: SettingsColumn(children: left)),
            Expanded(flex: 5, child: SettingsColumn(children: right)),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final profile = b.profile;
    final route = (
      b,
      b.startedAt,
      profile?.mode,
      profile?.address,
      profile?.selected,
      profile?.ruleMode,
      profile?.active?.selections,
    );
    if (checkRoute != route) {
      checkRoute = route;
      checks = {};
    }
    if (profile == null) return Hint(l.netError);
    final preview = profile.catalog
        .where((feed) => feed.url == previewUrl)
        .firstOrNull;
    final labels = [
      text('概览', 'Overview'),
      text('代理', 'Proxies'),
      text('订阅', 'Subscriptions'),
      text('连接', 'Connections'),
      text('规则', 'Rules'),
      text('日志', 'Logs'),
      text('高级', 'Advanced'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: SealSpace.lg,
      children: [
        Wrap(
          spacing: SealSpace.xs,
          runSpacing: SealSpace.xs,
          children: [
            for (final (index, label) in labels.indexed)
              HoverButton(
                key: ValueKey('network-$index'),
                onPressed: () => select(index),
                builder: (context, states) => Semantics(
                  button: true,
                  selected: tab == index,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: SealSpace.lg,
                      vertical: SealSpace.sm,
                    ),
                    decoration: BoxDecoration(
                      color: tab == index
                          ? SealColors.glassSelected
                          : states.isHovered
                          ? SealColors.glassHover
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                        color: states.isFocused
                            ? SealColors.accent
                            : tab == index
                            ? SealColors.glassBorder
                            : Colors.transparent,
                      ),
                    ),
                    child: Text(
                      label,
                      style: TextStyle(
                        color: tab == index
                            ? SealColors.accent
                            : SealColors.textSecondary,
                        fontWeight: tab == index
                            ? FontWeight.w600
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        if (b.busy) const ProgressBar(),
        if (b.notice.isNotEmpty)
          InfoBar(
            title: Text(networkNotice(l, b.notice)),
            severity: ['deferred', 'replaced'].contains(b.notice)
                ? InfoBarSeverity.info
                : InfoBarSeverity.warning,
            action: ['selection', 'staleSelection'].contains(b.notice)
                ? Button(onPressed: () => select(2), child: Text(l.netSources))
                : null,
          ),
        ContentMotion(
          index: tab,
          child: switch (tab) {
            1 => NetworkProxies(
              boot: b,
              onFeeds: () => select(2),
              preview: preview,
              onPreview: previewFeed,
            ),
            2 => NetworkFeeds(boot: b, onProxies: () => select(1)),
            3 => NetworkConnections(monitor: b.monitor),
            4 => NetworkRules(
              boot: b,
              onOverview: () => select(0),
              onProxies: () => select(1),
              onFeeds: () => select(2),
              preview: preview,
              onPreview: previewFeed,
            ),
            5 => NetworkLogs(monitor: b.monitor),
            6 => NetworkAdvanced(boot: b),
            _ => overview(profile),
          },
        ),
      ],
    );
  }
}
