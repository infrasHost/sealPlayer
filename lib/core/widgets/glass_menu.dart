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
    if (items.any((e) => e is MenuFlyoutSubItem)) {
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
    return WindowGlass(
      radius: 14,
      blur: !overVideo,
      child: ConstrainedBox(
        constraints: constraints,
        child: IntrinsicWidth(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(7),
            child: Shortcuts(
              shortcuts: const {
                SingleActivator(LogicalKeyboardKey.arrowDown):
                    NextFocusIntent(),
                SingleActivator(LogicalKeyboardKey.arrowUp):
                    PreviousFocusIntent(),
              },
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final item in items)
                    if (item is MenuFlyoutItem)
                      _MenuRow(key: item.key, item: item)
                    else
                      item.build(context),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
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
