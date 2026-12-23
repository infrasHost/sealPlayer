import 'dart:async';
import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart' show StateProvider;
import 'package:go_router/go_router.dart';

import '../../features/beacon/beacon_panel.dart';
import '../../features/home/home_page.dart';
import '../../features/network/network_panel.dart';
import '../../features/offline/offline_widgets.dart';
import '../../features/offline/offline_manager.dart';
import '../../features/servers/server_dialog.dart';
import '../../features/library/library_page.dart';
import '../../features/search/search_page.dart';
import '../../features/seerr/seerr_providers.dart';
import '../../features/seerr/seerr_widgets.dart';
import '../../features/servers/server_picker.dart';
import '../../features/servers/server_avatar.dart';
import '../../features/servers/server_editor.dart';
import '../../features/servers/server_actions.dart';
import '../../features/servers/login_page.dart';
import '../../features/settings/network_notice.dart';
import '../../features/settings/network_setup.dart';
import '../net/network_boot.dart';
import '../l10n/app_localizations.dart';
import '../servers/servers.dart';
import '../servers/account_scope.dart';
import '../storage/library_prefs.dart';
import '../theme/tokens.dart';
import '../widgets/content_motion.dart';
import '../widgets/glass_menu.dart';
import 'panel_buttons.dart';
import 'router.dart';
import 'window_chrome.dart';

const _tabs = [
  AppDestination.home,
  AppDestination.library,
  AppDestination.favorites,
  AppDestination.discover,
];

class BrowsePane extends StatelessWidget {
  const BrowsePane({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return MediaQuery(
      data: media.copyWith(
        padding: EdgeInsets.only(
          top: media.size.width < SealSpace.stackedWidth ? 114 : 66,
          bottom: 76,
        ),
      ),
      child: child,
    );
  }
}

/// Browsing chrome only. Sign-in and the transparent player live outside this route.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, required this.location, required this.child});
  final String location;
  final Widget child;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  static const _searchWithActions = 176.0;
  final _serverFlyout = FlyoutController();
  final _networkFlyout = FlyoutController();
  final _beaconFlyout = FlyoutController();
  final _offlineFlyout = FlyoutController();
  final _input = TextEditingController();
  final _focus = FocusNode();
  final _anchor = LayerLink();
  final _historyScroll = ScrollController();
  bool _historyOpen = false;
  int _highlight = -1;
  String _typed = '';
  Timer? _debounce;
  var _selected = AppDestination.home;
  var _searching = false;
  bool _seerr = false;
  StateProvider<List<String>> get _historySource =>
      recentSearchesProvider(_seerr);
  double _refreshTurns = 0;
  bool _compactInput = false;

  @override
  void initState() {
    super.initState();
    _input.addListener(_changed);
    _focus.addListener(_focusChanged);
  }

  void _closePopovers({FlyoutController? except}) {
    for (final controller in [
      _serverFlyout,
      _networkFlyout,
      _offlineFlyout,
      _beaconFlyout,
    ]) {
      if (controller != except && controller.isAttached && controller.isOpen) {
        controller.forceClose();
      }
    }
  }

  Future<void> _openPanel(FlyoutController controller) async {
    _closePopovers(except: controller);
    if (controller.isOpen) {
      controller.close();
      return;
    }
    final network = controller == _networkFlyout;
    final offline = controller == _offlineFlyout;
    if (offline) unawaited(ref.read(offlineProvider.notifier).checkFiles());
    final action = await controller.showToolbarFlyout(
      placementMode: network
          ? FlyoutPlacementMode.bottomLeft
          : FlyoutPlacementMode.bottomRight,
      builder: (flyout, close) {
        final labels = AppLocalizations.of(flyout);
        final size = MediaQuery.sizeOf(flyout);
        final height =
            (size.height - (size.width < SealSpace.stackedWidth ? 124 : 76))
                .clamp(0.0, network ? 580.0 : 560.0);
        void leave(VoidCallback action) => Navigator.pop(flyout, action);
        void settings(String path) => leave(() => context.push(path));
        final title = FluentTheme.of(flyout).typography.bodyStrong;
        return WindowGlass(
          radius: 18,
          child: Container(
            key: offline
                ? const Key('offlineFlyout')
                : network
                ? const Key('networkFlyout')
                : const Key('beaconFlyout'),
            width: (size.width - 24).clamp(
              0.0,
              network || offline ? 380.0 : 384.0,
            ),
            constraints: BoxConstraints(maxHeight: height),
            padding: const EdgeInsets.all(SealSpace.md),
            child: offline
                ? OfflinePanel(
                    onClose: close,
                    onNavigate: leave,
                    openCenter: () => settings(offlinePath),
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: SealSpace.sm,
                    children: [
                      Row(
                        spacing: SealSpace.sm,
                        children: [
                          Expanded(
                            child: network
                                ? Text(labels.netSwitchTitle, style: title)
                                : BeaconStatus(
                                    builder: (label, color, _, _) => Tooltip(
                                      message: label,
                                      child: Text(
                                        label,
                                        style: title?.copyWith(color: color),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ),
                          ),
                          PanelCloseButton(onPressed: close),
                        ],
                      ),
                      Flexible(
                        child: network
                            ? NetworkPanel(
                                onManageFeeds: () =>
                                    settings('/settings?tab=network&section=2'),
                              )
                            : BeaconPanel(
                                compact: true,
                                dialogContext: context,
                                onNavigate: leave,
                              ),
                      ),
                      if (network) ...[
                        const Divider(),
                        panelNavigationButton(
                          onPressed: () => settings('/settings?tab=network'),
                          label: labels.netOpenFull,
                        ),
                      ],
                    ],
                  ),
          ),
        );
      },
    );
    if (mounted) action?.call();
  }

  int _searchVisit = 0;
  void _openSearch() {
    _closePopovers();
    if (widget.location == AppDestination.search.path) return;
    _compactInput = false;
    final visit = ++_searchVisit;
    context.push(AppDestination.search.path).then((_) {
      if (mounted && visit == _searchVisit) _endSearch();
    });
  }

  bool get _composing =>
      _input.value.composing.isValid && !_input.value.composing.isCollapsed;

  void _changed() {
    if (_composing) {
      _debounce?.cancel();
      return;
    }
    if (_typed != _input.text) {
      _typed = _input.text;
      if (_focus.hasFocus) _showHistory();
    }
    _debounce?.cancel();
    if (_seerr || _input.text.trim() == ref.read(searchTermProvider)) {
      return;
    }
    _debounce = Timer(
      const Duration(milliseconds: 400),
      () => _submit(live: true),
    );
  }

  void _submit({bool live = false}) {
    _debounce?.cancel();
    if (_composing ||
        ModalRoute.isCurrentOf(context) == false ||
        (widget.location != _selected.path &&
            widget.location != AppDestination.search.path)) {
      return;
    }
    final term = _input.text.trim();
    if (!live || _matches(ref.read(_historySource)).isEmpty) {
      _hideHistory();
    }
    if (_seerr) {
      if (live) return;
      if (term.isNotEmpty && term == ref.read(seerrSearchTermProvider)) {
        refreshSeerr(ref);
      }
      submitSearch(ref, term, seerr: true);
      return;
    }
    if (!live && term.isNotEmpty && term == ref.read(searchTermProvider)) {
      refreshSearch(ref);
    }
    submitSearch(ref, term);
    if (term.isNotEmpty) _openSearch();
  }

  void _focusChanged() => _focus.hasFocus ? _showHistory() : _hideHistory();

  void _showHistory() {
    if (!mounted || !ref.read(prefSearchHistory.provider)) return;
    setState(() {
      _historyOpen = true;
      _highlight = -1;
    });
    if (_historyScroll.hasClients) _historyScroll.jumpTo(0);
  }

  void _hideHistory() {
    if (mounted && _historyOpen) setState(() => _historyOpen = false);
  }

  List<String> _matches(List<String> recent) {
    if (!_historyOpen || !ref.read(prefSearchHistory.provider)) return const [];
    final term = _input.text.trim().toLowerCase();
    return recent.where((q) => q.toLowerCase().contains(term)).toList();
  }

  void _choose(String term) {
    _input.value = TextEditingValue(
      text: term,
      selection: TextSelection.collapsed(offset: term.length),
    );
    _submit();
  }

  KeyEventResult _historyKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent || _composing) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape && _historyOpen) {
      _hideHistory();
      return KeyEventResult.handled;
    }
    final matches = _matches(ref.read(_historySource));
    if (matches.isEmpty) return KeyEventResult.ignored;
    if (key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.arrowDown) {
      _debounce?.cancel();
      final down = key == LogicalKeyboardKey.arrowDown;
      setState(
        () => _highlight = _highlight < 0 && !down
            ? matches.length - 1
            : (_highlight + (down ? 1 : -1)) % matches.length,
      );
      final selected = _rowKeys[_highlight].currentContext;
      if (selected != null) Scrollable.ensureVisible(selected, alignment: .5);
      return KeyEventResult.handled;
    }
    if ((key == LogicalKeyboardKey.enter ||
            key == LogicalKeyboardKey.numpadEnter) &&
        _highlight >= 0 &&
        _highlight < matches.length) {
      _choose(matches[_highlight]);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  final _rowKeys = List.generate(12, (_) => GlobalKey());

  Widget _history(AppLocalizations l, List<String> matches) =>
      TextFieldTapRegion(
        child: ExcludeFocus(
          child: WindowGlass(
            key: const Key('searchHistory'),
            radius: 14,
            child: SingleChildScrollView(
              controller: _historyScroll,
              padding: const EdgeInsets.all(7),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    child: Text(
                      l.recentSearches,
                      style: const TextStyle(color: SealColors.textSecondary),
                    ),
                  ),
                  for (final (i, query) in matches.indexed)
                    Row(
                      key: _rowKeys[i],
                      children: [
                        Expanded(
                          child: GlassMenuRow(
                            item: MenuFlyoutItem(
                              closeAfterClick: false,
                              selected: _highlight == i,
                              leading: const Icon(
                                FluentIcons.history,
                                size: 14,
                              ),
                              text: Text(
                                query,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              onPressed: () => _choose(query),
                            ),
                          ),
                        ),
                        Tooltip(
                          message: l.searchRemoveHistory,
                          child: IconButton(
                            key: ValueKey('removeSearch:$query'),
                            icon: const Icon(FluentIcons.clear, size: 12),
                            onPressed: () {
                              _debounce?.cancel();
                              _highlight = -1;
                              saveSearchHistory(
                                ref,
                                ref
                                    .read(_historySource)
                                    .where((s) => s != query)
                                    .toList(),
                                seerr: _seerr,
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  const Divider(),
                  GlassMenuRow(
                    item: MenuFlyoutItem(
                      closeAfterClick: false,
                      text: Text(l.searchClearHistory),
                      onPressed: () {
                        _debounce?.cancel();
                        saveSearchHistory(ref, [], seerr: _seerr);
                        _hideHistory();
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

  void _endSearch() {
    _hideHistory();
    _closePopovers();
    _searchVisit++;
    if (_compactInput) setState(() => _compactInput = false);
    ref.read(searchAllProvider.notifier).state = false;
    _focus.unfocus();
    _debounce?.cancel();
    ref.read(searchTermProvider.notifier).state = '';
    ref.read(seerrSearchTermProvider.notifier).state = '';
    _input.clear();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _serverFlyout.dispose();
    _networkFlyout.dispose();
    _beaconFlyout.dispose();
    _offlineFlyout.dispose();
    _historyScroll.dispose();
    _focus.removeListener(_focusChanged);
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _tab(AppDestination tab) {
    _endSearch();
    if (tab == AppDestination.home) refreshHome(ref);
    context.go(tab.path);
  }

  void _refresh() {
    if (_searching) return refreshSearch(ref);
    switch (_selected) {
      case AppDestination.home:
        refreshHome(ref);
      case AppDestination.library:
        refreshLibraries(ref);
      case AppDestination.favorites:
        refreshFavorites(ref);
      case AppDestination.discover:
        if (_seerr) {
          ref.invalidate(seerrSessionProvider);
          refreshSeerr(ref);
        }
      default:
        return;
    }
  }

  Widget _servers(AppLocalizations l, double width) {
    final current = ref.watch(currentServerProvider);
    final iconOnly = width < 68 + 2 * _Press.padding;
    return ChromeControl(
      child: WindowGlass(
        child: ServerPicker(
          key: const Key('serverPicker'),
          controller: _serverFlyout,
          onBeforeOpen: () => _closePopovers(except: _serverFlyout),
          buttonBuilder: (context, open, controller) => _Press(
            label: l.navServers,
            semanticLabel: current == null
                ? l.navServers
                : '${l.navServers}: ${current.displayName}',
            onPressed: open,
            horizontalPadding: iconOnly ? 0 : _Press.padding,
            child: ConstrainedBox(
              constraints: iconOnly
                  ? const BoxConstraints.tightFor(width: browseChromeHeight)
                  : BoxConstraints(maxWidth: width - 2 * _Press.padding),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 9,
                children: [
                  if (current == null)
                    const Icon(FluentIcons.server, size: 16)
                  else
                    ServerAvatar(server: current, size: 22),
                  if (!iconOnly) ...[
                    Flexible(
                      child: Text(
                        current?.displayName ?? l.navServers,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    FlyoutChevron(controller),
                  ],
                ],
              ),
            ),
          ),
          onSelect: (server) {
            if (current?.id == server.id) return;
            _endSearch();
            context.go(AppDestination.home.path);
            ref.read(prefCurrentServer.provider.notifier).set(server.id);
          },
          onAdd: () => showDialog<void>(
            context: context,
            barrierDismissible: false,
            builder: (_) => const ServerLoginForm(dialog: true),
          ),
          onEdit: (server) => editServer(context, server),
          onRoutes: (server) => manageServerRoutes(context, server),
          onRemove: (server) => removeServer(context, ref, server),
          onDebug: kDebugMode ? () => context.push(debugPlayerPath) : null,
        ),
      ),
    );
  }

  Widget _scopeToggle(AppLocalizations l, bool all) {
    final hint = all ? l.switchSearchToCurrent : l.switchSearchToAll;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 4),
      child: Tooltip(
        message: hint,
        excludeFromSemantics: true,
        child: HoverButton(
          key: const Key('searchScope'),
          onPressed: () {
            _hideHistory();
            ref.read(searchAllProvider.notifier).state = !all;
            _focus.requestFocus();
          },
          builder: (context, states) => Semantics(
            label: hint,
            toggled: all,
            button: true,
            child: AnimatedContainer(
              duration: _feedbackDuration(context),
              curve: Curves.easeOut,
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: states.isFocused
                      ? SealColors.accent
                      : Colors.transparent,
                ),
                color: states.isPressed
                    ? const Color(0x44FFFFFF)
                    : all
                    ? SealColors.glassSelected
                    : states.isHovered
                    ? SealColors.glassHover
                    : Colors.transparent,
              ),
              child: Icon(
                all ? FluentIcons.globe : FluentIcons.server,
                size: 15,
                color: all ? SealColors.accentBright : SealColors.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _search(AppLocalizations l, double width) {
    final slim = width < _searchWithActions;
    final showPrefix = !slim && (!_seerr || width >= 240);
    const clearWidth = 32.0;
    // Leave space for input, field padding, and the clear action at any text scale.
    final tagWidth = width - 40 - 20 - clearWidth - 4 - (showPrefix ? 31 : 0);
    return ChromeControl(
      child: CompositedTransformTarget(
        link: _anchor,
        child: TextFieldTapRegion(
          child: Focus(
            canRequestFocus: false,
            onKeyEvent: _historyKey,
            child: WindowGlass(
              child: SizedBox(
                height: 40,
                // Keep interactive actions outside the TextBox's merged semantics.
                child: Stack(
                  alignment: AlignmentDirectional.centerEnd,
                  children: [
                    Positioned.fill(
                      child: TextBox(
                        key: const Key('browseSearch'),
                        controller: _input,
                        focusNode: _focus,
                        placeholder: _seerr
                            ? l.seerrSearchHint
                            : ref.watch(searchAllProvider)
                            ? l.searchAllServers
                            : l.searchCurrent,
                        textInputAction: TextInputAction.search,
                        onEditingComplete: () {},
                        onSubmitted: (_) => _submit(),
                        onTap: _showHistory,
                        onTapOutside: (_) => _focus.unfocus(),
                        suffix: ValueListenableBuilder(
                          valueListenable: _input,
                          builder: (context, value, _) {
                            final clear = !slim && value.text.isNotEmpty;
                            return Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (_seerr && !slim)
                                  Padding(
                                    padding: EdgeInsets.only(
                                      right: clear ? 4 : 9,
                                    ),
                                    child: ConstrainedBox(
                                      constraints: BoxConstraints(
                                        maxWidth: tagWidth,
                                      ),
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: SeerrTag(l.discoverSearchScope),
                                      ),
                                    ),
                                  ),
                                if (clear) const SizedBox(width: clearWidth),
                                if (!_seerr) SizedBox(width: slim ? 36 : 58),
                              ],
                            );
                          },
                        ),
                        // Fluent draws a separate foreground underline even with a custom border.
                        highlightColor: Colors.transparent,
                        unfocusedColor: Colors.transparent,
                        prefix: !showPrefix
                            ? null
                            : const Padding(
                                padding: EdgeInsetsDirectional.only(start: 15),
                                child: Icon(FluentIcons.search, size: 16),
                              ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: WidgetStateProperty.resolveWith(
                          (states) => BoxDecoration(
                            color: Colors
                                .transparent, // Paint only the shared glass below.
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(
                              color: states.isFocused
                                  ? SealColors.accent
                                  : Colors.transparent,
                            ),
                          ),
                        ),
                      ),
                    ),
                    ValueListenableBuilder(
                      valueListenable: _input,
                      builder: (context, value, _) => Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (!slim && value.text.isNotEmpty)
                            SizedBox(
                              width: clearWidth,
                              child: Tooltip(
                                message: l.clearSearch,
                                child: IconButton(
                                  key: const Key('clearSearch'),
                                  icon: const Icon(FluentIcons.clear, size: 13),
                                  onPressed: () {
                                    _input.clear();
                                    _submit();
                                    _focus.requestFocus();
                                    _showHistory();
                                  },
                                ),
                              ),
                            ),
                          if (!slim && !_seerr)
                            SizedBox(
                              width: 22,
                              child: Center(
                                child: Consumer(
                                  builder: (_, ref, _) =>
                                      _searching &&
                                          ref.watch(searchLoadingProvider)
                                      ? Semantics(
                                          label: l.searchInProgress,
                                          child: const SizedBox.square(
                                            key: Key('searchLoading'),
                                            dimension: 14,
                                            child: ProgressRing(
                                              strokeWidth: 1.6,
                                            ),
                                          ),
                                        )
                                      : const SizedBox.shrink(),
                                ),
                              ),
                            ),
                          if (!_seerr)
                            _scopeToggle(l, ref.watch(searchAllProvider)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    _seerr =
        widget.location == AppDestination.discover.path &&
        ref.watch(
          currentServerProvider.select((s) => s?.seerrUrl.isNotEmpty == true),
        );
    ref.listen(_seerr ? seerrSearchTermProvider : searchTermProvider, (
      _,
      term,
    ) {
      if (term != _input.text.trim() && (_seerr || term.isNotEmpty)) {
        _input.value = TextEditingValue(
          text: term,
          selection: TextSelection.collapsed(offset: term.length),
        );
      }
    });
    ref.listen(searchAccount, (_, _) {
      _endSearch();
      if (widget.location == AppDestination.search.path) {
        context.go(AppDestination.home.path);
      }
    });
    final body = MediaOrigin(id: ref.watch(searchAccount), child: widget.child);
    for (final tab in _tabs) {
      if (tab.path == widget.location) _selected = tab;
    }
    final browsing =
        widget.location == AppDestination.search.path ||
        _selected.path == widget.location;
    if (browsing) _searching = widget.location == AppDestination.search.path;
    final matches =
        browsing && _historyOpen && ref.watch(prefSearchHistory.provider)
        ? _matches(ref.watch(_historySource))
        : const <String>[];
    return WindowChromeHost(
      child: LayoutBuilder(
        builder: (context, box) {
          final inset = SealSpace.browseInset(box.maxWidth);
          const trailing =
              browseChromeButtonsWidth +
              4 * browseChromeHeight +
              5 * SealSpace.sm;
          final inputWidth = math.min(
            450.0,
            box.maxWidth - 2 * (inset + trailing),
          );
          final compact = inputWidth < (_seerr ? _searchWithActions : 100);
          final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
          final pill = !compact && box.maxWidth >= 1020 * scale;
          final editing = compact && (_compactInput || _searching);
          void backFromSearch() {
            _endSearch();
            if (!_searching) return;
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/home');
            }
          }

          final stacked = box.maxWidth < SealSpace.stackedWidth;
          final captionSpace = stacked
              ? 0.0
              : browseChromeButtonsWidth + SealSpace.sm;
          final available = box.maxWidth - 2 * inset - captionSpace;
          // Seven targets share the row when search folds into a button.
          final gap = available < 7 * browseChromeHeight + 6 * SealSpace.sm
              ? SealSpace.xs
              : SealSpace.sm;
          final searchWidth = editing
              ? available - browseChromeHeight - gap
              : inputWidth;
          final pickerWidth = compact
              ? available - 6 * (browseChromeHeight + gap)
              : (box.maxWidth - inputWidth) / 2 -
                    inset -
                    2 * gap -
                    (pill ? 108 : browseChromeHeight);
          final tools = Row(
            mainAxisSize: MainAxisSize.min,
            spacing: gap,
            children: [
              if (compact && !editing)
                _tool(
                  _seerr ? l.seerrSearchHint : l.searchCurrent,
                  FluentIcons.search,
                  () {
                    _closePopovers();
                    setState(() => _compactInput = true);
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted) _focus.requestFocus();
                    });
                  },
                ),
              ChromeControl(
                child: WindowRoundButton(
                  label: l.refreshPage,
                  onPressed: () {
                    if (!MediaQuery.disableAnimationsOf(context)) {
                      setState(() => _refreshTurns++);
                    }
                    _refresh();
                  },
                  child: AnimatedRotation(
                    key: const Key('refreshRotation'),
                    turns: _refreshTurns,
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : SealMotion.refresh,
                    curve: Curves.easeOutCubic,
                    child: const Icon(FluentIcons.refresh, size: 17),
                  ),
                ),
              ),
              ChromeControl(
                child: ToolbarFlyoutTarget(
                  controller: _offlineFlyout,
                  child: OfflineButton(
                    key: const Key('offlineButton'),
                    onPressed: () => _openPanel(_offlineFlyout),
                  ),
                ),
              ),
              ChromeControl(
                child: ToolbarFlyoutTarget(
                  controller: _beaconFlyout,
                  child: BeaconButton(
                    key: const Key('beaconButton'),
                    onPressed: () => _openPanel(_beaconFlyout),
                  ),
                ),
              ),
              _tool(l.navSettings, FluentIcons.settings, () {
                _closePopovers();
                context.push(AppDestination.settings.path);
              }),
            ],
          );
          final leading = ContentMotion(
            index: _searching || editing ? 1 : 0,
            child: _searching || editing
                ? _tool(l.back, FluentIcons.back, backFromSearch)
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: gap,
                    children: [
                      _servers(l, pickerWidth.clamp(browseChromeHeight, 181.0)),
                      ChromeControl(
                        child: ToolbarFlyoutTarget(
                          controller: _networkFlyout,
                          child: NetworkButton(
                            key: const Key('networkButton'),
                            pill: pill ? _networkFlyout : null,
                            onPressed: () => _openPanel(_networkFlyout),
                          ),
                        ),
                      ),
                    ],
                  ),
          );
          final header = editing
              ? Padding(
                  padding: EdgeInsets.only(right: captionSpace),
                  child: Row(
                    spacing: gap,
                    children: [
                      leading,
                      Expanded(child: _search(l, searchWidth)),
                    ],
                  ),
                )
              : Stack(
                  alignment: Alignment.center,
                  children: [
                    Align(alignment: Alignment.centerLeft, child: leading),
                    if (!compact)
                      SizedBox(
                        width: searchWidth,
                        child: _search(l, searchWidth),
                      ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Padding(
                        padding: EdgeInsets.only(right: captionSpace),
                        child: tools,
                      ),
                    ),
                  ],
                );
          // Equal-width dock items need room for the longest translation.
          const iconSize = 15.0, labelGap = 7.0, dockPadding = 4.0;
          final labelWidth =
              (box.maxWidth - 2 * (inset + dockPadding)) / _tabs.length -
              2 * _Press.padding -
              iconSize -
              labelGap;
          final style = DefaultTextStyle.of(context).style;
          final showLabels =
              !stacked &&
              _tabs.every(
                (tab) =>
                    TextPainter.computeWidth(
                      text: TextSpan(text: tab.label(l), style: style),
                      textDirection: Directionality.of(context),
                      textScaler: MediaQuery.textScalerOf(context),
                    ).ceilToDouble() <=
                    labelWidth,
              );
          final idx = _tabs.indexOf(_selected);
          final dock = WindowGlass(
            child: Padding(
              padding: const EdgeInsets.all(dockPadding),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: AnimatedAlign(
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : SealMotion.short,
                      curve: Curves.easeOutCubic,
                      alignment: Alignment(
                        -1.0 + 2.0 * idx / (_tabs.length - 1),
                        0,
                      ),
                      child: FractionallySizedBox(
                        widthFactor: 1 / _tabs.length,
                        heightFactor: 1,
                        child: DecoratedBox(
                          key: const Key('dockIndicator'),
                          decoration: navigationIndicator,
                        ),
                      ),
                    ),
                  ),
                  IntrinsicWidth(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final tab in _tabs)
                          Expanded(
                            child: _Press(
                              key: ValueKey(tab),
                              label: tab.label(l),
                              selected: tab == _selected,
                              onPressed: () => _tab(tab),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                spacing: labelGap,
                                children: [
                                  Icon(
                                    tab.icon,
                                    size: iconSize,
                                    color: tab == _selected
                                        ? SealColors.textPrimary
                                        : showLabels
                                        ? SealColors.textSecondary
                                        : null,
                                  ),
                                  if (showLabels) Text(tab.label(l)),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
          return ColoredBox(
            color: SealColors.backgroundDeep,
            child: Stack(
              fit: StackFit.expand,
              children: [
                const HomeBackdrop(),
                MediaQuery(
                  data: MediaQuery.of(context).copyWith(size: box.biggest),
                  child: body,
                ),
                TweenAnimationBuilder<double>(
                  tween: Tween(end: browsing ? 1.0 : 0.0),
                  duration: _feedbackDuration(context),
                  curve: Curves.easeOutCubic,
                  builder: (context, value, child) => value == 0
                      ? const SizedBox.shrink()
                      : IgnorePointer(
                          ignoring: !browsing,
                          child: ExcludeFocus(
                            excluding: !browsing,
                            child: Opacity(opacity: value, child: child),
                          ),
                        ),
                  child: TickerMode(
                    enabled: browsing,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Positioned(
                          top: 12,
                          left: 0,
                          right: 0,
                          height: stacked ? 88 : browseChromeHeight,
                          child: WindowChromeDragArea(
                            child: Stack(
                              children: [
                                Positioned(
                                  top: stacked ? 48 : 0,
                                  left: inset,
                                  right: inset,
                                  height: browseChromeHeight,
                                  child: header,
                                ),
                                Positioned(
                                  top: 0,
                                  right: inset,
                                  child: const ChromeControl(
                                    child: SizedBox(
                                      width: browseChromeButtonsWidth,
                                      height: browseChromeHeight,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        Positioned(
                          bottom: 14,
                          left: inset,
                          right: inset,
                          child: Center(child: dock),
                        ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  top: stacked ? 114 : 66,
                  left: inset,
                  right: inset,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: box.maxHeight * .45),
                    child: const _NetworkNotices(),
                  ),
                ),
                if (matches.isNotEmpty && (!compact || editing))
                  Align(
                    alignment: Alignment.topLeft,
                    child: CompositedTransformFollower(
                      link: _anchor,
                      showWhenUnlinked: false,
                      targetAnchor: Alignment.bottomLeft,
                      offset: const Offset(0, 6),
                      child: SizedBox(
                        width: searchWidth,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxHeight: math.max(
                              0,
                              math.min(
                                390,
                                box.maxHeight - (stacked ? 120 : 72),
                              ),
                            ),
                          ),
                          child: _history(l, matches),
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  top: SealSpace.md,
                  right: inset,
                  child: const WindowChromeCapsule(),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _tool(String label, IconData icon, VoidCallback activate) =>
      ChromeControl(
        child: WindowRoundButton(
          label: label,
          onPressed: activate,
          child: Icon(icon, size: 17),
        ),
      );
}

class _NetworkNotices extends ConsumerWidget {
  const _NetworkNotices();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final owner = ref.watch(networkBootProvider);
    if (owner == null) return const SizedBox.shrink();
    final l = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: owner,
      builder: (context, _) => SingleChildScrollView(
        primary: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (owner.systemWarning)
              InfoBar.warning(
                key: const Key('systemProxyWarning'),
                title: Text(l.netWindowsWarning),
                action: Button(
                  onPressed: () {
                    owner.dismissSystemWarning();
                    showNetworkSettingsDialog(context);
                  },
                  child: Text(l.netEdit),
                ),
                onClose: owner.dismissSystemWarning,
              ),
            if (owner.announcement.isNotEmpty)
              InfoBar(
                title: Text(networkNotice(l, owner.announcement)),
                onClose: owner.dismissAnnouncement,
              ),
          ],
        ),
      ),
    );
  }
}

Duration _feedbackDuration(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context) ? Duration.zero : SealMotion.fast;

class _Press extends StatelessWidget {
  static const padding = 13.0;
  const _Press({
    super.key,
    required this.label,
    required this.onPressed,
    required this.child,
    this.selected,
    this.semanticLabel,
    this.horizontalPadding = padding,
  });
  final String label;
  final String? semanticLabel;
  final VoidCallback? onPressed;
  final bool? selected;
  final double horizontalPadding;
  final Widget child;
  @override
  Widget build(BuildContext context) => Tooltip(
    message: label,
    excludeFromSemantics: true,
    child: HoverButton(
      onPressed: onPressed,
      builder: (context, states) => Semantics(
        label: semanticLabel ?? label,
        excludeSemantics: true,
        button: true,
        selected: selected,
        child: FocusBorder(
          focused: states.isFocused,
          child: AnimatedContainer(
            duration: _feedbackDuration(context),
            curve: Curves.easeOut,
            height: 40,
            decoration: BoxDecoration(
              color: states.isPressed
                  ? SealColors.glassSelected
                  : selected != true && states.isHovered
                  ? SealColors.glassHover
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Builder(
              builder: (context) {
                final ink =
                    selected == false && !states.isHovered && !states.isFocused
                    ? SealColors.textSecondary
                    : SealColors.textPrimary;
                return DefaultTextStyle.merge(
                  style: TextStyle(color: ink),
                  child: IconTheme.merge(
                    data: IconThemeData(color: ink),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: horizontalPadding,
                      ),
                      child: Center(widthFactor: 1, child: child),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    ),
  );
}
