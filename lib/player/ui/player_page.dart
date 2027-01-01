// The player page: video shows through wherever this page paints nothing.
import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/emby/emby_client.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/log/app_log.dart';
import '../../core/router/panel_buttons.dart';
import '../../core/router/router.dart';
import '../../core/router/window_chrome.dart';
import '../../core/servers/servers.dart';
import '../../core/servers/account_scope.dart';
import '../../core/storage/app_storage.dart';
import '../../core/storage/watch_history.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/media.dart'
    show
        ErrorView,
        BackButton,
        episodeArtworkBatch,
        episodeCode,
        warmEmbyImages;
import '../../features/detail/detail_page.dart' show refreshPlaybackProgress;
import '../../features/beacon/beacon.dart';
import '../../features/beacon/beacon_panel.dart';
import '../../features/network/network_panel.dart';
import '../../features/offline/offline_manager.dart';
import '../../features/offline/offline_record.dart';
import '../../features/trakt/trakt.dart';
import '../danmaku/dandanplay.dart';
import '../danmaku/danmaku_overlay.dart';
import '../danmaku/danmaku_stage.dart';
import '../playback_logic.dart';
import '../playback_session.dart';
import '../player_prefs.dart';
import 'crt_exit.dart';
import 'player_controls.dart';
import 'player_overlays.dart';
import 'search_dialogs.dart';
import 'side_panels.dart';

const _hideAfter = Duration(seconds: 3);

enum _Panel { subtitleStyle, danmaku, room, network }

class PlayerPage extends ConsumerWidget {
  const PlayerPage({
    super.key,
    required this.itemId,
    this.startTicks = 0,
    this.selection = PlaybackSelection.none,
    this.launch,
    this.downloadId,
  });
  final String? downloadId;
  final RoomLaunch? launch;
  final String itemId;
  final int startTicks;

  /// Tracks picked on the detail page; the source's own defaults when empty.
  final PlaybackSelection selection;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (downloadId != null) {
      final copy = ref.watch(
        offlineProvider.select((rows) => rows[downloadId]),
      );
      if (copy == null) return const AccountUnavailable();
      return _Player(
        key: ValueKey(copy.id),
        page: this,
        copy: copy,
        client: ref.watch(accountClientProvider(copy.serverId)),
      );
    }
    final client = ref.watch(embyProvider);
    if (client == null) return const AccountUnavailable();
    final account = ref.watch(currentServerProvider)?.id;
    return _Player(key: ValueKey(account), page: this, client: client);
  }
}

class _Player extends ConsumerStatefulWidget {
  const _Player({super.key, required this.page, this.client, this.copy});
  final PlayerPage page;
  final EmbyClient? client;
  final OfflineRecord? copy;

  @override
  ConsumerState<_Player> createState() => _PlayerPageState();
}

class _PlayerPageState extends ConsumerState<_Player>
    with WidgetsBindingObserver {
  late final PlaybackSession _session;
  late final ProviderContainer _container;
  late final ProviderContainer _root;
  ProviderSubscription<ProviderContainer>? _accountLease;
  final _focus = FocusNode();
  Timer? _hideTimer;
  Timer? _toastTimer;
  String? _toast;
  bool _chrome = true;
  bool _leaving = false;
  bool _overCaption = false;
  bool _overTools = false;
  bool _fullscreen = false;
  Object? _roomAlert;
  bool _typing = false;
  int _openMenus = 0;
  _Panel? _panel;

  late final _danmaku = DanmakuLoader(
    ref.read(stateBoxProvider),
    _session.accountId,
  );
  (String, String?)? _danmakuItem;
  Object? _densitySource;
  List<double> _density = const [];
  Object? _thumbnailTarget;
  List<DanmakuComment> _shown = const [];
  Object? _shownFrom;

  @override
  void initState() {
    super.initState();
    CrtExit.prepare();
    WidgetsBinding.instance.addObserver(this);
    FocusManager.instance.addListener(_panelFocusChanged);
    _container = ProviderScope.containerOf(context, listen: false);
    final copy = widget.copy;
    final account = copy?.serverId ?? ref.read(currentServerProvider)?.id;
    _root = ref.read(appContainerProvider);
    if (_root != _container && account != null) {
      _accountLease = _root.listen(
        accountContainerProvider(account),
        (_, _) {},
      );
    }
    _session = PlaybackSession(
      widget.client,
      ref.read(stateBoxProvider),
      accountId: account,
      history: account == null
          ? null
          : _root.read(watchHistoryProvider.notifier).track(account),
      options: ref.read(playerOptionsProvider),
      userOptions: ref.read(userMpvConfProvider).options,
      subtitleDir: subtitleFilesDir(ref.read(supportDirProvider), account),
      liveDirect: ref.read(prefLiveDirect.provider),
      strmDirect:
          account != null &&
          ref.read(savedAccountProvider(account))?.strmDirect == true,
      onWatched: (item) {
        if (widget.client case final client?) recordWatched(ref, item, client);
      },
      downloads: _root.read(offlineProvider.notifier),
    );
    // After the assignment: opening notifies at once, and the listener reads `_session`.
    _session.addListener(_changed);
    final page = widget.page;
    final launch = page.launch;
    if (copy != null && launch != null) {
      _session.openRoom(
        launch,
        copy.item.id,
        PlaybackSelection(sourceId: copy.source.id),
        copy.localPlayed ? 0 : copy.localPositionTicks,
        download: copy,
      );
    } else if (copy != null) {
      _session.openOffline(copy, _root.read(visibleDownloadsProvider));
    } else if (launch == null) {
      _session.open(
        page.itemId,
        startTicks: page.startTicks,
        selection: page.selection,
      );
    } else {
      _session.openRoom(launch, page.itemId, page.selection, page.startTicks);
    }
    _danmaku.addListener(_changed);
    if (widget.client != null) {
      _danmaku.client = DandanplayClient(
        appId: ref.read(secretDandanplayAppId.provider),
        appSecret: ref.read(secretDandanplayAppSecret.provider),
        chConvert: ref.read(prefDanmakuConvert.provider),
        sources: [
          for (final source in danmakuSources(
            ref.read(prefDanmakuSources.provider),
          ))
            if (source.enabled) source.url,
        ],
      );
    }
    _wake();
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _toastTimer?.cancel();
    FocusManager.instance.removeListener(_panelFocusChanged);
    WidgetsBinding.instance.removeObserver(this);
    _focus.dispose();
    _session.removeListener(_changed);
    _danmaku.dispose();
    // The pages underneath show progress and "next up"; refresh them once the server has the stop report.
    unawaited(
      _session.close().whenComplete(() {
        try {
          if (_session.playedDownload) {
            unawaited(_root.read(offlineProvider.notifier).sync());
          }
          if (_session.openedItems.isEmpty || _accountLease?.closed == true) {
            return;
          }
          for (final container in {_container, _root}) {
            if (container.read(currentServerProvider)?.id ==
                _session.accountId) {
              refreshPlaybackProgress(container, _session.openedItems);
            }
          }
        } finally {
          _accountLease?.close();
        }
      }),
    );
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    if (_session.fullscreen != _fullscreen) {
      _fullscreen = _session.fullscreen;
      _overTools = _overCaption = false;
      _wake();
    }
    final room = _session.room;
    final alert =
        room?.request ??
        _session.roomProblem ??
        switch (room) {
          _ when room?.ready == false => 'reconnecting',
          _ when _session.requestSent => 'sent',
          _ when _session.waitingForGroup => 'waiting',
          _ => null,
        };
    if (alert != _roomAlert) {
      _roomAlert = alert;
      if (alert != null) _wake();
    }
    // A new item (first load, or the next episode) needs its own comments.
    final item = _session.item;
    final target = (_session.episodes, item?.id);
    if (!_session.offline &&
        !_session.loading &&
        item != null &&
        _session.episodes.isNotEmpty &&
        _thumbnailTarget != target) {
      _thumbnailTarget = target;
      final episodes = _session.episodes
          .where(
            (episode) => _session.live || episode.seasonId == item.seasonId,
          )
          .toList();
      warmEmbyImages(
        ref,
        episodeArtworkBatch(episodes, item.id).map(episodeThumbnail),
        isCurrent: () => _thumbnailTarget == target,
      );
    }
    final match = (item?.id, _session.source?.id);
    if (!_session.offline &&
        item != null &&
        !_session.loading &&
        match != _danmakuItem &&
        !_session.live &&
        ref.read(prefDanmakuOn.provider)) {
      _danmakuItem = (item.id, _session.source?.id);
      unawaited(
        _danmaku.load(
          item,
          fingerprint: _session.fingerprint,
          seconds: _session.duration.round(),
        ),
      );
    }
    setState(() {});
  }

  void _danmakuSwitched(bool on) {
    _danmakuItem = null;
    on ? _changed() : _danmaku.clear();
  }

  void _menuChanged(bool open) {
    if (!mounted) return;
    _openMenus += open ? 1 : -1;
    if (_openMenus == 0 && _panel == null) _focus.requestFocus();
    _wake();
  }

  Future<T?> _dialog<T>(Widget dialog) async {
    _menuChanged(true);
    try {
      await setInputMethod(true);
      if (!mounted) return null;
      return await showDialog<T>(context: context, builder: (_) => dialog);
    } finally {
      _menuChanged(false);
      if (mounted) await setInputMethod(false);
    }
  }

  Future<void> _searchSubtitles() async {
    final item = _session.item;
    if (item == null) return;
    final path = await _dialog<String>(
      OnlineSubtitleDialog(item: item, directory: _session.subtitleDir),
    );
    if (path != null) _session.setLocalSubtitle(path);
  }

  Future<void> _matchDanmaku() async {
    final item = _session.item, client = _danmaku.client;
    if (item == null || client == null) return;
    final anime = await _dialog<DanmakuAnime>(
      DanmakuMatchDialog(client: client, keyword: item.seriesName ?? item.name),
    );
    if (mounted && anime != null && _session.item?.id == item.id) {
      await _danmaku.choose(anime);
    }
  }

  void _switchRoute(int index) {
    final account = _session.accountId;
    if (account == null) return;
    final server = ref.read(savedAccountProvider(account));
    if (server == null || index == server.route) return;
    ref.read(serversProvider.notifier).put(server.copyWith(route: index));
  }

  Widget _toolbarButton(Widget child) => MouseRegion(
    onEnter: (_) {
      _overTools = true;
      _wake();
    },
    onExit: (_) {
      _overTools = false;
      _wake();
    },
    child: child,
  );

  bool get _editingText {
    final focused = FocusManager.instance.primaryFocus?.context;
    return focused?.widget is EditableText ||
        focused?.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _session.endForward(cancel: true);
  }

  void _panelFocusChanged() {
    if (!_focus.hasFocus || _editingText) _session.endForward(cancel: true);
    final typing = _panel != null && _focus.hasFocus && _editingText;
    if (_typing == typing) return;
    _typing = typing;
    if (_openMenus == 0) unawaited(setInputMethod(typing));
  }

  void _togglePanel(_Panel panel) {
    setState(() => _panel = _panel == panel ? null : panel);
    if (_openMenus == 0) _focus.requestFocus();
    _wake();
  }

  /// Shows the bars and restarts the timer that hides them.
  void _wake() {
    _hideTimer?.cancel();
    _hideTimer = Timer(_hideAfter, () {
      if (mounted &&
          !_overCaption &&
          !_overTools &&
          _openMenus == 0 &&
          _panel == null &&
          !_session.paused) {
        setState(() => _chrome = false);
      }
    });
    if (!_chrome) setState(() => _chrome = true);
  }

  void _say(String message) {
    _toastTimer?.cancel();
    setState(() => _toast = message);
    _toastTimer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _toast = null);
    });
  }

  void _leave() {
    if (_leaving || ModalRoute.isCurrentOf(context) == false) return;
    _leaving = true;
    if (!_session.loading && _session.error == null) CrtExit.show(context);
    context.canPop() ? context.pop() : context.go(AppDestination.home.path);
  }

  void _back() {
    if (_panel != null) {
      _togglePanel(_panel!);
    } else if (_session.fullscreen) {
      _session.setFullscreen(false);
    } else {
      _leave();
    }
  }

  void _volume(int delta) {
    _session.setVolume(_session.volume + delta * _session.volumeStep);
    _say(AppLocalizations.of(context).playerVolume(_session.volume));
  }

  void _speed(int step) {
    if (!_session.canSetSpeed) return;
    final index = (speeds.indexOf(_session.speed) + step).clamp(
      0,
      speeds.length - 1,
    );
    _session.setSpeed(speeds[index]);
    _say('${speeds[index]}×');
  }

  void _screenshot() {
    final l10n = AppLocalizations.of(context);
    final directory = ref.read(prefScreenshotDir.provider);
    try {
      final path = _session.screenshot(
        directory: directory.isEmpty ? defaultScreenshotDir() : directory,
        format: ref.read(prefScreenshotFormat.provider),
        subtitles: ref.read(prefScreenshotSubtitles.provider),
      );
      _say(l10n.playerScreenshotSaved(path));
    } on Object catch (error, stack) {
      AppLog.error('screenshot failed', error, stack);
      _say(l10n.playerScreenshotFailed);
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) {
      if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
        _session.endForward(cancel: event.synthesized);
      }
      return KeyEventResult.ignored;
    }
    final ctrl = HardwareKeyboard.instance.isControlPressed;
    final key = event.logicalKey;
    if (key != LogicalKeyboardKey.escape && _editingText) {
      return KeyEventResult.ignored;
    }
    if (key == LogicalKeyboardKey.space) {
      _session.togglePause();
    } else if (key == LogicalKeyboardKey.arrowLeft) {
      _session.seekBy(_session.seekStep(ahead: false, large: ctrl));
    } else if (key == LogicalKeyboardKey.arrowRight) {
      if (ctrl && !_session.holdingForward) {
        _session.endForward(cancel: true);
        _session.seekBy(_session.seekStep(ahead: true, large: true));
      } else if (event is KeyDownEvent) {
        _session.beginForward();
      }
    } else if (key == LogicalKeyboardKey.arrowUp) {
      _volume(1);
    } else if (key == LogicalKeyboardKey.arrowDown) {
      _volume(-1);
    } else if (key == LogicalKeyboardKey.keyF) {
      _session.setFullscreen(!_session.fullscreen);
    } else if (key == LogicalKeyboardKey.escape) {
      _back();
    } else if (key == LogicalKeyboardKey.keyM) {
      _session.toggleMute();
    } else if (key == LogicalKeyboardKey.keyS) {
      _screenshot();
    } else if (key == LogicalKeyboardKey.bracketLeft) {
      _speed(-1);
    } else if (key == LogicalKeyboardKey.bracketRight) {
      _speed(1);
    } else if (key == LogicalKeyboardKey.keyN) {
      _session.playNext();
    } else if (key == LogicalKeyboardKey.keyP) {
      _session.playPrevious();
    } else if (key == LogicalKeyboardKey.pageUp) {
      _session.previousChapter();
    } else if (key == LogicalKeyboardKey.pageDown) {
      _session.nextChapter();
    } else {
      return KeyEventResult.ignored;
    }
    _wake();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final session = _session;
    final failed = session.error != null;
    final room = session.room;
    final chrome = _chrome || session.paused || failed || session.finished;
    final next = session.next;
    final account = session.accountId;
    final server = session.offline || account == null
        ? null
        : ref.watch(savedAccountProvider(account));
    final skippable = session.skippable;
    final size = MediaQuery.sizeOf(context);
    if (account != null) {
      ref.listen(accountClientProvider(account), (_, client) {
        if (client != null) session.switchClient(client);
      });
    }
    ref.listen(
      subtitleStyleProvider,
      (_, style) => session.setProperties(style),
    );
    ref.listen(prefDanmakuOn.provider, (_, on) => _danmakuSwitched(on));
    final filter = ref.watch(danmakuFilterProvider);
    final source = (_danmaku.comments, filter);
    if (source != _shownFrom) {
      _shownFrom = source;
      _shown = filterDanmaku(_danmaku.comments, filter);
    }
    final heat =
        ref.watch(prefDanmakuHeat.provider) &&
        ref.watch(prefDanmakuOn.provider);
    final offset = ref.watch(prefDanmakuOffset.provider);
    final densitySource = (_shown, session.duration, offset, heat);
    if (_densitySource != densitySource) {
      _densitySource = densitySource;
      _density = heat
          ? danmakuDensity(_shown, session.duration, offset: offset)
          : const [];
    }
    final back = BackButton(onPressed: _leave);
    final tools = [
      if (!session.offline)
        _toolbarButton(
          NetworkButton(
            key: const Key('networkButton'),
            onPressed: () => _togglePanel(_Panel.network),
          ),
        ),
      _toolbarButton(
        BeaconButton(
          key: const Key('beaconButton'),
          player: session,
          onPressed: () => _togglePanel(_Panel.room),
        ),
      ),
      if (!session.fullscreen) _toolbarButton(const PlayerPinButton()),
    ];
    final player = WindowChromeHost(
      playback: true,
      fullscreen: session.fullscreen,
      onButtonHover: (over) {
        _overCaption = over;
        _wake();
      },
      child: Focus(
        focusNode: _focus,
        autofocus: true,
        // Only here to receive the shortcuts. As a semantics node it would swallow the
        // controls below into one merged node.
        includeSemantics: false,
        onKeyEvent: _onKey,
        child: Listener(
          onPointerSignal: (signal) {
            if (signal is PointerScrollEvent &&
                _openMenus == 0 &&
                _panel == null) {
              _volume(signal.scrollDelta.dy < 0 ? 1 : -1);
            }
          },
          child: MouseRegion(
            cursor: chrome ? MouseCursor.defer : SystemMouseCursors.none,
            onHover: (_) => _wake(),
            child: ColoredBox(
              // Opaque until there is a picture to show, and again when playback has failed.
              color:
                  failed ||
                      session.loading &&
                          session.retrying == 0 &&
                          session.position == 0
                  ? const Color(0xFF000000)
                  : const Color(0x00000000),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      _focus.requestFocus();
                      session.togglePause();
                      _wake();
                    },
                    onDoubleTap: () =>
                        session.setFullscreen(!session.fullscreen),
                  ),
                  if (!failed &&
                      !session.offline &&
                      _shown.isNotEmpty &&
                      ref.watch(prefDanmakuOn.provider))
                    DanmakuOverlay(session: session, comments: _shown),
                  if (session.error case final VersionMissing missing)
                    Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(24, 68, 24, 24),
                        child: VersionPicker(
                          missing: missing,
                          onSelected: room?.ready == true
                              ? session.chooseAlternative
                              : null,
                          onOnline:
                              missing.downloads.isNotEmpty && session.canStream
                              ? () => session.chooseAlternative(null)
                              : null,
                        ),
                      ),
                    )
                  else if (session.error case final BeaconError e)
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 480),
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(SealSpace.xl),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            spacing: SealSpace.md,
                            children: [
                              InfoBar.error(
                                title: Text(beaconMessage(context, e.code)),
                              ),
                              Wrap(
                                spacing: SealSpace.sm,
                                children: [
                                  Button(
                                    onPressed: _leave,
                                    child: Text(l10n.back),
                                  ),
                                  if (room != null && e.code != 'stale_media')
                                    FilledButton(
                                      onPressed: session.retry,
                                      child: Text(l10n.retry),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                  else if (failed)
                    ErrorView(
                      error: session.offline
                          ? l10n.offlinePlaybackError
                          : room == null
                          ? session.error!
                          : roomPlaybackMessage(context, session.error!),
                      onRetry: session.retry,
                    )
                  else if (session.loading ||
                      session.buffering ||
                      session.seeking && session.slow)
                    IgnorePointer(
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          spacing: SealSpace.md,
                          children: [
                            const ProgressRing(),
                            if (session.retrying > 0)
                              Pill(l10n.playerReconnecting(session.retrying, 5))
                            else if (session.slow)
                              Pill(l10n.playerSlow),
                          ],
                        ),
                      ),
                    ),
                  if (session.holdingForward || _toast != null)
                    Align(
                      alignment: const Alignment(0, -0.7),
                      child: IgnorePointer(
                        child: Pill(
                          session.holdingForward
                              ? '▶▶  ${session.speed}×'
                              : _toast!,
                        ),
                      ),
                    ),
                  if (session.countdown != null && next != null)
                    Positioned(
                      // Clear of an open side panel.
                      right: SealSpace.xl + (_panel == null ? 0 : 340),
                      bottom: chrome ? 160 : 24,
                      child: NextCard(
                        title: '${episodeCode(next)} ${next.name}'.trim(),
                        seconds: session.countdown!,
                        onPlay: session.playNext,
                        onCancel: session.cancelCountdown,
                      ),
                    ),
                  if (skippable != null)
                    Positioned(
                      // Clear of an open side panel.
                      right: SealSpace.xl + (_panel == null ? 0 : 340),
                      bottom: chrome ? 160 : 24,
                      child: FilledButton(
                        onPressed: session.skip,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: SealSpace.sm,
                            vertical: SealSpace.xs,
                          ),
                          child: Text(
                            skippable == SkipKind.intro
                                ? l10n.playerSkipIntro
                                : l10n.playerSkipCredits,
                          ),
                        ),
                      ),
                    ),
                  // Hidden bars take no clicks, so a click on the bare picture pauses.
                  IgnorePointer(
                    ignoring: !chrome,
                    child: AnimatedOpacity(
                      opacity: chrome ? 1 : 0,
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 180),
                      child: Column(
                        children: [
                          if (!session.fullscreen && chrome)
                            WindowChromeBar(
                              leading: back,
                              overVideo: true,
                              actions: tools,
                            )
                          else if (chrome)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                              child: Row(
                                spacing: SealSpace.sm,
                                children: [back, const Spacer(), ...tools],
                              ),
                            ),
                          const Spacer(),
                          if (!failed)
                            PlayerBottomBar(
                              session: session,
                              density: _density,
                              onScreenshot: _screenshot,
                              onSubtitleSearch: _searchSubtitles,
                              onSubtitleStyle: () =>
                                  _togglePanel(_Panel.subtitleStyle),
                              onDanmaku: () => _togglePanel(_Panel.danmaku),
                              routes: [
                                for (final route
                                    in server?.routes ?? const <ServerRoute>[])
                                  route.name.isEmpty
                                      ? Uri.parse(route.url).host
                                      : route.name,
                              ],
                              route: server?.route ?? 0,
                              onRoute: _switchRoute,
                              onMenu: _menuChanged,
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (size.height >= 160 &&
                      _panel != null &&
                      (_panel == _Panel.room ||
                          _panel == _Panel.network ||
                          !failed))
                    Positioned(
                      top: 60,
                      right: SealSpace.md,
                      width: (size.width - 2 * SealSpace.md)
                          .clamp(0, 340)
                          .toDouble(),
                      bottom: size.height >= 320 ? 140 : SealSpace.md,
                      child: switch (_panel!) {
                        _Panel.room || _Panel.network => SidePanel(
                          key: ValueKey(_panel),
                          title: _panel == _Panel.room
                              ? l10n.watchTogether
                              : l10n.netSwitchTitle,
                          onClose: _back,
                          children: [
                            if (_panel == _Panel.room)
                              BeaconPanel(player: session)
                            else
                              const NetworkPanel(),
                          ],
                        ),
                        _Panel.subtitleStyle => SubtitleStylePanel(
                          session: session,
                          onMenu: _menuChanged,
                          onClose: () => _togglePanel(_Panel.subtitleStyle),
                        ),
                        _Panel.danmaku => DanmakuPanel(
                          loader: _danmaku,
                          onClose: () => _togglePanel(_Panel.danmaku),
                          onMatch: _matchDanmaku,
                        ),
                      },
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: player,
    );
  }
}
