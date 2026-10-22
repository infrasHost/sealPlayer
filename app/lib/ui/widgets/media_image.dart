/// Reusable authenticated artwork with a persistent token-free disk cache.
library;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/app_state.dart';
import '../../app/image_cache.dart';
import '../theme.dart';

class MediaImage extends StatelessWidget {
  const MediaImage({
    super.key,
    required this.url,
    this.headers = const {},
    this.fit = BoxFit.cover,
    this.icon = Icons.movie_outlined,
    this.alignment = Alignment.center,
  });

  final String? url;
  final Map<String, String> headers;
  final BoxFit fit;
  final IconData icon;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    final preferences = context.watch<AppState?>()?.preferences;
    final placeholder = ColoredBox(
      color: context.seal.surfaceHigh,
      child: Center(
        child: Icon(icon, color: context.seal.textFaint, size: 32),
      ),
    );
    final imageUrl = url;
    if (imageUrl == null || imageUrl.isEmpty) return placeholder;

    if (preferences?.imageCacheEnabled == false) {
      return Image.network(
        imageUrl,
        headers: headers,
        fit: fit,
        alignment: alignment,
        gaplessPlayback: true,
        loadingBuilder: (context, child, progress) =>
            progress == null ? child : placeholder,
        errorBuilder: (_, __, ___) => placeholder,
      );
    }

    return CachedNetworkImage(
      imageUrl: imageUrl,
      httpHeaders: headers,
      cacheManager: SealImageCache.forDays(preferences?.imageCacheDays ?? 30),
      fit: fit,
      alignment: alignment,
      fadeInDuration: const Duration(milliseconds: 180),
      placeholder: (_, __) => placeholder,
      errorWidget: (_, __, ___) => placeholder,
    );
  }
}
