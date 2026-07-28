library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app/app_state.dart';
import '../app/server_profile.dart';
import '../l10n/app_localizations.dart';
import 'theme.dart';
import 'widgets/page_header.dart';
import 'widgets/scoped_media_grid.dart';

class FavoritesScreen extends StatefulWidget {
  const FavoritesScreen({super.key});

  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen> {
  late Future<MultiServerItems> _future = _load();

  Future<MultiServerItems> _load() => context.read<AppState>().loadFavorites();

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
      return const Center(child: CircularProgressIndicator());
    }
    if (snapshot.hasError && snapshot.data == null) {
      return Center(
        child: Text(
          '${l10n.loadingFailed}: ${snapshot.error}',
          style: const TextStyle(color: SealColors.textSecondary),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ScopedMediaGrid(
        items: snapshot.data?.items ?? const [],
        onTap: _open,
        empty: ListView(
          children: [
            const SizedBox(height: 180),
            Center(
              child: Text(
                l10n.noContent,
                style: const TextStyle(color: SealColors.textSecondary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
