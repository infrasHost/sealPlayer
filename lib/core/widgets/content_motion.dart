import 'package:flutter/widgets.dart';

import '../theme/tokens.dart';

class ContentMotion extends StatefulWidget {
  const ContentMotion({
    super.key,
    required this.index,
    this.directional = false,
    this.duration,
    required this.child,
  });

  final int index;
  final bool directional;
  final Duration? duration;
  final Widget child;

  @override
  State<ContentMotion> createState() => _ContentMotionState();
}

class _ContentMotionState extends State<ContentMotion>
    with SingleTickerProviderStateMixin {
  late final _progress = AnimationController(vsync: this, value: 1);
  double _offset = 0;

  @override
  void didUpdateWidget(ContentMotion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index == widget.index) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _progress.value = 1;
      return;
    }
    _offset = widget.directional
        ? (widget.index - oldWidget.index).sign * SealMotion.offsetMedium
        : 0;
    _progress.duration =
        widget.duration ??
        (widget.directional ? SealMotion.exit : SealMotion.section);
    _progress.forward(from: 0);
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) _progress.value = 1;
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _progress,
      child: widget.child,
      builder: (context, child) {
        final value = Curves.easeOutCubic.transform(_progress.value);
        return Transform.translate(
          offset: Offset(_offset * (1 - value), 0),
          child: IgnorePointer(
            ignoring: value == 0,
            child: Opacity(opacity: value, child: child),
          ),
        );
      },
    );
  }
}
