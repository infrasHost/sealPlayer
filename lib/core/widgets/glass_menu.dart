import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';

import '../l10n/app_localizations.dart';
import '../router/window_chrome.dart';
import '../theme/tokens.dart';

class FlyoutChevron extends StatelessWidget {
  const FlyoutChevron(this.controller, {super.key});
  final FlyoutController controller;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    child: const Icon(FluentIcons.chevron_down, size: 10),
    builder: (context, child) => AnimatedRotation(
      turns: controller.isOpen ? .5 : 0,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : SealMotion.short,
      curve: Curves.easeOutCubic,
      child: child,
    ),
  );
}

extension GlassChoices on FlyoutController {
  void showChoices(List<MenuFlyoutItemBase> items, {bool compact = false}) {
    if (isOpen) return;
    final context = attachState.context;
    final overVideo = WindowChromeScope.maybeOf(context)?.overVideo == true;
    final target = context.findRenderObject()! as RenderBox;
    final navigator = Navigator.of(context).context.findRenderObject();
    final width = MatrixUtils.transformRect(
      target.getTransformTo(navigator),
      Offset.zero & target.size,
    ).width;
    showFlyout<void>(
      transitionDuration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : SealMotion.short,
      transitionCurve: Curves.easeOutCubic,
      placementMode: FlyoutPlacementMode.bottomLeft,
      margin: 0,
      builder: (_) => GlassMenu(
        overVideo: overVideo,
        constraints: compact
            ? GlassMenu._defaultConstraints
            : BoxConstraints.tightFor(width: width),
        items: items,
      ),
    );
  }
}

/// One clipped, translucent surface for command menus and value pickers.
///
/// A [MenuFlyoutSubItem] opens [GlassSubPage] inside the same surface instead of
/// cascading a second flyout: over video a second flyout would blur and shadow
/// the separate video HWND.
class GlassMenu extends StatefulWidget {
  const GlassMenu({
    super.key,
    required this.items,
    this.constraints = _defaultConstraints,
    this.overVideo = false,
    this.openPage = false,
  });
  static const _defaultConstraints = BoxConstraints(
    minWidth: 192,
    maxWidth: 380,
  );
  final List<MenuFlyoutItemBase> items;
  final BoxConstraints constraints;
  final bool overVideo;

  /// Open on the first [GlassMenuPageItem] instead of the menu's own rows.
  final bool openPage;

  @override
  State<GlassMenu> createState() => _GlassMenuState();
}

class _GlassMenuState extends State<GlassMenu> {
  GlassMenuPageItem? _opened;
  final Map<int, FocusNode> _pageFocusNodes = {};
  FocusNode? _returnFocus;

  @override
  void initState() {
    super.initState();
    if (widget.openPage) {
      _opened = widget.items.whereType<GlassMenuPageItem>().firstOrNull;
    }
  }

  void open(GlassMenuPageItem item, FocusNode? focusNode) {
    _returnFocus = focusNode;
    setState(() => _opened = item);
  }

  /// A menu opened straight on its page has no rows to return to.
  void back() {
    if (widget.openPage || _opened == null) {
      Navigator.of(context).maybePop();
      return;
    }
    final focusNode = _returnFocus;
    _returnFocus = null;
    setState(() => _opened = null);
    if (focusNode != null) {
      Future<void>.delayed(FluentTheme.of(context).fastAnimationDuration, () {
        if (mounted) focusNode.requestFocus();
      });
    }
  }

  FocusNode pageFocusNode(int index) =>
      _pageFocusNodes.putIfAbsent(index, FocusNode.new);

  @override
  void dispose() {
    for (final focusNode in _pageFocusNodes.values) {
      focusNode.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items, overVideo = widget.overVideo;
    // Fluent owns cascading menus away from the video, including their hover
    // timers and dismissal.
    if (!overVideo && items.any((e) => e is MenuFlyoutSubItem)) {
      return MenuFlyout(
        items: items,
        color: SealColors.glassTint,
        constraints: widget.constraints,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: SealColors.glassBorder),
        ),
        itemMargin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      );
    }
    final theme = FluentTheme.of(context);
    final size = MediaQuery.sizeOf(context);
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : theme.fastAnimationDuration;
    final opened = _opened;
    final twoColumns =
        overVideo &&
        size.width < 560 &&
        items.length > 1 &&
        items.any(
          (item) => item is MenuFlyoutSubItem || item is GlassMenuPageItem,
        );
    final split = (items.length + 1) ~/ 2;
    Widget column(Iterable<MenuFlyoutItemBase> entries, int offset) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, item) in entries.indexed)
          _rowOf(context, item, state: this, focusIndex: offset + index),
      ],
    );
    final rows = SingleChildScrollView(
      padding: const EdgeInsets.all(7),
      child: twoColumns
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 7,
              children: [
                Expanded(child: column(items.take(split), 0)),
                Expanded(child: column(items.skip(split), split)),
              ],
            )
          : IntrinsicWidth(child: column(items, 0)),
    );
    return WindowGlass(
      radius: SealRadius.menu,
      blur: !overVideo,
      child: ConstrainedBox(
        constraints: twoColumns
            ? BoxConstraints(
                maxWidth: math.max(0.0, size.width - 24),
                maxHeight: size.height * .7,
              )
            : widget.constraints,
        child: CallbackShortcuts(
          bindings: {const SingleActivator(LogicalKeyboardKey.escape): back},
          child: Shortcuts(
            shortcuts: const {
              SingleActivator(LogicalKeyboardKey.arrowDown): NextFocusIntent(),
              SingleActivator(LogicalKeyboardKey.arrowUp):
                  PreviousFocusIntent(),
            },
            // The surface holds its place while its content and size move over.
            child: AnimatedSize(
              duration: duration,
              curve: theme.animationCurve,
              child: AnimatedSwitcher(
                duration: duration,
                layoutBuilder: (current, previous) => Stack(
                  fit: StackFit.passthrough,
                  alignment: Alignment.center,
                  children: [...previous, ?current],
                ),
                child: KeyedSubtree(
                  key: ValueKey(opened != null),
                  child: opened == null
                      ? rows
                      : ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: math.min(
                              widget.constraints.maxWidth,
                              math.max(0.0, size.width - 24),
                            ),
                            maxHeight: size.height * .7,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(7),
                            child: opened.page(context, back),
                          ),
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A row that opens [page] inside the same menu instead of closing it.
class GlassMenuPageItem extends MenuFlyoutItem {
  GlassMenuPageItem({
    required super.text,
    required this.page,
    super.leading,
    super.trailing,
  }) : super(onPressed: () {}, closeAfterClick: false);

  /// The second-level page, given the callback that returns to the rows.
  final Widget Function(BuildContext context, VoidCallback back) page;
}

/// The second level of a [MenuFlyoutSubItem]: a back row, then its commands.
class GlassSubPage extends StatelessWidget {
  const GlassSubPage({super.key, required this.item, required this.back});
  final MenuFlyoutSubItem item;
  final VoidCallback back;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      GlassMenuRow(
        item: MenuFlyoutItem(
          leading: const Icon(FluentIcons.back, size: 14),
          text: Text(AppLocalizations.of(context).back),
          closeAfterClick: false,
          onPressed: back,
        ),
      ),
      const Divider(),
      Flexible(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final child in item.items(context)) _rowOf(context, child),
            ],
          ),
        ),
      ),
    ],
  );
}

Widget _rowOf(
  BuildContext context,
  MenuFlyoutItemBase item, {
  _GlassMenuState? state,
  int? focusIndex,
}) => switch (item) {
  final GlassMenuPageItem page => GlassMenuRow(
    key: item.key,
    item: page,
    focusNode: (state ?? context.findAncestorStateOfType<_GlassMenuState>())
        ?.pageFocusNode(focusIndex ?? 0),
  ),
  // A group becomes one row that opens its commands as a page.
  final MenuFlyoutSubItem group => GlassMenuRow(
    key: item.key,
    item: GlassMenuPageItem(
      text: group.text,
      leading: group.leading,
      trailing: group.trailing,
      page: (context, back) => GlassSubPage(item: group, back: back),
    ),
    focusNode: (state ?? context.findAncestorStateOfType<_GlassMenuState>())
        ?.pageFocusNode(focusIndex ?? 0),
  ),
  final MenuFlyoutItem row => GlassMenuRow(key: item.key, item: row),
  MenuFlyoutSeparator() => const Divider(
    style: DividerThemeData(
      horizontalMargin: EdgeInsets.symmetric(vertical: SealSpace.xs),
    ),
  ),
  _ => item.build(context),
};

class GlassMenuRow extends StatelessWidget {
  const GlassMenuRow({super.key, required this.item, this.focusNode});
  final MenuFlyoutItem item;
  final FocusNode? focusNode;
  @override
  Widget build(BuildContext context) => Semantics(
    selected: item.selected,
    child: HoverButton(
      focusNode: focusNode ?? item.focusNode,
      onLongPress: item.onLongPress,
      onPressed: item.onPressed == null
          ? null
          : () {
              final row = item;
              if (row is GlassMenuPageItem) {
                context.findAncestorStateOfType<_GlassMenuState>()?.open(
                  row,
                  focusNode ?? row.focusNode,
                );
                return;
              }
              if (row.closeAfterClick) Navigator.of(context).maybePop();
              row.onPressed!();
            },
      builder: (context, states) => Container(
        constraints: const BoxConstraints(minHeight: 40),
        margin: const EdgeInsets.symmetric(vertical: 1),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
        decoration: glassRowDecoration(selected: item.selected, states: states),
        child: Row(
          spacing: 10,
          children: [
            if (item.leading != null) item.leading!,
            Expanded(
              child: DefaultTextStyle.merge(
                style: TextStyle(
                  color: states.isDisabled
                      ? SealColors.textFaint
                      : SealColors.textPrimary,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                child: item.text,
              ),
            ),
            if (item.trailing != null) item.trailing!,
          ],
        ),
      ),
    ),
  );
}

/// The row material, so a page can style its own cells like the menu's rows.
BoxDecoration glassRowDecoration({
  required bool selected,
  required Set<WidgetState> states,
}) => BoxDecoration(
  borderRadius: BorderRadius.circular(9),
  color: selected || states.isPressed
      ? SealColors.glassSelected
      : states.isHovered || states.isFocused
      ? SealColors.glassHover
      : Colors.transparent,
  border: Border.all(
    color: states.isFocused ? SealColors.accent : Colors.transparent,
  ),
);

/// Shares the trigger material with the sort and playback controls. A null
/// callback keeps the selected value readable without opening an empty list.
class GlassCombo<T> extends StatefulWidget {
  const GlassCombo({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
    this.isExpanded = false,
  });
  final T? value;
  final List<ComboBoxItem<T>> items;
  final ValueChanged<T?>? onChanged;
  final bool isExpanded;
  @override
  State<GlassCombo<T>> createState() => _GlassComboState<T>();
}

class _GlassComboState<T> extends State<GlassCombo<T>> {
  final controller = FlyoutController();
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final current = widget.items
        .where((i) => i.value == widget.value)
        .firstOrNull;
    return FlyoutTarget(
      controller: controller,
      child: Button(
        onPressed: widget.onChanged == null || widget.items.isEmpty
            ? null
            : () => controller.showChoices([
                for (final item in widget.items)
                  MenuFlyoutItem(
                    text: item.child,
                    selected: item == current,
                    trailing: item == current
                        ? const Icon(FluentIcons.check_mark, size: 13)
                        : null,
                    onPressed: !item.enabled
                        ? null
                        : () {
                            item.onTap?.call();
                            widget.onChanged?.call(item.value);
                          },
                  ),
              ]),
        child: Row(
          mainAxisSize: widget.isExpanded ? MainAxisSize.max : MainAxisSize.min,
          spacing: 10,
          children: [
            Flexible(
              fit: widget.isExpanded ? FlexFit.tight : FlexFit.loose,
              child: DefaultTextStyle.merge(
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                child: widget.isExpanded || current == null
                    ? current?.child ?? const Text('—')
                    : IndexedStack(
                        index: widget.items.indexOf(current),
                        alignment: Alignment.center,
                        children: [for (final item in widget.items) item.child],
                      ),
              ),
            ),
            FlyoutChevron(controller),
          ],
        ),
      ),
    );
  }
}
