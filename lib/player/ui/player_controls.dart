// The controls paint only their own surfaces; libmpv owns the video window.
import 'dart:io';

import '../../core/widgets/glass_menu.dart';
import 'package:fluent_ui/fluent_ui.dart';

import '../../core/emby/models/base_item.dart';
import '../../core/emby/models/media_stream.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/seal_slider.dart';
import '../../core/widgets/media.dart' show episodeCode;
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
    final episodes = session.episodes
        .where((e) => live || e.seasonId == item?.seasonId)
        .toList();
    final previous = live ? l.livePreviousChannel : l.playerPreviousEpisode;
    final next = live ? l.liveNextChannel : l.playerNextEpisode;
    final speedLabel =
        '${session.speed == session.speed.roundToDouble() ? session.speed.round() : session.speed}×';
    const digits = TextStyle(
      color: SealColors.textSecondary,
      fontSize: 12,
      fontFeatures: [FontFeature.tabularFigures()],
    );

    return LayoutBuilder(
      builder: (context, box) {
        final compact = box.maxWidth < 900, narrow = box.maxWidth < 560;
        final more = <MenuFlyoutItemBase>[];
        final tools = <Widget>[];
        void group(
          String name,
          IconData icon,
          List<MenuFlyoutItemBase> Function() items, {
          String? caption,
        }) {
          if (compact) {
            more.add(
              MenuFlyoutSubItem(
                text: Text(name),
                leading: Icon(icon, size: 14),
                items: (_) => items(),
              ),
            );
          } else {
            tools.add(
              _MenuButton(
                tooltip: name,
                icon: icon,
                caption: caption,
                onMenu: onMenu,
                menu: (_) => GlassMenu(overVideo: true, items: items()),
              ),
            );
          }
        }

        void action(String name, IconData icon, VoidCallback callback) {
          if (compact) {
            more.add(
              MenuFlyoutItem(
                text: Text(name),
                leading: Icon(icon, size: 14),
                onPressed: callback,
              ),
            );
          } else {
            tools.add(
              _BarButton(icon: icon, tooltip: name, onPressed: callback),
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
        if (!live) {
          group(
            l.playerSpeed,
            FluentIcons.play,
            () => [
              for (final speed in speeds)
                _choice(
                  '$speed×',
                  speed == session.speed,
                  () => session.setSpeed(speed),
                ),
              const MenuFlyoutSeparator(),
              _choice(
                session.hwdecCurrent.isEmpty || session.hwdecCurrent == 'no'
                    ? l.playerSoftwareDecoding
                    : '${l.playerSoftwareDecoding}  (${l.playerNow(session.hwdecCurrent)})',
                session.softwareDecoding,
                session.toggleSoftwareDecoding,
              ),
            ],
            caption: speedLabel,
          );
        }
        if (audio.length > 1) {
          group(
            l.mediaAudio,
            FluentIcons.music_note,
            () => [
              for (final s in audio)
                _choice(
                  s.label,
                  s.index == session.audioIndex,
                  () => session.setAudio(s),
                ),
            ],
          );
        }
        if (!live && chapters.length > 1) {
          group(l.playerChapters, FluentIcons.bulleted_list, () {
            final starts = session.chapterStarts;
            final index = starts.lastIndexWhere((s) => s <= session.position);
            return [
              for (final (i, ch) in chapters.indexed)
                _choice(
                  '${formatPosition(starts[i])}  ${ch.name}',
                  i == index,
                  () => session.seek(starts[i]),
                ),
            ];
          });
        }
        if (episodes.length > 1) {
          group(
            live ? l.liveChannels : l.kindEpisodes,
            FluentIcons.playlist_music,
            () => [
              for (final e in episodes)
                _choice(
                  live
                      ? '${e.channelNumber ?? ''} ${e.name}'.trim()
                      : '${e.indexNumber ?? ''}. ${e.name}',
                  e.id == item?.id,
                  () => session.open(
                    e.id,
                    startTicks: e.userData?.playbackPositionTicks ?? 0,
                  ),
                ),
            ],
          );
        }
        if (session.sources.length > 1) {
          group(
            l.playerVersion,
            FluentIcons.switch_widget,
            () => [
              for (final s in session.sources)
                _choice(
                  s.name ?? s.id,
                  s.id == source?.id,
                  () => session.setSource(s),
                ),
            ],
          );
        }
        if (routes.length > 1) {
          group(
            l.playerRoute,
            FluentIcons.internet_sharing,
            () => [
              for (final (i, name) in routes.indexed)
                _choice(name, i == route, () => onRoute(i)),
            ],
          );
        }
        if (!live) action(l.danmaku, FluentIcons.comment, onDanmaku);
        action(l.playerScreenshot, FluentIcons.camera, onScreenshot);
        final inset = narrow ? SealSpace.md : SealSpace.xl;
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
                  SeekBar(session: session),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(formatPosition(session.position), style: digits),
                      Text(formatPosition(session.duration), style: digits),
                    ],
                  ),
                ],
                const SizedBox(height: SealSpace.xs),
                Row(
                  children: [
                    if (!narrow && episodes.isNotEmpty)
                      _BarButton(
                        icon: FluentIcons.previous,
                        tooltip: previous,
                        onPressed: session.previous == null
                            ? null
                            : session.playPrevious,
                      ),
                    _BarButton(
                      icon: session.finished
                          ? FluentIcons.refresh
                          : session.paused
                          ? FluentIcons.play_solid
                          : FluentIcons.pause,
                      tooltip: session.paused || session.finished
                          ? l.play
                          : l.playerPause,
                      onPressed: session.togglePause,
                      size: 19,
                    ),
                    if (!narrow && episodes.isNotEmpty)
                      _BarButton(
                        icon: FluentIcons.next,
                        tooltip: next,
                        onPressed: session.next == null
                            ? null
                            : session.playNext,
                      ),
                    _BarButton(
                      icon: session.muted || session.volume == 0
                          ? FluentIcons.volume_disabled
                          : FluentIcons.volume3,
                      tooltip: session.muted ? l.playerUnmute : l.playerMute,
                      onPressed: session.toggleMute,
                    ),
                    SizedBox(
                      width: narrow
                          ? (box.maxWidth - 230).clamp(20.0, 62.0)
                          : 96,
                      child: SealSlider(
                        semanticLabel: l.playerVolume(session.volume),
                        value: session.muted ? 0 : session.volume.toDouble(),
                        onChanged: (value) => session.setVolume(value.round()),
                      ),
                    ),
                    const Spacer(),
                    ...tools,
                    if (compact)
                      _MenuButton(
                        key: const ValueKey('playerMore'),
                        tooltip: l.playerMore,
                        icon: FluentIcons.more,
                        onMenu: onMenu,
                        menu: (_) => GlassMenu(overVideo: true, items: more),
                      ),
                    _MenuButton(
                      key: const ValueKey('playerSubtitles'),
                      tooltip: l.mediaSubtitles,
                      icon: FluentIcons.closed_caption,
                      onMenu: onMenu,
                      menu: (_) => _SubtitleMenu(
                        session: session,
                        search: onSubtitleSearch,
                        style: onSubtitleStyle,
                      ),
                    ),
                    _BarButton(
                      icon: session.fullscreen
                          ? FluentIcons.back_to_window
                          : FluentIcons.full_screen,
                      tooltip: session.fullscreen
                          ? l.playerExitFullscreen
                          : l.playerFullscreen,
                      onPressed: () =>
                          session.setFullscreen(!session.fullscreen),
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
    return GlassMenu(overVideo: true,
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
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.caption,
    this.size = 16,
  });
  final IconData icon;
  final String tooltip;
  final String? caption;
  final VoidCallback? onPressed;
  final double size;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    excludeFromSemantics: true,
    child: IconButton(
      icon: Semantics(
        label: tooltip,
        excludeSemantics: true,
        child: Padding(
          padding: const EdgeInsets.all(SealSpace.xs),
          child: caption == null
              ? Icon(icon, size: size)
              : Text(
                  caption!,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
        ),
      ),
      onPressed: onPressed,
    ),
  );
}

class _MenuButton extends StatefulWidget {
  const _MenuButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.menu,
    required this.onMenu,
    this.caption,
  });
  final String tooltip;
  final IconData icon;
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
    notify(true);
    try {
      await _controller.showFlyout<void>(
        placementMode: FlyoutPlacementMode.topCenter,
        builder: widget.menu,
      );
    } finally {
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
