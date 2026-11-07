library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app/app_state.dart';
import '../app/server_profile.dart';
import '../l10n/app_localizations.dart';
import 'theme.dart';
import 'widgets/adaptive_state_view.dart';
import 'widgets/page_header.dart';
import 'widgets/scoped_media_grid.dart';

class FavoritesScreen extends StatefulWidget {
  const FavoritesScreen({super.key});

  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen> {
  FavoriteCategory _category = FavoriteCategory.all;
  late Future<MultiServerItems> _future = _load();

  Future<MultiServerItems> _load() =>
      context.read<AppState>().loadFavorites(category: _category);

  void _select(FavoriteCategory category) {
    if (category == _category) return;
    setState(() {
      _category = category;
      _future = _load();
    });
  }

  String _label(AppLocalizations l10n, FavoriteCategory category) =>
      switch (category) {
        FavoriteCategory.all => l10n.all,
        FavoriteCategory.movies => l10n.favoriteMovies,
        FavoriteCategory.series => l10n.favoriteSeries,
        FavoriteCategory.episodes => l10n.favoriteEpisodes,
        FavoriteCategory.collections => l10n.favoriteCollections,
        FavoriteCategory.people => l10n.favoritePeople,
        FavoriteCategory.channels => l10n.favoriteChannels,
        FavoriteCategory.videos => l10n.favoriteVideos,
      };

  Future<void> _refresh() async {
    final future = _load();
    setState(() {
      _future = future;
    });
    await future;
  }

  Future<void> _open(ScopedMediaItem item) async {
    await openScopedMedia(context, item);
    if (mounted) await _refresh();
  }

  void _clearFavoriteFilter() {
    if (_category == FavoriteCategory.all) return;
    _select(FavoriteCategory.all);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return FutureBuilder<MultiServerItems>(
      future: _future,
      builder: (context, snapshot) {
        final data = snapshot.data;
        return Column(
          children: [
            PageHeader(
              title: l10n.favorites,
              subtitle: data == null
                  ? l10n.loading
                  : '${data.items.length} ${l10n.items}',
              actions: [
                IconButton(
                  tooltip: l10n.retry,
                  onPressed: _refresh,
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ],
            ),
            // Category chips (reference groups favourites by kind).
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 28),
                children: [
                  for (final category in FavoriteCategory.values)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        key: ValueKey('favorites-${category.name}'),
                        label: Text(_label(l10n, category)),
                        selected: category == _category,
                        checkmarkColor: context.seal.onAccent,
                        onSelected: (_) => _select(category),
                      ),
                    ),
                ],
              ),
            ),
            if (data?.hasPartialFailure == true)
              PartialResultBanner(message: l10n.partialFailure),
            if (data?.hasStaleData == true)
              PartialResultBanner(
                message: l10n.staleCacheNotice,
                warning: true,
              ),
            Expanded(child: _body(snapshot, l10n)),
          ],
        );
      },
    );
  }

  Widget _body(
    AsyncSnapshot<MultiServerItems> snapshot,
    AppLocalizations l10n,
  ) {
    if (snapshot.connectionState != ConnectionState.done &&
        snapshot.data == null) {
      return const MediaGridSkeleton();
    }
    if (snapshot.hasError && snapshot.data == null) {
      return AdaptiveStateView(
        icon: Icons.cloud_off_outlined,
        title: l10n.errorTitle,
        message: l10n.errorGeneric,
        actionLabel: l10n.retry,
        onAction: _refresh,
        details: snapshot.error.toString(),
        detailsLabel: l10n.errorDetails,
      );
    }
    final favoriteFilterActive = _category != FavoriteCategory.all;
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ScopedMediaGrid(
        items: snapshot.data?.items ?? const [],
        onTap: _open,
        empty: AdaptiveStateView(
          icon: Icons.favorite_border_rounded,
          title: l10n.noContent,
          actionLabel: favoriteFilterActive
              ? l10n.emptyClearFilters
              : l10n.retry,
          onAction: favoriteFilterActive ? _clearFavoriteFilter : _refresh,
        ),
      ),
    );
  }
}
