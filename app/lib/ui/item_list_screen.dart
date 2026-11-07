/// Browses the items inside a library view or folder as a poster grid.
///
/// Movies open their detail screen; series route to [SeriesScreen] (season /
/// episode navigation). Series are never expanded to a flat episode list here.
library;

import 'live_channel_screen.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app/app_state.dart';
import '../app/server_profile.dart';
import '../emby/models/base_item.dart';
import '../l10n/app_localizations.dart';
import 'detail_screen.dart';
import 'series_screen.dart';
import 'theme.dart';
import 'widgets/adaptive_state_view.dart';
import 'widgets/poster_card.dart';

class ItemListScreen extends StatefulWidget {
  const ItemListScreen({
    super.key,
    required this.parent,
    this.serverId,
  });

  /// The library view or folder whose children we list.
  final BaseItem parent;
  final String? serverId;

  @override
  State<ItemListScreen> createState() => _ItemListScreenState();
}

class _ItemListScreenState extends State<ItemListScreen> {
  late final String _serverId;
  late final ServerSession _session;
  late Future<List<BaseItem>> _future;

  @override
  void initState() {
    super.initState();
    final app = context.read<AppState>();
    _serverId = widget.serverId ?? app.activeServerId ?? '';
    _session = app.sessionFor(_serverId)!;
    _future = _load();
  }

  Future<List<BaseItem>> _load() async {
    final client = _session.client;
    if (client == null) throw StateError('server unavailable');
    final isPerson = widget.parent.type == 'Person';
    final res = await client.getItems(
      parentId: isPerson ? null : widget.parent.id,
      personIds: isPerson ? widget.parent.id : null,
      recursive: isPerson ||
          widget.parent.collectionType == 'movies' ||
          widget.parent.collectionType == 'tvshows' ||
          widget.parent.collectionType == 'homevideos',
      includeItemTypes: isPerson
          ? const ['Movie', 'Series', 'Episode', 'Video']
          : switch (widget.parent.collectionType) {
              'movies' => const ['Movie'],
              'tvshows' => const ['Series'],
              'homevideos' => const ['Video'],
              _ => null,
            },
    );
    return res.items;
  }

  void _refresh() {
    setState(() => _future = _load());
  }

  void _open(BaseItem item) {
    final Widget page = switch (item.type) {
      'TvChannel' => LiveChannelScreen(item: item, serverId: _serverId),
      'Series' => SeriesScreen(series: item, serverId: _serverId),
      'Person' ||
      'BoxSet' ||
      'Folder' ||
      'CollectionFolder' =>
        ItemListScreen(parent: item, serverId: _serverId),
      _ when item.isFolder => ItemListScreen(parent: item, serverId: _serverId),
      _ => DetailScreen(item: item, serverId: _serverId),
    };
    final route = MaterialPageRoute<void>(builder: (_) => page);
    Navigator.of(context).push(route);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final client = _session.client;
    if (client == null) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.parent.name)),
        body: AdaptiveStateView(
          icon: Icons.lock_outline,
          title: l10n.reauthRequired,
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(widget.parent.name)),
      body: FutureBuilder<List<BaseItem>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const MediaGridSkeleton();
          }
          if (snap.hasError) {
            return AdaptiveStateView(
              icon: Icons.cloud_off_outlined,
              title: l10n.errorTitle,
              message: l10n.errorGeneric,
              actionLabel: l10n.retry,
              onAction: _refresh,
              details: snap.error.toString(),
              detailsLabel: l10n.errorDetails,
            );
          }
          final items = snap.data ?? const [];
          if (items.isEmpty) {
            return AdaptiveStateView(
              icon: Icons.video_library_outlined,
              title: l10n.noContent,
              actionLabel: l10n.retry,
              onAction: _refresh,
            );
          }
          return GridView.builder(
            padding: const EdgeInsets.all(SealSpace.xl),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 160,
              childAspectRatio: (2 / 3) / 1.22,
              crossAxisSpacing: SealSpace.md,
              mainAxisSpacing: SealSpace.lg,
            ),
            itemCount: items.length,
            itemBuilder: (context, i) => PosterCard(
              item: items[i],
              client: client,
              onTap: () => _open(items[i]),
            ),
          );
        },
      ),
    );
  }
}
