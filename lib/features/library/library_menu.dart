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

  void _open() => _flyout.showChoices([
    for (final option in widget.options.entries)
      MenuFlyoutItem(
        key: ValueKey('choice-${option.key}'),
        selected: option.key == widget.value,
        text: Text(option.value, maxLines: 2, overflow: TextOverflow.ellipsis),
        trailing: option.key == widget.value
            ? Icon(widget.direction ?? FluentIcons.check_mark, size: 14)
            : null,
        onPressed: () => widget.onSelected(option.key),
      ),
  ], compact: widget.compact);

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
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: browseChromeHeight,
                    minWidth: widget.compact ? 0 : 100,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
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
                      if (widget.direction case final direction?)
                        Icon(direction, size: 14)
                      else
                        FlyoutChevron(_flyout),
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
