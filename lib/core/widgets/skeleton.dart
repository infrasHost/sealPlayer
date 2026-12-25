import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:material_ui/material_ui.dart' show Theme;

import '../theme/tokens.dart';

/// A whole content block shares one ticker, one shader and one repaint boundary.
/// Standalone boxes and cards automatically supply their own group.
class SkeletonGroup extends StatefulWidget {
  const SkeletonGroup({super.key, required this.child});
  static const period = Duration(milliseconds: 1500);
  final Widget child;
  @override
  State<SkeletonGroup> createState() => _SkeletonGroupState();
}

class _SkeletonGroupState extends State<SkeletonGroup>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: SkeletonGroup.period,
  );
  bool _animate = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _animate =
        TickerMode.valuesOf(context).enabled &&
        !(MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    if (!_animate) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark =
        (FluentTheme.maybeOf(context)?.brightness ??
            Theme.of(context).brightness) ==
        Brightness.dark;
    final base = dark ? const Color(0xFF30343A) : const Color(0xFFE1E3E6);
    final crest = dark ? const Color(0xFF484D54) : const Color(0xFFF4F5F7);
    return RepaintBoundary(
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: AnimatedBuilder(
            animation: _controller,
            child: _SkeletonScope(child: widget.child),
            builder: (_, child) {
              if (!_animate) {
                return ColorFiltered(
                  colorFilter: ColorFilter.mode(base, BlendMode.srcIn),
                  child: child,
                );
              }
              final t = Curves.easeInOut.transform(_controller.value);
              final pulse = (1 - math.cos(2 * math.pi * t)) * .10;
              final fill = Color.lerp(base, crest, pulse)!;
              return ShaderMask(
                blendMode: BlendMode.srcIn,
                shaderCallback: (bounds) => LinearGradient(
                  begin: Alignment(t * 3 - 2, 0),
                  end: Alignment(t * 3 - 1, 0),
                  colors: [fill, crest, fill],
                ).createShader(bounds),
                child: child,
              );
            },
          ),
        ),
      ),
    );
  }
}

class _SkeletonScope extends InheritedWidget {
  const _SkeletonScope({required super.child});
  static Widget wrap(BuildContext context, Widget block) =>
      context.dependOnInheritedWidgetOfExactType<_SkeletonScope>() == null
      ? SkeletonGroup(child: block)
      : block;
  @override
  bool updateShouldNotify(_SkeletonScope oldWidget) => false;
}

class SkeletonBox extends StatelessWidget {
  const SkeletonBox({
    super.key,
    required this.width,
    required this.height,
    this.borderRadius = 6,
  });
  final double width, height, borderRadius;
  @override
  Widget build(BuildContext context) => _SkeletonScope.wrap(
    context,
    Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(borderRadius),
      ),
    ),
  );
}

/// A cover, title and two short lines of summary; use [aspectRatio] for stills.
class SkeletonCard extends StatelessWidget {
  const SkeletonCard({super.key, this.width = 148, this.aspectRatio = 2 / 3});
  final double width, aspectRatio;
  @override
  Widget build(BuildContext context) => _SkeletonScope.wrap(
    context,
    SizedBox(
      width: width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          SkeletonBox(
            width: width,
            height: width / aspectRatio,
            borderRadius: 8,
          ),
          const SizedBox(height: 7),
          SkeletonBox(width: width * .66, height: 12),
          const SizedBox(height: 5),
          SkeletonBox(width: width * .55, height: 7),
          const SizedBox(height: 4),
          SkeletonBox(width: width * .38, height: 7),
        ],
      ),
    ),
  );
}

/// Fade only incoming content. Never retain a previous account's results or
/// animate over a cached refresh. No ticker when reduced motion is enabled.
class ContentReveal extends StatelessWidget {
  const ContentReveal({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) == true;
    final entering = ModalRoute.of(context)?.animation?.isAnimating == true;
    return TweenAnimationBuilder<double>(
      duration: reduced ? Duration.zero : SealMotion.normal,
      curve: Curves.easeOut,
      tween: Tween(begin: reduced || entering ? 1.0 : .45, end: 1),
      child: child,
      builder: (_, opacity, child) =>
          Opacity(opacity: reduced ? 1 : opacity, child: child),
    );
  }
}
