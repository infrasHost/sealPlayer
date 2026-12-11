import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';

import '../router/window_chrome.dart';
import '../theme/tokens.dart';

/// One clipped, translucent surface for command menus and value pickers.
class GlassMenu extends StatelessWidget {
  const GlassMenu({
    super.key,
    required this.items,
    this.constraints = const BoxConstraints(minWidth: 192, maxWidth: 380),
    this.overVideo = false,
  });
  final List<MenuFlyoutItemBase> items;
  final BoxConstraints constraints;
  final bool overVideo;

  @override
  Widget build(BuildContext context) {
    // Fluent owns cascading menus, including their hover timers and dismissal.
    // Over video a cascade would blur and shadow the separate video HWND, so
    // its groups flatten into the same translucent list instead.
    if (!overVideo && items.any((e) => e is MenuFlyoutSubItem)) {
      return MenuFlyout(
        items: items,
        color: SealColors.glassTint,
        constraints: constraints,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: SealColors.glassBorder),
        ),
        itemMargin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      );
    }
    final blocks = overVideo
        ? _blocks(context)
        : [for (final item in items) [item]];
    // A flattened group list outgrows a narrow window, so it splits in two.
    final size = MediaQuery.sizeOf(context);
    final twoColumns = overVideo && size.width < 560;
    final content = twoColumns
        ? _TwoColumns(blocks: blocks)
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final block in blocks)
                for (final item in block) _rowOf(context, item),
            ],
          );
    return WindowGlass(
      radius: 14,
      blur: !overVideo,
      child: ConstrainedBox(
        constraints: twoColumns
            ? BoxConstraints(
                maxWidth: math.min(640, size.width - 24),
                maxHeight: size.height * .7,
              )
            : constraints,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(7),
          child: Shortcuts(
            shortcuts: const {
              SingleActivator(LogicalKeyboardKey.arrowDown): NextFocusIntent(),
              SingleActivator(LogicalKeyboardKey.arrowUp):
                  PreviousFocusIntent(),
            },
            child: twoColumns ? content : IntrinsicWidth(child: content),
          ),
        ),
      ),
    );
  }

  /// One block per group: its section row, then the commands it held.
  List<List<MenuFlyoutItemBase>> _blocks(BuildContext context) => [
    for (final item in items)
      if (item is MenuFlyoutSubItem)
        [_MenuSectionItem(item), ...item.items(context)]
      else
        [item],
  ];
}

Widget _rowOf(BuildContext context, MenuFlyoutItemBase item) =>
    item is MenuFlyoutItem
    ? _MenuRow(key: item.key, item: item)
    : item.build(context);

/// Marks the start of a flattened group, so columns cut between groups.
class _MenuSectionItem extends MenuFlyoutItemBase {
  _MenuSectionItem(this.item);
  final MenuFlyoutSubItem item;

  @override
  Widget build(BuildContext context) => _MenuSection(item);
}

/// The flattened groups in two balanced columns, so a narrow window shows
/// every command without scrolling.
class _TwoColumns extends StatelessWidget {
  const _TwoColumns({required this.blocks});
  final List<List<MenuFlyoutItemBase>> blocks;

  @override
  Widget build(BuildContext context) {
    final cut = _cut();
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 7,
      children: [
        for (final column in [blocks.sublist(0, cut), blocks.sublist(cut)])
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final block in column)
                  for (final item in block) _rowOf(context, item),
              ],
            ),
          ),
      ],
    );
  }

  /// Cuts between groups nearest the middle, so no group is torn apart.
  int _cut() {
    final rows = blocks.fold(0, (sum, block) => sum + block.length);
    var best = blocks.length, bestCost = double.infinity, before = 0;
    for (var i = 1; i < blocks.length; i++) {
      before += blocks[i - 1].length;
      final cost = (before - rows / 2).abs();
      if (cost < bestCost) {
        bestCost = cost;
        best = i;
      }
    }
    return best;
  }
}

/// The name of a flattened group: readable, not a command, not focusable.
class _MenuSection extends StatelessWidget {
  const _MenuSection(this.item);
  final MenuFlyoutSubItem item;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(13, 7, 13, 3),
    child: Row(
      spacing: 10,
      children: [
        if (item.leading case final leading?)
          IconTheme.merge(
            data: const IconThemeData(color: SealColors.textSecondary),
            child: leading,
          ),
        Expanded(
          child: DefaultTextStyle.merge(
            style: const TextStyle(
              color: SealColors.textSecondary,
              fontSize: 13,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            child: item.text,
          ),
        ),
      ],
    ),
  );
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({super.key, required this.item});
  final MenuFlyoutItem item;
  @override
  Widget build(BuildContext context) => Semantics(
    selected: item.selected,
    child: HoverButton(
      focusNode: item.focusNode,
      onLongPress: item.onLongPress,
      onPressed: item.onPressed == null
          ? null
          : () {
              if (item.closeAfterClick) Navigator.of(context).maybePop();
              item.onPressed!();
            },
      builder: (context, states) => Container(
        constraints: const BoxConstraints(minHeight: 40),
        margin: const EdgeInsets.symmetric(vertical: 1),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(9),
          color: item.selected || states.isPressed
              ? SealColors.glassSelected
              : states.isHovered || states.isFocused
              ? SealColors.glassHover
              : Colors.transparent,
          border: Border.all(
            color: states.isFocused ? SealColors.accent : Colors.transparent,
          ),
        ),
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
            : () {
                if (controller.isOpen) return;
                controller.showFlyout<void>(
                  placementMode: FlyoutPlacementMode.bottomLeft,
                  builder: (_) => GlassMenu(
                    items: [
                      for (final i in widget.items)
                        MenuFlyoutItem(
                          text: i.child,
                          selected: i == current,
                          trailing: i == current
                              ? const Icon(FluentIcons.check_mark, size: 13)
                              : null,
                          onPressed: !i.enabled
                              ? null
                              : () {
                                  i.onTap?.call();
                                  widget.onChanged?.call(i.value);
                                },
                        ),
                    ],
                  ),
                );
              },
        child: Row(
          mainAxisSize: widget.isExpanded ? MainAxisSize.max : MainAxisSize.min,
          spacing: 10,
          children: [
            Flexible(
              fit: widget.isExpanded ? FlexFit.tight : FlexFit.loose,
              child: DefaultTextStyle.merge(
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                child: current?.child ?? const Text('—'),
              ),
            ),
            const Icon(FluentIcons.chevron_down, size: 10),
          ],
        ),
      ),
    );
  }
}
