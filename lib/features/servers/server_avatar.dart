import 'package:cached_network_image/cached_network_image.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/servers/servers.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/image_cache.dart';

class ServerAvatar extends ConsumerWidget {
  const ServerAvatar({super.key, required this.server, required this.size});

  final Server server;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final product = server.productName.toLowerCase();
    final fallback = ColoredBox(
      color: SealColors.surfaceHigh,
      child: Center(
        child: product.contains('jellyfin')
            ? SvgPicture.string(_jellyfin, width: size * .76)
            : product.contains('emby')
            ? SvgPicture.string(_emby, width: size * .82)
            : Icon(
                FluentIcons.server,
                size: size * .55,
                color: SealColors.textSecondary,
              ),
      ),
    );
    final signedIn = ref.watch(
      tokensProvider.select((tokens) => tokens[server.id]?.isNotEmpty == true),
    );
    final client = signedIn
        ? ref.watch(accountClientProvider(server.id))
        : null;
    final tag = server.primaryImageTag;
    return SizedBox.square(
      dimension: size,
      child: ClipOval(
        child: client == null
            ? fallback
            : CachedNetworkImage(
                key: ValueKey(server.id),
                imageUrl: client.userImageUrl(tag: tag),
                httpHeaders: {
                  ...client.imageHeaders,
                  imageServerOrigin: client.serverUrl,
                  imageRouteOverride: client.routeOverride.name,
                  if (client.ignoreCertificateErrors) imageAllowBadCert: '1',
                  if (client.proxyPrivate) imageProxyPrivate: '1',
                },
                cacheManager: imageCacheManager,
                cacheKey: '${server.id}/avatar/${tag ?? ''}',
                memCacheWidth: 96,
                fit: BoxFit.cover,
                fadeInDuration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 150),
                placeholder: (_, _) => fallback,
                errorWidget: (_, _, _) => fallback,
              ),
      ),
    );
  }
}

const _emby = '''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 32 32">
<path fill="#57B53E" d="M16 1 31 16 16 31 1 16Z"/>
<path fill="#439832" d="M1 16H31L16 31Z"/>
<path fill="white" d="M13 10 23 16 13 22Z"/>
</svg>''';

const _jellyfin =
    '''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 32 32">
<defs><linearGradient id="g" x1="0%" y1="100%" x2="100%" y2="0%"><stop stop-color="#AA5CC3"/><stop offset="1" stop-color="#00A4DC"/></linearGradient></defs>
<path fill="url(#g)" fill-rule="evenodd" d="M14 3 Q16 0 18 3 Q26 14 30 26 Q31 29 28 29 H4 Q1 29 2 26 Q6 14 14 3Z M16 8 Q10 16 7 25 H25 Q22 16 16 8Z M16 14 L20 22 H12Z"/>
</svg>''';
