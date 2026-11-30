// What is drawn over the video: the top bar, the seek bar and the row of buttons and menus.
import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';

import '../../core/emby/models/base_item.dart';
import '../../core/emby/models/media_stream.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/media.dart' show BackButton, episodeCode;
import '../../core/widgets/seal_slider.dart';
import '../playback_logic.dart';
import '../playback_session.dart';
import 'seek_bar.dart';

const speeds = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0, 3.0];

String itemTitle(BaseItem item) => switch (item.type) {
      'Episode' => [item.seriesName, episodeCode(item), item.name],
      // A channel shows what is on air.
      'TvChannel' => [item.channelNumber, item.name, item.currentProgram?.name],
      _ => [item.name],
    }.whereType<String>().where((s) => s.isNotEmpty).join('  ·  ');

/// Fades from [color] at the bar's own edge of the picture to nothing, so text stays readable.
class _Scrim extends StatelessWidget {
  const _Scrim({required this.top, required this.child});
  final bool top;
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: top ? Alignment.topCenter : Alignment.bottomCenter,
            end: top ? Alignment.bottomCenter : Alignment.topCenter,
            colors: const [Color(0xD9000000), Color(0x00000000)],
          ),
        ),
        child: child,
      );
}

class PlayerTopBar extends StatelessWidget {
  const PlayerTopBar({super.key, required this.session, required this.onBack});
  final PlaybackSession session;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    // The channel list carries the programme on air; the item loaded for playback may not.
    final item = session.item;
    final shown = item == null ? null : session.episodes.where((e) => session.live && e.id == item.id).firstOrNull ?? item;
    return _Scrim(
        top: true,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(SealSpace.lg, SealSpace.lg, SealSpace.xl, SealSpace.xxl * 2),
          child: Row(
            spacing: SealSpace.md,
            children: [
              BackButton(onPressed: onBack),
              Expanded(
                child: Text(
                  shown == null ? '' : itemTitle(shown),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: FluentTheme.of(context).typography.bodyStrong,
                ),
              ),
            ],
          ),
        ),
      );
  }
}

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
  final VoidCallback onScreenshot;
  final VoidCallback onSubtitleSearch;
  final VoidCallback onSubtitleStyle;
  final VoidCallback onDanmaku;

  /// Display names of the server's routes, and the one in use.
  final List<String> routes;
  final int route;
  final ValueChanged<int> onRoute;

  /// Called with true when a menu opens and false when it closes, so the bar stays up meanwhile.
  final ValueChanged<bool> onMenu;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final source = session.source;
    final audio = source == null ? const <MediaStream>[] : audioStreams(source);
    final subtitles = source == null ? const <MediaStream>[] : subtitleStreams(source);
    final seasonEpisodes = [
      for (final episode in session.episodes)
        if (episode.seasonId == session.item?.seasonId) episode,
    ];
    final chapters = session.item?.chapters ?? const <ChapterInfo>[];
    const numbers = TextStyle(fontSize: 13, fontFeatures: [FontFeature.tabularFigures()]);
    final live = session.live;

    MenuFlyoutItem choice(String text, bool selected, VoidCallback onPressed) => MenuFlyoutItem(
          leading: Icon(FluentIcons.check_mark, size: 12, color: selected ? null : const Color(0x00000000)),
          text: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis),
          onPressed: onPressed,
        );

    return _Scrim(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(SealSpace.xl, SealSpace.xxl * 2, SealSpace.xl, SealSpace.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!live) SeekBar(session: session),
            const SizedBox(height: SealSpace.xs),
            Row(
              children: [
                if (session.episodes.isNotEmpty)
                  _BarButton(
                    icon: FluentIcons.previous,
                    tooltip: live ? l10n.livePreviousChannel : l10n.playerPreviousEpisode,
                    onPressed: session.previous == null ? null : session.playPrevious,
                  ),
                _BarButton(
                  icon: session.finished
                      ? FluentIcons.refresh
                      : session.paused
                          ? FluentIcons.play_solid
                          : FluentIcons.pause,
                  tooltip: session.paused || session.finished ? l10n.play : l10n.playerPause,
                  onPressed: session.togglePause,
                  size: 18,
                ),
                if (session.episodes.isNotEmpty)
                  _BarButton(
                    icon: FluentIcons.next,
                    tooltip: live ? l10n.liveNextChannel : l10n.playerNextEpisode,
                    onPressed: session.next == null ? null : session.playNext,
                  ),
                _BarButton(
                  icon: session.muted || session.volume == 0 ? FluentIcons.volume_disabled : FluentIcons.volume3,
                  tooltip: session.muted ? l10n.playerUnmute : l10n.playerMute,
                  onPressed: session.toggleMute,
                ),
                SizedBox(
                  width: 96,
                  child: SealSlider(
                    semanticLabel: l10n.playerVolume(session.volume),
                    value: session.muted ? 0 : session.volume.toDouble(),
                    onChanged: (value) => session.setVolume(value.round()),
                  ),
                ),
                const SizedBox(width: SealSpace.lg),
                Text(
                  live ? l10n.liveNow : '${formatPosition(session.position)} / ${formatPosition(session.duration)}',
                  style: numbers,
                ),
                const Spacer(),
                _MenuButton(
                  icon: FluentIcons.closed_caption,
                  tooltip: l10n.mediaSubtitles,
                  onMenu: onMenu,
                  items: () => [
                    choice(
                      l10n.playerSubtitleOff,
                      session.subtitleIndex == null && session.localSubtitle == null,
                      () => session.setSubtitle(null),
                    ),
                    for (final s in subtitles)
                      choice(s.label, s.index == session.subtitleIndex, () => session.setSubtitle(s)),
                    for (final path in session.localSubtitles)
                      choice(
                        path.split(Platform.pathSeparator).last,
                        path == session.localSubtitle,
                        () => session.setLocalSubtitle(path),
                      ),
                    const MenuFlyoutSeparator(),
                    if (subtitles.isNotEmpty)
                      MenuFlyoutSubItem(
                        text: Text(l10n.playerSecondSubtitle),
                        items: (context) => [
                          choice(
                            l10n.playerSubtitleOff,
                            session.secondaryIndex == null,
                            () => session.setSecondarySubtitle(null),
                          ),
                          for (final s in subtitles)
                            if (s.index != session.subtitleIndex)
                              choice(
                                s.label,
                                s.index == session.secondaryIndex,
                                () => session.setSecondarySubtitle(s),
                              ),
                        ],
                      ),
                    MenuFlyoutItem(
                      leading: const Icon(FluentIcons.search, size: 12),
                      text: Text(l10n.onlineSubTitle),
                      onPressed: onSubtitleSearch,
                    ),
                    MenuFlyoutItem(
                      leading: const Icon(FluentIcons.font_size, size: 12),
                      text: Text(l10n.subStyleTitle),
                      onPressed: onSubtitleStyle,
                    ),
                  ],
                ),
                if (audio.length > 1)
                  _MenuButton(
                    icon: FluentIcons.music_note,
                    tooltip: l10n.mediaAudio,
                    onMenu: onMenu,
                    items: () => [
                      for (final s in audio) choice(s.label, s.index == session.audioIndex, () => session.setAudio(s)),
                    ],
                  ),
                if (chapters.length > 1)
                  _MenuButton(
                    icon: FluentIcons.bulleted_list,
                    tooltip: l10n.playerChapters,
                    onMenu: onMenu,
                    items: () {
                      final starts = session.chapterStarts;
                      final current = starts.lastIndexWhere((s) => s <= session.position);
                      return [
                        for (final (i, chapter) in chapters.indexed)
                          choice(
                            '${formatPosition(starts[i])}  ${chapter.name}',
                            i == current,
                            () => session.seek(starts[i]),
                          ),
                      ];
                    },
                  ),
                if (seasonEpisodes.length > 1)
                  _MenuButton(
                    icon: FluentIcons.playlist_music,
                    tooltip: live ? l10n.liveChannels : l10n.kindEpisodes,
                    onMenu: onMenu,
                    items: () => [
                      for (final episode in seasonEpisodes)
                        choice(
                          live
                              ? '${episode.channelNumber ?? ''} ${episode.name}'.trim()
                              : '${episode.indexNumber ?? ''}. ${episode.name}',
                          episode.id == session.item?.id,
                          () => session.open(
                            episode.id,
                            startTicks: episode.userData?.playbackPositionTicks ?? 0,
                          ),
                        ),
                    ],
                  ),
                if (session.sources.length > 1)
                  _MenuButton(
                    icon: FluentIcons.switch_widget,
                    tooltip: l10n.playerVersion,
                    onMenu: onMenu,
                    items: () => [
                      for (final s in session.sources)
                        choice(s.name ?? s.id, s.id == source?.id, () => session.setSource(s)),
                    ],
                  ),
                if (!live)
                  _MenuButton(
                  label: '${session.speed == session.speed.roundToDouble() ? session.speed.round() : session.speed}×',
                  tooltip: l10n.playerSpeed,
                  onMenu: onMenu,
                  items: () => [
                    for (final speed in speeds) choice('$speed×', speed == session.speed, () => session.setSpeed(speed)),
                    const MenuFlyoutSeparator(),
                    choice(
                      session.hwdecCurrent.isEmpty || session.hwdecCurrent == 'no'
                          ? l10n.playerSoftwareDecoding
                          : '${l10n.playerSoftwareDecoding}  (${l10n.playerNow(session.hwdecCurrent)})',
                      session.softwareDecoding,
                      session.toggleSoftwareDecoding,
                    ),
                  ],
                ),
                if (routes.length > 1)
                  _MenuButton(
                    icon: FluentIcons.internet_sharing,
                    tooltip: l10n.playerRoute,
                    onMenu: onMenu,
                    items: () => [
                      for (final (index, name) in routes.indexed) choice(name, index == route, () => onRoute(index)),
                    ],
                  ),
                if (!live) _BarButton(icon: FluentIcons.comment, tooltip: l10n.danmaku, onPressed: onDanmaku),
                _BarButton(icon: FluentIcons.camera, tooltip: l10n.playerScreenshot, onPressed: onScreenshot),
                _BarButton(
                  icon: session.fullscreen ? FluentIcons.back_to_window : FluentIcons.full_screen,
                  tooltip: session.fullscreen ? l10n.playerExitFullscreen : l10n.playerFullscreen,
                  onPressed: () => session.setFullscreen(!session.fullscreen),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _BarButton extends StatelessWidget {
  const _BarButton({required this.icon, required this.tooltip, required this.onPressed, this.size = 16});
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final double size;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: IconButton(
          icon: Padding(padding: const EdgeInsets.all(SealSpace.xs), child: Icon(icon, size: size)),
          onPressed: onPressed,
        ),
      );
}

/// A bar button that opens a menu above itself.
class _MenuButton extends StatefulWidget {
  const _MenuButton({
    required this.tooltip,
    required this.items,
    required this.onMenu,
    this.icon,
    this.label,
  });

  final IconData? icon;
  final String? label;
  final String tooltip;

  /// Built when the menu opens, so it shows the state of that moment.
  final List<MenuFlyoutItemBase> Function() items;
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
    widget.onMenu(true);
    await _controller.showFlyout<void>(
      placementMode: FlyoutPlacementMode.topCenter,
      builder: (context) => MenuFlyout(items: widget.items()),
    );
    widget.onMenu(false);
  }

  @override
  Widget build(BuildContext context) => FlyoutTarget(
        controller: _controller,
        child: Tooltip(
          message: widget.tooltip,
          child: IconButton(
            icon: Padding(
              padding: const EdgeInsets.all(SealSpace.xs),
              child: widget.icon != null
                  ? Icon(widget.icon, size: 16)
                  : Text(widget.label!, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
            ),
            onPressed: _open,
          ),
        ),
      );
}
