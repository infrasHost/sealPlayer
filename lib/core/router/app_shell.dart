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
import '../../features/servers/server_editor.dart';
import '../../features/servers/server_actions.dart';
import '../../features/servers/login_page.dart';
import '../l10n/app_localizations.dart';
import '../servers/servers.dart';
import '../servers/account_scope.dart';
import '../theme/tokens.dart';
import 'router.dart';
import 'window_chrome.dart';

const _tabs = [
  AppDestination.home,
  AppDestination.library,
  AppDestination.favorites,
];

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

  void _changed() {
    _debounce?.cancel();
    if (_input.value.composing.isValid) return;
    final term = _input.text.trim();
    if (term == ref.read(searchTermProvider)) return;
    _debounce = Timer(const Duration(milliseconds: 400), () {
      if (!_focus.hasFocus) return;
      ref.read(searchTermProvider.notifier).state = term;
      if (term.isNotEmpty && widget.location != AppDestination.search.path) {
        _openSearch();
      }
    });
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

  VoidCallback? get _refresh => switch (widget.location) {
    '/home' => () => refreshHome(ref),
    '/library' => () => refreshLibraries(ref),
    '/favorites' => () => refreshFavorites(ref),
    '/search' => () => refreshSearch(ref),
    _ => null,
  };

  Widget _servers(AppLocalizations l, double width) {
    final current = ref.watch(currentServerProvider);
    return ChromeControl(
      child: WindowGlass(
        child: ServerPicker(
          key: const Key('serverPicker'),
          buttonBuilder: (context, open) => _Press(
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
                  const Icon(FluentIcons.server, size: 16),
                  Flexible(
                    child: Text(
                      current?.displayName ?? l.navServers,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const Icon(FluentIcons.chevron_down, size: 10),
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
                    ? SealColors.glassSelected
                    : all
                    ? SealColors.glassHover
                    : states.isHovered
                    ? const Color(0x30FFFFFF)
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
        // Two actions in one visual pill, not one merged accessibility node.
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
                suffix: const SizedBox(width: 36),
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
            _scopeToggle(l, ref.watch(searchAllProvider)),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final body = MediaOrigin(
      id: ref.watch(currentServerProvider)?.id,
      child: widget.child,
    );
    final home = widget.location == '/home';
    final managed = ['/settings', licensesPath].contains(widget.location);
    for (final tab in _tabs) {
      if (tab.path == widget.location) _selected = tab;
    }
    final detail = widget.location.startsWith('/item/');
    final drilldown =
        detail || widget.location == '/list' || widget.location == '/live';
    return WindowChromeHost(
      child: drilldown
          ? Stack(
              fit: StackFit.expand,
              children: [
                const ColoredBox(color: SealColors.backgroundDeep),
                if (!detail) const HomeBackdrop(),
                body,
              ],
            )
          : managed
          ? ColoredBox(color: SealColors.background, child: widget.child)
          : LayoutBuilder(
              builder: (context, box) {
                const inset = 12.0, gap = 8.0;
                const trailing = browseChromeButtonsWidth + 2 * 44 + 3 * gap;
                final inputWidth = math.min(
                  450.0,
                  box.maxWidth - 2 * (inset + trailing),
                );
                final compact = inputWidth < 176;
                final searching = widget.location == AppDestination.search.path;
                final editing = compact && (_compactInput || searching);
                void backFromSearch() {
                  _endSearch();
                  if (!searching) return;
                  if (context.canPop()) {
                    context.pop();
                  } else {
                    context.go('/home');
                  }
                }

                final stacked = box.maxWidth < 405;
                final top = stacked ? 114.0 : 66.0;
                final captionSpace = stacked
                    ? 0.0
                    : browseChromeButtonsWidth + gap;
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
                    if (_refresh != null)
                      ChromeControl(
                        child: WindowRoundButton(
                          label: l.refreshPage,
                          onPressed: () {
                            if (!MediaQuery.disableAnimationsOf(context)) {
                              setState(() => _refreshTurns++);
                            }
                            _refresh?.call();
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
                final leading = searching || editing
                    ? _tool(l.back, FluentIcons.back, backFromSearch)
                    : _servers(
                        l,
                        (box.maxWidth -
                                2 * inset -
                                captionSpace -
                                (compact ? 180 : 128))
                            .clamp(12.0, 155.0),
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
                          Align(
                            alignment: Alignment.centerLeft,
                            child: leading,
                          ),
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
                const bottom = 76.0;
                final showLabels =
                    box.maxWidth >=
                    440 * MediaQuery.textScalerOf(context).scale(14) / 14;
                final dock = WindowGlass(
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final tab in _tabs)
                          _Press(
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
                      ],
                    ),
                  ),
                );
                return ColoredBox(
                  color: SealColors.backgroundDeep,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (!home) const HomeBackdrop(),
                      if (home)
                        MediaQuery(
                          data: MediaQuery.of(context).copyWith(
                            padding: EdgeInsets.only(top: top, bottom: bottom),
                          ),
                          child: body,
                        )
                      else
                        Padding(
                          padding: EdgeInsets.only(top: top, bottom: bottom),
                          child: body,
                        ),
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
                                  child: WindowChromeCapsule(),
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

Duration _feedbackDuration(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context)
    ? Duration.zero
    : const Duration(milliseconds: 120);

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
              border: Border.all(
                color: selected == true
                    ? const Color(0x54FFFFFF)
                    : Colors.transparent,
              ),
              color: selected == true
                  ? const Color(0xFF434955)
                  : selected == null && states.isHovered
                  ? const Color(0x33FFFFFF)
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
