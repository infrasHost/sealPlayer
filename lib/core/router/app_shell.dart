import 'dart:async';
import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/home/home_page.dart';
import '../../features/library/library_page.dart';
import '../../features/search/search_page.dart';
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
import '../theme/tokens.dart';
import '../widgets/content_motion.dart';
import '../widgets/glass_menu.dart';
import 'router.dart';
import 'window_chrome.dart';

const _tabs = [
  AppDestination.home,
  AppDestination.library,
  AppDestination.favorites,
];

class BrowsePane extends StatelessWidget {
  const BrowsePane({super.key, required this.home, required this.child});

  final bool home;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return MediaQuery(
      data: media.copyWith(
        padding: EdgeInsets.only(
          top: media.size.width < 405 ? 114 : 66,
          bottom: 76,
        ),
      ),
      child: SafeArea(top: !home, bottom: false, child: child),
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
  final _input = TextEditingController();
  final _focus = FocusNode();
  Timer? _debounce;
  var _selected = AppDestination.home;
  var _searching = false;
  double _refreshTurns = 0;
  bool _compactInput = false;

  @override
  void initState() {
    super.initState();
    _input.addListener(_changed);
  }

  int _searchVisit = 0;
  void _openSearch() {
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
    _debounce?.cancel();
    if (_composing || _input.text.trim() == ref.read(searchTermProvider)) {
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 400), _submit);
  }

  void _submit() {
    _debounce?.cancel();
    if (_composing ||
        ModalRoute.isCurrentOf(context) == false ||
        (widget.location != _selected.path &&
            widget.location != AppDestination.search.path)) {
      return;
    }
    final term = _input.text.trim();
    ref.read(searchTermProvider.notifier).state = term;
    if (term.isNotEmpty) _openSearch();
  }

  void _endSearch() {
    _searchVisit++;
    if (_compactInput) setState(() => _compactInput = false);
    ref.read(searchAllProvider.notifier).state = false;
    _focus.unfocus();
    _debounce?.cancel();
    ref.read(searchTermProvider.notifier).state = '';
    _input.clear();
  }

  @override
  void dispose() {
    _debounce?.cancel();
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
      default:
        return;
    }
  }

  Widget _servers(AppLocalizations l, double width) {
    final current = ref.watch(currentServerProvider);
    return ChromeControl(
      child: WindowGlass(
        child: ServerPicker(
          key: const Key('serverPicker'),
          buttonBuilder: (context, open, controller) => _Press(
            label: l.navServers,
            semanticLabel: current == null
                ? l.navServers
                : '${l.navServers}: ${current.displayName}',
            onPressed: open,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: width),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 9,
                children: [
                  if (current == null)
                    const Icon(FluentIcons.server, size: 16)
                  else
                    ServerAvatar(server: current, size: 22),
                  Flexible(
                    child: Text(
                      current?.displayName ?? l.navServers,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  FlyoutChevron(controller),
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

  Widget _search(AppLocalizations l) => ChromeControl(
    child: WindowGlass(
      child: SizedBox(
        height: 40,
        // Keep the actions outside the input semantics.
        child: Stack(
          alignment: AlignmentDirectional.centerEnd,
          children: [
            Positioned.fill(
              child: TextBox(
                key: const Key('browseSearch'),
                controller: _input,
                focusNode: _focus,
                placeholder: ref.watch(searchAllProvider)
                    ? l.searchAllServers
                    : l.searchCurrent,
                textInputAction: TextInputAction.search,
                onEditingComplete: () {},
                onSubmitted: (_) => _submit(),
                suffix: ValueListenableBuilder(
                  valueListenable: _input,
                  builder: (context, value, _) =>
                      SizedBox(width: value.text.isEmpty ? 36 : 68),
                ),
                // Fluent draws a separate foreground underline even with a custom border.
                highlightColor: Colors.transparent,
                unfocusedColor: Colors.transparent,
                prefix: const Padding(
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
                  if (value.text.isNotEmpty)
                    Tooltip(
                      message: l.clearSearch,
                      child: IconButton(
                        key: const Key('clearSearch'),
                        icon: const Icon(FluentIcons.clear, size: 13),
                        onPressed: () {
                          _input.clear();
                          _submit();
                          _focus.requestFocus();
                        },
                      ),
                    ),
                  _scopeToggle(l, ref.watch(searchAllProvider)),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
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
    return WindowChromeHost(
      child: LayoutBuilder(
        builder: (context, box) {
          const inset = 12.0, gap = 8.0;
          const trailing = browseChromeButtonsWidth + 2 * 44 + 3 * gap;
          final inputWidth = math.min(
            450.0,
            box.maxWidth - 2 * (inset + trailing),
          );
          final compact = inputWidth < 176;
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

          final stacked = box.maxWidth < 405;
          final captionSpace = stacked ? 0.0 : browseChromeButtonsWidth + gap;
          final tools = Row(
            mainAxisSize: MainAxisSize.min,
            spacing: gap,
            children: [
              if (compact && !editing)
                _tool(l.searchCurrent, FluentIcons.search, () {
                  setState(() => _compactInput = true);
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) _focus.requestFocus();
                  });
                }),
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
                        : const Duration(milliseconds: 440),
                    curve: Curves.easeOutCubic,
                    child: const Icon(FluentIcons.refresh, size: 17),
                  ),
                ),
              ),
              _tool(
                l.navSettings,
                FluentIcons.settings,
                () => context.push(AppDestination.settings.path),
              ),
            ],
          );
          final leading = ContentMotion(
            index: _searching || editing ? 1 : 0,
            child: _searching || editing
                ? _tool(l.back, FluentIcons.back, backFromSearch)
                : _servers(
                    l,
                    (box.maxWidth -
                            2 * inset -
                            captionSpace -
                            (compact ? 180 : 128))
                        .clamp(12.0, 155.0),
                  ),
          );
          final header = editing
              ? Padding(
                  padding: EdgeInsets.only(right: captionSpace),
                  child: Row(
                    spacing: gap,
                    children: [
                      leading,
                      Expanded(child: _search(l)),
                    ],
                  ),
                )
              : Stack(
                  alignment: Alignment.center,
                  children: [
                    Align(alignment: Alignment.centerLeft, child: leading),
                    if (!compact)
                      SizedBox(width: inputWidth, child: _search(l)),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Padding(
                        padding: EdgeInsets.only(right: captionSpace),
                        child: tools,
                      ),
                    ),
                  ],
                );
          final showLabels =
              box.maxWidth >=
              440 * MediaQuery.textScalerOf(context).scale(14) / 14;
          final dock = WindowGlass(
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: AnimatedAlign(
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : SealMotion.short,
                      curve: Curves.easeOutCubic,
                      alignment: Alignment(_tabs.indexOf(_selected) - 1.0, 0),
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
                                spacing: 7,
                                children: [
                                  Icon(
                                    tab.icon,
                                    size: 15,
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
                                const Positioned(
                                  top: 0,
                                  right: inset,
                                  child: ChromeControl(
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
                const Positioned(
                  top: inset,
                  right: inset,
                  child: WindowChromeCapsule(),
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
  const _Press({
    super.key,
    required this.label,
    required this.onPressed,
    required this.child,
    this.selected,
    this.semanticLabel,
  });
  final String label;
  final String? semanticLabel;
  final VoidCallback? onPressed;
  final bool? selected;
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
            padding: const EdgeInsets.symmetric(horizontal: 13),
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
                    child: Center(widthFactor: 1, child: child),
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
