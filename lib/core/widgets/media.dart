// Shared building blocks for every browsing page: images, cards, rows, and load states.
import 'dart:async';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/servers/server_actions.dart';
import '../../features/servers/server_editor.dart';
import '../emby/emby_client.dart';
import '../emby/models/base_item.dart';
import '../emby/models/media_stream.dart';
import '../l10n/app_localizations.dart';
import '../log/app_log.dart';
import '../router/router.dart';
import '../router/window_chrome.dart';
import '../servers/servers.dart';
import '../servers/account_scope.dart';
import '../storage/library_prefs.dart';
import '../theme/tokens.dart';
import 'cached_artwork.dart';
import 'image_cache.dart';
import 'section_rail.dart';
import 'skeleton.dart';
import 'content_placeholder.dart';

/// An image of an Emby item, cached on disk. Shows [icon] when the item has no such image.
class EmbyImage extends ConsumerWidget {
  const EmbyImage({
    super.key,
    required this.itemId,
    required this.tag,
    this.type = 'Primary',
    this.width = 400,
    this.icon = FluentIcons.video,
    this.alignment = Alignment.center,
    this.fit = BoxFit.cover,
    this.fallback,
    this.placeholder,
    this.onError,
    this.onRetry,
  });

  final String? itemId;
  final String? tag;
  final String type;

  /// Requested pixel width; the server scales the image down to it.
  final int width;
  final IconData icon;
  final Alignment alignment;
  final BoxFit fit;

  /// Shown instead of [icon] when the image cannot be loaded.
  final Widget? fallback;

  /// Shown while loading; a plain surface by default.
  final Widget? placeholder;

  /// Called when the image fails, so a caller can swap to its own fallback.
  final VoidCallback? onError;

  /// Called when the failed image starts loading again.
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final client = ref.watch(embyProvider);
    final fallbackWidget =
        fallback ??
        ColoredBox(
          color: SealColors.surfaceHigh,
          child: Center(
            child: Icon(icon, size: 28, color: SealColors.textFaint),
          ),
        );
    if (client == null || itemId == null || tag == null) {
      onError?.call();
      return fallbackWidget;
    }
    final quality = ref.watch(prefImageQuality.provider);
    final provider = _provider(
      ref,
      client,
      ref.watch(currentServerProvider)?.id,
      quality,
    );
    return CachedArtwork(
      imageUrl: provider.url,
      httpHeaders: provider.headers!,
      cacheKey: provider.cacheKey!,
      fit: fit,
      alignment: alignment,
      memCacheWidth: _imageSize(quality).width ?? width,
      fadeInDuration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 180),
      placeholder:
          placeholder ??
          const SkeletonBox(
            width: double.infinity,
            height: double.infinity,
            borderRadius: 0,
          ),
      fallback: fallbackWidget,
      onError: onError,
      onRetry: onRetry,
    );
  }

  ({int? width, int? quality}) _imageSize(String preset) => switch (preset) {
    'original' => (width: null, quality: null),
    'low' => (width: (width * .5).ceil(), quality: 55),
    'medium' => (width: (width * .75).ceil(), quality: 75),
    _ => (width: width, quality: 90),
  };

  CachedNetworkImageProvider _provider(
    WidgetRef ref,
    EmbyClient client,
    String? serverId,
    String preset,
  ) {
    final size = _imageSize(preset);
    final key = '$serverId/$itemId/$type/$tag/$width';
    return CachedNetworkImageProvider(
      client.imageUrl(
        itemId!,
        type,
        tag: tag,
        maxWidth: size.width,
        quality: size.quality,
      ),
      headers: {
        ...client.imageHeaders,
        imageServerOrigin: client.serverUrl,
        if (_cacheOnly(client, serverId)) imageCacheOnly: '1',
        imageRouteOverride: client.routeOverride.name,
        if (client.ignoreCertificateErrors) imageAllowBadCert: '1',
        if (client.proxyPrivate) imageProxyPrivate: '1',
      },
      cacheManager: ref.read(imageCacheManagerProvider),
      cacheKey: preset == 'high' ? key : '$key/$preset',
    );
  }

  factory EmbyImage.card(BaseItem item, {bool wide = false, Widget? fallback}) {
    if (wide && item.type != 'Episode') {
      final thumb = item.imageTags['Thumb'];
      if (thumb != null) {
        return EmbyImage(
          itemId: item.id,
          tag: thumb,
          type: 'Thumb',
          width: 480,
          fallback: fallback,
        );
      }
      if (item.hasBackdrop) {
        return EmbyImage(
          itemId: item.id,
          tag: item.backdropImageTag,
          type: 'Backdrop',
          width: 480,
          fallback: fallback,
        );
      }
    }
    final inherited =
        !item.hasPrimaryImage && item.seriesPrimaryImageTag != null;
    return EmbyImage(
      itemId: inherited ? item.seriesId : item.id,
      tag: inherited ? item.seriesPrimaryImageTag : item.primaryImageTag,
      width: wide ? 480 : 400,
      fallback: fallback,
      icon: item.type == 'Person' ? FluentIcons.contact : FluentIcons.video,
    );
  }
}

const _artworkBatchSize = 24;

bool _cacheOnly(EmbyClient client, String? serverId) =>
    serverId != null &&
    client.credentials.userId.isNotEmpty &&
    !client.credentials.isAuthenticated;

Iterable<BaseItem> episodeArtworkBatch(
  List<BaseItem> episodes,
  String? currentId,
) {
  final center = episodes.indexWhere((episode) => episode.id == currentId);
  if (center <= 0) return episodes.take(_artworkBatchSize);
  final batch = [episodes[center]];
  for (
    var distance = 1;
    batch.length < _artworkBatchSize && batch.length < episodes.length;
    distance++
  ) {
    if (center + distance < episodes.length) {
      batch.add(episodes[center + distance]);
    }
    if (center >= distance) batch.add(episodes[center - distance]);
  }
  return batch.take(_artworkBatchSize);
}

void warmEmbyImages(
  WidgetRef ref,
  Iterable<EmbyImage> images, {
  bool decode = false,
  bool Function()? isCurrent,
}) {
  final server = ref.read(currentServerProvider);
  if (server?.disableImagePreload == true) return;
  final client = ref.read(embyProvider);
  if (client == null || _cacheOnly(client, server?.id)) return;
  final context = ref.context;
  WidgetsBinding.instance.addPostFrameCallback((_) async {
    if (!context.mounted || ref.read(embyProvider) != client) return;
    late final preset = ref.read(prefImageQuality.provider);
    late final serverId = ref.read(currentServerProvider)?.id;
    for (final image in images.take(_artworkBatchSize)) {
      if (image.itemId == null || image.tag == null) continue;
      if (!context.mounted ||
          ref.read(embyProvider) != client ||
          ref.read(currentServerProvider)?.disableImagePreload == true ||
          isCurrent?.call() == false) {
        return;
      }
      final provider = image._provider(ref, client, serverId, preset);
      if (decode) {
        unawaited(
          precacheImage(
            ResizeImage(
              provider,
              width: image._imageSize(preset).width ?? image.width,
            ),
            context,
            onError: (_, _) {},
          ),
        );
      } else {
        try {
          await provider.cacheManager!.getSingleFile(
            provider.url,
            key: provider.cacheKey!,
            headers: provider.headers!,
          );
        } on Object {
          continue;
        }
      }
    }
  });
}

void warmMediaCards(
  WidgetRef ref,
  Iterable<BaseItem> items, {
  bool wide = false,
  bool Function()? isCurrent,
}) {
  if (items.isNotEmpty) {
    warmEmbyImages(
      ref,
      items.map((item) => EmbyImage.card(item, wide: wide)),
      isCurrent: isCurrent,
    );
  }
}

/// Opens the page that fits [item]'s type.
void openItem(BuildContext context, BaseItem item) {
  switch (item.type) {
    case 'Person':
      context.pushMedia(listPath(title: item.name, personId: item.id));
    case 'BoxSet' || 'Folder' || 'CollectionFolder' || 'UserView':
      context.pushMedia(
        listPath(
          title: item.name,
          parentId: item.id,
          collectionType: item.collectionType,
        ),
      );
    default:
      // The card is the detail page's fallback while it loads, or if it cannot.
      context.pushMedia(itemPath(item.id), extra: item);
  }
}

String episodeCode(BaseItem item) {
  final season = item.parentIndexNumber, episode = item.indexNumber;
  if (episode == null) return '';
  return season == null ? 'E$episode' : 'S$season:E$episode';
}

String videoBadge(BaseItem item) {
  final stream = item.mediaStreams
      .followedBy(item.mediaSources.expand((s) => s.mediaStreams))
      .where((stream) => stream.isVideo)
      .firstOrNull;
  return stream == null ? '' : videoStreamBadge(stream);
}

String videoStreamBadge(MediaStream stream) {
  final range = [
    stream.videoRange,
    stream.videoType,
    stream.extendedVideoType,
    stream.extendedVideoSubType,
    stream.displayTitle,
  ].whereType<String>().join(' ').toUpperCase();
  return [
    if (stream.height case final height? when height > 0)
      '${height}p'
    else if ((stream.width ?? 0) >= 3840)
      '4K',
    if ((stream.dvProfile?.isNotEmpty ?? false) ||
        RegExp(r'DOLBY\s*VISION|DOVI|\bDV\b').hasMatch(range))
      'Dolby Vision'
    else if (range.contains('HDR'))
      'HDR'
    else if (range.contains('HLG'))
      'HLG',
  ].join(' · ');
}

/// A poster with its title. [wide] uses a 16:9 still, for rows of things to resume.
class MediaCard extends ConsumerWidget {
  const MediaCard({
    super.key,
    required this.item,
    this.wide = false,
    this.wall = false,
    this.episodeOverview = false,
    this.showSpecs = false,
    this.onPressed,
  });

  final BaseItem item;
  final bool wide;
  final bool wall;
  final bool episodeOverview;
  final bool showSpecs;
  final VoidCallback? onPressed;

  static const _lineHeight = 1.4;

  static double textHeight(
    BuildContext context, {
    bool wall = false,
    bool episodeOverview = false,
  }) {
    final scaler = MediaQuery.textScalerOf(context);
    double line(double size) =>
        (scaler.scale(size) * _lineHeight).ceilToDouble();
    final title = wall ? 2 * line(15) : line(13);
    final subtitle = (episodeOverview ? 2 : 1) * line(12);
    final minimum = wall
        ? 68.0
        : episodeOverview
        ? 88.0
        : 46.0;
    return math.max(minimum, SealSpace.sm + title + subtitle);
  }

  /// Height of a card that is [width] wide.
  static double heightFor(
    BuildContext context,
    double width, {
    bool wide = false,
    bool wall = false,
    bool episodeOverview = false,
  }) =>
      width / (wide ? 16 / 9 : 2 / 3) +
      textHeight(context, wall: wall, episodeOverview: episodeOverview);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final specs = showSpecs ? videoBadge(item) : '';
    final rating = item.communityRating;
    final showRating = rating != null && ref.watch(prefShowRating.provider);
    final isEpisode = item.type == 'Episode';
    final code = isEpisode ? episodeCode(item) : '';
    final title = isEpisode && wide && !episodeOverview
        ? (item.seriesName ?? item.name)
        : item.name;
    final subtitle = switch (item.type) {
      'Episode' when episodeOverview => item.overview?.trim() ?? '',
      'Episode' when wide => '$code ${item.name}'.trim(),
      'Episode' => code,
      'Person' => '',
      _ => item.productionYear?.toString() ?? '',
    };
    final image = EmbyImage.card(item, wide: wide);
    final data = item.userData;
    final progress = (data?.playedPercentage ?? 0) / 100;
    final showCount =
        (data?.unplayedItemCount ?? 0) > 0 &&
        !ref.watch(prefHideCount.provider);
    return HoverButton(
      onPressed: onPressed ?? () => openItem(context, item),
      builder: (context, states) => FocusBorder(
        focused: states.isFocused,
        style: const FocusThemeData(
          borderRadius: BorderRadius.all(Radius.circular(SealRadius.md)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(SealRadius.md),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    AnimatedScale(
                      scale: states.isHovered ? 1.04 : 1,
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      child: image,
                    ),
                    if (specs.isNotEmpty || episodeOverview && code.isNotEmpty)
                      Positioned(
                        right: 40,
                        top: SealSpace.sm,
                        left: SealSpace.sm,
                        child: Align(
                          alignment: Alignment.topLeft,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: SealSpace.sm,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: SealColors.scrim,
                              borderRadius: BorderRadius.circular(
                                SealRadius.sm,
                              ),
                            ),
                            child: Text(
                              specs.isNotEmpty ? specs : code,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: SealColors.textPrimary,
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (data?.played ?? false)
                      Positioned(
                        top: SealSpace.sm,
                        right: SealSpace.sm,
                        child: _Badge(
                          label: AppLocalizations.of(context).filterPlayed,
                          child: const Icon(FluentIcons.check_mark, size: 10),
                        ),
                      )
                    else if (showCount)
                      Positioned(
                        top: SealSpace.sm,
                        right: SealSpace.sm,
                        child: _Badge(
                          label: AppLocalizations.of(
                            context,
                          ).unwatchedCount(data!.unplayedItemCount!),
                          child: Text(
                            '${data.unplayedItemCount!.clamp(0, 999)}',
                            textScaler: TextScaler.noScaling,
                            maxLines: 1,
                          ),
                        ),
                      ),
                    if (showRating)
                      Positioned(
                        right: SealSpace.sm,
                        bottom: SealSpace.sm,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: const Color(0xCC101318),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            child: Text.rich(
                              TextSpan(
                                children: [
                                  const TextSpan(
                                    text: '★',
                                    style: TextStyle(
                                      color: SealColors.ratingStar,
                                    ),
                                  ),
                                  TextSpan(
                                    text: ' ${rating.toStringAsFixed(1)}',
                                  ),
                                ],
                              ),
                              textScaler: TextScaler.noScaling,
                              style: const TextStyle(
                                fontSize: 12,
                                color: SealColors.textPrimary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (progress > 0 && progress < 1)
                      Align(
                        alignment: Alignment.bottomLeft,
                        child: FractionallySizedBox(
                          widthFactor: progress,
                          child: const ColoredBox(
                            color: SealColors.accent,
                            child: SizedBox(height: 3, width: double.infinity),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            SizedBox(
              height: textHeight(
                context,
                wall: wall,
                episodeOverview: episodeOverview,
              ),
              child: Padding(
                padding: const EdgeInsets.only(
                  top: SealSpace.sm,
                  left: 2,
                  right: 2,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: wall ? 2 : 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: wall ? 15 : 13,
                        height: _lineHeight,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (subtitle.isNotEmpty)
                      Text(
                        subtitle,
                        maxLines: episodeOverview ? 2 : 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          height: _lineHeight,
                          color: SealColors.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Circle marker for the played tick and unplayed count, on the shared glass.
class _Badge extends StatelessWidget {
  const _Badge({required this.child, required this.label});
  final String label;
  final Widget child;

  static const double size = SealSpace.xl;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: Semantics(
      label: label,
      excludeSemantics: true,
      child: WindowGlass(
        radius: size / 2,
        child: Center(
          child: DefaultTextStyle.merge(
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: SealColors.textPrimary,
            ),
            child: IconTheme.merge(
              data: const IconThemeData(color: SealColors.textPrimary),
              child: child,
            ),
          ),
        ),
      ),
    ),
  );
}

/// Page padding shared by headers, rows and grids.
const pageInset = SealSpace.xl;

class SectionTitle extends StatelessWidget {
  const SectionTitle(
    this.text, {
    super.key,
    this.onSeeAll,
    this.onOpen,
    this.horizontalPadding,
  });
  final String text;
  final VoidCallback? onSeeAll, onOpen;
  final double? horizontalPadding;

  static const _vertical = EdgeInsets.only(
    top: SealSpace.xxl,
    bottom: SealSpace.md,
  );

  static double singleLineHeight(BuildContext context) {
    final style = FluentTheme.of(context).typography.subtitle!;
    return _vertical.vertical +
        MediaQuery.textScalerOf(context).scale(style.fontSize!) * style.height!;
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding:
        _vertical +
        EdgeInsets.symmetric(
          horizontal:
              horizontalPadding ??
              SealSpace.browseInset(MediaQuery.sizeOf(context).width),
        ),
    child: Row(
      children: [
        Expanded(
          child: onOpen == null
              ? Text(text, style: FluentTheme.of(context).typography.subtitle)
              : Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: HoverButton(
                    onPressed: onOpen,
                    builder: (context, states) => FocusBorder(
                      focused: states.isFocused,
                      style: const FocusThemeData(
                        borderRadius: BorderRadius.all(
                          Radius.circular(SealRadius.md),
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          spacing: 6,
                          children: [
                            Flexible(
                              child: Text(
                                text,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: FluentTheme.of(
                                  context,
                                ).typography.subtitle,
                              ),
                            ),
                            Icon(
                              FluentIcons.chevron_right,
                              size: 14,
                              color: states.isHovered
                                  ? SealColors.accent
                                  : SealColors.textSecondary,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
        ),
        if (onSeeAll != null)
          HyperlinkButton(
            onPressed: onSeeAll,
            child: Text(AppLocalizations.of(context).seeAll),
          ),
      ],
    ),
  );
}

/// A titled, horizontally scrolling row of cards. Renders nothing when [items] is empty.
class MediaRow extends StatelessWidget {
  static const wideWidth = 264.0;
  static const wideCoverHeight = wideWidth * 9 / 16;

  const MediaRow({
    super.key,
    required this.title,
    required this.items,
    this.wide = false,
    this.episodeOverview = false,
    this.showSpecs = false,
    this.onOpen,
    this.pager = false,
    this.pagerAlways = false,
  });

  final String title;
  final List<BaseItem> items;
  final bool wide;
  final bool episodeOverview;
  final bool showSpecs;
  final VoidCallback? onOpen;

  /// Overlay left/right page buttons instead of the bar underneath (the home page).
  final bool pager;

  /// Keep the page buttons up while a side can scroll, not only on hover or focus.
  final bool pagerAlways;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final width = wide ? wideWidth : 148.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(title, onOpen: onOpen),
        SectionRail(
          // Room below the cards, so the arrows and card text never crowd the next row.
          height:
              MediaCard.heightFor(
                context,
                width,
                wide: wide,
                episodeOverview: episodeOverview,
              ) +
              SealSpace.lg,
          itemWidth: width,
          itemCount: items.length,
          arrows: pager
              ? (pagerAlways ? RailArrows.always : RailArrows.onHover)
              : RailArrows.none,
          itemBuilder: (context, index) => SizedBox(
            width: width,
            child: MediaCard(
              item: items[index],
              showSpecs: showSpecs,
              wide: wide,
              episodeOverview: episodeOverview,
            ),
          ),
        ),
      ],
    );
  }
}

/// Columns and card height for a poster grid that is [width] wide.
SliverGridDelegateWithFixedCrossAxisCount posterGridDelegate(
  BuildContext context,
  double width, {
  bool wall = false,
}) {
  final columns =
      ((width - pageInset * 2 + SealSpace.lg) /
              ((wall ? 184 : 148) + SealSpace.lg))
          .floor()
          .clamp(2, 12);
  final cardWidth =
      (width - pageInset * 2 - SealSpace.lg * (columns - 1)) / columns;
  return SliverGridDelegateWithFixedCrossAxisCount(
    crossAxisCount: columns,
    crossAxisSpacing: SealSpace.lg,
    mainAxisSpacing: SealSpace.lg,
    mainAxisExtent: MediaCard.heightFor(context, cardWidth, wall: wall),
  );
}

/// Library walls and live channels sit on the shell's full-window artwork.
class BrowseDrilldown extends StatelessWidget {
  const BrowseDrilldown({super.key, required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      MediaDetailBar(title: title, onBack: context.backOrHome),
      Expanded(child: child),
    ],
  );
}

class MediaDetailBar extends StatelessWidget {
  const MediaDetailBar({
    super.key,
    this.title,
    this.center,
    required this.onBack,
  });
  final Widget? center;
  final String? title;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => WindowChromeBar(
    leading: BackButton(onPressed: onBack),
    center: center,
    title: title == null
        ? null
        : Text(
            title!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: FluentTheme.of(context).typography.subtitle,
          ),
    trailing: WindowRoundButton(
      label: AppLocalizations.of(context).navSearch,
      onPressed: () => context.push('/search'),
      child: const Icon(FluentIcons.search, size: 16),
    ),
  );
}

/// Page title with a back button when there is somewhere to go back to.
class SealHeader extends StatelessWidget {
  const SealHeader({
    super.key,
    required this.title,
    this.trailing,
    this.windowBar = false,
  });
  final String title;
  final Widget? trailing;
  final bool windowBar;

  @override
  Widget build(BuildContext context) {
    final back = context.canPop() ? BackButton(onPressed: context.pop) : null;
    final text = Text(title, maxLines: 1, overflow: TextOverflow.ellipsis);
    if (windowBar && WindowChromeScope.maybeOf(context) != null) {
      final wrap = trailing != null && MediaQuery.sizeOf(context).width < 500;
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          WindowChromeBar(
            leading: back,
            title: DefaultTextStyle.merge(
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
              child: text,
            ),
            trailing: wrap ? null : trailing,
          ),
          if (wrap)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: trailing,
            ),
        ],
      );
    }
    final leading = back == null
        ? null
        : Padding(
            padding: const EdgeInsets.only(right: SealSpace.sm),
            child: back,
          );
    return Padding(
      padding: EdgeInsetsDirectional.only(
        bottom: 18,
        start: leading == null ? pageInset : 0,
      ),
      child: Row(
        children: [
          ?leading,
          Expanded(
            child: DefaultTextStyle.merge(
              style: FluentTheme.of(context).typography.title,
              child: text,
            ),
          ),
          const SizedBox(width: pageInset),
          if (trailing != null) ...[
            Flexible(
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 160),
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: trailing,
                ),
              ),
            ),
            const SizedBox(width: pageInset),
          ],
        ],
      ),
    );
  }
}

/// Back arrow with a tooltip; also used on top of artwork.
class BackButton extends StatelessWidget {
  const BackButton({super.key, required this.onPressed});
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => WindowRoundButton(
    label: AppLocalizations.of(context).back,
    onPressed: onPressed,
    child: const Icon(FluentIcons.back, size: 16),
  );
}

class LoadingView extends StatelessWidget {
  const LoadingView({super.key, this.wide = false});
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final width = wide ? MediaRow.wideWidth : 148.0;
    return SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(),
      child: SizedBox(
        height: MediaCard.heightFor(context, width, wide: wide) + SealSpace.lg,
        child: SkeletonRail(width: width, aspectRatio: wide ? 16 / 9 : 2 / 3),
      ),
    );
  }
}

class EmptyView extends StatelessWidget {
  const EmptyView({
    super.key,
    required this.message,
    this.icon = FluentIcons.video,
  });
  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: pageInset),
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: SealSpace.md,
        children: [
          Icon(icon, size: 32, color: SealColors.textFaint),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: SealColors.textSecondary),
          ),
        ],
      ),
    ),
  );
}

/// What went wrong, in the user's words, with the way out.
String describeError(AppLocalizations l10n, Object error) {
  if (error is AccountUnavailableException) return l10n.accountUnavailable;
  if (error is EmbyApiException) {
    if (error.badCertificate) return l10n.errorCertificate;
    return switch (error.statusCode) {
      401 => l10n.errorUnauthorized,
      403 => l10n.errorForbidden,
      null => l10n.errorUnreachable,
      final code => l10n.errorServer(code),
    };
  }
  return AppLog.redactSecrets('$error');
}

class ErrorView extends ConsumerWidget {
  const ErrorView({super.key, required this.error, this.onRetry, this.action});
  final Object error;
  final VoidCallback? onRetry;
  final Widget? action;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    if (action == null && needsSignIn(error)) {
      final server = ref.watch(currentServerProvider);
      if (server != null) {
        return AccountSignInNotice(server: server, error: error);
      }
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: pageInset),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: SealSpace.md,
            children: [
              const Icon(
                FluentIcons.plug_disconnected,
                size: 32,
                color: SealColors.textFaint,
              ),
              Text(describeError(l10n, error), textAlign: TextAlign.center),
              Wrap(
                alignment: WrapAlignment.center,
                runSpacing: SealSpace.sm,
                spacing: SealSpace.sm,
                children: [
                  ?action,
                  if (onRetry != null)
                    FilledButton(onPressed: onRetry, child: Text(l10n.retry)),
                  Button(
                    onPressed: () {
                      final server = ref.read(currentServerProvider);
                      if (server != null) manageServerRoutes(context, server);
                    },
                    child: Text(l10n.switchRoute),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Renders an item list that may be showing cached data while it refreshes.
class AsyncItems extends ConsumerStatefulWidget {
  const AsyncItems({
    super.key,
    required this.value,
    required this.onRetry,
    required this.builder,
    this.artwork,
    this.placeholder = const LoadingView(),
  });
  final Widget placeholder;
  final AsyncValue<List<BaseItem>> value;
  final VoidCallback onRetry;
  final Widget Function(List<BaseItem> items) builder;
  final EmbyImage Function(BaseItem item)? artwork;

  @override
  ConsumerState<AsyncItems> createState() => _AsyncItemsState();
}

class _AsyncItemsState extends ConsumerState<AsyncItems> {
  @override
  void initState() {
    super.initState();
    _warmImages();
  }

  @override
  void didUpdateWidget(AsyncItems oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value.value != oldWidget.value.value) _warmImages();
  }

  void _warmImages() {
    final items = widget.value.value;
    if (items == null || items.isEmpty) return;
    final artwork =
        widget.artwork ??
        (item) => EmbyImage.card(item, wide: item.type == 'Episode');
    warmEmbyImages(
      ref,
      items.map(artwork),
      isCurrent: () => widget.value.value == items,
    );
  }

  @override
  Widget build(BuildContext context) {
    final value = widget.value;
    // Cached data stays up when the refresh fails.
    if (value.hasValue) {
      return ContentReveal(child: widget.builder(value.requireValue));
    }
    if (value.hasError) {
      return ErrorView(error: value.error!, onRetry: widget.onRetry);
    }
    return widget.placeholder;
  }
}
