import 'package:fluent_ui/fluent_ui.dart';

import '../router/window_chrome.dart';
import '../theme/tokens.dart';

class PanelSegments extends StatelessWidget {
  const PanelSegments({
    super.key,
    required this.labels,
    required this.selected,
    required this.onChanged,
    this.icons,
    this.pending,
    this.disabledIndex,
  });
  final List<String> labels;
  final List<IconData>? icons;
  final int selected;
  final int? pending, disabledIndex;
  final ValueChanged<int>? onChanged;

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0x14FFFFFF),
        border: Border.all(color: SealColors.glassBorder),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: AnimatedAlign(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : SealMotion.short,
              curve: Curves.easeOutCubic,
              alignment: Alignment(selected * 2 / (labels.length - 1) - 1, 0),
              child: FractionallySizedBox(
                widthFactor: 1 / labels.length,
                heightFactor: 1,
                child: DecoratedBox(decoration: navigationIndicator),
              ),
            ),
          ),
          Row(
            children: [
              for (final (index, label) in labels.indexed)
                Expanded(
                  child: HoverButton(
                    onPressed: onChanged == null || index == disabledIndex
                        ? null
                        : () => onChanged!(index),
                    builder: (context, states) => Semantics(
                      button: true,
                      enabled: !states.isDisabled,
                      selected: selected == index,
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 32),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: states.isPressed
                              ? SealColors.glassSelected
                              : states.isHovered
                              ? SealColors.glassHover
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(19),
                          border: Border.all(
                            color: states.isFocused
                                ? SealColors.accent
                                : Colors.transparent,
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          spacing: SealSpace.xs,
                          children: [
                            if (pending == index &&
                                MediaQuery.disableAnimationsOf(context))
                              const Icon(FluentIcons.clock, size: 12)
                            else if (pending == index)
                              const SizedBox.square(
                                dimension: 12,
                                child: ProgressRing(strokeWidth: 1.6),
                              )
                            else if (icons != null && scale <= 1.1)
                              Icon(icons![index], size: 13),
                            Flexible(
                              child: Text(
                                label,
                                style: index == disabledIndex
                                    ? const TextStyle(
                                        color: SealColors.textFaint,
                                      )
                                    : null,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
