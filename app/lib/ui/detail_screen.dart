/// Movie and episode detail page with source/track preparation, chapters,
/// optimistic user-state updates and server-scoped playback.
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app/app_state.dart';
import '../app/server_profile.dart';
import '../emby/emby_client.dart';
import '../emby/models/base_item.dart';
import '../emby/models/media_source_info.dart';
import '../l10n/app_localizations.dart';
import '../player/prepared_playback.dart';
import 'formatters.dart';
import 'theme.dart';
import 'widgets/adaptive_horizontal_scroller.dart';
import 'widgets/media_image.dart';
import 'widgets/poster_card.dart';

class DetailScreen extends StatefulWidget {
  const DetailScreen({super.key, required this.item, this.serverId});

  final BaseItem item;
  final String? serverId;

  @override
  State<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends State<DetailScreen> {
  late final String _serverId;
  late BaseItem _item = widget.item;
  PreparedPlayback? _prepared;
  PlaybackSelection? _selection;
  List<BaseItem> _similar = const [];
  bool _loading = true;
  bool _launching = false;
  bool _updatingFavorite = false;
  bool _updatingPlayed = false;
  late bool _favorite = widget.item.userData?.isFavorite ?? false;
  late bool _played = widget.item.userData?.played ?? false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    final app = context.read<AppState>();
    _serverId = widget.serverId ?? app.activeServerId ?? '';
    _load();
  }

  ServerSession? _session(AppState app) => app.sessionFor(_serverId);

  Future<void> _load() async {
    final app = context.read<AppState>();
    final session = _session(app);
    final client = session?.client;
    if (client == null) {
      setState(() {
        _loading = false;
        _error = StateError('server unavailable');
      });
      return;
    }
    BaseItem item = _item;
    Object? detailError;
    try {
      item = await client.getItem(widget.item.id);
    } catch (error) {
      detailError = error;
    }

    PreparedPlayback? prepared;
    final service = session!.playback;
    if (service != null) {
      try {
        prepared = await service.prepare(item);
      } catch (error) {
        detailError ??= error;
      }
    }

    List<BaseItem> similar = const [];
    try {
      similar = (await client.getSimilar(item.id, limit: 20)).items;
    } catch (_) {
      // Similar content is optional and never blocks the core detail page.
    }
    if (!mounted) return;
    setState(() {
      _item = item;
      _favorite = item.userData?.isFavorite ?? _favorite;
      _played = item.userData?.played ?? _played;
      _prepared = prepared;
      _selection = prepared?.defaultSelection(app.preferences.player);
      _similar = similar;
      _error = detailError;
      _loading = false;
    });
  }

  Future<void> _play({required bool resume, int? startTicks}) async {
    final app = context.read<AppState>();
    final session = _session(app);
    if (session == null || !session.isOnline || session.playback == null) {
      _message(AppLocalizations.of(context).staleCacheNotice);
      return;
    }
    var prepared = _prepared;
    var selection = _selection;
    if (prepared == null || selection == null) {
      try {
        prepared = await session.playback!.prepare(_item);
        selection = prepared.defaultSelection(app.preferences.player);
        if (!mounted) return;
        setState(() {
          _prepared = prepared;
          _selection = selection;
        });
      } catch (error) {
        if (!mounted) return;
        _message('${AppLocalizations.of(context).noPlayback}: $error');
        return;
      }
    }
    setState(() => _launching = true);
    try {
      final result = await session.playback!.playPrepared(
        prepared,
        selection: selection,
        startTicks: startTicks ??
            (resume ? (_item.userData?.playbackPositionTicks ?? 0) : 0),
      );
      if (!result.ok && mounted) {
        _message(
          result.stderr.isNotEmpty
              ? result.stderr
              : 'Player exited with code ${result.exitCode}',
        );
      }
    } catch (error) {
      if (mounted) _message(error.toString());
    } finally {
      if (mounted) setState(() => _launching = false);
    }
  }

  Future<void> _toggleFavorite() async {
    final session = _session(context.read<AppState>());
    if (session == null || !session.isOnline || _updatingFavorite) {
      _message(AppLocalizations.of(context).offlineWrites);
      return;
    }
    final previous = _favorite;
    setState(() {
      _favorite = !previous;
      _updatingFavorite = true;
    });
    try {
      await session.client!.setFavorite(_item.id, !previous);
    } catch (error) {
      if (mounted) {
        setState(() => _favorite = previous);
        _message(error.toString());
      }
    } finally {
      if (mounted) setState(() => _updatingFavorite = false);
    }
  }

  Future<void> _togglePlayed() async {
    final session = _session(context.read<AppState>());
    if (session == null || !session.isOnline || _updatingPlayed) {
      _message(AppLocalizations.of(context).offlineWrites);
      return;
    }
    final previous = _played;
    setState(() {
      _played = !previous;
      _updatingPlayed = true;
    });
    try {
      await session.client!.setPlayed(_item.id, !previous);
    } catch (error) {
      if (mounted) {
        setState(() => _played = previous);
        _message(error.toString());
      }
    } finally {
      if (mounted) setState(() => _updatingPlayed = false);
    }
  }

  void _selectSource(String sourceId) {
    final prepared = _prepared;
    if (prepared == null || _selection?.mediaSourceId == sourceId) return;
    final sourceOnly = PreparedPlayback(
      item: _item,
      mediaSources: [prepared.source(sourceId)],
    );
    setState(() {
      _selection = sourceOnly.defaultSelection(
        context.read<AppState>().preferences.player,
      );
    });
  }

  void _message(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 4)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final session = _session(app);
    final client = session?.client;
    if (client == null) {
      return _Unavailable(error: _error);
    }
    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            key: const ValueKey('detail-overlap-sliver'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _DetailHeader(
                  item: _item,
                  client: client,
                  refreshing: _loading,
                  onRefresh: _load,
                ),
                if (_loading) const LinearProgressIndicator(),
                _DetailBody(
                  item: _item,
                  client: client,
                  session: session!,
                  prepared: _prepared,
                  selection: _selection,
                  similar: _similar,
                  favorite: _favorite,
                  played: _played,
                  launching: _launching,
                  updatingFavorite: _updatingFavorite,
                  updatingPlayed: _updatingPlayed,
                  detailError: _error,
                  onPlay: () => _play(resume: false),
                  onResume: () => _play(resume: true),
                  onFavorite: _toggleFavorite,
                  onPlayed: _togglePlayed,
                  onSource: _selectSource,
                  onSelection: (selection) =>
                      setState(() => _selection = selection),
                  onChapter: (chapter) => _play(
                    resume: false,
                    startTicks: chapter.startPositionTicks,
                  ),
                  onSimilar: (item) => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => DetailScreen(
                        item: item,
                        serverId: _serverId,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailHeader extends StatelessWidget {
  const _DetailHeader({
    required this.item,
    required this.client,
    required this.refreshing,
    required this.onRefresh,
  });

  final BaseItem item;
  final EmbyClient client;
  final bool refreshing;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) => SizedBox(
        key: const ValueKey('detail-hero'),
        height: 370,
        child: Stack(
          fit: StackFit.expand,
          children: [
            _DetailHero(item: item, client: client),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: kToolbarHeight,
              child: AppBar(
                forceMaterialTransparency: true,
                backgroundColor: Colors.transparent,
                foregroundColor: SealColors.textPrimary,
                surfaceTintColor: Colors.transparent,
                shadowColor: Colors.transparent,
                elevation: 0,
                scrolledUnderElevation: 0,
                actions: [
                  IconButton(
                    tooltip: AppLocalizations.of(context).refreshDetails,
                    onPressed: refreshing ? null : onRefresh,
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
}

class _DetailHero extends StatelessWidget {
  const _DetailHero({required this.item, required this.client});

  final BaseItem item;
  final EmbyClient client;

  @override
  Widget build(BuildContext context) {
    final backdrop = client.backdropUrl(item, maxWidth: 1600);
    return Stack(
      fit: StackFit.expand,
      children: [
        MediaImage(
          url: backdrop,
          headers: client.imageHeaders,
          alignment: Alignment.topCenter,
          icon: Icons.landscape_outlined,
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0x54171717),
                Color(0x00171717),
                SealColors.background
              ],
              stops: [0, .45, 1],
            ),
          ),
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [Color(0xB5171717), Colors.transparent],
              stops: [0, .55],
            ),
          ),
        ),
      ],
    );
  }
}

class _DetailBody extends StatelessWidget {
  const _DetailBody({
    required this.item,
    required this.client,
    required this.session,
    required this.prepared,
    required this.selection,
    required this.similar,
    required this.favorite,
    required this.played,
    required this.launching,
    required this.updatingFavorite,
    required this.updatingPlayed,
    required this.detailError,
    required this.onPlay,
    required this.onResume,
    required this.onFavorite,
    required this.onPlayed,
    required this.onSource,
    required this.onSelection,
    required this.onChapter,
    required this.onSimilar,
  });

  final BaseItem item;
  final EmbyClient client;
  final ServerSession session;
  final PreparedPlayback? prepared;
  final PlaybackSelection? selection;
  final List<BaseItem> similar;
  final bool favorite;
  final bool played;
  final bool launching;
  final bool updatingFavorite;
  final bool updatingPlayed;
  final Object? detailError;
  final VoidCallback onPlay;
  final VoidCallback onResume;
  final VoidCallback onFavorite;
  final VoidCallback onPlayed;
  final ValueChanged<String> onSource;
  final ValueChanged<PlaybackSelection> onSelection;
  final ValueChanged<ChapterInfo> onChapter;
  final ValueChanged<BaseItem> onSimilar;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final source = prepared == null || selection == null
        ? null
        : prepared!.source(selection!.mediaSourceId);
    return Padding(
      padding: const EdgeInsets.fromLTRB(34, 0, 34, 56),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Transform.translate(
            offset: const Offset(0, -72),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final narrow = constraints.maxWidth < 760;
                final poster = _Poster(item: item, client: client);
                final summary = _Summary(
                  item: item,
                  session: session,
                  prepared: prepared,
                  selection: selection,
                  source: source,
                  favorite: favorite,
                  played: played,
                  launching: launching,
                  updatingFavorite: updatingFavorite,
                  updatingPlayed: updatingPlayed,
                  onPlay: onPlay,
                  onResume: onResume,
                  onFavorite: onFavorite,
                  onPlayed: onPlayed,
                  onSource: onSource,
                  onSelection: onSelection,
                );
                if (narrow) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [poster, const SizedBox(height: 22), summary],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    poster,
                    const SizedBox(width: 28),
                    Expanded(child: summary),
                  ],
                );
              },
            ),
          ),
          if (detailError != null)
            Container(
              margin: const EdgeInsets.only(bottom: 18),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: SealColors.warning.withValues(alpha: .10),
                borderRadius: BorderRadius.circular(SealRadius.card),
              ),
              child: Text(
                detailError.toString(),
                style: const TextStyle(color: SealColors.warning, fontSize: 12),
              ),
            ),
          if (item.overview?.isNotEmpty == true) ...[
            _SectionTitle(l10n.overview),
            const SizedBox(height: 9),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 980),
              child: Text(
                item.overview!,
                style: const TextStyle(
                  color: SealColors.textSecondary,
                  fontSize: 14,
                  height: 1.68,
                ),
              ),
            ),
          ],
          if (item.chapters.isNotEmpty) ...[
            const SizedBox(height: 28),
            _SectionTitle(l10n.chapters),
            const SizedBox(height: 12),
            _ChapterRow(
              item: item,
              client: client,
              onChapter: onChapter,
            ),
          ],
          if (item.people.isNotEmpty) ...[
            const SizedBox(height: 30),
            _SectionTitle(l10n.cast),
            const SizedBox(height: 12),
            _PeopleRow(people: item.people.take(24).toList(), client: client),
          ],
          if (similar.isNotEmpty) ...[
            const SizedBox(height: 30),
            _SectionTitle(l10n.similar),
            const SizedBox(height: 12),
            SizedBox(
              height: 270,
              child: AdaptiveHorizontalScroller(
                builder: (context, controller) => ListView.separated(
                  controller: controller,
                  scrollDirection: Axis.horizontal,
                  itemCount: similar.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 14),
                  itemBuilder: (context, index) => SizedBox(
                    width: 132,
                    child: PosterCard(
                      item: similar[index],
                      client: client,
                      onTap: () => onSimilar(similar[index]),
                    ),
                  ),
                ),
              ),
            ),
          ],
          if (item.studios.isNotEmpty || item.externalUrls.isNotEmpty) ...[
            const SizedBox(height: 30),
            Wrap(
              spacing: 40,
              runSpacing: 22,
              children: [
                if (item.studios.isNotEmpty)
                  _LinkGroup(
                    title: l10n.studios,
                    children: [for (final studio in item.studios) Text(studio)],
                  ),
                if (item.externalUrls.isNotEmpty)
                  _LinkGroup(
                    title: l10n.externalLinks,
                    children: [
                      for (final link in item.externalUrls)
                        TextButton.icon(
                          onPressed: () => launchUrl(
                            Uri.parse(link.url),
                            mode: LaunchMode.externalApplication,
                          ),
                          icon: const Icon(Icons.open_in_new_rounded, size: 15),
                          label: Text(link.name),
                        ),
                    ],
                  ),
              ],
            ),
          ],
          if (source != null) ...[
            const SizedBox(height: 30),
            _SectionTitle(l10n.mediaInfo),
            const SizedBox(height: 12),
            _MediaInfo(source: source),
          ],
        ],
      ),
    );
  }
}

class _Poster extends StatelessWidget {
  const _Poster({required this.item, required this.client});
  final BaseItem item;
  final EmbyClient client;

  @override
  Widget build(BuildContext context) => Container(
        key: const ValueKey('detail-poster'),
        width: 190,
        height: 285,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(SealRadius.poster),
          boxShadow: const [
            BoxShadow(
                color: Colors.black54, blurRadius: 24, offset: Offset(0, 8)),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(SealRadius.poster),
          child: MediaImage(
            url: client.primaryImageUrl(item, maxHeight: 680),
            headers: client.imageHeaders,
          ),
        ),
      );
}

class _Summary extends StatelessWidget {
  const _Summary({
    required this.item,
    required this.session,
    required this.prepared,
    required this.selection,
    required this.source,
    required this.favorite,
    required this.played,
    required this.launching,
    required this.updatingFavorite,
    required this.updatingPlayed,
    required this.onPlay,
    required this.onResume,
    required this.onFavorite,
    required this.onPlayed,
    required this.onSource,
    required this.onSelection,
  });

  final BaseItem item;
  final ServerSession session;
  final PreparedPlayback? prepared;
  final PlaybackSelection? selection;
  final MediaSourceInfo? source;
  final bool favorite;
  final bool played;
  final bool launching;
  final bool updatingFavorite;
  final bool updatingPlayed;
  final VoidCallback onPlay;
  final VoidCallback onResume;
  final VoidCallback onFavorite;
  final VoidCallback onPlayed;
  final ValueChanged<String> onSource;
  final ValueChanged<PlaybackSelection> onSelection;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final resumeTicks = item.userData?.playbackPositionTicks ?? 0;
    final compactTitle = item.displayTitle.runes.length > 34;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          item.displayTitle,
          key: const ValueKey('detail-title'),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: compactTitle ? 24 : 32,
            height: compactTitle ? 1.05 : 1.08,
            fontWeight: FontWeight.w700,
            letterSpacing: -.5,
          ),
        ),
        if (item.taglines.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            item.taglines.first,
            style: const TextStyle(
              color: SealColors.textSecondary,
              fontSize: 14,
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
        const SizedBox(height: 13),
        _MetaLine(item: item),
        if (item.genres.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [
              for (final genre in item.genres) Chip(label: Text(genre))
            ],
          ),
        ],
        const SizedBox(height: 20),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            FilledButton.icon(
              onPressed: session.isOnline && !launching && selection != null
                  ? onPlay
                  : null,
              icon: launching
                  ? const SizedBox.square(
                      dimension: 17,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.black),
                    )
                  : const Icon(Icons.play_arrow_rounded),
              label: Text(l10n.play),
            ),
            if (resumeTicks > 0)
              OutlinedButton.icon(
                onPressed: session.isOnline && !launching && selection != null
                    ? onResume
                    : null,
                icon: const Icon(Icons.play_circle_outline_rounded),
                label: Text(
                  '${l10n.resume} · ${formatRuntime(l10n, resumeTicks)}',
                ),
              ),
            _ActionButton(
              active: favorite,
              busy: updatingFavorite,
              icon: favorite
                  ? Icons.favorite_rounded
                  : Icons.favorite_border_rounded,
              label: favorite ? l10n.unfavorite : l10n.favorite,
              onPressed: onFavorite,
            ),
            _ActionButton(
              active: played,
              busy: updatingPlayed,
              icon: played
                  ? Icons.check_circle_rounded
                  : Icons.check_circle_outline_rounded,
              label: played ? l10n.unplayed : l10n.markPlayed,
              onPressed: onPlayed,
            ),
          ],
        ),
        if (prepared != null && selection != null && source != null) ...[
          const SizedBox(height: 18),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              if (prepared!.mediaSources.length > 1)
                _SelectionMenu<String>(
                  icon: Icons.video_file_outlined,
                  label: l10n.versions,
                  value: selection!.mediaSourceId,
                  entries: [
                    for (final candidate in prepared!.mediaSources)
                      MapEntry(candidate.id, _sourceLabel(candidate)),
                  ],
                  onSelected: onSource,
                ),
              if (source!.audioStreams.isNotEmpty)
                _SelectionMenu<int>(
                  icon: Icons.audiotrack_rounded,
                  label: l10n.audioTrack,
                  value: selection!.audioStreamIndex ??
                      source!.audioStreams.first.index,
                  entries: [
                    for (final stream in source!.audioStreams)
                      MapEntry(stream.index, stream.label),
                  ],
                  onSelected: (value) => onSelection(
                    selection!.copyWith(audioStreamIndex: value),
                  ),
                ),
              _SelectionMenu<int>(
                icon: Icons.subtitles_outlined,
                label: l10n.subtitleTrack,
                value: selection!.subtitleStreamIndex ?? -1,
                entries: [
                  MapEntry(-1, l10n.off),
                  for (final stream in source!.subtitleStreams)
                    MapEntry(stream.index, stream.label),
                ],
                onSelected: (value) => onSelection(
                  value < 0
                      ? selection!.copyWith(clearSubtitle: true)
                      : selection!.copyWith(subtitleStreamIndex: value),
                ),
              ),
              if (context
                  .read<AppState>()
                  .preferences
                  .player
                  .secondarySubtitles)
                _SelectionMenu<int>(
                  icon: Icons.closed_caption_outlined,
                  label: l10n.secondarySubtitle,
                  value: selection!.secondarySubtitleStreamIndex ?? -1,
                  entries: [
                    MapEntry(-1, l10n.off),
                    for (final stream in source!.subtitleStreams)
                      MapEntry(stream.index, stream.label),
                  ],
                  onSelected: (value) => onSelection(
                    value < 0
                        ? selection!.copyWith(clearSecondarySubtitle: true)
                        : selection!.copyWith(
                            secondarySubtitleStreamIndex: value,
                          ),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }

  static String _sourceLabel(MediaSourceInfo source) {
    final name = source.name?.trim();
    if (name?.isNotEmpty == true) return name!;
    return [
      source.container?.toUpperCase(),
      if (source.bitrate != null)
        '${(source.bitrate! / 1000000).toStringAsFixed(1)} Mbps',
    ].whereType<String>().join(' · ');
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.active,
    required this.busy,
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final bool active;
  final bool busy;
  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
        onPressed: busy ? null : onPressed,
        icon: busy
            ? const SizedBox.square(
                dimension: 15,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Icon(
                icon,
                color: active ? Theme.of(context).colorScheme.primary : null,
              ),
        label: Text(label),
      );
}

class _SelectionMenu<T> extends StatelessWidget {
  const _SelectionMenu({
    required this.icon,
    required this.label,
    required this.value,
    required this.entries,
    required this.onSelected,
  });

  final IconData icon;
  final String label;
  final T value;
  final List<MapEntry<T, String>> entries;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final selected = entries.where((entry) => entry.key == value);
    return PopupMenuButton<T>(
      initialValue: value,
      onSelected: onSelected,
      itemBuilder: (_) => [
        for (final entry in entries)
          PopupMenuItem<T>(value: entry.key, child: Text(entry.value)),
      ],
      child: Container(
        constraints: const BoxConstraints(maxWidth: 260),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
        decoration: BoxDecoration(
          color: SealColors.surfaceHigh,
          border: Border.all(color: SealColors.divider),
          borderRadius: BorderRadius.circular(SealRadius.control),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: SealColors.textSecondary),
            const SizedBox(width: 7),
            Flexible(
              child: Text(
                '$label · ${selected.isEmpty ? '' : selected.first.value}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12),
              ),
            ),
            const SizedBox(width: 5),
            const Icon(Icons.keyboard_arrow_down, size: 16),
          ],
        ),
      ),
    );
  }
}

class _MetaLine extends StatelessWidget {
  const _MetaLine({required this.item});
  final BaseItem item;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final parts = <String>[
      if (item.officialRating?.isNotEmpty == true) item.officialRating!,
      if (item.productionYear != null) '${item.productionYear}',
      if (item.runTimeTicks != null) formatRuntime(l10n, item.runTimeTicks!),
    ];
    return Wrap(
      spacing: 12,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (item.communityRating != null)
          RatingBadge(rating: item.communityRating!),
        Text(
          parts.join('  ·  '),
          style: const TextStyle(color: SealColors.textSecondary, fontSize: 13),
        ),
      ],
    );
  }
}

class _ChapterRow extends StatelessWidget {
  const _ChapterRow({
    required this.item,
    required this.client,
    required this.onChapter,
  });

  final BaseItem item;
  final EmbyClient client;
  final ValueChanged<ChapterInfo> onChapter;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SizedBox(
      height: 132,
      child: AdaptiveHorizontalScroller(
        builder: (context, controller) => ListView.separated(
          controller: controller,
          scrollDirection: Axis.horizontal,
          itemCount: item.chapters.length,
          separatorBuilder: (_, __) => const SizedBox(width: 12),
          itemBuilder: (context, index) {
            final chapter = item.chapters[index];
            final url = client.chapterImageUrl(
              item.id,
              chapter.chapterIndex ?? index,
              tag: chapter.imageTag,
              maxWidth: 320,
            );
            return InkWell(
              onTap: () => onChapter(chapter),
              borderRadius: BorderRadius.circular(SealRadius.card),
              child: SizedBox(
                width: 190,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(SealRadius.card),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            MediaImage(
                              url: url,
                              headers: client.imageHeaders,
                              icon: Icons.movie_filter_outlined,
                            ),
                            const Align(
                              alignment: Alignment.center,
                              child: CircleAvatar(
                                radius: 16,
                                backgroundColor: Colors.black54,
                                child: Icon(
                                  Icons.play_arrow_rounded,
                                  size: 20,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      chapter.name.isEmpty
                          ? l10n.chapterNumber(index + 1)
                          : chapter.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Text(
                      formatRuntime(l10n, chapter.startPositionTicks),
                      style: const TextStyle(
                        color: SealColors.textFaint,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _PeopleRow extends StatelessWidget {
  const _PeopleRow({required this.people, required this.client});

  final List<Person> people;
  final EmbyClient client;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 138,
        child: AdaptiveHorizontalScroller(
          builder: (context, controller) => ListView.separated(
            controller: controller,
            scrollDirection: Axis.horizontal,
            itemCount: people.length,
            separatorBuilder: (_, __) => const SizedBox(width: 16),
            itemBuilder: (context, index) {
              final person = people[index];
              final url = person.hasPrimaryImage
                  ? client.imageUrl(
                      person.id,
                      'Primary',
                      tag: person.primaryImageTag,
                      maxHeight: 180,
                    )
                  : null;
              return SizedBox(
                width: 82,
                child: Column(
                  children: [
                    ClipOval(
                      child: SizedBox.square(
                        dimension: 72,
                        child: MediaImage(
                          url: url,
                          headers: client.imageHeaders,
                          icon: Icons.person_outline_rounded,
                        ),
                      ),
                    ),
                    const SizedBox(height: 7),
                    Text(
                      person.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          fontSize: 11, fontWeight: FontWeight.w500),
                    ),
                    if (person.role?.isNotEmpty == true)
                      Text(
                        person.role!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            color: SealColors.textFaint, fontSize: 10),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      );
}

class _LinkGroup extends StatelessWidget {
  const _LinkGroup({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 320,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _SectionTitle(title),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 6, children: children),
          ],
        ),
      );
}

class _MediaInfo extends StatelessWidget {
  const _MediaInfo({required this.source});
  final MediaSourceInfo source;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final video =
        source.mediaStreams.where((stream) => stream.isVideo).firstOrNull;
    final values = <(String, String)>[
      (l10n.sourceName, source.name ?? source.path ?? source.id),
      if (source.container != null)
        ('Container', source.container!.toUpperCase()),
      if (video?.width != null && video?.height != null)
        (l10n.resolution, '${video!.width} × ${video.height}'),
      if (source.bitrate != null)
        (
          l10n.bitrate,
          '${(source.bitrate! / 1000000).toStringAsFixed(2)} Mbps'
        ),
      if (source.size != null) (l10n.fileSize, _formatBytes(source.size!)),
    ];
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (final value in values)
          Container(
            width: 230,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: SealColors.surface,
              border: Border.all(color: SealColors.divider),
              borderRadius: BorderRadius.circular(SealRadius.card),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value.$1,
                  style: const TextStyle(
                      color: SealColors.textFaint, fontSize: 10),
                ),
                const SizedBox(height: 4),
                Text(
                  value.$2,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Text(
        text,
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
      );
}

class _Unavailable extends StatelessWidget {
  const _Unavailable({required this.error});
  final Object? error;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(),
        body: Center(
          child: Text(
            '${AppLocalizations.of(context).loadingFailed}\n${error ?? ''}',
            textAlign: TextAlign.center,
            style: const TextStyle(color: SealColors.textSecondary),
          ),
        ),
      );
}

String _formatBytes(int bytes) {
  if (bytes >= 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }
  if (bytes >= 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(bytes / 1024).toStringAsFixed(1)} KB';
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
