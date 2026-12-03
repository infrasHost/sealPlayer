import '../../core/widgets/glass_menu.dart';
import 'package:fluent_ui/fluent_ui.dart';

import '../../core/router/window_chrome.dart';
import '../../core/theme/tokens.dart';

/// One hit target and one glass outline. The menu, not another nested button,
/// owns the choices and the current sort direction.
class LibraryMenu<T> extends StatefulWidget {
  const LibraryMenu({
    super.key,
    required this.value,
    required this.options,
    required this.label,
    required this.onSelected,
    this.leading,
    this.direction,
    this.compact = false,
    this.hint,
  });
  final T value;
  final Map<T, String> options;
  final String label;
  final ValueChanged<T> onSelected;
  final IconData? leading, direction;
  final bool compact;
  final String? hint;
  @override
  State<LibraryMenu<T>> createState() => _LibraryMenuState<T>();
}

class _LibraryMenuState<T> extends State<LibraryMenu<T>> {
  final _flyout = FlyoutController();
  @override
  void dispose() {
    _flyout.dispose();
    super.dispose();
  }

  void _open() {
    if (_flyout.isOpen) return;
    _flyout.showFlyout<void>(
      placementMode: FlyoutPlacementMode.bottomLeft,
      builder: (context) => GlassMenu(
        items: [
          for (final e in widget.options.entries)
            MenuFlyoutItem(
              key: ValueKey('choice-${e.key}'),
              selected: e.key == widget.value,
              text: Text(e.value, maxLines: 2, overflow: TextOverflow.ellipsis),
              trailing: e.key == widget.value
                  ? Icon(widget.direction ?? FluentIcons.check_mark, size: 14)
                  : null,
              onPressed: () => widget.onSelected(e.key),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = widget.options[widget.value] ?? widget.label;
    return FlyoutTarget(
      controller: _flyout,
      child: Tooltip(
        message: widget.hint ?? text,
        excludeFromSemantics: true,
        child: HoverButton(
          onPressed: _open,
          semanticLabel: '${widget.label}: $text',
          builder: (context, states) => WindowGlass(
            borderColor: states.isFocused
                ? SealColors.accentBright
                : SealColors.glassBorder,
            child: ColoredBox(
              color: states.isHovered || states.isPressed
                  ? SealColors.glassHover
                  : Colors.transparent,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: SizedBox(
                  height: 38,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 8,
                    children: [
                      if (widget.leading != null)
                        Icon(widget.leading, size: 14),
                      if (!widget.compact)
                        Flexible(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 155),
                            child: Text(
                              text,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      Icon(
                        widget.direction ?? FluentIcons.chevron_down,
                        size: widget.direction == null ? 10 : 14,
                      ),
                    ],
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
