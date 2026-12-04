// A full-window blurred artwork under a scrim, painted once and cached as a layer.
import 'dart:ui' as ui;

import 'package:fluent_ui/fluent_ui.dart';

/// Blurs [artwork] behind the page. Pass an [artworkKey] that changes with the
/// artwork so the switch fades; reduced motion makes it instant. A [blur] of
/// zero skips the filter. The scrim paints over the result, or pass null for none.
class FilmBackdrop extends StatelessWidget {
  const FilmBackdrop({
    super.key,
    required this.artwork,
    this.artworkKey,
    this.blur = 34,
    this.scrim = const Color(0xB4101318),
  });

  final Widget artwork;
  final Key? artworkKey;
  final double blur;
  final Color? scrim;

  @override
  Widget build(BuildContext context) {
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 450);
    final image = blur <= 0
        ? artwork
        : ImageFiltered(
            imageFilter: ui.ImageFilter.blur(
              sigmaX: blur,
              sigmaY: blur,
              tileMode: ui.TileMode.clamp,
            ),
            child: artwork,
          );
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: ClipRect(
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Only the artwork fades; the scrim stays put.
              AnimatedSwitcher(
                duration: duration,
                child: SizedBox.expand(key: artworkKey, child: image),
              ),
              if (scrim != null) ColoredBox(color: scrim!),
            ],
          ),
        ),
      ),
    );
  }
}
