import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/net/tls_endpoint.dart';
import '../../core/servers/servers.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/cached_artwork.dart';
import '../../core/widgets/image_cache.dart';
import '../../core/widgets/media.dart' show MediaCard, SectionTitle;
import '../../core/widgets/section_rail.dart';
import '../../core/widgets/skeleton.dart';
import 'seerr_dialogs.dart';
import 'seerr_models.dart';
import 'seerr_providers.dart';
import 'seerr_watch.dart';
import 'seerr_widgets.dart';

/// Images on the configured Seerr origin share the server's network route.
/// External images carry no server headers and use the third-party route.
({String url, Map<String, String> headers})? seerrArtwork(
  Server server,
  String? path, {
  required bool cacheImages,
  bool avatar = false,
  bool backdrop = false,
}) {
  final base = server.seerrUrl;
  if (base.isEmpty || path == null || path.trim().isEmpty) return null;
  final uri = Uri.tryParse(path);
  if (uri == null || uri.hasFragment || uri.userInfo.isNotEmpty) return null;
  final relative = path.startsWith('/') ? path : '/$path';
  String url;
  if (avatar) {
    if (uri.hasScheme) {
      if (!{'http', 'https'}.contains(uri.scheme) || uri.host.isEmpty) {
        return null;
      }
      url = path;
    } else {
      if (uri.hasAuthority) return null;
      url = '$base$relative';
    }
  } else {
    if (uri.hasScheme ||
        uri.hasAuthority ||
        uri.hasQuery ||
        relative.contains('..')) {
      return null;
    }
    final origin = cacheImages
        ? '$base/imageproxy/tmdb'
        : 'https://image.tmdb.org';
    final size = backdrop ? 'w1280' : 'w500';
    url = '$origin/t/p/$size$relative';
  }
  final own = sameHttpOrigin(Uri.parse(base), Uri.parse(url));
  return (
    url: url,
    headers: {
      if (own) ...{
        imageServerOrigin: base,
        imageRouteOverride: server.routeOverride.name,
        if (server.proxyPrivate) imageProxyPrivate: '1',
        if (server.seerrIgnoreCertificateErrors) imageAllowBadCert: '1',
      },
    },
  );
}

class SeerrImage extends ConsumerWidget {
  const SeerrImage(
    this.path, {
    super.key,
    this.avatar = false,
    this.backdrop = false,
    this.fallbackIcon,
    this.fit = BoxFit.cover,
  });
  final String? path;
  final bool avatar, backdrop;
  final IconData? fallbackIcon;
  final BoxFit fit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final server = ref.watch(currentServerProvider);
    final cache = ref.watch(
      seerrSessionProvider.select((s) => s.value?.settings.cacheImages == true),
    );
    final source = server == null
        ? null
        : seerrArtwork(
            server,
            path,
            avatar: avatar,
            backdrop: backdrop,
            cacheImages: cache,
          );
    final fallback = ColoredBox(
      color: SealColors.surface,
      child: Center(
        child: backdrop
            ? null
            : Icon(
                fallbackIcon ??
                    (avatar ? FluentIcons.contact : FluentIcons.my_movies_t_v),
                color: SealColors.textFaint,
                size: avatar ? 12 : 26,
              ),
      ),
    );
    if (source == null) return fallback;
    return CachedArtwork(
      imageUrl: source.url,
      cacheKey: 'seerr/${server!.id}/${source.url}',
      httpHeaders: source.headers,
      fit: fit,
      fadeInDuration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : SealMotion.short,
      fallback: fallback,
    );
  }
}

class SeerrRail extends StatelessWidget {
  const SeerrRail({
    super.key,
    required this.title,
    required this.items,
    this.onRetry,
  });
  final String title;
  final List<SeerrMedia>? items;
  final VoidCallback? onRetry;
  static const _width = 148.0;

  @override
  Widget build(BuildContext context) {
    final rail = SectionRail(
      height: MediaCard.heightFor(context, _width) + SealSpace.lg,
      itemWidth: _width,
      padding: const EdgeInsets.only(bottom: SealSpace.lg),
      arrows: items == null ? RailArrows.none : RailArrows.onHover,
      itemCount:
          items?.length ??
          (MediaQuery.sizeOf(context).width / (_width + SealSpace.lg)).ceil(),
      itemBuilder: (context, index) =>
          items == null ? const _PosterSkeleton() : _Poster(items![index]),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(title, horizontalPadding: 0),
        if (onRetry != null) SeerrRetry(onRetry!),
        if (items?.isNotEmpty == true)
          rail
        else if (onRetry == null && items == null)
          SkeletonGroup(child: rail)
        else if (onRetry == null)
          Text(
            AppLocalizations.of(context).seerrNoTitles,
            style: const TextStyle(color: SealColors.textSecondary),
          ),
      ],
    );
  }
}

class SeerrPosterGrid extends StatelessWidget {
  const SeerrPosterGrid(this.items, {super.key, this.loadingRows = 2});
  final List<SeerrMedia>? items;
  final int loadingRows;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      const gap = SealSpace.lg;
      final columns = ((box.maxWidth + gap) / (148 + gap)).floor().clamp(2, 12);
      final width = ((box.maxWidth + gap) / columns - gap).clamp(0.0, 184.0);
      final height = MediaCard.heightFor(context, width, wall: true);
      final grid = Wrap(
        runSpacing: gap,
        spacing: gap,
        children: [
          for (var i = 0; i < (items?.length ?? columns * loadingRows); i++)
            SizedBox(
              width: width,
              height: height,
              child: items == null
                  ? const _PosterSkeleton(wall: true)
                  : _Poster(items![i], wall: true),
            ),
        ],
      );
      return items == null ? SkeletonGroup(child: grid) : grid;
    },
  );
}

class _PosterSkeleton extends StatelessWidget {
  const _PosterSkeleton({this.wall = false});
  final bool wall;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Expanded(
        child: SkeletonBox(
          width: double.infinity,
          height: double.infinity,
          borderRadius: SealRadius.md,
        ),
      ),
      SizedBox(
        height: MediaCard.textHeight(context, wall: wall),
        child: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: SealSpace.sm,
          children: [
            SizedBox.shrink(),
            SkeletonBox(width: 104, height: 12),
            SkeletonBox(width: 68, height: 8),
          ],
        ),
      ),
    ],
  );
}

class _Poster extends ConsumerWidget {
  const _Poster(this.media, {this.wall = false});
  final SeerrMedia media;
  final bool wall;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final session = ref.watch(seerrSessionProvider).requireValue;
    final permissions = session.user.permissions;
    final movie = media.type == SeerrType.movie;
    final canRequest =
        permissions.canRequest(media.type) &&
        (media.status.canRequest ||
            !movie && media.status == SeerrStatus.partial);
    final can4k =
        session.settings.supports4k(media.type) &&
        permissions.canRequest(media.type, is4k: true) &&
        media.status4k.canRequest;
    final label = media.canWatch
        ? l.seerrWatch
        : canRequest
        ? l.seerrRequest
        : can4k
        ? l.seerrRequest4k
        : l.seerrMore;
    void open() => openSeerrDetail(context, media);
    void act() {
      if (media.canWatch) {
        watchInSeal(context, ref, media);
      } else if (canRequest || can4k) {
        showSeerrRequest(context, ref, media, is4k: !canRequest);
      } else {
        open();
      }
    }

    // Fluent's compact desktop density would trim 2 px from each padding edge.
    final action = FluentTheme(
      data: FluentTheme.of(
        context,
      ).copyWith(visualDensity: VisualDensity.standard),
      child: FilledButton(
        onPressed: act,
        style: const ButtonStyle(
          padding: WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          ),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(6)),
            ),
          ),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            height: 19 / 12,
          ),
        ),
      ),
    );
    final title = seerrTitle(l, media);
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : SealMotion.short;
    return FocusTraversalGroup(
      policy: WidgetOrderTraversalPolicy(),
      child: HoverButton(
        onPressed: open,
        builder: (context, states) {
          final active = states.isHovered || states.isFocused;
          return FocusBorder(
            focused: states.isFocused,
            style: const FocusThemeData(
              borderRadius: BorderRadius.all(Radius.circular(SealRadius.md)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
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
                              : SealMotion.emphasis,
                          curve: Curves.easeOutCubic,
                          child: SeerrImage(media.posterPath),
                        ),
                        Positioned(
                          left: SealSpace.sm,
                          right: SealSpace.sm,
                          top: SealSpace.sm,
                          child: _PosterBadges(media),
                        ),
                        Positioned(
                          left: SealSpace.sm,
                          right: SealSpace.sm,
                          bottom: SealSpace.sm,
                          child: IgnorePointer(
                            ignoring: !active,
                            child: AnimatedOpacity(
                              opacity: active ? 1 : 0,
                              duration: duration,
                              child: ExcludeFocus(
                                excluding: !active,
                                child: action,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SizedBox(
                  height: MediaCard.textHeight(context, wall: wall),
                  child: Padding(
                    padding: const EdgeInsets.only(
                      top: SealSpace.sm,
                      left: 2,
                      right: 2,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Tooltip(
                          message: title,
                          child: Text(
                            title,
                            maxLines: wall ? 2 : 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: wall ? 15 : 13,
                              height: 1.4,
                              fontWeight: FontWeight.w500,
                              color: SealColors.textPrimary,
                            ),
                          ),
                        ),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                media.year,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  height: 1.4,
                                  color: SealColors.textSecondary,
                                ),
                              ),
                            ),
                            if (media.rating case final rating?
                                when rating > 0) ...[
                              const Icon(
                                FluentIcons.favorite_star_fill,
                                size: 11,
                                color: SealColors.ratingStar,
                              ),
                              const SizedBox(width: SealSpace.xs),
                              Text(
                                rating.toStringAsFixed(1),
                                style: const TextStyle(
                                  fontSize: 12,
                                  height: 1.4,
                                  color: SealColors.textPrimary,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _PosterBadges extends StatelessWidget {
  const _PosterBadges(this.media);
  final SeerrMedia media;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final movie = media.type == SeerrType.movie;
    final has4k = media.status4k != SeerrStatus.unknown;
    final status =
        !media.status.canWatch &&
            (media.status4k.canWatch || media.status == SeerrStatus.unknown)
        ? media.status4k
        : media.status;
    final icon = switch (status) {
      SeerrStatus.available => FluentIcons.check_mark,
      SeerrStatus.partial => FluentIcons.more,
      SeerrStatus.pending => FluentIcons.clock,
      SeerrStatus.processing => FluentIcons.download,
      _ => FluentIcons.clear,
    };
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.topLeft,
            child: Container(
              decoration: BoxDecoration(
                color: SealColors.glassTint,
                borderRadius: BorderRadius.circular(SealRadius.sm),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              child: Text(
                movie ? l.seerrMovie : l.seerrTv,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: SealColors.textPrimary,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
        Column(
          spacing: 5,
          children: [
            if (status != SeerrStatus.unknown)
              Tooltip(
                message: status.label(l),
                child: Container(
                  width: SealSpace.xl,
                  height: SealSpace.xl,
                  decoration: BoxDecoration(
                    color: status.color,
                    shape: BoxShape.circle,
                    border: Border.all(color: SealColors.glassBorder),
                  ),
                  child: Icon(icon, size: 12, color: SealColors.backgroundDeep),
                ),
              ),
            if (has4k)
              Tooltip(
                message: '4K · ${media.status4k.label(l)}',
                child: Container(
                  decoration: BoxDecoration(
                    color: SealColors.glassTint,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 1,
                  ),
                  child: const Text(
                    '4K',
                    style: TextStyle(
                      fontSize: 10,
                      color: SealColors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
