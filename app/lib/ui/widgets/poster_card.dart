/// Poster-forward cards and rating badges shared by the home, list and search
/// screens. A [PosterCard] renders one item's poster with an optional resume
/// progress bar and a "played" tick; tapping it routes to the right screen.
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/app_state.dart';
import '../../emby/emby_client.dart';
import '../../emby/models/base_item.dart';
import '../../l10n/app_localizations.dart';
import '../theme.dart';
import 'media_image.dart';

/// A small gold star + numeric community rating (e.g. ★ 8.4).
class RatingBadge extends StatelessWidget {
  const RatingBadge({super.key, required this.rating, this.compact = false});

  final double rating;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.star_rounded, color: context.seal.star, size: 16),
        const SizedBox(width: 2),
        Text(
          rating.toStringAsFixed(1),
          style: TextStyle(
            color:
                compact ? context.seal.textSecondary : context.seal.textPrimary,
            fontSize: compact ? SealType.label : SealType.body,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

/// A poster tile: image with rounded corners, a resume progress bar overlaid at
/// the bottom, an optional played tick, then the title and a subtitle line.
///
/// [aspectRatio] defaults to 2:3 (movie/series poster). Episodes in a row look
/// better at 16:9 — callers pass that in.
class PosterCard extends StatelessWidget {
  const PosterCard({
    super.key,
    required this.item,
    required this.client,
    required this.onTap,
    this.aspectRatio = 2 / 3,
    this.showParentTitle = false,
    this.serverLabel,
  });

  final BaseItem item;
  final EmbyClient client;
  final VoidCallback onTap;
  final double aspectRatio;

  /// When true, show the series name as the primary label (used in mixed rows
  /// like "Continue Watching" where episodes appear among movies).
  final bool showParentTitle;
  final String? serverLabel;

  @override
  Widget build(BuildContext context) {
    final showRating = context.select<AppState, bool>(
      (app) => app.preferences.showPosterRatings,
    );
    final wide = aspectRatio > 1;
    final imageUrl = client.primaryImageUrl(
      item,
      maxHeight: wide ? null : 480,
      maxWidth: wide ? 480 : null,
    );
    final progress = item.userData?.playedPercentage;
    final played = item.userData?.played ?? false;

    final title = showParentTitle && item.seriesName != null
        ? item.seriesName!
        : item.name;
    final subtitle = _subtitle();

    return InkWell(
      onTap: onTap,
      hoverColor: context.seal.surfaceHover,
      borderRadius: BorderRadius.circular(SealRadius.poster),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: aspectRatio,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(SealRadius.poster),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  MediaImage(
                    url: imageUrl,
                    headers: client.imageHeaders,
                    icon: wide
                        ? Icons.smart_display_outlined
                        : Icons.movie_outlined,
                  ),
                  if (serverLabel != null)
                    Positioned(
                      left: 6,
                      top: 6,
                      child: Container(
                        constraints: const BoxConstraints(maxWidth: 104),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xD91A171D),
                          borderRadius: BorderRadius.circular(SealRadius.chip),
                        ),
                        child: Text(
                          serverLabel!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: context.seal.textPrimary,
                            fontSize: SealType.micro,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  if (played)
                    Positioned(
                      top: 6,
                      right: 6,
                      child: Tooltip(
                        message: AppLocalizations.of(context).played,
                        child: Container(
                          decoration: BoxDecoration(
                            color: context.seal.accent,
                            shape: BoxShape.circle,
                          ),
                          padding: const EdgeInsets.all(2),
                          child: const Icon(Icons.check,
                              size: 14, color: Colors.white),
                        ),
                      ),
                    ),
                  if (showRating && item.communityRating != null)
                    Positioned(
                      right: 6,
                      bottom: progress != null && progress > 0 && progress < 100
                          ? 8
                          : 6,
                      child: Container(
                        key: ValueKey('poster-rating-${item.id}'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xD91A171D),
                          borderRadius: BorderRadius.circular(SealRadius.chip),
                        ),
                        child: RatingBadge(
                          rating: item.communityRating!,
                          compact: true,
                        ),
                      ),
                    ),
                  if (progress != null && progress > 0 && progress < 100)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: LinearProgressIndicator(
                        value: progress / 100.0,
                        minHeight: 3,
                        backgroundColor: Colors.black45,
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: SealSpace.sm),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: context.seal.textPrimary,
              fontSize: SealType.body,
              fontWeight: FontWeight.w500,
            ),
          ),
          if (subtitle != null)
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: context.seal.textFaint,
                fontSize: SealType.caption,
              ),
            ),
        ],
      ),
    );
  }

  /// Secondary line under the title: episode code for episodes, year otherwise.
  String? _subtitle() {
    if (item.type == 'Episode') {
      final s = item.parentIndexNumber;
      final e = item.indexNumber;
      if (s != null && e != null) {
        return 'S${s.toString().padLeft(2, '0')}E${e.toString().padLeft(2, '0')}'
            '${showParentTitle ? '' : ' · ${item.name}'}';
      }
      return item.name;
    }
    if (item.productionYear != null) return '${item.productionYear}';
    return null;
  }
}
