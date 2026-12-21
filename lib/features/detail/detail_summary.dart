import 'package:fluent_ui/fluent_ui.dart';

import '../../core/emby/models/base_item.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/media.dart';
import 'detail_page.dart' show HeroHeader;

/// Use the same authenticated image for the clear hero and its blurred continuation.
Widget detailArtwork(BaseItem item, {bool preferSeries = false}) {
  const background = ColoredBox(color: SealColors.backgroundDeep);
  EmbyImage image(
    String? id,
    String? tag, {
    bool backdrop = false,
    int width = 1920,
    Widget fallback = background,
  }) => EmbyImage(
    itemId: id,
    tag: tag,
    type: backdrop ? 'Backdrop' : 'Primary',
    width: width,
    alignment: Alignment.topCenter,
    placeholder: background,
    fallback: fallback,
  );

  if (item.type == 'Episode') {
    final parent = item.parentBackdropItemId ?? item.seriesId;
    Widget series(Widget fallback) => parent == null
        ? fallback
        : image(parent, '', backdrop: true, fallback: fallback);
    Widget episode(Widget fallback) {
      final still = item.hasPrimaryImage
          ? image(item.id, item.primaryImageTag, fallback: fallback)
          : fallback;
      return item.hasBackdrop
          ? image(
              item.id,
              item.backdropImageTag,
              backdrop: true,
              fallback: still,
            )
          : still;
    }

    final poster = item.seriesPrimaryImageTag == null
        ? background
        : image(item.seriesId, item.seriesPrimaryImageTag, width: 640);
    return preferSeries ? series(episode(poster)) : episode(series(poster));
  }
  if (item.hasBackdrop) {
    return image(item.id, item.backdropImageTag, backdrop: true);
  }
  if (item.parentBackdropItemId != null) {
    return image(item.parentBackdropItemId, '', backdrop: true);
  }
  if (!item.hasPrimaryImage && item.seriesPrimaryImageTag != null) {
    return image(item.seriesId, item.seriesPrimaryImageTag, width: 640);
  }
  return image(item.id, item.primaryImageTag, width: 640);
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
