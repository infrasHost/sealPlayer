/// A horizontally-scrolling row of [PosterCard]s under a section header, plus
/// the header widget itself. Used to build the home screen's "Continue
/// Watching", "Next Up" and "Recently Added" rows.
library;

import 'package:flutter/material.dart';

import '../../emby/emby_client.dart';
import '../../emby/models/base_item.dart';
import '../../l10n/app_localizations.dart';
import '../theme.dart';
import 'adaptive_horizontal_scroller.dart';
import 'poster_card.dart';

/// A section title with an optional "See all" action on the right.
class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, this.onSeeAll});

  final String title;
  final VoidCallback? onSeeAll;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        SealSpace.xl,
        SealSpace.lg,
        SealSpace.lg,
        SealSpace.sm,
      ),
      child: Row(
        children: [
          Text(
            title,
            style: TextStyle(
              color: context.seal.textPrimary,
              fontSize: SealType.section,
              fontWeight: FontWeight.w700,
            ),
          ),
          const Spacer(),
          if (onSeeAll != null)
            TextButton(
              onPressed: onSeeAll,
              style: TextButton.styleFrom(
                foregroundColor: context.seal.textSecondary,
              ),
              child: Text(l10n.viewAll),
            ),
        ],
      ),
    );
  }
}

/// A horizontal, poster-forward row. [wide] switches from 2:3 posters (movies /
/// series) to 16:9 thumbnails (episodes, "Continue Watching").
class MediaRow extends StatelessWidget {
  const MediaRow({
    super.key,
    required this.title,
    required this.items,
    required this.client,
    required this.onTapItem,
    this.wide = false,
    this.showParentTitle = false,
    this.onSeeAll,
  });

  final String title;
  final List<BaseItem> items;
  final EmbyClient client;
  final void Function(BaseItem item) onTapItem;
  final bool wide;
  final bool showParentTitle;
  final VoidCallback? onSeeAll;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();

    // Card height drives the row height; width follows from the aspect ratio.
    final posterHeight = wide ? 128.0 : 210.0;
    final aspectRatio = wide ? 16 / 9 : 2 / 3;
    final cardWidth = posterHeight * aspectRatio;
    // Extra room under the poster for the title + subtitle lines.
    final rowHeight = posterHeight + 44;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(title: title, onSeeAll: onSeeAll),
        SizedBox(
          height: rowHeight,
          child: AdaptiveHorizontalScroller(
            builder: (context, controller) => ListView.separated(
              controller: controller,
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: SealSpace.xl),
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(width: SealSpace.md),
              itemBuilder: (context, i) {
                final item = items[i];
                return SizedBox(
                  width: cardWidth,
                  child: PosterCard(
                    item: item,
                    client: client,
                    aspectRatio: aspectRatio,
                    showParentTitle: showParentTitle,
                    onTap: () => onTapItem(item),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}
