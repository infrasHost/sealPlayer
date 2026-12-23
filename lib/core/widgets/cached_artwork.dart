import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../net/network_profile.dart';
import '../net/proxy.dart';
import 'image_cache.dart';

/// Keeps decoded artwork stable across route changes. Only a failed request
/// subscribes to network recovery, until it retries or leaves the tree.
class CachedArtwork extends ConsumerStatefulWidget {
  CachedArtwork({
    required this.imageUrl,
    required this.httpHeaders,
    required this.cacheKey,
    required this.fit,
    required this.fadeInDuration,
    required this.fallback,
    this.placeholder,
    this.alignment = Alignment.center,
    this.memCacheWidth,
    this.fadeOutDuration = Duration.zero,
    this.onError,
    this.onRetry,
  }) : super(key: ValueKey((cacheKey, memCacheWidth)));

  final String imageUrl, cacheKey;
  final Map<String, String> httpHeaders;
  final BoxFit fit;
  final Alignment alignment;
  final int? memCacheWidth;
  final Duration fadeInDuration, fadeOutDuration;
  final Widget fallback;
  final Widget? placeholder;
  final VoidCallback? onError, onRetry;

  @override
  ConsumerState<CachedArtwork> createState() => _CachedArtworkState();
}

class _CachedArtworkState extends ConsumerState<CachedArtwork> {
  StreamSubscription<void>? _core;
  StreamSubscription<NetworkProfile>? _routes;
  int _attempt = 0;
  bool _retrying = false;

  void _failed() {
    if (_core != null) return;
    widget.onError?.call();
    _core = coreChanges.listen((_) {
      if (coreReady) _retry();
    });
    _routes = routeChanges.listen((profile) {
      final route = widget.httpHeaders[imageRouteOverride];
      final mode = route == null
          ? profile.resolve(profile.others)
          : profile.serverMode(NetworkRoute.values.byName(route));
      if (mode == NetworkMode.subscription) _retry();
    });
  }

  @override
  void didUpdateWidget(CachedArtwork oldWidget) {
    super.didUpdateWidget(oldWidget);
    // CachedNetworkImageProvider compares cache keys, ignoring URL and headers.
    if (_core != null &&
        (oldWidget.imageUrl != widget.imageUrl ||
            !mapEquals(oldWidget.httpHeaders, widget.httpHeaders))) {
      _retry();
    }
  }

  Future<void> _retry() async {
    if (_retrying || widget.httpHeaders[imageCacheOnly] == '1') return;
    _retrying = true;
    final cache = ref.read(imageCacheManagerProvider);
    final provider = ResizeImage.resizeIfNeeded(
      widget.memCacheWidth,
      null,
      CachedNetworkImageProvider(widget.imageUrl, cacheKey: widget.cacheKey),
    );
    final key = await provider.obtainKey(ImageConfiguration.empty);
    if (!mounted) return;
    // Another view of this artwork may already have recovered.
    final memory = PaintingBinding.instance.imageCache;
    final status = memory.statusForKey(key);
    if (!status.keepAlive && !status.pending) {
      memory.evict(key);
      try {
        await cache.removeFile(widget.cacheKey);
      } on Object {
        // A missing file or unreadable cache index must not block recovery.
      }
    }
    if (!mounted) return;
    _stopListening();
    setState(() {
      _retrying = false;
      _attempt++;
    });
    widget.onRetry?.call();
  }

  void _stopListening() {
    unawaited(_core?.cancel());
    unawaited(_routes?.cancel());
    _core = null;
    _routes = null;
  }

  @override
  void dispose() {
    _stopListening();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CachedNetworkImage(
    key: ValueKey(_attempt),
    imageUrl: widget.imageUrl,
    cacheKey: widget.cacheKey,
    cacheManager: ref.watch(imageCacheManagerProvider),
    httpHeaders: widget.httpHeaders,
    memCacheWidth: widget.memCacheWidth,
    fit: widget.fit,
    alignment: widget.alignment,
    fadeInDuration: widget.fadeInDuration,
    fadeOutDuration: widget.fadeOutDuration,
    placeholder: (_, _) => widget.placeholder ?? widget.fallback,
    errorWidget: (_, _, _) {
      _failed();
      return widget.fallback;
    },
  );
}
