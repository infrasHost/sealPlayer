import 'package:cached_network_image/cached_network_image.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/net/tls_endpoint.dart';
import '../../core/servers/servers.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/image_cache.dart';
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
    this.fit = BoxFit.cover,
  });
  final String? path;
  final bool avatar, backdrop;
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
    final fallback = DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF30374A), SeerrColors.card2],
        ),
      ),
      child: Center(
        child: backdrop
            ? null
            : Icon(
                avatar ? FluentIcons.contact : FluentIcons.my_movies_t_v,
                color: SeerrColors.faint,
                size: avatar ? 12 : 26,
              ),
      ),
    );
    if (source == null) return fallback;
    return CachedNetworkImage(
      imageUrl: source.url,
      cacheManager: imageCacheManager,
      cacheKey: 'seerr/${server!.id}/${source.url}',
      httpHeaders: source.headers,
      fit: fit,
      fadeInDuration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : SealMotion.short,
      fadeOutDuration: Duration.zero,
      placeholder: (_, _) => fallback,
      errorWidget: (_, _, _) => fallback,
    );
  }
}

class SeerrRail extends StatelessWidget {
  const SeerrRail({super.key, required this.title, required this.items});
  final String title;
  final List<SeerrMedia> items;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 6,
    children: [
      Text(
        title,
        style: const TextStyle(
          color: SealColors.textPrimary,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
      ),
      LayoutBuilder(
        builder: (context, box) {
          final width = _posterWidth(box.maxWidth);
          return SectionRail(
            height: width * 1.5 + _captionHeight(context) + 4,
            itemWidth: width,
            separator: 12,
            padding: const EdgeInsets.only(top: 4),
            arrows: RailArrows.onHover,
            itemCount: items.length,
            itemBuilder: (context, index) =>
                SizedBox(width: width, child: _Poster(items[index])),
          );
        },
      ),
    ],
  );
}

double _posterWidth(double available) {
  final columns = ((available + 12) / 164).round().clamp(1, 12);
  return ((available + 12) / columns - 12).clamp(0, 196);
}

double _captionHeight(BuildContext context) =>
    23 + MediaQuery.textScalerOf(context).scale(25) * 1.4;

class SeerrPosterGrid extends StatelessWidget {
  const SeerrPosterGrid(this.items, {super.key, this.loadingRows = 2});
  final List<SeerrMedia>? items;
  final int loadingRows;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final width = _posterWidth(box.maxWidth);
      final count = ((box.maxWidth + 12) / (width + 12)).round();
      final loading = items == null;
      final grid = Wrap(
        runSpacing: 14,
        spacing: 12,
        children: [
          for (var i = 0; i < (items?.length ?? count * loadingRows); i++)
            SizedBox(
              width: width,
              height: width * 1.5 + _captionHeight(context),
              child: loading ? SkeletonCard(width: width) : _Poster(items![i]),
            ),
        ],
      );
      return loading ? SkeletonGroup(child: grid) : grid;
    },
  );
}

class _Poster extends ConsumerWidget {
  const _Poster(this.media);
  final SeerrMedia media;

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

    final title = seerrTitle(l, media);
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : SealMotion.short;
    return HoverButton(
      onPressed: open,
      builder: (context, states) {
        final active = states.isHovered || states.isFocused;
        return AnimatedContainer(
          duration: duration,
          curve: Curves.easeOut,
          transform: Matrix4.translationValues(0, active ? -2 : 0, 0),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: SeerrColors.card2,
            border: Border.all(
              color: states.isFocused
                  ? SealColors.accent
                  : active
                  ? const Color(0x47FFFFFF)
                  : SeerrColors.hairline,
            ),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    SeerrImage(media.posterPath),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color(0x54000000),
                            Colors.transparent,
                            Colors.transparent,
                            Color(0xA6080B11),
                          ],
                          stops: [0, .26, .62, 1],
                        ),
                      ),
                    ),
                    Positioned(
                      left: 7,
                      right: 7,
                      top: 7,
                      child: _PosterBadges(media),
                    ),
                    Positioned(
                      left: 7,
                      right: 7,
                      bottom: 7,
                      child: IgnorePointer(
                        ignoring: !active,
                        child: AnimatedOpacity(
                          opacity: active ? 1 : 0,
                          duration: duration,
                          child: ExcludeFocus(
                            excluding: !active,
                            child: SeerrButton(label: label, onPressed: act),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                height: _captionHeight(context) - 2,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 7,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Tooltip(
                        message: title,
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            height: 1.4,
                            fontWeight: FontWeight.w600,
                            color: SealColors.textPrimary,
                          ),
                        ),
                      ),
                      DefaultTextStyle(
                        style: DefaultTextStyle.of(context).style.copyWith(
                          fontSize: 12,
                          height: 1.4,
                          color: SeerrColors.faint,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                media.year,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (media.rating case final double rating
                                when rating > 0) ...[
                              const Icon(
                                FluentIcons.favorite_star_fill,
                                size: 11,
                                color: SealColors.ratingStar,
                              ),
                              const SizedBox(width: 4),
                              Text(rating.toStringAsFixed(1)),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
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
                color: const Color(0xD9111827),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: (movie ? SeerrColors.info : SeerrColors.purple)
                      .withValues(alpha: .48),
                ),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              child: Text(
                movie ? l.seerrMovie : l.seerrTv,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: movie
                      ? const Color(0xFFBFD9FF)
                      : const Color(0xFFD9CCFF),
                  fontSize: 10,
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
                  width: 21,
                  height: 21,
                  decoration: BoxDecoration(
                    color: status.color,
                    shape: BoxShape.circle,
                    border: Border.all(color: const Color(0xCCFFFFFF)),
                  ),
                  child: Icon(icon, size: 11, color: SeerrColors.card2),
                ),
              ),
            if (has4k)
              Tooltip(
                message: '4K · ${media.status4k.label(l)}',
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xDC111827),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: SeerrColors.warn),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 1,
                  ),
                  child: const Text(
                    '4K',
                    style: TextStyle(
                      fontSize: 10,
                      color: Color(0xFFFFD57A),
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
