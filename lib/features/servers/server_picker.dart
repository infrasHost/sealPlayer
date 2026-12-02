// The server bar: current server, the switch list, its local sort and density,
// and per-account actions. Actions leave the flyout and are handed to the host.
import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/router/window_chrome.dart';
import '../../core/servers/servers.dart';
import '../../core/storage/pref.dart';
import '../../core/theme/tokens.dart';

/// List order and density belong to the picker, not to the saved server order.
final prefServerListDescending = Pref<bool>(
  'serverPicker.nameDescending',
  false,
);
final prefServerListCompact = Pref<bool>('serverPicker.compact', false);

const _footerStyle = ButtonStyle(
  shape: WidgetStatePropertyAll(StadiumBorder()),
  padding: WidgetStatePropertyAll(
    EdgeInsets.symmetric(horizontal: 10, vertical: 8),
  ),
);

RoundedRectangleBorder _roundShape(double radius) => RoundedRectangleBorder(
  borderRadius: BorderRadius.circular(radius),
  side: const BorderSide(color: SealColors.divider),
);

/// A server button that opens a picker flyout. Every action closes the flyout
/// first and then calls its callback, so the host can push routes or dialogs.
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
  });

  final Widget Function(BuildContext context, VoidCallback open) buttonBuilder;
  final ValueChanged<Server> onSelect;
  final ValueChanged<Server> onEdit;
  final ValueChanged<Server> onRoutes;
  final ValueChanged<Server> onRemove;
  final VoidCallback onAdd;
  final VoidCallback? onDebug;

  @override
  ConsumerState<ServerPicker> createState() => _ServerPickerState();
}

class _ServerPickerState extends ConsumerState<ServerPicker> {
  final _flyout = FlyoutController();
  final _focus = FocusNode(debugLabel: 'serverPicker');

  @override
  void dispose() {
    _flyout.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    if (_flyout.isOpen) {
      _flyout.close();
      return;
    }
    final action = await _flyout.showFlyout<VoidCallback>(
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
    final l10n = AppLocalizations.of(flyoutContext);
    final typography = FluentTheme.of(flyoutContext).typography;
    final size = MediaQuery.sizeOf(flyoutContext);
    final width = math.min(360.0, size.width - 24);
    final height = math.min(520.0, size.height - 96);

    void leave(VoidCallback action) => Navigator.pop(flyoutContext, action);

    return WindowGlass(
      radius: 18,
      child: ConstrainedBox(
        key: const Key('serverPickerFlyout'),
        constraints: BoxConstraints(
          minWidth: math.min(300, width),
          maxWidth: width,
          maxHeight: height,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 12, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(l10n.navServers, style: typography.subtitle),
                  ),
                  const _ListPrefsButton(),
                ],
              ),
            ),
            const Divider(),
            Flexible(
              child: Consumer(
                builder: (context, ref, _) {
                  final servers = ref.watch(serversProvider);
                  final current = ref.watch(currentServerProvider);
                  final descending = ref.watch(
                    prefServerListDescending.provider,
                  );
                  final compact = ref.watch(prefServerListCompact.provider);
                  final ordered = [...servers]
                    ..sort(
                      (a, b) => a.displayName.toLowerCase().compareTo(
                        b.displayName.toLowerCase(),
                      ),
                    );
                  if (descending) ordered.setAll(0, ordered.reversed.toList());

                  if (ordered.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.all(SealSpace.lg),
                      child: Text(
                        l10n.serverAdd,
                        style: const TextStyle(color: SealColors.textSecondary),
                      ),
                    );
                  }

                  return ListView.builder(
                    key: const Key('serverPickerList'),
                    shrinkWrap: true,
                    padding: const EdgeInsets.symmetric(vertical: SealSpace.xs),
                    itemCount: ordered.length,
                    itemBuilder: (context, index) {
                      final server = ordered[index];
                      return _ServerRow(
                        key: Key('serverRow.${server.id}'),
                        server: server,
                        current: server.id == current?.id,
                        compact: compact,
                        onTap: () => leave(() => widget.onSelect(server)),
                        menuBuilder: (groupContext) => [
                          MenuFlyoutItem(
                            key: const Key('serverEdit'),
                            closeAfterClick: false,
                            leading: const Icon(FluentIcons.edit, size: 14),
                            text: Text(l10n.serverEdit),
                            onPressed: () => Navigator.pop(
                              groupContext,
                              () => widget.onEdit(server),
                            ),
                          ),
                          MenuFlyoutItem(
                            key: const Key('serverRoutes'),
                            closeAfterClick: false,
                            leading: const Icon(FluentIcons.globe, size: 14),
                            text: Text(l10n.serverRoutes),
                            onPressed: () => Navigator.pop(
                              groupContext,
                              () => widget.onRoutes(server),
                            ),
                          ),
                          const MenuFlyoutSeparator(),
                          MenuFlyoutItem(
                            key: const Key('serverRemoveLocal'),
                            closeAfterClick: false,
                            leading: const Icon(
                              FluentIcons.delete,
                              size: 14,
                              color: SealColors.star,
                            ),
                            text: Text(
                              l10n.serverRemoveLocal,
                              style: const TextStyle(color: SealColors.star),
                            ),
                            onPressed: () => Navigator.pop(
                              groupContext,
                              () => widget.onRemove(server),
                            ),
                          ),
                        ],
                        handOff: (groupContext, action) =>
                            Navigator.pop(groupContext, action),
                      );
                    },
                  );
                },
              ),
            ),
            const Divider(),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                SealSpace.md,
                SealSpace.sm,
                SealSpace.md,
                SealSpace.sm,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    spacing: SealSpace.sm,
                    children: [
                      Expanded(
                        child: Button(
                          key: const Key('serverAdd'),
                          style: _footerStyle,
                          onPressed: () => leave(widget.onAdd),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            spacing: SealSpace.sm,
                            children: [
                              const Icon(FluentIcons.add, size: 14),
                              Text(l10n.serverAdd),
                            ],
                          ),
                        ),
                      ),
                      if (widget.onDebug case final debug?)
                        Expanded(
                          child: Button(
                            key: const Key('serverDebug'),
                            style: _footerStyle,
                            onPressed: () => leave(debug),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              spacing: SealSpace.sm,
                              children: [
                                const Icon(FluentIcons.bug, size: 14),
                                Flexible(
                                  child: Text(
                                    l10n.navDebugPlayer,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => FlyoutTarget(
    controller: _flyout,
    child: Focus(
      focusNode: _focus,
      child: widget.buttonBuilder(context, _open),
    ),
  );
}

/// Gear in the list header. Choices apply immediately and stay while the
/// picker is closed; only the local list is reordered.
class _ListPrefsButton extends ConsumerStatefulWidget {
  const _ListPrefsButton();

  @override
  ConsumerState<_ListPrefsButton> createState() => _ListPrefsButtonState();
}

class _ListPrefsButtonState extends ConsumerState<_ListPrefsButton> {
  final _flyout = FlyoutController();

  @override
  void dispose() {
    _flyout.dispose();
    super.dispose();
  }

  MenuFlyoutItem choice({
    required Key key,
    required String label,
    required bool selected,
    required VoidCallback onPressed,
  }) => MenuFlyoutItem(
    key: key,
    closeAfterClick: false,
    leading: Icon(
      FluentIcons.check_mark,
      size: 12,
      color: selected ? null : const Color(0x00000000),
    ),
    text: Text(label),
    onPressed: onPressed,
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final descending = ref.watch(prefServerListDescending.provider);
    final compact = ref.watch(prefServerListCompact.provider);

    void set(Pref<bool> pref, bool value) {
      ref.read(pref.provider.notifier).set(value);
      _flyout.close();
    }

    return FlyoutTarget(
      controller: _flyout,
      child: Tooltip(
        message: l10n.serverListPrefs,
        child: SizedBox(
          width: 26,
          height: 26,
          child: IconButton(
            key: const Key('serverListPrefs'),
            iconButtonMode: IconButtonMode.small,
            style: ButtonStyle(
              padding: const WidgetStatePropertyAll(EdgeInsets.zero),
              shape: const WidgetStatePropertyAll(CircleBorder()),
              backgroundColor: WidgetStateProperty.resolveWith(
                (states) => states.isHovered || states.isPressed
                    ? SealColors.surfaceHover.withValues(alpha: 0.6)
                    : SealColors.surfaceHigh.withValues(alpha: 0.45),
              ),
            ),
            icon: const Icon(FluentIcons.settings, size: 13),
            onPressed: () => _flyout.showFlyout<void>(
              placementMode: FlyoutPlacementMode.bottomRight,
              builder: (context) => MenuFlyout(
                color: SealColors.glassTint,
                shape: _roundShape(SealRadius.md),
                items: [
                  choice(
                    key: const Key('listNameAsc'),
                    label: l10n.listNameAsc,
                    selected: !descending,
                    onPressed: () => set(prefServerListDescending, false),
                  ),
                  choice(
                    key: const Key('listNameDesc'),
                    label: l10n.listNameDesc,
                    selected: descending,
                    onPressed: () => set(prefServerListDescending, true),
                  ),
                  const MenuFlyoutSeparator(),
                  choice(
                    key: const Key('listStandard'),
                    label: l10n.listStandard,
                    selected: !compact,
                    onPressed: () => set(prefServerListCompact, false),
                  ),
                  choice(
                    key: const Key('listCompact'),
                    label: l10n.listCompact,
                    selected: compact,
                    onPressed: () => set(prefServerListCompact, true),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One account. The row switches server; the ellipsis opens its group menu
/// without switching. A group menu result is handed back to the parent flyout.
class _ServerRow extends StatefulWidget {
  const _ServerRow({
    super.key,
    required this.server,
    required this.current,
    required this.compact,
    required this.onTap,
    required this.menuBuilder,
    required this.handOff,
  });

  final Server server;
  final bool current;
  final bool compact;
  final VoidCallback onTap;
  final List<MenuFlyoutItemBase> Function(BuildContext groupContext)
  menuBuilder;
  final void Function(BuildContext groupContext, VoidCallback action) handOff;

  @override
  State<_ServerRow> createState() => _ServerRowState();
}

class _ServerRowState extends State<_ServerRow> {
  final _menu = FlyoutController();

  @override
  void dispose() {
    _menu.dispose();
    super.dispose();
  }

  Future<void> _groupMenu() async {
    final action = await _menu.showFlyout<VoidCallback>(
      placementMode: MediaQuery.sizeOf(context).width >= 680
          ? FlyoutPlacementMode.rightTop
          : FlyoutPlacementMode.bottomRight,
      builder: (context) => MenuFlyout(
        color: SealColors.glassTint,
        shape: _roundShape(SealRadius.md),
        items: widget.menuBuilder(context),
      ),
    );
    if (action != null && mounted) widget.handOff(context, action);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final typography = FluentTheme.of(context).typography;
    // Keep the row's second action outside HoverButton's MergeSemantics.
    return Stack(
      alignment: AlignmentDirectional.centerEnd,
      children: [
        HoverButton(
          onPressed: widget.onTap,
          builder: (context, states) {
            final fill = states.isPressed
                ? Colors.white.withValues(alpha: 0.10)
                : states.isHovered || states.isFocused
                ? Colors.white.withValues(alpha: 0.05)
                : widget.current
                ? Colors.white.withValues(alpha: 0.07)
                : const Color(0x00000000);
            final border = states.isFocused
                ? SealColors.textSecondary.withValues(alpha: 0.7)
                : const Color(0x00000000);
            final name = widget.server.displayName.trim();
            final initial = name.isEmpty
                ? '?'
                : name.characters.first.toUpperCase();
            return Semantics(
              button: true,
              selected: widget.current,
              label: '${widget.server.displayName} · ${widget.server.username}',
              excludeSemantics: true,
              child: Container(
                margin: const EdgeInsets.symmetric(
                  horizontal: SealSpace.xs,
                  vertical: 1,
                ),
                padding: EdgeInsetsDirectional.fromSTEB(
                  SealSpace.sm,
                  widget.compact ? SealSpace.xs : SealSpace.sm,
                  SealSpace.xs,
                  widget.compact ? SealSpace.xs : SealSpace.sm,
                ),
                decoration: BoxDecoration(
                  color: fill,
                  borderRadius: BorderRadius.circular(SealRadius.md),
                  border: Border.all(color: border),
                ),
                child: Row(
                  spacing: SealSpace.sm,
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: widget.current
                            ? SealColors.accent.withValues(alpha: 0.22)
                            : SealColors.surfaceHigh.withValues(alpha: 0.55),
                        shape: BoxShape.circle,
                        border: Border.all(color: SealColors.divider),
                      ),
                      child: Text(
                        initial,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: widget.current
                              ? SealColors.accentBright
                              : SealColors.textSecondary,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            widget.server.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: typography.bodyStrong,
                          ),
                          if (!widget.compact)
                            Text(
                              widget.server.username,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: SealColors.textSecondary,
                                fontSize: 12,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 24, height: 24),
                  ],
                ),
              ),
            );
          },
        ),
        Padding(
          padding: const EdgeInsetsDirectional.only(end: 9),
          child: FlyoutTarget(
            controller: _menu,
            child: Tooltip(
              message: l10n.serverMore,
              excludeFromSemantics: true, // The button also names its account.
              child: SizedBox(
                width: 24,
                height: 24,
                child: IconButton(
                  key: Key('serverMore.${widget.server.id}'),
                  iconButtonMode: IconButtonMode.small,
                  style: ButtonStyle(
                    padding: const WidgetStatePropertyAll(EdgeInsets.zero),
                    shape: const WidgetStatePropertyAll(CircleBorder()),
                    backgroundColor: WidgetStateProperty.resolveWith(
                      (states) => states.isHovered || states.isPressed
                          ? SealColors.surfaceHover.withValues(alpha: 0.7)
                          : const Color(0x00000000),
                    ),
                  ),
                  icon: Icon(
                    FluentIcons.more,
                    size: 12,
                    semanticLabel:
                        '${l10n.serverMore}: ${widget.server.displayName} · ${widget.server.username}',
                  ),
                  onPressed: _groupMenu,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
