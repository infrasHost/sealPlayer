import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/router/window_chrome.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/smooth_scroll.dart';

class SetupPage extends StatelessWidget {
  const SetupPage({
    super.key,
    this.library = false,
    this.leading,
    this.notice,
    required this.child,
    this.actions = const [],
  });

  final bool library;
  final Widget? leading;
  final Widget? notice;
  final Widget child;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final labels = AppLocalizations.of(context);
    final typography = FluentTheme.of(context).typography;
    return LayoutBuilder(
      builder: (context, bounds) {
        final wide = bounds.maxWidth >= 840 && bounds.maxHeight >= 360;
        final status = actions.isEmpty;
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final compact = bounds.maxHeight < 420 || scale > 1.4;
        final inset = bounds.maxWidth < 480 ? SealSpace.lg : SealSpace.xxl;
        final buttons = LayoutBuilder(
          builder: (context, size) => size.maxWidth < 380 * scale
              ? Wrap(
                  spacing: SealSpace.sm,
                  runSpacing: SealSpace.sm,
                  alignment: WrapAlignment.end,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: actions,
                )
              : Row(
                  spacing: SealSpace.sm,
                  children: [
                    for (final action in actions) Expanded(child: action),
                  ],
                ),
        );
        final form = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: SealSpace.xl,
          children: [
            if (status && !wide)
              SvgPicture.asset('assets/logo.svg', width: 80, height: 80),
            if (!status)
              Row(
                spacing: SealSpace.md,
                children: [
                  ?leading,
                  if (!wide && leading == null)
                    SvgPicture.asset('assets/logo.svg', width: 44, height: 44),
                  Expanded(
                    child: Text(
                      library ? labels.loginTitle : labels.netSetupTitle,
                      style: wide ? typography.title : typography.subtitle,
                    ),
                  ),
                ],
              ),
            child,
            if (!status && compact) buttons,
          ],
        );
        final body = SmoothScroll(
          child: SingleChildScrollView(
            padding: EdgeInsets.symmetric(
              horizontal: inset,
              vertical: SealSpace.xs,
            ),
            child: form,
          ),
        );
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ColoredBox(
                color: SealColors.backgroundDeep,
                child: Padding(
                  padding: EdgeInsets.only(
                    top: standaloneChromeHeight,
                    bottom: status ? standaloneChromeHeight : SealSpace.xl,
                  ),
                  child: Stack(
                    alignment: Alignment.topCenter,
                    children: [
                      Center(
                        child: SizedBox(
                          width: 584,
                          height: status ? null : 660,
                          child: status
                              ? body
                              : Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  spacing: SealSpace.xl,
                                  children: [
                                    Expanded(child: body),
                                    if (!compact)
                                      Padding(
                                        padding: EdgeInsets.symmetric(
                                          horizontal: inset,
                                        ),
                                        child: buttons,
                                      ),
                                  ],
                                ),
                        ),
                      ),
                      ?notice,
                    ],
                  ),
                ),
              ),
            ),
            if (wide)
              Expanded(
                child: _Welcome(
                  library: library,
                  title: status
                      ? labels.appTitle
                      : library
                      ? labels.loginSubtitle
                      : labels.setupWelcome,
                ),
              ),
          ],
        );
      },
    );
  }
}

class _Welcome extends StatelessWidget {
  const _Welcome({required this.library, required this.title});
  final bool library;
  final String title;

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(left: BorderSide(color: SealColors.divider)),
        gradient: RadialGradient(
          radius: .85,
          colors: [Color(0xFF252B35), Color(0xFF14191F)],
        ),
      ),
      child: Column(
        children: [
          const Spacer(),
          SvgPicture.asset('assets/logo.svg', width: 136, height: 136),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: SealSpace.xl),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: SealSpace.xxl,
                  ),
                  child: SizedBox(
                    height: 40,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        title,
                        style: FluentTheme.of(context).typography.title,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: RepaintBoundary(
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: library ? 1 : 0),
                      duration: reduced
                          ? Duration.zero
                          : const Duration(milliseconds: 800),
                      curve: Curves.easeOut,
                      builder: (context, tint, _) =>
                          RepeatingAnimationBuilder<double>(
                            animatable: Tween(begin: 0, end: 2 * math.pi),
                            duration: const Duration(seconds: 16),
                            paused:
                                !library ||
                                reduced ||
                                ModalRoute.isCurrentOf(context) == false,
                            builder: (context, phase, _) =>
                                CustomPaint(painter: _Ripples(phase, tint)),
                          ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Ripples extends CustomPainter {
  const _Ripples(this.phase, this.tint);
  final double phase;
  final double tint;

  @override
  void paint(Canvas canvas, Size size) {
    final color = Color.lerp(
      const Color(0xFFBCC6D0),
      const Color(0xFF8DD4FF),
      tint,
    )!;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final height = size.height;
    final width = size.width;
    for (var line = 0; line < 18; line++) {
      final fraction = line / 17;
      final angle = phase + fraction * 2.4;
      final swell = math.sin(angle) * .1;
      final crest = math.cos(angle) * .16;
      final path = Path()
        ..moveTo(0, height * (.24 + fraction * .52 + swell))
        ..cubicTo(
          width * .36,
          height * (1.12 - fraction * .58 + crest),
          width * .62,
          height * (-.34 + fraction * .86 - swell),
          width,
          height * (.52 + fraction * .24 - crest),
        );
      stroke.color = color.withValues(
        alpha: (.14 + tint * .16) * (1 - fraction * .76),
      );
      canvas.drawPath(path, stroke);
    }
  }

  @override
  bool shouldRepaint(_Ripples oldDelegate) =>
      oldDelegate.phase != phase || oldDelegate.tint != tint;
}
