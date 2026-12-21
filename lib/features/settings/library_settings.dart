import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/emby/cached.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/net/network_format.dart';
import '../../core/storage/app_storage.dart';
import '../../core/storage/library_prefs.dart';
import '../../core/widgets/image_cache.dart';
import 'settings_widgets.dart';

class LibrarySettings extends StatelessWidget {
  const LibrarySettings({super.key});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    Map<int, String> lifetimes(List<int> days) => {
      for (final n in days) n: l.cacheDays(n),
      0: l.cacheForever,
    };
    return SettingsColumn(
      children: [
        SettingsSection(
          children: [Check(label: l.libraryRemember, pref: prefRememberTab)],
        ),
        SettingsSection(
          title: l.navHome,
          children: [
            Check(label: l.libraryHideViews, pref: prefHideLibraries),
            Check(label: l.libraryHideResume, pref: prefHideResume),
            Check(label: l.libraryHideHero, pref: prefHideHero),
          ],
        ),
        SettingsSection(
          title: l.libraryDetail,
          children: [
            PrefChoice(l.libraryTitle, prefDetailLogo, {
              true: l.libraryLogo,
              false: l.libraryText,
            }),
            PrefChoice(l.libraryBackdrop, prefSeriesArtwork, {
              false: l.libraryEpisode,
              true: l.librarySeries,
            }),
            Check(label: l.libraryChapters, pref: prefDetailChapters),
          ],
        ),
        SettingsSection(
          title: l.libraryArtwork,
          children: [
            Check(label: l.libraryRating, pref: prefShowRating),
            Check(label: l.libraryHideCount, pref: prefHideCount),
            PrefChoice(l.libraryQuality, prefImageQuality, {
              'low': l.qualityLow,
              'medium': l.qualityMedium,
              'high': l.qualityHigh,
              'original': l.qualityOriginal,
            }),
          ],
        ),
        SettingsSection(
          title: l.navSearch,
          children: [
            Check(
              label: l.searchSpecs,
              hint: l.searchSpecsHint,
              pref: prefSearchSpecs,
            ),
            Check(label: l.searchKeep, pref: prefSearchHistory),
          ],
        ),
        SettingsSection(
          title: l.settingsCache,
          children: [
            Check(
              label: l.cacheFirst,
              hint: l.cacheFirstHint,
              pref: prefCacheData,
            ),
            PrefChoice(l.cacheDataDays, prefCacheDays, lifetimes([1, 7, 30])),
            const _CacheUsage(images: false),
            PrefChoice(l.cacheImageDays, prefImageDays, lifetimes([7, 30, 90])),
            const _CacheUsage(images: true),
          ],
        ),
      ],
    );
  }
}

class _CacheUsage extends ConsumerStatefulWidget {
  const _CacheUsage({required this.images});
  final bool images;
  @override
  ConsumerState<_CacheUsage> createState() => _CacheUsageState();
}

class _CacheUsageState extends ConsumerState<_CacheUsage> {
  late Future<int> _size = _measure();
  Future<int> _measure() => widget.images
      ? imageCacheBytes(Directory(imageCacheDir))
      : dataCacheBytes(ref.read(cacheBoxProvider));

  Future<int> _clear() async {
    if (widget.images) {
      await imageCacheManager.emptyCache();
      PaintingBinding.instance.imageCache.clear();
      await imageCacheBytes(Directory(imageCacheDir), clear: true);
    } else {
      await ref.read(cacheBoxProvider).clear();
    }
    return mounted ? _measure() : 0;
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return FutureBuilder<int>(
      future: _size,
      builder: (context, result) => SettingsRow(
        label: widget.images ? l.cacheImages : l.cacheData,
        hint: result.hasError
            ? l.cacheFailed
            : result.hasData
            ? formatBytes(result.requireData)
            : '…',
        controlWidth: 160,
        child: Button(
          onPressed: result.connectionState == ConnectionState.waiting
              ? null
              : () => setState(() {
                  _size = _clear();
                }),
          child: Text(l.settingsClearCache),
        ),
      ),
    );
  }
}
