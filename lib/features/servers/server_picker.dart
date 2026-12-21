import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/router/window_chrome.dart';
import '../../core/servers/servers.dart';
import '../../core/storage/watch_history.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/glass_menu.dart';
import 'library_stats.dart';
import 'server_actions.dart';
import 'server_avatar.dart';
import 'watch_history_dialog.dart';

class ServerPicker extends ConsumerStatefulWidget {
  const ServerPicker({
    super.key,
    required this.buttonBuilder,
    required this.onSelect,
    required this.onEdit,
    required this.onRoutes,
    required this.onRemove,
    required this.onAdd,
    this.onDebug,
    this.controller,
    this.onBeforeOpen,
  });

  final Widget Function(
    BuildContext context,
    VoidCallback open,
    FlyoutController controller,
  )
  buttonBuilder;
  final ValueChanged<Server> onSelect;
  final ValueChanged<Server> onEdit;
  final ValueChanged<Server> onRoutes;
  final ValueChanged<Server> onRemove;
  final VoidCallback onAdd;
  final VoidCallback? onDebug, onBeforeOpen;
  final FlyoutController? controller;

  @override
  ConsumerState<ServerPicker> createState() => _ServerPickerState();
}

class _ServerPickerState extends ConsumerState<ServerPicker> {
  FlyoutController? _owned;
  FlyoutController get _flyout =>
      widget.controller ?? (_owned ??= FlyoutController());
  final _focus = FocusNode(debugLabel: 'serverPicker');

  @override
  void dispose() {
    _owned?.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    if (_flyout.isOpen) {
      _flyout.close();
      return;
    }
    widget.onBeforeOpen?.call();
    final action = await _flyout.showFlyout<VoidCallback>(
      transitionDuration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : SealMotion.short,
      transitionCurve: Curves.easeOutCubic,
      placementMode: FlyoutPlacementMode.bottomRight,
      margin: 12,
      builder: (context) => _content(context),
    );
    // Esc, the barrier and every action come back here; the bar keeps focus.
    if (!mounted) return;
    // The wrapper takes focus first; the step moves it onto the bar button.
    _focus.requestFocus();
    FocusScope.of(context).nextFocus();
    action?.call();
  }

  Widget _content(BuildContext flyoutContext) {
    final labels = AppLocalizations.of(flyoutContext);
    final size = MediaQuery.sizeOf(flyoutContext);
    final width = (size.width - 24).clamp(0.0, 352.0);
    final height = math.min(
      math.max(0.0, size.height - 32),
      (size.height - 76).clamp(208.0, 520.0),
    );
    void leave(VoidCallback action) => Navigator.pop(flyoutContext, action);

    return WindowGlass(
      radius: 18,
      child: Container(
        key: const Key('serverPickerFlyout'),
        width: width,
        constraints: BoxConstraints(maxHeight: height),
        padding: const EdgeInsets.all(SealSpace.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: SealSpace.sm,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    labels.navServers,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: FluentTheme.of(flyoutContext).typography.subtitle,
                  ),
                ),
                _PickerMenu(
                  buttonKey: const Key('serverListPrefs'),
                  icon: FluentIcons.settings,
                  label: labels.serverListPrefs,
                  items: _preferences,
                ),
              ],
            ),
            Flexible(
              child: Consumer(
                builder: (context, ref, _) {
                  final servers = ref.watch(visibleServersProvider);
                  final current = ref.watch(currentServerProvider);
                  final manual =
                      ref.watch(serverSortProvider) == ServerSort.manual;
                  final hideDate = ref.watch(prefHideWatchDate.provider);
                  if (servers.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: SealSpace.sm,
                      ),
                      child: Text(
                        AppLocalizations.of(context).noVisibleServers,
                        style: const TextStyle(color: SealColors.textSecondary),
                      ),
                    );
                  }
                  final counts = <String, int>{};
                  String nameKey(Server server) =>
                      server.displayName.trim().toLowerCase();
                  for (final server in servers) {
                    counts.update(
                      nameKey(server),
                      (count) => count + 1,
                      ifAbsent: () => 1,
                    );
                  }
                  void move(int from, int to) => ref
                      .read(serversProvider.notifier)
                      .reorderVisible(from, to);
                  Widget card(BuildContext context, int index) {
                    final server = servers[index];
                    return _ServerCard(
                      key: Key('serverRow.${server.id}'),
                      server: server,
                      selected: current?.id == server.id,
                      showAccount: counts[nameKey(server)]! > 1,
                      hideDate: hideDate,
                      onSelect: () => leave(() => widget.onSelect(server)),
                      items: (menu) => _actions(menu, server),
                      dragIndex: manual && servers.length > 1 ? index : null,
                      onMoveUp: index > 0 ? () => move(index, index - 1) : null,
                      onMoveDown: index < servers.length - 1
                          ? () => move(index, index + 1)
                          : null,
                    );
                  }

                  const key = Key('serverPickerList');
                  if (!manual) {
                    return ListView.builder(
                      key: key,
                      shrinkWrap: true,
                      padding: EdgeInsets.zero,
                      itemCount: servers.length,
                      itemBuilder: card,
                    );
                  }
                  return ReorderableList(
                    key: key,
                    shrinkWrap: true,
                    padding: EdgeInsets.zero,
                    itemCount: servers.length,
                    itemBuilder: card,
                    onReorderItem: move,
                    proxyDecorator: (child, index, animation) => DecoratedBox(
                      decoration: BoxDecoration(
                        color: SealColors.surface,
                        borderRadius: BorderRadius.circular(SealRadius.lg),
                      ),
                      child: child,
                    ),
                  );
                },
              ),
            ),
            Button(
              key: const Key('serverAdd'),
              style: const ButtonStyle(
                shape: WidgetStatePropertyAll(
                  StadiumBorder(
                    side: BorderSide(color: SealColors.glassBorder),
                  ),
                ),
                padding: WidgetStatePropertyAll(
                  EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                ),
              ),
              onPressed: () => leave(widget.onAdd),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: SealSpace.sm,
                children: [
                  const Icon(FluentIcons.add, size: 14),
                  Flexible(
                    child: Text(
                      labels.serverAdd,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<MenuFlyoutItemBase> _preferences(BuildContext menu) {
    final labels = AppLocalizations.of(menu);
    final sort = ref.read(serverSortProvider);
    final hideDate = ref.read(prefHideWatchDate.provider);
    final showPrivate = ref.read(showPrivateServersProvider);
    MenuFlyoutItem order(
      String key,
      String label,
      IconData icon,
      ServerSort mode,
    ) => _item(
      key,
      label,
      icon,
      () => ref.read(serverSortProvider.notifier).set(mode),
      selected: sort == mode,
    );
    return [
      order(
        'listManual',
        AppLocalizations.of(menu).manualSort,
        FluentIcons.gripper_dots_vertical,
        ServerSort.manual,
      ),
      order(
        'listRecent',
        AppLocalizations.of(menu).lastWatched,
        FluentIcons.history,
        ServerSort.recent,
      ),
      order(
        'listNameAsc',
        labels.listNameAsc,
        FluentIcons.sort_up,
        ServerSort.nameAsc,
      ),
      order(
        'listNameDesc',
        labels.listNameDesc,
        FluentIcons.sort_down,
        ServerSort.nameDesc,
      ),
      const MenuFlyoutSeparator(),
      _item(
        'listHideWatchDate',
        AppLocalizations.of(menu).hideWatchedDate,
        FluentIcons.calendar,
        () => ref.read(prefHideWatchDate.provider.notifier).set(!hideDate),
        checked: hideDate,
      ),
      _item(
        'listShowPrivate',
        AppLocalizations.of(menu).showPrivateServers,
        FluentIcons.view,
        () => ref.read(showPrivateServersProvider.notifier).set(!showPrivate),
        checked: showPrivate,
      ),
      if (widget.onDebug case final debug?) ...[
        const MenuFlyoutSeparator(),
        _item(
          'serverDebug',
          labels.navDebugPlayer,
          FluentIcons.bug,
          debug,
          leave: menu,
        ),
      ],
    ];
  }

  List<MenuFlyoutItemBase> _actions(BuildContext menu, Server server) {
    final labels = AppLocalizations.of(menu);
    void update(Server Function(Server current) toggle) {
      final current = ref.read(savedAccountProvider(server.id));
      if (current != null) {
        ref.read(serversProvider.notifier).put(toggle(current));
      }
    }

    return [
      _item(
        'serverRoutes',
        labels.serverRoutes,
        FluentIcons.globe,
        () => widget.onRoutes(server),
        leave: menu,
      ),
      _item(
        'serverNote',
        AppLocalizations.of(menu).editServerNote,
        FluentIcons.memo,
        () => editServerNote(context, server),
        leave: menu,
      ),
      _item(
        'serverPrivate',
        AppLocalizations.of(menu).makePrivate,
        FluentIcons.lock,
        () => update((saved) => saved.copyWith(isPrivate: !saved.isPrivate)),
        checked: server.isPrivate,
      ),
      const MenuFlyoutSeparator(),
      _item(
        'serverStats',
        AppLocalizations.of(menu).libraryStats,
        FluentIcons.chart,
        () => showLibraryStats(context, server),
        leave: menu,
      ),
      _item(
        'serverHistory',
        AppLocalizations.of(menu).watchHistory,
        FluentIcons.history,
        () => showWatchHistory(context, server),
        leave: menu,
      ),
      const MenuFlyoutSeparator(),
      _item(
        'serverStrmDirect',
        AppLocalizations.of(menu).playStrmDirect,
        FluentIcons.link,
        () => update((saved) => saved.copyWith(strmDirect: !saved.strmDirect)),
        checked: server.strmDirect,
      ),
      _item(
        'serverDisableImagePreload',
        AppLocalizations.of(menu).disablePreload,
        FluentIcons.picture,
        () => update(
          (saved) =>
              saved.copyWith(disableImagePreload: !saved.disableImagePreload),
        ),
        checked: server.disableImagePreload,
      ),
      const MenuFlyoutSeparator(),
      _item(
        'serverPassword',
        AppLocalizations.of(menu).changePassword,
        FluentIcons.password_field,
        () => changeServerPassword(context, server),
        leave: menu,
      ),
      _item(
        'serverEdit',
        labels.serverEdit,
        FluentIcons.edit,
        () => widget.onEdit(server),
        leave: menu,
      ),
      _item(
        'serverRemoveLocal',
        labels.serverRemoveLocal,
        FluentIcons.delete,
        () => widget.onRemove(server),
        leave: menu,
        danger: true,
      ),
    ];
  }

  @override
  Widget build(BuildContext context) => FlyoutTarget(
    controller: _flyout,
    child: Focus(
      focusNode: _focus,
      child: widget.buttonBuilder(context, _open, _flyout),
    ),
  );
}

MenuFlyoutItem _item(
  String key,
  String label,
  IconData icon,
  VoidCallback action, {
  BuildContext? leave,
  bool selected = false,
  bool? checked,
  bool danger = false,
}) {
  final color = danger ? SealColors.star : null;
  return MenuFlyoutItem(
    key: Key(key),
    leading: Icon(icon, size: 15, color: color),
    text: Text(label, style: TextStyle(color: color)),
    selected: selected || checked == true,
    trailing: checked != null
        ? Icon(
            checked ? FluentIcons.checkbox_composite : FluentIcons.checkbox,
            size: 14,
          )
        : selected
        ? const Icon(FluentIcons.check_mark, size: 13)
        : null,
    closeAfterClick: leave == null,
    onPressed: leave == null ? action : () => Navigator.pop(leave, action),
  );
}

class _PickerMenu extends StatefulWidget {
  const _PickerMenu({
    required this.icon,
    required this.label,
    required this.buttonKey,
    required this.items,
    this.account,
  });
  final IconData icon;
  final String label;
  final String? account;
  final Key buttonKey;
  final List<MenuFlyoutItemBase> Function(BuildContext) items;

  @override
  State<_PickerMenu> createState() => _PickerMenuState();
}

class _PickerMenuState extends State<_PickerMenu> {
  final _menu = FlyoutController();

  @override
  void dispose() {
    _menu.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    if (_menu.isOpen) return;
    final size = MediaQuery.sizeOf(context);
    final beside = widget.account != null && size.width >= 680;
    final action = await _menu.showFlyout<VoidCallback>(
      horizontalOffset: beside ? SealSpace.xl : 0,
      placementMode: beside
          ? FlyoutPlacementMode.rightTop
          : FlyoutPlacementMode.bottomRight,
      builder: (menu) => GlassMenu(
        constraints: BoxConstraints(
          minWidth: (size.width - 16).clamp(0.0, 216.0),
          maxWidth: (size.width - 16).clamp(0.0, 300.0),
          maxHeight: math.max(0, size.height - (beside ? 16 : 24)),
        ),
        items: widget.items(menu),
      ),
    );
    if (action != null && mounted) Navigator.pop(context, action);
  }

  @override
  Widget build(BuildContext context) => FlyoutTarget(
    controller: _menu,
    child: Tooltip(
      message: widget.label,
      excludeFromSemantics: true,
      child: SizedBox.square(
        dimension: 32,
        child: IconButton(
          key: widget.buttonKey,
          iconButtonMode: IconButtonMode.small,
          style: const ButtonStyle(
            padding: WidgetStatePropertyAll(EdgeInsets.zero),
            shape: WidgetStatePropertyAll(CircleBorder()),
          ),
          icon: Icon(
            widget.icon,
            size: 16,
            semanticLabel: widget.account == null
                ? widget.label
                : '${widget.label}: ${widget.account}',
          ),
          onPressed: _open,
        ),
      ),
    ),
  );
}

String _watched(BuildContext context, DateTime date) {
  DateTime day(DateTime local) =>
      DateTime.utc(local.year, local.month, local.day);
  final days = day(DateTime.now()).difference(day(date.toLocal())).inDays;
  return switch (days) {
    <= 0 => AppLocalizations.of(context).watchedToday,
    1 => AppLocalizations.of(context).watchedYesterday,
    _ => AppLocalizations.of(context).watchedDaysAgo(days),
  };
}

class _ServerCard extends ConsumerWidget {
  const _ServerCard({
    super.key,
    required this.server,
    required this.selected,
    required this.showAccount,
    required this.hideDate,
    required this.onSelect,
    required this.items,
    required this.dragIndex,
    required this.onMoveUp,
    required this.onMoveDown,
  });

  final Server server;
  final bool selected;
  final bool showAccount;
  final bool hideDate;
  final VoidCallback onSelect;
  final List<MenuFlyoutItemBase> Function(BuildContext) items;
  final int? dragIndex;
  final VoidCallback? onMoveUp, onMoveDown;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = server.displayName;
    const secondary = TextStyle(color: SealColors.textSecondary, fontSize: 12);
    final watched = hideDate ? null : ref.watch(lastWatchedProvider(server.id));
    final note = server.note.trim();
    final detail = [
      if (note.isNotEmpty) note,
      if (watched != null) _watched(context, watched),
    ].join(' · ');
    final label = '$name · ${server.username}';
    final index = dragIndex;
    Widget body = HoverButton(
      key: GlobalObjectKey(server),
      cursor: index == null
          ? SystemMouseCursors.click
          : SystemMouseCursors.grab,
      onPressed: onSelect,
      builder: (context, states) => Semantics(
        button: true,
        selected: selected,
        label: detail.isEmpty ? label : '$label · $detail',
        excludeSemantics: true,
        child: DecoratedBox(
          decoration: glassRowDecoration(
            selected: selected,
            states: states,
          ).copyWith(borderRadius: BorderRadius.circular(SealRadius.lg)),
          child: Padding(
            padding: const EdgeInsets.all(SealSpace.md),
            child: Row(
              spacing: SealSpace.md,
              children: [
                ServerAvatar(server: server, size: 32),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      LayoutBuilder(
                        builder: (context, space) => Row(
                          mainAxisSize: MainAxisSize.min,
                          spacing: SealSpace.xs,
                          children: [
                            Flexible(
                              child: Text(
                                name,
                                style: FluentTheme.of(
                                  context,
                                ).typography.bodyStrong,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (showAccount && server.username.isNotEmpty)
                              ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth: space.maxWidth / 2,
                                ),
                                child: Tooltip(
                                  message: server.username,
                                  excludeFromSemantics: true,
                                  child: Text(
                                    '@${server.username}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: secondary,
                                  ),
                                ),
                              ),
                            if (server.isPrivate)
                              const Icon(
                                FluentIcons.lock,
                                size: 12,
                                color: SealColors.textSecondary,
                              ),
                          ],
                        ),
                      ),
                      if (detail.isNotEmpty)
                        Text(
                          detail,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: secondary,
                        ),
                    ],
                  ),
                ),
                const SizedBox.square(dimension: 32),
              ],
            ),
          ),
        ),
      ),
    );
    if (index != null) {
      body = ReorderableDragStartListener(
        index: index,
        child: CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.arrowUp, alt: true):
                ?onMoveUp,
            const SingleActivator(LogicalKeyboardKey.arrowDown, alt: true):
                ?onMoveDown,
          },
          child: body,
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Stack(
        alignment: AlignmentDirectional.centerEnd,
        children: [
          body,
          Padding(
            padding: const EdgeInsetsDirectional.only(end: SealSpace.md),
            child: _PickerMenu(
              buttonKey: Key('serverMore.${server.id}'),
              icon: FluentIcons.more,
              label: AppLocalizations.of(context).serverMore,
              account: label,
              items: items,
            ),
          ),
        ],
      ),
    );
  }
}
