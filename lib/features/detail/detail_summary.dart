import 'package:fluent_ui/fluent_ui.dart';

import '../../core/emby/models/base_item.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/media.dart';
import 'detail_page.dart' show HeroHeader;

/// Use the same authenticated image for the clear hero and its blurred continuation.
Widget detailArtwork(BaseItem item, {bool preferSeries = false}) {
  if (item.type == 'Episode') {
    final parentId = item.parentBackdropItemId ?? item.seriesId;
    final hasStill = item.hasBackdrop || item.hasPrimaryImage;
    if (parentId != null && (preferSeries || !hasStill)) {
      return EmbyImage(
        itemId: parentId,
        tag: '',
        type: 'Backdrop',
        width: 1920,
        alignment: Alignment.topCenter,
        placeholder: const ColoredBox(color: SealColors.backgroundDeep),
        fallback: hasStill
            ? detailArtwork(item)
            : const ColoredBox(color: SealColors.backgroundDeep),
      );
    }
    if (!item.hasBackdrop && item.hasPrimaryImage) {
      return EmbyImage(
        itemId: item.id,
        tag: item.primaryImageTag,
        width: 1920,
        alignment: Alignment.topCenter,
        placeholder: const ColoredBox(color: SealColors.backgroundDeep),
      );
    }
  }
  final inherited = !item.hasBackdrop && item.parentBackdropItemId != null;
  final wide = item.hasBackdrop || inherited;
  final seriesPoster =
      !wide && !item.hasPrimaryImage && item.seriesPrimaryImageTag != null;
  return EmbyImage(
    itemId: inherited
        ? item.parentBackdropItemId
        : seriesPoster
        ? item.seriesId
        : item.id,
    tag: inherited
        ? ''
        : wide
        ? item.backdropImageTag
        : seriesPoster
        ? item.seriesPrimaryImageTag
        : item.primaryImageTag,
    type: wide ? 'Backdrop' : 'Primary',
    width: wide ? 1920 : 640,
    alignment: Alignment.topCenter,
    placeholder: const ColoredBox(color: SealColors.backgroundDeep),
    fallback: const ColoredBox(color: SealColors.backgroundDeep),
  );
}

/// The summary can grow past the artwork at narrow widths or large text scales.
class DetailSummary extends StatelessWidget {
  const DetailSummary({
    super.key,
    required this.item,
    this.preferSeries = false,
    required this.identity,
    required this.information,
  });
  final BaseItem item;
  final Widget identity, information;
  final bool preferSeries;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final split = box.maxWidth >= 720;
      final inset = split ? (box.maxWidth * .035).clamp(28.0, 64.0) : pageInset;
      final viewportHeight = MediaQuery.sizeOf(context).height;
      final height = (viewportHeight * (viewportHeight < 800 ? .68 : .83))
          .clamp(400.0, 750.0);
      final compact = viewportHeight < 800;
      return Stack(
        children: [
          Positioned.fill(
            child: HeroHeader(
              height: height,
              backdrop: detailArtwork(item, preferSeries: preferSeries),
              child: const SizedBox.shrink(),
            ),
          ),
          Container(
            alignment: Alignment.bottomLeft,
            constraints: BoxConstraints(minHeight: height),
            padding: EdgeInsets.fromLTRB(
              inset,
              compact
                  ? 72
                  : split
                  ? 96
                  : 104,
              inset,
              compact ? 16 : 28,
            ),
            child: split
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    spacing: 30,
                    children: [
                      SizedBox(
                        width: (box.maxWidth * .28).clamp(236.0, 350.0),
                        child: identity,
                      ),
                      Expanded(child: information),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    spacing: 20,
                    children: [identity, information],
                  ),
          ),
        ],
      );
    },
  );
}
