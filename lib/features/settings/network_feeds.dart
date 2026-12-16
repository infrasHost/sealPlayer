import 'dart:convert';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/net/network_boot.dart';
import '../../core/net/network_profile.dart';
import '../../core/theme/tokens.dart';
import '../servers/server_dialog.dart';
import 'network_notice.dart';
import 'settings_widgets.dart';

extension on BuildContext {
  String text(String zh, String en) =>
      Localizations.localeOf(this).languageCode == 'zh' ? zh : en;
  AppLocalizations get labels => AppLocalizations.of(this);
}

extension FeedResetDialog on BuildContext {
  Future<bool> confirmFeedReset(List<String> groups) async {
    if (!mounted) return false;
    final confirmed = await showDialog<bool>(
      context: this,
      builder: (dialog) => ServerDialog(
        title: dialog.text('重置失效的分组选择？', 'Reset unavailable selections?'),
        onClose: () => Navigator.pop(dialog),
        content: Text(
          [
            dialog.text(
              '以下策略组的手动选择已失效。继续更新会重置这些选择，可能改变当前出口。',
              'Saved choices for these groups are unavailable. Updating will reset those choices and may change your route.',
            ),
            ...groups,
          ].join('\n'),
        ),
        actions: [
          Button(
            onPressed: () => Navigator.pop(dialog),
            child: Text(dialog.labels.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(dialog.text('重置并更新', 'Reset and update')),
          ),
        ],
      ),
    );
    return mounted && confirmed == true;
  }
}

String _route(BuildContext context, NetworkMode? via) => switch (via) {
  NetworkMode.direct => context.labels.netDirect,
  NetworkMode.system => context.labels.netSystem,
  NetworkMode.subscription => context.labels.netSubscription,
  _ => context.labels.netInherit,
};

String _hours(BuildContext context, int hours) => switch (hours) {
  0 => context.labels.netNever,
  1 => context.text('1 小时', '1 hour'),
  _ => context.labels.netHours(hours),
};

String _feedTitle(BuildContext context, NetworkFeed feed, int index) =>
    feed.label.isNotEmpty
    ? feed.label
    : '${context.text(feed.local ? '本地配置' : '订阅', feed.local ? 'Local profile' : 'Subscription')} ${index + 1}';

String _size(int bytes) {
  for (final unit in const {
    'TB': 1 << 40,
    'GB': 1 << 30,
    'MB': 1 << 20,
    'KB': 1024,
  }.entries) {
    if (bytes >= unit.value) {
      return '${(bytes / unit.value).toStringAsFixed(1)} ${unit.key}';
    }
  }
  return '$bytes B';
}

String _date(int stamp, {bool time = false}) => DateFormat(
  time ? 'yyyy-MM-dd HH:mm' : 'yyyy-MM-dd',
).format(DateTime.fromMillisecondsSinceEpoch(stamp));

Widget _interval(
  BuildContext context,
  int value,
  ValueChanged<int>? change, {
  int? inherited,
}) {
  final options = {
    if (inherited != null) -1,
    0,
    1,
    6,
    12,
    24,
    48,
    168,
    value,
  }.toList()..sort();
  return SettingsCombo<int>(
    value: value,
    onChanged: change == null ? null : (hours) => change(hours!),
    items: [
      for (final hours in options)
        ComboBoxItem(
          value: hours,
          child: Text(
            hours == -1
                ? '${context.text('默认', 'Default')} · ${_hours(context, inherited!)}'
                : _hours(context, hours),
          ),
        ),
    ],
  );
}

Widget _masked(
  TextEditingController controller,
  String hint, {
  bool enabled = true,
  ValueChanged<String>? submit,
}) => TextBox(
  controller: controller,
  enabled: enabled,
  obscureText: true,
  autocorrect: false,
  enableSuggestions: false,
  enableIMEPersonalizedLearning: false,
  placeholder: hint,
  prefix: const Padding(
    padding: EdgeInsetsDirectional.only(start: SealSpace.md),
    child: Icon(FluentIcons.link, size: 15, color: SealColors.textSecondary),
  ),
  onSubmitted: submit,
);

class FeedPreview extends StatelessWidget {
  const FeedPreview({
    super.key,
    required this.boot,
    required this.feed,
    required this.onFeeds,
    required this.onPreview,
  });

  final NetworkBoot boot;
  final NetworkFeed feed;
  final VoidCallback onFeeds;
  final ValueChanged<NetworkFeed>? onPreview;

  Future<void> activate() async {
    try {
      await boot.activate(feed);
    } on Object {
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final labels = context.labels, feeds = boot.profile!.catalog;
    final count = feed.nodes.length, rules = feed.policy?.rules.length ?? 0;
    return SettingsRow(
      label: labels.netInactive,
      hint: [
        if (feeds.length == 1) _feedTitle(context, feed, 0),
        context.text(
          '$count 个节点 · $rules 条规则',
          'Nodes: $count · Rules: $rules',
        ),
      ].join(' · '),
      controlWidth: feeds.length > 1 ? 474 : 260,
      child: Wrap(
        spacing: SealSpace.sm,
        runSpacing: SealSpace.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (feeds.length > 1)
            SettingsCombo<NetworkFeed>(
              value: feed,
              items: [
                for (final (index, item) in feeds.indexed)
                  ComboBoxItem(
                    value: item,
                    child: Text(
                      _feedTitle(context, item, index),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: boot.busy || onPreview == null
                  ? null
                  : (item) {
                      if (item != null) onPreview!(item);
                    },
            ),
          FilledButton(
            onPressed: boot.busy ? null : activate,
            child: Text(labels.netActivate),
          ),
          Button(onPressed: onFeeds, child: Text(labels.netSources)),
        ],
      ),
    );
  }
}

class NetworkFeeds extends StatefulWidget {
  const NetworkFeeds({super.key, required this.boot, required this.onProxies});
  final NetworkBoot boot;
  final VoidCallback onProxies;

  @override
  State<NetworkFeeds> createState() => _NetworkFeedsState();
}

class _NetworkFeedsState extends State<NetworkFeeds> {
  final input = TextEditingController();
  NetworkBoot get boot => widget.boot;
  String? fileError;

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> run(Future<void> Function() change) async {
    if (boot.busy) return;
    if (fileError != null) setState(() => fileError = null);
    try {
      await change();
    } on Object {
      if (mounted && boot.notice.isEmpty) setState(() => fileError = 'failed');
    }
  }

  Future<void> importFile() async {
    const limit = 2 * 1024 * 1024;
    final bytes = BytesBuilder(copy: false);
    try {
      final file = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(
            label: 'Clash',
            extensions: ['yaml', 'yml', 'json', 'txt'],
          ),
        ],
      );
      if (file == null || !mounted) return;
      await for (final chunk in file.openRead()) {
        if (!mounted) return;
        if (bytes.length + chunk.length > limit) {
          setState(() => fileError = 'size');
          return;
        }
        bytes.add(chunk);
      }
      final body = utf8.decode(bytes.takeBytes());
      if (mounted) await editor(body: body);
    } on Object {
      if (mounted) setState(() => fileError = 'document');
    }
  }

  Future<void> editor({NetworkFeed? feed, String? body}) async {
    final adding = feed == null && body == null;
    if (fileError != null) setState(() => fileError = null);
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _FeedDialog(
        boot: boot,
        previous: feed,
        localBody: body,
        initialUrl: adding ? input.text.trim() : '',
      ),
    );
    if (mounted && saved == true && adding) input.clear();
  }

  Future<void> submit() async {
    final url = input.text.trim();
    if (boot.busy) return;
    if (!validSubscriptionUrl(url)) return editor();
    await run(() async {
      await boot.saveFeed(url, '', confirmReset: context.confirmFeedReset);
      if (mounted && input.text.trim() == url) input.clear();
    });
  }

  String deleteHint(NetworkProfile profile) {
    final labels = context.labels;
    final uses = [
      if (profile.mode == NetworkMode.subscription) labels.netDefaultExit,
      if (profile.emby == NetworkRoute.subscription) labels.proxyEmby,
      if (profile.others == NetworkRoute.subscription) labels.proxyOthers,
      ...boot.serverOverrides(NetworkRoute.subscription),
    ].join(context.text('、', ', '));
    return context.text(
      '$uses 正在使用此订阅，请先切换出口。',
      'In use by $uses. Change the route before deleting this subscription.',
    );
  }

  Future<void> remove(NetworkFeed feed, String name) async {
    final labels = context.labels;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => ContentDialog(
        title: Text(labels.netDelete),
        content: Text(name),
        actions: [
          Button(
            onPressed: () => Navigator.pop(dialog),
            child: Text(labels.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(labels.netDelete),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    if (!boot.canRemoveFeed(feed)) {
      setState(() {});
      return;
    }
    await run(() => boot.removeFeed(feed));
  }

  void move(NetworkFeed feed, int target) {
    final profile = boot.profile!;
    final all = profile.catalog.toList();
    final index = all.indexWhere((item) => item.url == feed.url);
    if (index < 0 || index == target || target < 0 || target >= all.length) {
      return;
    }
    all.insert(target, all.removeAt(index));
    run(() => boot.configure(profile.withSettings(feeds: all)));
  }

  Future<void> chooseNode(NetworkFeed feed) async {
    final labels = context.labels;
    final names = [
      for (final node in feed.nodes) node['name'] as String,
      for (final group in feed.policy?.proxyGroups ?? const [])
        group['name'] as String,
    ];
    var selected = feed.contains(feed.lastNode) ? feed.lastNode : names.first;
    final node = await showDialog<String>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (context, update) => ServerDialog(
          title: labels.netChoose,
          onClose: () => Navigator.pop(dialog),
          content: SettingsCombo<String>(
            value: selected,
            items: [
              for (final name in names)
                ComboBoxItem(value: name, child: Text(name)),
            ],
            onChanged: (value) => update(() => selected = value!),
          ),
          actions: [
            Button(
              onPressed: () => Navigator.pop(dialog),
              child: Text(labels.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, selected),
              child: Text(labels.netUse),
            ),
          ],
        ),
      ),
    );
    if (!mounted || node == null) return;
    final current = boot.profile!.catalog
        .where((item) => item.url == feed.url)
        .firstOrNull;
    if (current == null || !current.contains(node)) {
      setState(() => fileError = 'missing');
      return;
    }
    await run(() => boot.choose(current, node, ''));
  }

  @override
  Widget build(BuildContext context) {
    final profile = boot.profile;
    final labels = context.labels;
    if (profile == null) return Hint(labels.netError);
    final feeds = profile.catalog;
    final idle = !boot.busy;
    final remote = feeds.any((feed) => !feed.local);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: SealSpace.lg,
      children: [
        LayoutBuilder(
          builder: (context, bounds) {
            final field = _masked(
              input,
              labels.netUrl,
              enabled: idle,
              submit: (_) => submit(),
            );
            final actions = Wrap(
              runSpacing: SealSpace.sm,
              spacing: SealSpace.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton(
                  onPressed: idle ? submit : null,
                  child: Text(context.text('导入', 'Import')),
                ),
                Button(
                  onPressed: idle ? editor : null,
                  child: Text(labels.netAdd),
                ),
                Tooltip(
                  message: context.text('从本地文件导入', 'Import a local file'),
                  child: IconButton(
                    key: const Key('feedFile'),
                    icon: const Icon(FluentIcons.folder_open),
                    onPressed: idle ? importFile : null,
                  ),
                ),
              ],
            );
            return bounds.maxWidth < 620
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: SealSpace.sm,
                    children: [field, actions],
                  )
                : Row(
                    spacing: SealSpace.md,
                    children: [
                      Expanded(child: field),
                      actions,
                    ],
                  );
          },
        ),
        if (fileError case final error?)
          InfoBar(
            title: Text(networkNotice(labels, error)),
            severity: InfoBarSeverity.warning,
          ),
        if (feeds.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: SealSpace.xxl),
            child: Center(child: Hint(labels.netEmpty)),
          )
        else ...[
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: SealSpace.md,
            runSpacing: SealSpace.sm,
            children: [
              Text(
                '${labels.netSources} · ${feeds.length}',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (remote)
                Button(
                  onPressed: idle
                      ? () => run(
                          () => boot.refreshAll(
                            confirmReset: context.confirmFeedReset,
                          ),
                        )
                      : null,
                  child: Text(context.text('全部更新', 'Refresh all')),
                ),
            ],
          ),
          LayoutBuilder(
            builder: (context, bounds) {
              final columns = (bounds.maxWidth / 368).floor().clamp(1, 3);
              return Column(
                spacing: SealSpace.md,
                children: [
                  for (var start = 0; start < feeds.length; start += columns)
                    IntrinsicHeight(
                      child: Row(
                        spacing: SealSpace.md,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (
                            var index = start;
                            index < start + columns;
                            index++
                          )
                            if (index < feeds.length)
                              Expanded(
                                key: GlobalObjectKey(feeds[index].url),
                                child: card(feeds[index], index, profile),
                              )
                            else
                              const Spacer(),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
          if (remote)
            SettingsRow(
              label: context.text('默认更新间隔', 'Default refresh interval'),
              controlWidth: settingsComboWidth,
              child: _interval(
                context,
                profile.hours,
                idle
                    ? (hours) => run(
                        () =>
                            boot.configure(profile.withSettings(hours: hours)),
                      )
                    : null,
              ),
            ),
        ],
      ],
    );
  }

  Widget card(NetworkFeed feed, int index, NetworkProfile profile) {
    final labels = context.labels;
    final title = _feedTitle(context, feed, index);
    final active = feed.url == profile.active?.url;
    final canRemove = boot.canRemoveFeed(feed);
    final idle = !boot.busy;
    final sortable = profile.catalog.length > 1 && idle;
    final interval = feed.interval < 0 ? profile.hours : feed.interval;
    final enabled = feed.enabled && interval > 0;
    final selected = active ? profile.selected : feed.lastNode;
    final count = feed.nodes.length;
    final summary = [
      if (feed.local) context.text('本地', 'Local'),
      context.text('$count 个节点', count == 1 ? '1 node' : '$count nodes'),
      if (feed.policy?.nodesOnly == true) context.text('仅节点', 'Nodes only'),
      if (feed.skipped > 0)
        context.text('跳过 ${feed.skipped} 个', '${feed.skipped} skipped'),
      if (selected.isNotEmpty) selected,
    ].join(' · ');
    void toggle(bool checked) => run(
      () => boot.configure(
        profile.withSettings(
          feeds: [
            for (final item in profile.catalog)
              if (item.url == feed.url)
                item.edit(
                  enabled: checked,
                  interval: checked && interval == 0
                      ? (profile.hours > 0 ? -1 : 24)
                      : item.interval,
                )
              else
                item,
          ],
        ),
      ),
    );

    Widget action(String label, IconData icon, VoidCallback? press) => Tooltip(
      message: label,
      child: IconButton(
        icon: Icon(icon, size: 15),
        onPressed: idle ? press : null,
      ),
    );
    return CallbackShortcuts(
      bindings: {
        if (sortable) ...{
          const SingleActivator(LogicalKeyboardKey.arrowUp, alt: true): () =>
              move(feed, index - 1),
          const SingleActivator(LogicalKeyboardKey.arrowDown, alt: true): () =>
              move(feed, index + 1),
        },
      },
      child: DragTarget<NetworkFeed>(
        onWillAcceptWithDetails: (drag) =>
            sortable && drag.data.url != feed.url,
        onAcceptWithDetails: (drag) => move(drag.data, index),
        builder: (context, candidates, rejected) => AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.all(SealSpace.lg),
          decoration: BoxDecoration(
            color: candidates.isNotEmpty
                ? SealColors.surfaceHigh
                : settingsCard,
            border: Border.all(
              color: candidates.isNotEmpty
                  ? SealColors.accent
                  : active
                  ? SealColors.accentMuted
                  : settingsHairline,
            ),
            borderRadius: BorderRadius.circular(SealRadius.lg),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: SealSpace.sm,
            children: [
              Row(
                spacing: SealSpace.sm,
                children: [
                  if (active)
                    const Icon(
                      FluentIcons.check_mark,
                      size: 14,
                      color: SealColors.success,
                    ),
                  Expanded(
                    child: Tooltip(
                      message: title,
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  if (sortable)
                    Draggable<NetworkFeed>(
                      data: feed,
                      feedback: Container(
                        constraints: const BoxConstraints(maxWidth: 240),
                        padding: const EdgeInsets.all(SealSpace.md),
                        decoration: BoxDecoration(
                          color: SealColors.surfaceHigh,
                          borderRadius: BorderRadius.circular(SealRadius.md),
                        ),
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: SealColors.textPrimary,
                            fontSize: 14,
                          ),
                        ),
                      ),
                      child: Tooltip(
                        message: context.text(
                          '拖动排序，或按 Alt + ↑ / ↓',
                          'Drag to reorder or press Alt + ↑ / ↓',
                        ),
                        child: const MouseRegion(
                          cursor: SystemMouseCursors.grab,
                          child: SizedBox.square(
                            dimension: 26,
                            child: Icon(
                              FluentIcons.gripper_dots_vertical,
                              color: SealColors.textSecondary,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              Text(
                summary,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: SealColors.textSecondary),
              ),
              if (feed.updated > 0 && feed.updated <= 8640000000000000)
                Text(
                  '${context.text(feed.local ? '导入于' : '更新于', feed.local ? 'Imported' : 'Updated')} ${_date(feed.updated, time: true)}',
                  style: const TextStyle(
                    fontSize: 13,
                    color: SealColors.textFaint,
                  ),
                ),
              if (!feed.local) ..._usage(context, feed),
              const Spacer(),
              if (!feed.local)
                Row(
                  spacing: SealSpace.sm,
                  children: [
                    Expanded(
                      child: Text(
                        '${_route(context, feed.via)} · ${context.text('自动更新', 'Auto-refresh')} ${enabled ? _hours(context, interval) : labels.netNever}',
                        style: const TextStyle(color: SealColors.textSecondary),
                      ),
                    ),
                    Tooltip(
                      message: labels.netEnabled,
                      child: SettingsSwitch(
                        checked: enabled,
                        semanticLabel: '${labels.netEnabled} · $title',
                        onChanged: idle ? toggle : null,
                      ),
                    ),
                  ],
                ),
              const SizedBox(
                height: 1,
                child: ColoredBox(color: settingsHairline),
              ),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                runSpacing: SealSpace.sm,
                children: [
                  Button(
                    onPressed: !idle
                        ? null
                        : active
                        ? widget.onProxies
                        : () => run(() => boot.activate(feed)),
                    child: Text(
                      active
                          ? context.text('管理节点', 'Manage nodes')
                          : labels.netActivate,
                    ),
                  ),
                  Wrap(
                    children: [
                      if (!active &&
                          (count > 1 ||
                              feed.policy?.proxyGroups.isNotEmpty == true))
                        action(
                          labels.netChoose,
                          FluentIcons.network_tower,
                          () => chooseNode(feed),
                        ),
                      if (!feed.local)
                        action(
                          labels.netRefresh,
                          FluentIcons.refresh,
                          () => run(
                            () => boot.refreshFeed(
                              feed,
                              confirmReset: context.confirmFeedReset,
                            ),
                          ),
                        ),
                      action(
                        labels.netEditSource,
                        FluentIcons.edit,
                        () => editor(feed: feed),
                      ),
                      action(
                        canRemove ? labels.netDelete : deleteHint(profile),
                        FluentIcons.delete,
                        canRemove ? () => remove(feed, title) : null,
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Iterable<Widget> _usage(BuildContext context, NetworkFeed feed) sync* {
  final used = feed.usedBytes, total = feed.totalBytes, expires = feed.expires;
  final capped = total != null && total > 0;
  final dated = expires != null && expires > 0 && expires <= 8640000000000000;
  if (used == null && !capped && !dated) return;
  final expired = dated && expires <= DateTime.now().millisecondsSinceEpoch;
  yield Wrap(
    alignment: WrapAlignment.spaceBetween,
    spacing: SealSpace.sm,
    children: [
      if (used != null || capped)
        Text(
          [if (used != null) _size(used), if (capped) _size(total)].join(' / '),
        ),
      if (dated)
        Text(
          '${expired ? context.text('已到期', 'Expired') : context.text('到期', 'Expires')} ${_date(expires)}',
          style: TextStyle(
            color: expired ? SealColors.star : SealColors.textSecondary,
            fontSize: 13,
          ),
        ),
    ],
  );
  if (used != null && capped) {
    yield ProgressBar(
      value: (100 * used / total).clamp(0.0, 100.0),
      backgroundColor: settingsHairline,
    );
  }
}

class _FeedDialog extends StatefulWidget {
  const _FeedDialog({
    required this.boot,
    required this.initialUrl,
    this.previous,
    this.localBody,
  });
  final NetworkBoot boot;
  final String initialUrl;
  final NetworkFeed? previous;
  final String? localBody;

  @override
  State<_FeedDialog> createState() => _FeedDialogState();
}

class _FeedDialogState extends State<_FeedDialog> {
  bool get local => widget.localBody != null || widget.previous?.local == true;
  late final name = TextEditingController(text: widget.previous?.label);
  late final address = TextEditingController(
    text: local ? '' : widget.previous?.url ?? widget.initialUrl,
  );
  late NetworkMode? via = widget.previous?.via;
  late int interval = widget.previous?.interval ?? -1;
  String? error;
  bool saving = false;

  @override
  void dispose() {
    name.dispose();
    address.dispose();
    super.dispose();
  }

  Future<void> save() async {
    final boot = widget.boot;
    final profile = boot.profile;
    if (saving || boot.busy || profile == null) return;
    final url = address.text.trim(), label = name.text.trim();
    if (!local && !validSubscriptionUrl(url)) {
      setState(() => error = 'address');
      return;
    }
    final previous = widget.previous;
    final current = profile.catalog
        .where((item) => item.url == previous?.url)
        .firstOrNull;
    if (previous != null && current == null) {
      setState(() => error = 'failed');
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      if (widget.localBody case final body?) {
        await boot.importLocal(body, label);
      } else if (current != null && (local || url == current.url)) {
        await boot.configure(
          profile.withSettings(
            feeds: [
              for (final item in profile.catalog)
                if (item.url == current.url)
                  item.edit(label: label, interval: interval, via: via)
                else
                  item,
            ],
          ),
        );
      } else {
        await boot.saveFeed(
          url,
          label,
          previous: current,
          via: via,
          interval: interval,
          confirmReset: context.confirmFeedReset,
        );
      }
      if (mounted) Navigator.pop(context, true);
    } on Object {
      if (mounted) {
        setState(() {
          saving = false;
          error = boot.notice;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final labels = context.labels;
    final title = widget.previous != null
        ? labels.netEditSource
        : local
        ? context.text('导入本地配置', 'Import local profile')
        : labels.netAdd;
    return PopScope(
      canPop: !saving,
      child: ServerDialog(
        title: title,
        onClose: saving ? null : () => Navigator.pop(context),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: SealSpace.md,
          children: [
            InfoLabel(
              label: labels.netSourceLabel,
              child: TextBox(
                enabled: !saving,
                controller: name,
                maxLength: 80,
                autofocus: true,
                onSubmitted: (_) => save(),
              ),
            ),
            if (local)
              Hint(
                context.text(
                  '仅导入文件内容，不保存文件路径或自动更新。',
                  'Only the file contents are imported. The file path is not saved and updates are manual.',
                ),
              )
            else ...[
              InfoLabel(
                label: labels.netUrl,
                child: _masked(
                  address,
                  'https://',
                  enabled: !saving,
                  submit: (_) => save(),
                ),
              ),
              InfoLabel(
                label: labels.netVia,
                child: SettingsCombo<String>(
                  value: via?.name ?? 'default',
                  items: [
                    for (final mode in [
                      null,
                      NetworkMode.direct,
                      NetworkMode.subscription,
                      NetworkMode.system,
                    ])
                      ComboBoxItem(
                        value: mode?.name ?? 'default',
                        child: Text(_route(context, mode)),
                      ),
                  ],
                  onChanged: saving
                      ? null
                      : (value) => setState(() {
                          via = value == 'default'
                              ? null
                              : NetworkMode.values.byName(value!);
                        }),
                ),
              ),
              InfoLabel(
                label: labels.netInterval,
                child: _interval(
                  context,
                  interval,
                  saving ? null : (hours) => setState(() => interval = hours),
                  inherited: widget.boot.profile!.hours,
                ),
              ),
            ],
            if (error case final code?)
              InfoBar(
                title: Text(networkNotice(labels, code)),
                severity: InfoBarSeverity.error,
              ),
          ],
        ),
        actions: [
          Button(
            onPressed: saving ? null : () => Navigator.pop(context),
            child: Text(labels.cancel),
          ),
          FilledButton(
            onPressed: saving ? null : save,
            child: saving
                ? const SizedBox.square(
                    dimension: 16,
                    child: ProgressRing(strokeWidth: 2),
                  )
                : Text(labels.netSave),
          ),
        ],
      ),
    );
  }
}
