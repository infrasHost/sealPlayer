import 'package:fluent_ui/fluent_ui.dart';

import '../../core/emby/models/base_item.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/media.dart';
import 'detail_page.dart' show HeroHeader;

/// The artwork has a fixed fade; summary text and controls can grow below it.
class DetailSummary extends StatelessWidget {
  const DetailSummary({
    super.key,
    required this.item,
    required this.summary,
    required this.onBack,
  });

  final BaseItem item;
  final Widget summary;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final episode = item.type == 'Episode';
    final useSeriesPoster =
        episode && !item.hasPrimaryImage && item.seriesPrimaryImageTag != null;
    final poster = Container(
      width: 168,
      height: 252,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: SealColors.surfaceHigh,
        borderRadius: BorderRadius.circular(SealRadius.md),
        border: Border.all(color: SealColors.divider),
        boxShadow: const [
          BoxShadow(
            color: Color(0x66000000),
            blurRadius: 18,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: EmbyImage(
        itemId: useSeriesPoster ? item.seriesId : item.id,
        tag: useSeriesPoster
            ? item.seriesPrimaryImageTag
            : item.primaryImageTag,
      ),
    );
    final backdrop = item.hasBackdrop || item.parentBackdropItemId != null
        ? EmbyImage(
            itemId: item.hasBackdrop ? item.id : item.parentBackdropItemId,
            tag: item.hasBackdrop ? item.backdropImageTag : '',
            type: 'Backdrop',
            width: 1920,
            alignment: Alignment.topCenter,
            fallback: const ColoredBox(color: SealColors.backgroundDeep),
          )
        : const ColoredBox(color: SealColors.backgroundDeep);
    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < 760;
        final height = narrow
            ? 260.0
            : (MediaQuery.sizeOf(context).height * .48).clamp(300.0, 440.0);
        return Stack(
          children: [
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: HeroHeader(
                height: height,
                backdrop: backdrop,
                child: const SizedBox.shrink(),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                pageInset,
                height - 170,
                pageInset,
                SealSpace.sm,
              ),
              child: narrow
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: SealSpace.lg,
                      children: [poster, summary],
                    )
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      spacing: SealSpace.xl,
                      children: [
                        poster,
                        Expanded(child: summary),
                      ],
                    ),
            ),
            Positioned(
              top: SealSpace.lg,
              left: SealSpace.lg,
              child: BackButton(onPressed: onBack),
            ),
          ],
        );
      },
    );
  }
}
