import 'package:fluent_ui/fluent_ui.dart';

import '../theme/tokens.dart';
import 'skeleton.dart';

/// The loading rail uses the same fixed cover width as its content. A clipped
/// partial last card hints that the loaded rail can be scrolled horizontally.
class SkeletonRail extends StatelessWidget {
  const SkeletonRail({
    super.key,
    this.width = 148,
    this.aspectRatio = 2 / 3,
    this.coverOnly = false,
  });
  final double width, aspectRatio;
  final bool coverOnly;
  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topLeft,
    child: SkeletonGroup(
      child: LayoutBuilder(
        builder: (context, box) => SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.symmetric(
            horizontal: SealSpace.browseInset(MediaQuery.sizeOf(context).width),
          ),
          child: Row(
            spacing: SealSpace.lg,
            children: [
              for (
                var i = 0;
                i < (box.maxWidth / (width + SealSpace.lg)).ceil();
                i++
              )
                if (coverOnly)
                  SkeletonBox(
                    width: width,
                    height: width / aspectRatio,
                    borderRadius: 8,
                  )
                else
                  SkeletonCard(width: width, aspectRatio: aspectRatio),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Short, read-only rows for text results and metadata while fetching.
class SkeletonLines extends StatelessWidget {
  const SkeletonLines({super.key});
  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topLeft,
    child: SkeletonGroup(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          spacing: 10,
          children: [
            for (final width in const [200.0, 310.0, 244.0])
              SkeletonBox(width: width, height: 12),
          ],
        ),
      ),
    ),
  );
}
