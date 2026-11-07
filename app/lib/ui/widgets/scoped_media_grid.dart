library;

import '../live_channel_screen.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/app_state.dart';
import '../../app/server_profile.dart';
import '../../l10n/app_localizations.dart';
import '../detail_screen.dart';
import '../item_list_screen.dart';
import '../series_screen.dart';
import '../theme.dart';
import 'poster_card.dart';

Future<void> openScopedMedia(
  BuildContext context,
  ScopedMediaItem scoped,
) {
  final item = scoped.item;
  final page = switch (item.type) {
    'TvChannel' =>
      LiveChannelScreen(item: item, serverId: scoped.serverId),
    'Series' => SeriesScreen(series: item, serverId: scoped.serverId),
    'Person' ||
    'BoxSet' ||
    'Folder' ||
    'CollectionFolder' =>
      ItemListScreen(parent: item, serverId: scoped.serverId),
    _ when item.isFolder =>
      ItemListScreen(parent: item, serverId: scoped.serverId),
    _ => DetailScreen(item: item, serverId: scoped.serverId),
  };
  return Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => page),
  );
}

class ScopedMediaGrid extends StatelessWidget {
  const ScopedMediaGrid({
    super.key,
    required this.items,
    this.showServerBadge = true,
    this.padding = const EdgeInsets.fromLTRB(28, 12, 28, 36),
    this.posterWidth = 164,
    this.onTap,
    this.empty,
    this.controller,
  });

  final List<ScopedMediaItem> items;
  final bool showServerBadge;
  final EdgeInsets padding;
  final double posterWidth;
  final ValueChanged<ScopedMediaItem>? onTap;
  final Widget? empty;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return empty ??
          Center(
            child: Text(
              AppLocalizations.of(context).noContent,
              style: TextStyle(color: context.seal.textSecondary),
            ),
          );
    }
    final app = context.watch<AppState>();
    return GridView.builder(
      controller: controller,
      padding: padding,
      gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: posterWidth,
        childAspectRatio: (2 / 3) / 1.22,
        crossAxisSpacing: SealSpace.lg,
        mainAxisSpacing: SealSpace.xl,
      ),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final scoped = items[index];
        final session = app.sessionFor(scoped.serverId);
        final client = session?.client;
        if (client == null) return const SizedBox.shrink();
        return PosterCard(
          key: ValueKey(scoped.key),
          item: scoped.item,
          client: client,
          serverLabel: showServerBadge ? session!.profile.displayName : null,
          onTap: () => (onTap ?? (value) => openScopedMedia(context, value))(
            scoped,
          ),
        );
      },
    );
  }
}
