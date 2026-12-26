// The controls paint only their own surfaces; libmpv owns the video window.
import 'dart:io';
import 'dart:math' as math;

import '../../core/widgets/glass_menu.dart';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';

import '../../core/emby/models/base_item.dart';
import '../../core/emby/models/media_stream.dart';
import '../../core/emby/ticks.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/servers/account_scope.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/seal_slider.dart';
import '../../core/widgets/media.dart' show EmbyImage, episodeCode;
import '../playback_logic.dart';
import '../playback_session.dart';
import 'seek_bar.dart';

const speeds = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0, 3.0];

String itemTitle(BaseItem item) => switch (item.type) {
  'Episode' => [item.seriesName, episodeCode(item), item.name],
  'TvChannel' => [item.channelNumber, item.name, item.currentProgram?.name],
  _ => [item.name],
}.whereType<String>().where((s) => s.isNotEmpty).join('  ·  ');

MenuFlyoutItem _choice(String label, bool selected, VoidCallback action) =>
    MenuFlyoutItem(
      leading: Icon(
        FluentIcons.check_mark,
        size: 12,
        color: selected ? SealColors.accentBright : Colors.transparent,
      ),
      text: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      selected: selected,
      onPressed: action,
    );

class PlayerBottomBar extends StatelessWidget {
  const PlayerBottomBar({
    super.key,
    required this.session,
    this.density = const [],
    required this.onScreenshot,
    required this.onMenu,
    required this.onSubtitleSearch,
    required this.onSubtitleStyle,
    required this.onDanmaku,
    required this.routes,
    required this.route,
    required this.onRoute,
  });

  final PlaybackSession session;
  final List<double> density;
  final VoidCallback onScreenshot, onSubtitleSearch, onSubtitleStyle, onDanmaku;
  final List<String> routes;
  final int route;
  final ValueChanged<int> onRoute;
  final ValueChanged<bool> onMenu;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final live = session.live, item = session.item, source = session.source;
    final shown = live
        ? session.episodes.where((e) => e.id == item?.id).firstOrNull ?? item
        : item;
    final audio = source == null ? const <MediaStream>[] : audioStreams(source);
    final chapters = item?.chapters ?? const <ChapterInfo>[];
    final episodes = !session.canChangeMedia
        ? const <BaseItem>[]
        : session.episodes
              .where((e) => live || e.seasonId == item?.seasonId)
              .toList();
    final previous = live ? l.livePreviousChannel : l.playerPreviousEpisode;
    final next = live ? l.liveNextChannel : l.playerNextEpisode;
    String speedText(double speed) =>
        '${speed == speed.roundToDouble() ? speed.round() : speed}×';
    final speedLabel = speedText(session.speed);
    const digits = TextStyle(
      color: SealColors.textSecondary,
      fontSize: 12,
      fontFeatures: [FontFeature.tabularFigures()],
    );

    return LayoutBuilder(
      builder: (context, box) {
        final compact = box.maxWidth < 900, narrow = box.maxWidth < 560;
        final controlSpacing = narrow ? SealSpace.sm : SealSpace.md;
        final more = <MenuFlyoutItemBase>[];
        final tools = <Widget>[];

        List<MenuFlyoutItemBase> zoomItems() => [
          for (final mode in VideoZoom.values)
            _choice(
              switch (mode) {
                VideoZoom.fit => l.videoFit,
                VideoZoom.fill => l.videoFill,
                VideoZoom.stretch => l.videoStretch,
                _ => mode.ratio!,
              },
              session.zoom == mode,
              () => session.setZoom(mode),
            ),
        ];
        List<MenuFlyoutItemBase> routeItems() => [
          for (final (i, name) in routes.indexed)
            _choice(name, i == route, () => onRoute(i)),
        ];
        final softwareDecodingLabel =
            session.hwdecCurrent.isEmpty || session.hwdecCurrent == 'no'
            ? l.playerSoftwareDecoding
            : '${l.playerSoftwareDecoding}  (${l.playerNow(session.hwdecCurrent)})';
        List<MenuFlyoutItemBase> speedItems() => [
          if (session.canSetSpeed)
            for (final speed in speeds)
              _choice(
                speedText(speed),
                speed == session.speed,
                () => session.setSpeed(speed),
              ),
        ];

        // Settings owns zoom, route, screenshot and mpv's own stats display.
        final settingsItems = <MenuFlyoutItemBase>[
          MenuFlyoutSubItem(
            text: Text(l.videoZoom),
            leading: const Icon(FluentIcons.aspect_ratio, size: 14),
            items: (_) => zoomItems(),
          ),
          if (routes.length > 1)
            MenuFlyoutSubItem(
              text: Text(l.playerRoute),
              leading: const Icon(FluentIcons.internet_sharing, size: 14),
              items: (_) => routeItems(),
            )
          else
            MenuFlyoutItem(
              text: Text(l.playerRoute),
              leading: const Icon(FluentIcons.internet_sharing, size: 14),
              selected: routes.isNotEmpty,
              onPressed: null,
            ),
          MenuFlyoutItem(
            text: Text(l.playerScreenshot),
            leading: const Icon(FluentIcons.camera, size: 14),
            onPressed: onScreenshot,
          ),
          MenuFlyoutItem(
            key: const ValueKey('playerStatsToggle'),
            text: Text(l.playerStats),
            leading: const Icon(FluentIcons.info, size: 14),
            selected: session.statsVisible,
            onPressed: session.toggleStats,
          ),
          MenuFlyoutItem(
            key: const ValueKey('playerSoftwareDecodingToggle'),
            text: Text(softwareDecodingLabel),
            leading: const Icon(FluentIcons.code, size: 14),
            selected: session.softwareDecoding,
            onPressed: session.toggleSoftwareDecoding,
          ),
        ];
        // Right-side order: speed, audio, subtitles, danmaku, settings, fullscreen.
        final speedButton = _MenuButton(
          key: const ValueKey('playerSpeed'),
          session: session,
          tooltip: l.playerSpeed,
          icon: null,
          caption: speedLabel,
          onMenu: onMenu,
          menu: (_) => GlassMenu(overVideo: true, items: speedItems()),
        );
        final audioButton = _MenuButton(
          key: const ValueKey('playerAudio'),
          session: session,
          tooltip: l.mediaAudio,
          icon: FluentIcons.music_note,
          onMenu: onMenu,
          menu: (_) => GlassMenu(
            overVideo: true,
            items: [
              for (final s in audio)
                _choice(
                  s.label,
                  s.index == session.audioIndex,
                  () => session.setAudio(s),
                ),
            ],
          ),
        );
        final subtitleButton = _MenuButton(
          key: const ValueKey('playerSubtitles'),
          session: session,
          tooltip: l.mediaSubtitles,
          icon: FluentIcons.cc,
          onMenu: onMenu,
          menu: (_) => _SubtitleMenu(
            session: session,
            search: onSubtitleSearch,
            style: onSubtitleStyle,
          ),
        );
        final danmakuButton = _BarButton(
          key: const ValueKey('playerDanmaku'),
          icon: FluentIcons.comment,
          tooltip: l.danmaku,
          onPressed: onDanmaku,
        );
        final settingsMenu = _MenuButton(
          key: const ValueKey('playerSettings'),
          session: session,
          tooltip: l.playerSettings,
          icon: FluentIcons.settings,
          onMenu: onMenu,
          menu: (_) => GlassMenu(overVideo: true, items: settingsItems),
        );
        final fullscreenButton = _BarButton(
          key: const ValueKey('playerFullscreen'),
          icon: session.fullscreen
              ? FluentIcons.back_to_window
              : FluentIcons.full_screen,
          tooltip: session.fullscreen
              ? l.playerExitFullscreen
              : l.playerFullscreen,
          onPressed: () => session.setFullscreen(!session.fullscreen),
        );
        final rightTools = <Widget>[
          if (!live) speedButton,
          if (audio.length > 1) audioButton,
          subtitleButton,
          if (!live && !session.offline) danmakuButton,
          settingsMenu,
          fullscreenButton,
        ];
        final visibleRightTools = compact
            ? [subtitleButton, settingsMenu, fullscreenButton]
            : rightTools;
        if (compact) {
          if (!live) {
            more.add(
              MenuFlyoutSubItem(
                text: Text(l.playerSpeed),
                items: (_) => speedItems(),
              ),
            );
          }
          if (audio.length > 1) {
            more.add(
              MenuFlyoutSubItem(
                text: Text(l.mediaAudio),
                leading: const Icon(FluentIcons.music_note, size: 14),
                items: (_) => [
                  for (final stream in audio)
                    _choice(
                      stream.label,
                      stream.index == session.audioIndex,
                      () => session.setAudio(stream),
                    ),
                ],
              ),
            );
          }
          if (!live && !session.offline) {
            more.add(
              MenuFlyoutItem(
                text: Text(l.danmaku),
                leading: const Icon(FluentIcons.comment, size: 14),
                onPressed: onDanmaku,
              ),
            );
          }
        }
        if (session.canChangeMedia && session.sources.length > 1) {
          final versions = [
            for (final mediaSource in session.sources)
              _choice(
                mediaSource.name ?? mediaSource.id,
                mediaSource.id == source?.id,
                () => session.setSource(mediaSource),
              ),
          ];
          if (compact) {
            more.add(
              MenuFlyoutSubItem(
                text: Text(l.playerVersion),
                leading: const Icon(FluentIcons.switch_widget, size: 14),
                items: (_) => versions,
              ),
            );
          } else {
            tools.add(
              _MenuButton(
                session: session,
                tooltip: l.playerVersion,
                icon: FluentIcons.switch_widget,
                onMenu: onMenu,
                menu: (_) => GlassMenu(overVideo: true, items: versions),
              ),
            );
          }
        }

        if (narrow && episodes.isNotEmpty) {
          more.addAll([
            MenuFlyoutItem(
              text: Text(previous),
              onPressed: session.previous == null ? null : session.playPrevious,
            ),
            MenuFlyoutItem(
              text: Text(next),
              onPressed: session.next == null ? null : session.playNext,
            ),
          ]);
        }
        if (!live && session.canSeek && chapters.length > 1) {
          List<MenuFlyoutItemBase> chapterItems() {
            final starts = [
              for (final chapter in chapters)
                ticksToSeconds(chapter.startPositionTicks),
            ];
            final index = starts.lastIndexWhere((s) => s <= session.position);
            return [
              for (final (i, chapter) in chapters.indexed)
                _choice(
                  '${formatPosition(starts[i])}  ${chapter.name}',
                  i == index,
                  () => session.seek(starts[i]),
                ),
            ];
          }

          if (compact) {
            more.add(
              MenuFlyoutSubItem(
                text: Text(l.playerChapters),
                leading: const Icon(FluentIcons.bulleted_list, size: 14),
                items: (_) => chapterItems(),
              ),
            );
          } else {
            tools.add(
              _MenuButton(
                session: session,
                tooltip: l.playerChapters,
                icon: FluentIcons.bulleted_list,
                onMenu: onMenu,
                menu: (_) => GlassMenu(overVideo: true, items: chapterItems()),
              ),
            );
          }
        }
        if (episodes.length > 1) {
          final name = live ? l.liveChannels : l.playerEpisodes;
          final page = GlassMenuPageItem(
            text: Text(name),
            leading: const Icon(FluentIcons.playlist_music, size: 14),
            trailing: const Icon(FluentIcons.chevron_right, size: 12),
            page: (context, back) {
              final picker = _EpisodePage(
                session: session,
                episodes: episodes,
                back: compact ? back : null,
              );
              final account = session.accountId;
              return session.offline || account == null
                  ? picker
                  : AccountScope(accountId: account, child: picker);
            },
          );
          if (compact) {
            more.add(page);
          } else {
            tools.add(
              _MenuButton(
                session: session,
                tooltip: name,
                icon: FluentIcons.playlist_music,
                onMenu: onMenu,
                menu: (_) => GlassMenu(
                  overVideo: true,
                  openPage: true,
                  constraints: const BoxConstraints(
                    minWidth: 260,
                    maxWidth: 420,
                  ),
                  items: [page],
                ),
              ),
            );
          }
        }
        final inset = box.maxWidth < 320
            ? SealSpace.sm
            : narrow
            ? SealSpace.md
            : SealSpace.xl;
        return DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x00000000), Color(0xAE08090C), Color(0xEB08090C)],
              stops: [0, .42, 1],
            ),
          ),
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              inset,
              narrow ? 24 : 42,
              inset,
              SealSpace.md,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (shown != null)
                  Text(
                    itemTitle(shown),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: FluentTheme.of(context).typography.subtitle,
                  ),
                if (live)
                  Text(l.liveNow, style: digits)
                else ...[
                  IgnorePointer(
                    ignoring: !session.seekBarEnabled,
                    child: SeekBar(session: session, density: density),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(formatPosition(session.position), style: digits),
                      Text(
                        session.duration > 0
                            ? formatPosition(session.duration)
                            : '--:--',
                        style: digits,
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: SealSpace.xs),
                Row(
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: controlSpacing,
                      children: [
                        if (!narrow && episodes.isNotEmpty)
                          _BarButton(
                            key: const ValueKey('playerPrevious'),
                            icon: FluentIcons.previous,
                            tooltip: previous,
                            onPressed: session.previous == null
                                ? null
                                : session.playPrevious,
                          ),
                        _BarButton(
                          key: const ValueKey('playerPause'),
                          icon: session.finished
                              ? FluentIcons.refresh
                              : session.paused
                              ? FluentIcons.play_solid
                              : FluentIcons.pause,
                          tooltip: session.paused || session.finished
                              ? l.play
                              : l.playerPause,
                          onPressed: session.canPause
                              ? session.togglePause
                              : null,
                          size: 28,
                        ),
                        if (!narrow && episodes.isNotEmpty)
                          _BarButton(
                            key: const ValueKey('playerNext'),
                            icon: FluentIcons.next,
                            tooltip: next,
                            onPressed: session.next == null
                                ? null
                                : session.playNext,
                          ),
                        _BarButton(
                          key: const ValueKey('playerMute'),
                          icon: session.muted || session.volume == 0
                              ? FluentIcons.volume_disabled
                              : FluentIcons.volume3,
                          tooltip: session.muted
                              ? l.playerUnmute
                              : l.playerMute,
                          onPressed: session.toggleMute,
                        ),
                      ],
                    ),
                    SizedBox(
                      width: narrow
                          ? (box.maxWidth - 290).clamp(20.0, 62.0)
                          : 96,
                      child: SealSlider(
                        semanticLabel: session.volume > 100
                            ? '${l.playerVolume(session.volume)}, ${l.playerVolumeBoost}'
                            : l.playerVolume(session.volume),
                        max: session.volumeMax.toDouble(),
                        breakpointValue: session.volumeMax > 100 ? 100 : null,
                        keyboardStep: session.volumeStep.toDouble(),
                        value: session.muted ? 0 : session.volume.toDouble(),
                        onChanged: (value) => session.setVolume(value.round()),
                        valueLabel: (value) {
                          final volume = (session.muted ? 0 : value).round();
                          if (volume <= 100) return '$volume%';
                          return narrow
                              ? '+${volume - 100}%'
                              : '$volume% · ${l.playerVolumeBoost}';
                        },
                      ),
                    ),
                    const Spacer(),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: controlSpacing,
                      children: [
                        ...tools,
                        if (compact && more.isNotEmpty)
                          _MenuButton(
                            key: const ValueKey('playerMore'),
                            session: session,
                            tooltip: l.playerMore,
                            icon: FluentIcons.more,
                            onMenu: onMenu,
                            menu: (_) =>
                                GlassMenu(overVideo: true, items: more),
                          ),
                      ],
                      ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: controlSpacing,
                      children: visibleRightTools,
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _EpisodePage extends StatefulWidget {
  const _EpisodePage({
    required this.session,
    required this.episodes,
    required this.back,
  });
  final PlaybackSession session;
  final List<BaseItem> episodes;

  /// Null when the menu opened straight onto this page: there are no rows to
  /// go back to, so the page leaves the back row out.
  final VoidCallback? back;
  @override
  State<_EpisodePage> createState() => _EpisodePageState();
}

class _EpisodePageState extends State<_EpisodePage> {
  bool numbersOnly = false;
  final _current = FocusNode();
  final _scroll = ScrollController();
  late final _playing = widget.episodes.indexWhere(
    (episode) => episode.id == widget.session.item?.id,
  );
  (int, double, double)? _layout;

  @override
  void dispose() {
    _current.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final back = widget.back;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          spacing: 7,
          children: [
            if (back != null)
              Expanded(
                child: GlassMenuRow(
                  item: MenuFlyoutItem(
                    leading: const Icon(FluentIcons.back, size: 14),
                    text: Text(l.back),
                    closeAfterClick: false,
                    onPressed: back,
                  ),
                ),
              ),
            Expanded(
              child: GlassMenuRow(
                item: MenuFlyoutItem(
                  // The row offers the other mode, so it names what it switches to.
                  leading: Icon(
                    numbersOnly ? FluentIcons.list : FluentIcons.number_field,
                    size: 14,
                  ),
                  text: Text(
                    numbersOnly ? l.playerEpisodesFull : l.playerEpisodesNumber,
                  ),
                  closeAfterClick: false,
                  onPressed: () => setState(() => numbersOnly = !numbersOnly),
                ),
              ),
            ),
          ],
        ),
        const Divider(),
        Flexible(child: LayoutBuilder(builder: _episodeList)),
      ],
    );
  }

  Widget _episodeList(BuildContext context, BoxConstraints box) {
    final scale = math.max(
      1.0,
      MediaQuery.textScalerOf(context).scale(14) / 14,
    );
    final columns = numbersOnly ? math.max(1, box.maxWidth ~/ (54 * scale)) : 1;
    final extent = (numbersOnly ? 40.0 : 88.0) * scale;
    final gap = numbersOnly ? 7.0 : 2.0;
    final rows = (widget.episodes.length / columns).ceil();
    final contentHeight = rows == 0 ? 0.0 : rows * (extent + gap) - gap;
    final listHeight = math.min(contentHeight, box.maxHeight);
    final layout = (columns, extent, box.maxHeight);
    if (_playing >= 0 && _layout != layout) {
      _layout = layout;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scroll.hasClients || _layout != layout) return;
        final position = _scroll.position;
        final offset =
            (_playing ~/ columns) * (extent + gap) -
            (position.viewportDimension - extent) / 2;
        _scroll.jumpTo(offset.clamp(0.0, position.maxScrollExtent));
        _current.requestFocus();
      });
    }
    final grid = GridView.builder(
      controller: _scroll,
      shrinkWrap: true,
      primary: false,
      scrollCacheExtent: numbersOnly
          ? null
          : const ScrollCacheExtent.viewport(1),
      padding: EdgeInsets.zero,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        mainAxisExtent: extent,
        mainAxisSpacing: gap,
        crossAxisSpacing: gap,
      ),
      itemCount: widget.episodes.length,
      itemBuilder: (context, index) {
        final episode = widget.episodes[index];
        final number = widget.session.live
            ? episode.channelNumber
            : episode.indexNumber;
        final label = '${number ?? index + 1}';
        return _EpisodeCell(
          key: ValueKey(episode.id),
          focusNode: index == _playing ? _current : null,
          selected: index == _playing,
          onPressed: () {
            widget.session.playEpisode(episode);
            Navigator.of(context).pop();
          },
          padding: numbersOnly
              ? EdgeInsets.zero
              : const EdgeInsets.symmetric(horizontal: 13),
          child: numbersOnly
              ? Center(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                )
              : _details(
                  episode,
                  label,
                  !widget.session.offline && box.maxWidth >= 260,
                ),
        );
      },
    );
    return SizedBox(
      height: listHeight,
      child: columns == 1
          ? grid
          : Shortcuts(
              shortcuts: const {
                SingleActivator(LogicalKeyboardKey.arrowDown):
                    DirectionalFocusIntent(TraversalDirection.down),
                SingleActivator(LogicalKeyboardKey.arrowUp):
                    DirectionalFocusIntent(TraversalDirection.up),
              },
              child: grid,
            ),
    );
  }

  Widget _details(BaseItem episode, String number, bool showStill) {
    const caption = TextStyle(
      color: SealColors.textSecondary,
      fontSize: 12,
      height: 1.3,
    );
    return Row(
      spacing: 10,
      children: [
        if (showStill &&
            (episode.primaryImageTag ?? episode.seriesPrimaryImageTag) != null)
          ClipRRect(
            borderRadius: BorderRadius.circular(SealRadius.sm),
            child: SizedBox(
              width: 96,
              height: 54,
              child: episodeThumbnail(episode),
            ),
          ),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 2,
            children: [
              Text(number, style: caption, maxLines: 1),
              Text(
                episode.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: SealColors.textPrimary,
                  fontSize: 14,
                  height: 1.3,
                ),
              ),
              if (episode.runTimeTicks != null)
                Text(
                  formatPosition(ticksToSeconds(episode.runTimeTicks!)),
                  style: caption,
                  maxLines: 1,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

EmbyImage episodeThumbnail(BaseItem episode) => EmbyImage(
  itemId: episode.primaryImageTag != null ? episode.id : episode.seriesId,
  tag: episode.primaryImageTag ?? episode.seriesPrimaryImageTag,
  width: 192,
);

/// One episode, in the menu's row material.
class _EpisodeCell extends StatelessWidget {
  const _EpisodeCell({
    super.key,
    required this.onPressed,
    required this.selected,
    required this.padding,
    required this.child,
    this.focusNode,
  });
  final VoidCallback onPressed;
  final bool selected;
  final EdgeInsets padding;
  final Widget child;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    child: HoverButton(
      focusNode: focusNode,
      onPressed: onPressed,
      builder: (context, states) => Container(
        constraints: const BoxConstraints(minHeight: 40),
        padding: padding,
        decoration: glassRowDecoration(selected: selected, states: states),
        child: child,
      ),
    ),
  );
}

class _SubtitleMenu extends StatefulWidget {
  const _SubtitleMenu({
    required this.session,
    required this.search,
    required this.style,
  });
  final PlaybackSession session;
  final VoidCallback search, style;
  @override
  State<_SubtitleMenu> createState() => _SubtitleMenuState();
}

class _SubtitleMenuState extends State<_SubtitleMenu> {
  bool secondary = false;
  @override
  Widget build(BuildContext context) {
    final session = widget.session, l = AppLocalizations.of(context);
    final source = session.source;
    final tracks = source == null
        ? const <MediaStream>[]
        : subtitleStreams(source);
    final selected = secondary ? session.secondaryIndex : session.subtitleIndex;
    return GlassMenu(
      overVideo: true,
      constraints: const BoxConstraints(minWidth: 220, maxWidth: 340),
      items: [
        MenuFlyoutItemBuilder(
          builder: (_) => Padding(
            padding: const EdgeInsets.all(SealSpace.xs),
            child: Wrap(
              spacing: SealSpace.xs,
              children: [
                for (final second in [false, true])
                  ToggleButton(
                    checked: secondary == second,
                    onChanged: (_) => setState(() => secondary = second),
                    style: ToggleButtonThemeData(
                      checkedButtonStyle: ToggleButtonTheme.of(context)
                          .checkedButtonStyle!
                          .copyWith(
                            shape: const WidgetStatePropertyAll(
                              StadiumBorder(),
                            ),
                          ),
                      uncheckedButtonStyle: const ButtonStyle(
                        shape: WidgetStatePropertyAll(StadiumBorder()),
                      ),
                    ),
                    child: Text(
                      second ? l.playerSecondSubtitle : l.playerPrimarySubtitle,
                    ),
                  ),
              ],
            ),
          ),
        ),
        const MenuFlyoutSeparator(),
        _choice(
          l.playerSubtitleOff,
          selected == null && (secondary || session.localSubtitle == null),
          () => secondary
              ? session.setSecondarySubtitle(null)
              : session.setSubtitle(null),
        ),
        for (final track in tracks)
          if (!secondary || track.index != session.subtitleIndex)
            _choice(
              track.label,
              track.index == selected,
              () => secondary
                  ? session.setSecondarySubtitle(track)
                  : session.setSubtitle(track),
            ),
        if (!secondary)
          for (final path in session.localSubtitles)
            _choice(
              path.split(Platform.pathSeparator).last,
              path == session.localSubtitle,
              () => session.setLocalSubtitle(path),
            ),
        const MenuFlyoutSeparator(),
        if (!session.offline)
          MenuFlyoutItem(
            leading: const Icon(FluentIcons.search, size: 14),
            text: Text(l.onlineSubTitle),
            onPressed: widget.search,
          ),
        MenuFlyoutItem(
          leading: const Icon(FluentIcons.font_size, size: 14),
          text: Text(l.subStyleTitle),
          onPressed: widget.style,
        ),
      ],
    );
  }
}

class _BarButton extends StatelessWidget {
  const _BarButton({
    super.key,
    this.icon,
    required this.tooltip,
    required this.onPressed,
    this.caption,
    this.size = 24,
  });
  final IconData? icon;
  final String tooltip;
  final String? caption;
  final VoidCallback? onPressed;
  final double size;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    excludeFromSemantics: true,
    child: HoverButton(
      onPressed: onPressed,
      builder: (context, states) {
        final disabled = states.isDisabled;
        final active = !disabled &&
            (states.isPressed || states.isHovered || states.isFocused);
        final iconColor = disabled
            ? SealColors.textFaint
            : active
            ? SealColors.textPrimary
            : SealColors.textSecondary;
        final duration = MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : SealMotion.fast;
        return Semantics(
          label: tooltip,
          excludeSemantics: true,
          child: AnimatedContainer(
            duration: duration,
            curve: Curves.easeOutCubic,
            width: icon == null ? null : 40,
            height: 40,
            padding: icon == null
                ? const EdgeInsets.symmetric(horizontal: 8)
                : EdgeInsets.zero,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: states.isFocused && !disabled
                  ? Border.all(color: SealColors.accent, width: 2)
                  : null,
            ),
            child: Stack(
              alignment: Alignment.center,
              fit: icon == null ? StackFit.loose : StackFit.expand,
              children: [
                Positioned.fill(
                  child: AnimatedScale(
                    scale: active ? 1 : 0.5,
                    duration: duration,
                    curve: Curves.easeOutCubic,
                    child: AnimatedOpacity(
                      opacity: active ? 1 : 0,
                      duration: duration,
                      curve: Curves.easeOutCubic,
                      child: AnimatedContainer(
                        duration: duration,
                        curve: Curves.easeOutCubic,
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(20),
                          gradient: RadialGradient(
                            colors: [
                              SealColors.accent.withValues(
                                alpha: states.isPressed ? 0.42 : 0.28,
                              ),
                              SealColors.accent.withValues(alpha: 0),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (caption == null)
                  Center(child: Icon(icon!, size: size, color: iconColor))
                else
                  Center(
                    child: Text(
                      caption!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: iconColor,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class _MenuButton extends StatefulWidget {
  const _MenuButton({
    super.key,
    required this.session,
    required this.tooltip,
    this.icon,
    required this.menu,
    required this.onMenu,
    this.caption,
  });
  final PlaybackSession session;
  final String tooltip;
  final IconData? icon;
  final String? caption;
  final WidgetBuilder menu;
  final ValueChanged<bool> onMenu;
  @override
  State<_MenuButton> createState() => _MenuButtonState();
}

class _MenuButtonState extends State<_MenuButton> {
  final _controller = FlyoutController();
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    final notify = widget.onMenu;
    final session = widget.session;
    final itemId = session.item?.id;
    void closeOnItemChange() {
      if (session.item?.id != itemId &&
          _controller.isAttached &&
          _controller.isOpen) {
        _controller.forceClose();
      }
    }

    notify(true);
    session.addListener(closeOnItemChange);
    try {
      await _controller.showFlyout<void>(
        placementMode: FlyoutPlacementMode.topCenter,
        builder: widget.menu,
      );
    } finally {
      session.removeListener(closeOnItemChange);
      notify(false);
    }
  }

  @override
  Widget build(BuildContext context) => FlyoutTarget(
    controller: _controller,
    child: _BarButton(
      icon: widget.icon,
      tooltip: widget.tooltip,
      caption: widget.caption,
      onPressed: _open,
    ),
  );
}
