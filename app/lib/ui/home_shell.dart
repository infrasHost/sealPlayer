/// Persistent frameless desktop shell shared by browsing, search, details and
/// settings. Only the inner navigator changes, so native chrome and server
/// switching remain available everywhere.
library;

import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:window_manager/window_manager.dart';

import '../app/app_preferences.dart';
import '../app/app_state.dart';
import '../app/server_profile.dart';
import '../l10n/app_localizations.dart';
import 'aggregate_screen.dart';
import 'favorites_screen.dart';
import 'home_screen.dart';
import 'library_screen.dart';
import 'search_screen.dart';
import 'server_dialogs.dart';
import 'settings_screen.dart';
import 'theme.dart';

enum ShellDestination {
  home,
  favorites,
  aggregate,
  libraries,
  search,
  settings
}

/// Shell-level keyboard actions. Playback shortcuts (Space / arrows / F / M)
/// live in the player process; these only navigate the Flutter shell so the
/// two halves never compete for the same key.
enum _ShellAction {
  focusSearch,
  back,
  refresh,
  toggleSidebar,
  help,
  home,
  favorites,
  aggregate,
  libraries,
  search,
  settings,
}

/// One shared horizontal inset for every sidebar block. Keeping the nav items,
/// divider, expanded panels and dock cards on the same inset is what makes the
/// selected highlights line up instead of drifting a few pixels per row.
const double _sidebarInset = 10.0;

/// Single vertical rhythm between sidebar blocks (panel -> cards -> divider).
const double _dockGap = 8.0;
const double _dockCardHeight = 52.0;
const double _dockActionWidth = 52.0;
const double _dockPanelInner = 6.0;

/// Tracks the inner navigator's top route so the sidebar can highlight the
/// libraries entry while a LibraryScreen pushed from home / aggregate is on
/// screen. The destination itself stays untouched, so the back stack keeps
/// returning to the page that opened the library.
class _ShellRouteObserver extends NavigatorObserver {
  _ShellRouteObserver(this.onTopChanged);

  final ValueChanged<String?> onTopChanged;
  final List<Route<dynamic>> _routes = <Route<dynamic>>[];

  void _emit() =>
      onTopChanged(_routes.isEmpty ? null : _routes.last.settings.name);

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.add(route);
    _emit();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.remove(route);
    _emit();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.remove(route);
    _emit();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (oldRoute != null) _routes.remove(oldRoute);
    if (newRoute != null) _routes.add(newRoute);
    _emit();
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  final _navigatorKey = GlobalKey<NavigatorState>();
  late ShellDestination _destination;
  late final _ShellRouteObserver _routeObserver;
  bool _libraryPageActive = false;
  bool _serverPromptOpen = false;
  bool _sidebarForcedCollapsed = false;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _destination =
        switch (context.read<AppState>().preferences.startupDestination) {
      StartupDestination.home => ShellDestination.home,
      StartupDestination.favorites => ShellDestination.favorites,
      StartupDestination.aggregate => ShellDestination.aggregate,
    };
    _routeObserver = _ShellRouteObserver((name) {
      final active = name == libraryPageRouteName;
      if (active == _libraryPageActive) return;
      // Route observers fire while the navigator is building; defer the
      // rebuild so we never call setState() during build.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && active != _libraryPageActive) {
          setState(() => _libraryPageActive = active);
        }
      });
    });
  }

  void _ensureOnboarding(AppState app) {
    if (app.hasProfiles || _serverPromptOpen) return;
    _serverPromptOpen = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await showAddServerDialog(context, required: true);
      _serverPromptOpen = false;
      if (mounted && !context.read<AppState>().hasProfiles) {
        _ensureOnboarding(context.read<AppState>());
      }
    });
  }

  // "New version available" toast, once per launch, after a startup check.
  void _announceUpdate(AppState app) {
    if (!app.takeUpdateNotice()) return;
    final update = app.availableUpdate!;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final l10n = AppLocalizations.of(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 10),
          content: Text(l10n.updateAvailable('v${update.version}')),
          action: SnackBarAction(
            label: l10n.viewRelease,
            onPressed: () => launchUrl(
              Uri.parse(update.url),
              mode: LaunchMode.externalApplication,
            ),
          ),
        ),
      );
    });
  }

  void _handleShellAction(_ShellAction action) {
    switch (action) {
      case _ShellAction.focusSearch:
        _openDestination(ShellDestination.search);
        return;
      case _ShellAction.back:
        _navigatorKey.currentState?.maybePop();
        return;
      case _ShellAction.refresh:
        _openDestination(_destination);
        return;
      case _ShellAction.toggleSidebar:
        setState(() => _sidebarForcedCollapsed = !_sidebarForcedCollapsed);
        return;
      case _ShellAction.help:
        _showShortcutHelp();
        return;
      case _ShellAction.home:
        _openDestination(ShellDestination.home);
        return;
      case _ShellAction.favorites:
        _openDestination(ShellDestination.favorites);
        return;
      case _ShellAction.aggregate:
        _openDestination(ShellDestination.aggregate);
        return;
      case _ShellAction.libraries:
        _openDestination(ShellDestination.libraries);
        return;
      case _ShellAction.search:
        _openDestination(ShellDestination.search);
        return;
      case _ShellAction.settings:
        _openDestination(ShellDestination.settings);
        return;
    }
  }

  void _showShortcutHelp() {
    final l10n = AppLocalizations.of(context);
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.shortcutsTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('Ctrl + F   ${l10n.shortcutSearch}'),
            Text('Ctrl + R   ${l10n.shortcutRefresh}'),
            Text('Ctrl + B   ${l10n.shortcutToggleSidebar}'),
            Text('Alt + \u2190 / Esc   ${l10n.back}'),
            Text('Ctrl + 1..6   ${l10n.home} / ${l10n.favorites} / '
                '${l10n.aggregate} / ${l10n.libraries} / ${l10n.search} / '
                '${l10n.settings}'),
            Text('Ctrl + /   ${l10n.shortcutsTitle}'),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.confirmAction),
          ),
        ],
      ),
    );
  }

  void _openDestination(ShellDestination destination, {String query = ''}) {
    _searchQuery = query;
    setState(() => _destination = destination);
    final navigator = _navigatorKey.currentState;
    if (navigator == null) return;
    navigator.pushAndRemoveUntil(
      _rootRoute(destination, query: query),
      (_) => false,
    );
  }

  Route<void> _rootRoute(ShellDestination destination, {String query = ''}) =>
      PageRouteBuilder<void>(
        settings: RouteSettings(name: '/${destination.name}'),
        transitionDuration: const Duration(milliseconds: 160),
        reverseTransitionDuration: const Duration(milliseconds: 160),
        // Destination pages have no Scaffold of their own. Without an opaque
        // layer the route removed by pushAndRemoveUntil keeps painting beneath
        // the fade-in for the whole transition, so the previous page bleeds
        // through. The ColoredBox sits OUTSIDE FadeTransition: the background
        // is fully painted at t=0 and only the content fades / slides in.
        opaque: true,
        pageBuilder: (_, __, ___) => _DestinationHost(
          destination: destination,
          searchQuery: query,
        ),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
          );
          return ColoredBox(
            color: context.seal.background,
            child: FadeTransition(
              opacity: curved,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, 0.012),
                  end: Offset.zero,
                ).animate(curved),
                child: child,
              ),
            ),
          );
        },
      );

  Future<void> _switchServer(ServerSession session) async {
    if (session.status == ServerSessionStatus.reauthRequired) {
      await showAddServerDialog(context, reconnect: session);
      return;
    }
    await context.read<AppState>().switchServer(session.profile.id);
    if (!mounted) return;
    if (_destination == ShellDestination.home ||
        _destination == ShellDestination.libraries) {
      _openDestination(_destination);
    }
  }

  Future<void> _serverAction(ServerSession session, String action) async {
    if (action.startsWith(_routeActionPrefix)) {
      await context.read<AppState>().switchRoute(
            session.profile.id,
            action.substring(_routeActionPrefix.length),
          );
      return;
    }
    switch (action) {
      case 'reconnect':
        await showAddServerDialog(context, reconnect: session);
        return;
      case 'edit':
        await showEditServerDialog(context, session);
        return;
      case 'password':
        await showChangePasswordDialog(context, session);
        return;
      case 'remove':
        if (!await confirmRemoveServer(context, session) || !mounted) return;
        await context.read<AppState>().removeServer(session.profile.id);
        if (mounted) _ensureOnboarding(context.read<AppState>());
        return;
    }
  }

  static const _routeActionPrefix = 'route:';

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    _ensureOnboarding(app);
    _announceUpdate(app);
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.keyF, control: true):
            () => _handleShellAction(_ShellAction.focusSearch),
        const SingleActivator(LogicalKeyboardKey.keyR, control: true):
            () => _handleShellAction(_ShellAction.refresh),
        const SingleActivator(LogicalKeyboardKey.keyB, control: true):
            () => _handleShellAction(_ShellAction.toggleSidebar),
        const SingleActivator(LogicalKeyboardKey.slash, control: true):
            () => _handleShellAction(_ShellAction.help),
        const SingleActivator(LogicalKeyboardKey.escape):
            () => _handleShellAction(_ShellAction.back),
        const SingleActivator(LogicalKeyboardKey.arrowLeft, alt: true):
            () => _handleShellAction(_ShellAction.back),
        const SingleActivator(LogicalKeyboardKey.digit1, control: true):
            () => _handleShellAction(_ShellAction.home),
        const SingleActivator(LogicalKeyboardKey.digit2, control: true):
            () => _handleShellAction(_ShellAction.favorites),
        const SingleActivator(LogicalKeyboardKey.digit3, control: true):
            () => _handleShellAction(_ShellAction.aggregate),
        const SingleActivator(LogicalKeyboardKey.digit4, control: true):
            () => _handleShellAction(_ShellAction.libraries),
        const SingleActivator(LogicalKeyboardKey.digit5, control: true):
            () => _handleShellAction(_ShellAction.search),
        const SingleActivator(LogicalKeyboardKey.digit6, control: true):
            () => _handleShellAction(_ShellAction.settings),
      },
      child: FocusTraversalGroup(
        child: Scaffold(
          body: LayoutBuilder(
            builder: (context, constraints) {
              final collapsed =
                  constraints.maxWidth < SealLayout.collapseBreakpoint ||
                  _sidebarForcedCollapsed;
          final sidebarWidth = collapsed
              ? SealLayout.collapsedSidebarWidth
              : SealLayout.sidebarWidth;
          return ColoredBox(
            color: context.seal.background,
            child: Column(
              children: [
                DesktopTitleBar(
                  sidebarWidth: sidebarWidth,
                  onBack: () => _navigatorKey.currentState?.maybePop(),
                  onSearch: (query) => _openDestination(
                    ShellDestination.search,
                    query: query,
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: Row(
                    children: [
                      ServerSidebar(
                        width: sidebarWidth,
                        collapsed: collapsed,
                        destination: _libraryPageActive
                            ? ShellDestination.libraries
                            : _destination,
                        onDestination: _openDestination,
                        onAddServer: () => showAddServerDialog(context),
                        onSwitchServer: _switchServer,
                        onServerAction: _serverAction,
                      ),
                      const VerticalDivider(width: 1),
                      Expanded(
                        child: ClipRect(
                          child: Navigator(
                            key: _navigatorKey,
                            observers: [_routeObserver],
                            initialRoute: '/${_destination.name}',
                            onGenerateInitialRoutes: (_, __) => [
                              _rootRoute(
                                _destination,
                                query: _searchQuery,
                              ),
                            ],
                            onGenerateRoute: (_) => _rootRoute(_destination),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
        ),
      ),
    );
  }
}

class _DestinationHost extends StatelessWidget {
  const _DestinationHost({
    required this.destination,
    required this.searchQuery,
  });

  final ShellDestination destination;
  final String searchQuery;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final active = app.activeSession;
    if ((destination == ShellDestination.home ||
            destination == ShellDestination.libraries) &&
        active?.client == null) {
      return _ServerUnavailable(session: active);
    }
    return switch (destination) {
      ShellDestination.home => HomeScreen(
          key: ValueKey('home:${app.activeServerId}'),
        ),
      ShellDestination.favorites => const FavoritesScreen(),
      ShellDestination.aggregate => const AggregateScreen(),
      ShellDestination.libraries => LibraryScreen(
          key: ValueKey('libraries:${app.activeServerId}'),
        ),
      ShellDestination.search => SearchScreen(initialQuery: searchQuery),
      ShellDestination.settings => const SettingsScreen(),
    };
  }
}

class _ServerUnavailable extends StatelessWidget {
  const _ServerUnavailable({required this.session});

  final ServerSession? session;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_off_outlined,
                size: 52, color: context.seal.textFaint),
            const SizedBox(height: 18),
            Text(
              session == null ? l10n.noServers : l10n.reauthRequired,
              style: const TextStyle(fontSize: SealType.appBar, fontWeight: FontWeight.w600),
            ),
            if (session != null) ...[
              const SizedBox(height: 8),
              Text(
                session!.profile.serverUrl,
                style: TextStyle(color: context.seal.textSecondary),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: () =>
                    showAddServerDialog(context, reconnect: session),
                icon: const Icon(Icons.login_rounded),
                label: Text(l10n.reconnect),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class DesktopTitleBar extends StatefulWidget {
  const DesktopTitleBar({
    super.key,
    required this.sidebarWidth,
    required this.onBack,
    required this.onSearch,
  });

  final double sidebarWidth;
  final VoidCallback onBack;
  final ValueChanged<String> onSearch;

  @override
  State<DesktopTitleBar> createState() => _DesktopTitleBarState();
}

class _DesktopTitleBarState extends State<DesktopTitleBar> {
  final _search = TextEditingController();
  bool _maximized = false;

  @override
  void initState() {
    super.initState();
    unawaited(_readMaximized());
  }

  Future<void> _readMaximized() async {
    try {
      final maximized = await windowManager.isMaximized();
      if (mounted) setState(() => _maximized = maximized);
    } catch (_) {
      // Desktop plugin channels are absent in widget tests.
    }
  }

  Future<void> _toggleMaximize() async {
    try {
      if (await windowManager.isMaximized()) {
        await windowManager.unmaximize();
      } else {
        await windowManager.maximize();
      }
      await _readMaximized();
    } catch (_) {
      // Desktop plugin channels are absent in widget tests.
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SizedBox(
      height: SealLayout.titleBarHeight,
      child: ColoredBox(
        color: context.seal.backgroundDeep,
        child: Row(
          children: [
            SizedBox(
              width: widget.sidebarWidth,
              child: DragToMoveArea(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: Row(
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.primary,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(
                          Icons.play_arrow_rounded,
                          size: 22,
                          color: context.seal.onAccent,
                        ),
                      ),
                      if (widget.sidebarWidth > 100) ...[
                        const SizedBox(width: 10),
                        const Text(
                          'SealPlayer',
                          style: TextStyle(
                            fontSize: SealType.button,
                            fontWeight: FontWeight.w700,
                            letterSpacing: .2,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            _TitleIconButton(
              tooltip: l10n.back,
              icon: Icons.arrow_back_rounded,
              onPressed: widget.onBack,
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Stack(
                alignment: Alignment.center,
                children: [
                  const Positioned.fill(
                      child: DragToMoveArea(child: SizedBox())),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: SizedBox(
                      height: 36,
                      child: TextField(
                        controller: _search,
                        onSubmitted: (value) {
                          final query = value.trim();
                          if (query.isNotEmpty) widget.onSearch(query);
                        },
                        decoration: InputDecoration(
                          hintText: l10n.searchHint,
                          prefixIcon:
                              const Icon(Icons.search_rounded, size: 19),
                          contentPadding:
                              const EdgeInsets.symmetric(vertical: 0),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            _TitleIconButton(
              tooltip: l10n.minimize,
              icon: Icons.remove_rounded,
              onPressed: windowManager.minimize,
            ),
            _TitleIconButton(
              tooltip: _maximized ? l10n.restore : l10n.maximize,
              icon: _maximized
                  ? Icons.filter_none_rounded
                  : Icons.crop_square_rounded,
              onPressed: _toggleMaximize,
            ),
            _TitleIconButton(
              tooltip: l10n.close,
              icon: Icons.close_rounded,
              close: true,
              onPressed: windowManager.close,
            ),
          ],
        ),
      ),
    );
  }
}

class _TitleIconButton extends StatefulWidget {
  const _TitleIconButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.close = false,
  });

  final String tooltip;
  final IconData icon;
  final FutureOr<void> Function() onPressed;
  final bool close;

  @override
  State<_TitleIconButton> createState() => _TitleIconButtonState();
}

class _TitleIconButtonState extends State<_TitleIconButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: widget.tooltip,
        child: MouseRegion(
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onPressed,
            child: Container(
              width: 46,
              height: SealLayout.titleBarHeight,
              color: _hovered
                  ? (widget.close ? const Color(0xFFE5484D) : Colors.white10)
                  : Colors.transparent,
              child:
                  Icon(widget.icon, size: 18, color: context.seal.textPrimary),
            ),
          ),
        ),
      );
}

class ServerSidebar extends StatelessWidget {
  const ServerSidebar({
    super.key,
    required this.width,
    required this.collapsed,
    required this.destination,
    required this.onDestination,
    required this.onAddServer,
    required this.onSwitchServer,
    required this.onServerAction,
  });

  final double width;
  final bool collapsed;
  final ShellDestination destination;
  final ValueChanged<ShellDestination> onDestination;
  final VoidCallback onAddServer;
  final ValueChanged<ServerSession> onSwitchServer;
  final void Function(ServerSession, String) onServerAction;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final navItems = <(ShellDestination, IconData, String)>[
      (ShellDestination.home, Icons.home_rounded, l10n.home),
      (
        ShellDestination.favorites,
        Icons.favorite_outline_rounded,
        l10n.favorites
      ),
      (ShellDestination.aggregate, Icons.all_inclusive_rounded, l10n.aggregate),
      (
        ShellDestination.libraries,
        Icons.video_library_outlined,
        l10n.libraries
      ),
    ];
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      width: width,
      color: context.seal.backgroundDeep,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 12),
          for (final item in navItems)
            _SidebarItem(
              collapsed: collapsed,
              icon: item.$2,
              label: item.$3,
              selected: destination == item.$1,
              onTap: () => onDestination(item.$1),
            ),
          const Spacer(),
          _ServerDockArea(
            collapsed: collapsed,
            onAddServer: onAddServer,
            onSwitchServer: onSwitchServer,
            onServerAction: onServerAction,
          ),
          const SizedBox(height: _dockGap),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: _sidebarInset),
            child: Divider(key: ValueKey('sidebar-dock-divider'), height: 1),
          ),
          const SizedBox(height: _dockGap),
          _SidebarItem(
            collapsed: collapsed,
            icon: Icons.settings_outlined,
            label: l10n.settings,
            selected: destination == ShellDestination.settings,
            onTap: () => onDestination(ShellDestination.settings),
            verticalInset: 0,
            highlightKey: const ValueKey('sidebar-settings-highlight'),
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }
}

enum _DockPanel { none, servers, global }

/// Two independent cards pinned directly above Settings. The left card owns
/// the server switcher, the right one owns global actions. The panels are
/// mutually exclusive (opening one closes the other) and span the full sidebar
/// width so both lists stay readable.
class _ServerDockArea extends StatefulWidget {
  const _ServerDockArea({
    required this.collapsed,
    required this.onAddServer,
    required this.onSwitchServer,
    required this.onServerAction,
  });

  final bool collapsed;
  final VoidCallback onAddServer;
  final ValueChanged<ServerSession> onSwitchServer;
  final void Function(ServerSession, String) onServerAction;

  @override
  State<_ServerDockArea> createState() => _ServerDockAreaState();
}

class _ServerDockAreaState extends State<_ServerDockArea> {
  _DockPanel _panel = _DockPanel.none;
  bool _manageHovered = false;
  bool _pointerInside = false;

  /// A per-server popup menu is rendered in an overlay outside the dock. Its
  /// barrier makes MouseRegion report an exit, which used to collapse the
  /// panel and unmount the PopupMenuButton. The SDK's showMenu().then() starts
  /// with `if (!mounted) return`, so onSelected never fired. While a menu is
  /// open we pin the panel, then collapse it one frame after dismissal.
  bool _menuOpen = false;

  void _show(_DockPanel panel) {
    // A modal menu barrier can also deliver stray enter events; keep the
    // server list pinned until the menu is fully dismissed.
    if (_menuOpen) return;
    if (_panel != panel) setState(() => _panel = panel);
  }

  void _toggle(_DockPanel panel) =>
      _show(_panel == panel ? _DockPanel.none : panel);

  void _hide() {
    if (_menuOpen) return;
    if (_panel != _DockPanel.none) setState(() => _panel = _DockPanel.none);
  }

  void _menuOpened() => _menuOpen = true;

  void _menuDismissed() {
    _menuOpen = false;
    // Defer until the popup route has finished popping; rebuilding the dock
    // inside the route's completion callback can deactivate it mid-pop.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_menuOpen && !_pointerInside) {
        if (_panel != _DockPanel.none) {
          setState(() => _panel = _DockPanel.none);
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return MouseRegion(
      onEnter: (_) => _pointerInside = true,
      onExit: (_) {
        _pointerInside = false;
        _hide();
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AnimatedSize(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            alignment: Alignment.bottomCenter,
            child: _panel == _DockPanel.none
                ? const SizedBox(width: double.infinity, height: 0)
                : _DockPanelFrame(
                    collapsed: widget.collapsed,
                    key: ValueKey(_panel == _DockPanel.servers
                        ? 'server-dock-list'
                        : 'server-dock-global'),
                    child: _panel == _DockPanel.servers
                        ? _ServerListPanel(
                            app: app,
                            collapsed: widget.collapsed,
                            onSwitchServer: (value) {
                              _hide();
                              widget.onSwitchServer(value);
                            },
                            onServerAction: widget.onServerAction,
                            onMenuOpened: _menuOpened,
                            onMenuDismissed: _menuDismissed,
                          )
                        : _GlobalActionsPanel(
                            app: app,
                            collapsed: widget.collapsed,
                            onAddServer: () {
                              _hide();
                              widget.onAddServer();
                            },
                            onSort: () {
                              _hide();
                              showDialog<void>(
                                context: context,
                                builder: (_) => const _ServerOrderDialog(),
                              );
                            },
                          ),
                  ),
          ),
          _dockRow(context),
        ],
      ),
    );
  }

  BoxDecoration _dockCard(BuildContext context, bool expanded) => BoxDecoration(
        color: expanded ? context.seal.surfaceHover : context.seal.surface,
        borderRadius: BorderRadius.circular(SealRadius.card),
        border: Border.all(color: context.seal.divider),
      );

  Widget _dockRow(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final session = context.watch<AppState>().activeSession;
    final serversOpen = _panel == _DockPanel.servers;
    final globalOpen = _panel == _DockPanel.global;

    // Left card: current server. Hovering / tapping opens the full server
    // list; each row there has its own per-server secondary menu.
    final left = MouseRegion(
      onEnter: (_) => _show(_DockPanel.servers),
      child: GestureDetector(
        key: const ValueKey('server-dock'),
        behavior: HitTestBehavior.opaque,
        onTap: () => _toggle(_DockPanel.servers),
        child: Container(
          height: _dockCardHeight,
          decoration: _dockCard(context, serversOpen),
          padding: const EdgeInsets.symmetric(
              horizontal: _dockPanelInner + 4, vertical: 8),
          child: LayoutBuilder(
            builder: (context, constraints) {
              // The width animates during collapse; keep the label compact
              // until there is actually room for the text column.
              final narrow = constraints.maxWidth < 120;
              final label = _DockServerLabel(
                session: session,
                collapsed: narrow,
                expanded: serversOpen,
              );
              return narrow
                  ? FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: label,
                    )
                  : label;
            },
          ),
        ),
      ),
    );

    // Right card: one single management button. At rest it shows an edit
    // pencil; hovering (or the panel being open) shows an upward arrow. The
    // whole card is one hit target with one tooltip - no inner split.
    final arrowUp = _manageHovered || globalOpen;
    final right = MouseRegion(
      onEnter: (_) {
        if (!_manageHovered) setState(() => _manageHovered = true);
        _show(_DockPanel.global);
      },
      onExit: (_) {
        if (_manageHovered) setState(() => _manageHovered = false);
      },
      child: GestureDetector(
        key: const ValueKey('server-dock-actions'),
        behavior: HitTestBehavior.opaque,
        onTap: () => _toggle(_DockPanel.global),
        child: Tooltip(
          message: l10n.manageServer,
          child: Container(
            height: _dockCardHeight,
            width: widget.collapsed ? null : _dockActionWidth,
            decoration: _dockCard(context, globalOpen),
            alignment: Alignment.center,
            child: Icon(
              arrowUp ? Icons.keyboard_arrow_up_rounded : Icons.edit_outlined,
              size: 18,
              color: context.seal.textSecondary,
            ),
          ),
        ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: _sidebarInset),
      child: widget.collapsed
          ? Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                left,
                const SizedBox(height: _dockGap),
                right,
              ],
            )
          : Row(
              children: [
                Expanded(child: left),
                const SizedBox(width: _dockGap),
                right,
              ],
            ),
    );
  }
}

class _DockServerLabel extends StatelessWidget {
  const _DockServerLabel({
    required this.session,
    required this.collapsed,
    required this.expanded,
  });

  final ServerSession? session;
  final bool collapsed;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (session == null) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment:
            collapsed ? MainAxisAlignment.center : MainAxisAlignment.start,
        children: [
          Icon(Icons.add_circle_outline_rounded,
              size: 20, color: context.seal.textSecondary),
          if (!collapsed) ...[
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                l10n.addServer,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style:
                    TextStyle(fontSize: SealType.label, color: context.seal.textSecondary),
              ),
            ),
          ],
        ],
      );
    }
    final current = session!;
    final statusColor = switch (current.status) {
      ServerSessionStatus.online => context.seal.success,
      ServerSessionStatus.connecting => context.seal.warning,
      ServerSessionStatus.offline => context.seal.textFaint,
      ServerSessionStatus.reauthRequired => context.seal.warning,
      ServerSessionStatus.disconnected => context.seal.textFaint,
    };
    final baseStatus = switch (current.status) {
      ServerSessionStatus.online => l10n.connected,
      ServerSessionStatus.connecting => l10n.connecting,
      ServerSessionStatus.offline => l10n.offline,
      ServerSessionStatus.reauthRequired => l10n.reauthRequired,
      ServerSessionStatus.disconnected => l10n.offline,
    };
    final route = current.activeRoute;
    final statusText = route.id == ServerRoute.mainId
        ? baseStatus
        : '$baseStatus · ${route.name.isEmpty ? route.url : route.name}';
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment:
          collapsed ? MainAxisAlignment.center : MainAxisAlignment.start,
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            ServerAvatar(profile: current.profile, radius: 16),
            Positioned(
              right: -1,
              bottom: -1,
              child: Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  color: statusColor,
                  shape: BoxShape.circle,
                  border: Border.all(color: context.seal.surface, width: 2),
                ),
              ),
            ),
          ],
        ),
        if (!collapsed) ...[
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  current.profile.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: SealType.bodySmall, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Text(
                  statusText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: statusColor, fontSize: SealType.micro),
                ),
              ],
            ),
          ),
          Icon(
            expanded ? Icons.expand_more_rounded : Icons.expand_less_rounded,
            size: 15,
            color: context.seal.textFaint,
          ),
        ],
      ],
    );
  }
}

class _DockPanelFrame extends StatelessWidget {
  const _DockPanelFrame({
    super.key,
    required this.collapsed,
    required this.child,
  });

  final bool collapsed;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          _sidebarInset, _dockGap, _sidebarInset, _dockGap),
      child: Container(
        key: const ValueKey('server-dock-panel-box'),
        decoration: BoxDecoration(
          color: context.seal.surface,
          borderRadius: BorderRadius.circular(SealRadius.card),
          border: Border.all(color: context.seal.divider),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 232),
          child: ShaderMask(
            shaderCallback: (rect) => const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: <Color>[
                Color(0x00FFFFFF),
                Color(0xFFFFFFFF),
                Color(0xFFFFFFFF),
                Color(0x00FFFFFF),
              ],
              // Keep the fade narrow so it hints at more rows without
              // washing out the first/last selected highlight edge.
              stops: <double>[0.0, 0.03, 0.97, 1.0],
            ).createShader(rect),
            blendMode: BlendMode.dstIn,
            child: ScrollConfiguration(
              behavior: const _DockScrollBehavior(),
              child: SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                // Inner inset keeps the selected row's highlight off the panel
                // border; without it the two rounded edges visually merge. A
                // collapsed 76px rail cannot afford the full inset, so shrink it.
                padding: EdgeInsets.symmetric(
                  horizontal: collapsed ? 2 : _dockPanelInner,
                  vertical: _dockPanelInner,
                ),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DockScrollBehavior extends MaterialScrollBehavior {
  const _DockScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => const <PointerDeviceKind>{
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.stylus,
      };
}

class _ServerListPanel extends StatelessWidget {
  const _ServerListPanel({
    required this.app,
    required this.collapsed,
    required this.onSwitchServer,
    required this.onServerAction,
    required this.onMenuOpened,
    required this.onMenuDismissed,
  });

  final AppState app;
  final bool collapsed;
  final ValueChanged<ServerSession> onSwitchServer;
  final void Function(ServerSession, String) onServerAction;
  final VoidCallback onMenuOpened;
  final VoidCallback onMenuDismissed;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final sessions = app.visibleSessions;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (sessions.isEmpty)
          Padding(
            padding: const EdgeInsets.all(14),
            child: Text(
              l10n.noServers,
              style: TextStyle(fontSize: SealType.label, color: context.seal.textFaint),
            ),
          ),
        for (var i = 0; i < sessions.length; i++) ...[
          if (i > 0) const SizedBox(height: 4),
          _ServerTile(
            session: sessions[i],
            collapsed: collapsed,
            selected: sessions[i].profile.id == app.activeServerId,
            onTap: () => onSwitchServer(sessions[i]),
            onAction: (action) => onServerAction(sessions[i], action),
            onMenuOpened: onMenuOpened,
            onMenuDismissed: onMenuDismissed,
          ),
        ],
      ],
    );
  }
}

/// The right card's independent list: operations that are not tied to a single
/// server. Kept separate from the per-server menu in the left card's rows.
class _GlobalActionsPanel extends StatelessWidget {
  const _GlobalActionsPanel({
    required this.app,
    required this.collapsed,
    required this.onAddServer,
    required this.onSort,
  });

  final AppState app;
  final bool collapsed;
  final VoidCallback onAddServer;
  final VoidCallback onSort;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final showPrivate = app.preferences.showPrivateServers;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _DockActionTile(
          key: const ValueKey('server-dock-add-action'),
          collapsed: collapsed,
          icon: Icons.add_rounded,
          label: l10n.addServer,
          onTap: onAddServer,
        ),
        const SizedBox(height: 4),
        _DockActionTile(
          key: const ValueKey('toggle-private-servers'),
          collapsed: collapsed,
          icon: showPrivate
              ? Icons.visibility_outlined
              : Icons.visibility_off_outlined,
          label:
              showPrivate ? l10n.hidePrivateServers : l10n.showPrivateServers,
          onTap: () => app.setShowPrivateServers(!showPrivate),
        ),
        const SizedBox(height: 4),
        _DockActionTile(
          key: const ValueKey('sort-servers'),
          collapsed: collapsed,
          icon: Icons.reorder_rounded,
          label: l10n.sortServers,
          onTap: onSort,
        ),
      ],
    );
  }
}

/// Small dialog opened from the global actions list. Dragging applies the new
/// order immediately, including private servers, and persists it.
class _ServerOrderDialog extends StatelessWidget {
  const _ServerOrderDialog();

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final l10n = AppLocalizations.of(context);
    final sessions = app.sessions;
    final double listHeight =
        (sessions.length * 56.0).clamp(160.0, 320.0).toDouble();
    return AlertDialog(
      title: Text(l10n.sortServers),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.sortServersHint,
              style: TextStyle(fontSize: SealType.label, color: context.seal.textSecondary),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: listHeight,
              child: ReorderableListView.builder(
                buildDefaultDragHandles: false,
                itemCount: sessions.length,
                onReorderItem: (oldIndex, newIndex) {
                  // onReorderItem already accounts for the removed item, so
                  // newIndex is the final insertion slot.
                  final ids = sessions.map((e) => e.profile.id).toList();
                  final moved = ids.removeAt(oldIndex);
                  ids.insert(newIndex, moved);
                  unawaited(app.reorderServers(ids));
                },
                itemBuilder: (context, index) {
                  final profile = sessions[index].profile;
                  return ListTile(
                    key: ValueKey('server-order-${profile.id}'),
                    dense: true,
                    leading: ReorderableDragStartListener(
                      index: index,
                      // A real hit-test area keeps the handle draggable with
                      // both mouse and touch, not just a bare glyph.
                      child: ColoredBox(
                        color: Colors.transparent,
                        child: SizedBox(
                          width: 32,
                          height: 40,
                          child: Icon(Icons.drag_handle_rounded,
                              size: 18, color: context.seal.textFaint),
                        ),
                      ),
                    ),
                    title: Text(
                      profile.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: SealType.body),
                    ),
                    trailing: profile.isPrivate
                        ? Tooltip(
                            message: l10n.privateServer,
                            child: Icon(Icons.lock_outline_rounded,
                                size: 15, color: context.seal.textFaint),
                          )
                        : null,
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.close),
        ),
      ],
    );
  }
}

class _DockActionTile extends StatelessWidget {
  const _DockActionTile({
    super.key,
    required this.collapsed,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final bool collapsed;
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final color = enabled ? context.seal.textSecondary : context.seal.textFaint;
    final tile = InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(SealRadius.control),
      child: Padding(
        padding:
            EdgeInsets.symmetric(horizontal: collapsed ? 4 : 10, vertical: 9),
        child: Row(
          mainAxisAlignment:
              collapsed ? MainAxisAlignment.center : MainAxisAlignment.start,
          children: [
            Icon(icon, size: 17, color: color),
            if (!collapsed) ...[
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: SealType.label, color: color),
                ),
              ),
            ],
          ],
        ),
      ),
    );
    return collapsed ? Tooltip(message: label, child: tile) : tile;
  }
}

class _ServerTile extends StatelessWidget {
  const _ServerTile({
    required this.session,
    required this.collapsed,
    required this.selected,
    required this.onTap,
    required this.onAction,
    required this.onMenuOpened,
    required this.onMenuDismissed,
  });

  final ServerSession session;
  final bool collapsed;
  final bool selected;
  final VoidCallback onTap;
  final ValueChanged<String> onAction;
  final VoidCallback onMenuOpened;
  final VoidCallback onMenuDismissed;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final statusColor = switch (session.status) {
      ServerSessionStatus.online => context.seal.success,
      ServerSessionStatus.connecting => context.seal.warning,
      ServerSessionStatus.offline => context.seal.textFaint,
      ServerSessionStatus.reauthRequired => context.seal.warning,
      ServerSessionStatus.disconnected => context.seal.textFaint,
    };
    final baseStatus = switch (session.status) {
      ServerSessionStatus.online => l10n.connected,
      ServerSessionStatus.connecting => l10n.connecting,
      ServerSessionStatus.offline => l10n.offline,
      ServerSessionStatus.reauthRequired => l10n.reauthRequired,
      ServerSessionStatus.disconnected => l10n.offline,
    };
    // Name the route in use when it is not the main URL.
    final route = session.activeRoute;
    final statusText = route.id == ServerRoute.mainId
        ? baseStatus
        : '$baseStatus · ${route.name.isEmpty ? route.url : route.name}';
    final tile = InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(SealRadius.control),
      child: Container(
        key: ValueKey('server-tile-${session.profile.id}'),
        padding:
            EdgeInsets.symmetric(horizontal: collapsed ? 4 : 10, vertical: 9),
        decoration: BoxDecoration(
          color: selected
              ? Theme.of(context).colorScheme.primary.withValues(alpha: .13)
              : null,
          borderRadius: BorderRadius.circular(SealRadius.control),
        ),
        child: Row(
          mainAxisAlignment:
              collapsed ? MainAxisAlignment.center : MainAxisAlignment.start,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                ServerAvatar(profile: session.profile, radius: 17),
                Positioned(
                  right: -1,
                  bottom: -1,
                  child: Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      color: statusColor,
                      shape: BoxShape.circle,
                      border: Border.all(
                          color: context.seal.backgroundDeep, width: 2),
                    ),
                  ),
                ),
              ],
            ),
            if (!collapsed) ...[
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      session.profile.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: SealType.body,
                        fontWeight:
                            selected ? FontWeight.w600 : FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      statusText,
                      style: TextStyle(color: statusColor, fontSize: SealType.micro),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: l10n.manageServer,
                // Pin the list while the overlay menu is up. Without this the
                // barrier's mouse-exit collapses the panel, unmounts this
                // button and the SDK silently drops onSelected.
                onOpened: onMenuOpened,
                onCanceled: onMenuDismissed,
                onSelected: (value) {
                  onMenuDismissed();
                  onAction(value);
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'edit',
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.edit_outlined, size: 18),
                      title: Text(l10n.edit),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'reconnect',
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.login_rounded, size: 18),
                      title: Text(l10n.reconnect),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'password',
                    enabled: session.client != null,
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.password_rounded, size: 18),
                      title: Text(l10n.changePassword),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'remove',
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.delete_outline, size: 18),
                      title: Text(l10n.remove),
                    ),
                  ),
                  if (session.profile.routes.isNotEmpty) ...[
                    const PopupMenuDivider(),
                    for (final candidate in session.profile.allRoutes)
                      PopupMenuItem(
                        value: '${_HomeShellState._routeActionPrefix}'
                            '${candidate.id}',
                        child: ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            candidate.id == session.activeRouteId
                                ? Icons.radio_button_checked_rounded
                                : Icons.radio_button_off_rounded,
                            size: 18,
                          ),
                          title: Text(
                            candidate.id == ServerRoute.mainId
                                ? l10n.mainRoute
                                : (candidate.name.isEmpty
                                    ? candidate.url
                                    : candidate.name),
                          ),
                          subtitle: Text(
                            candidate.url,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: SealType.micro),
                          ),
                        ),
                      ),
                  ],
                ],
                icon: const Icon(Icons.more_horiz_rounded, size: 18),
              ),
            ],
          ],
        ),
      ),
    );
    return collapsed
        ? Tooltip(
            message: '${session.profile.displayName}\n$statusText',
            child: tile,
          )
        : tile;
  }
}

class _SidebarItem extends StatelessWidget {
  const _SidebarItem({
    required this.collapsed,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.verticalInset = 2,
    this.highlightKey,
  });

  final bool collapsed;
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final double verticalInset;
  final Key? highlightKey;

  @override
  Widget build(BuildContext context) {
    final color = selected
        ? Theme.of(context).colorScheme.primary
        : context.seal.textSecondary;
    // The inset belongs OUTSIDE the InkWell. With the margin on the inner
    // Container, hover/splash covered the full sidebar width while the
    // selected background stopped 10px short - two different highlight edges.
    final content = Padding(
      padding: EdgeInsets.symmetric(
          horizontal: _sidebarInset, vertical: verticalInset),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(SealRadius.card),
        child: Container(
          key: highlightKey,
          height: 42,
          padding: EdgeInsets.symmetric(horizontal: collapsed ? 0 : 13),
          decoration: BoxDecoration(
            color: selected
                ? Theme.of(context).colorScheme.primary.withValues(alpha: .13)
                : null,
            borderRadius: BorderRadius.circular(SealRadius.card),
          ),
          child: Row(
            mainAxisAlignment:
                collapsed ? MainAxisAlignment.center : MainAxisAlignment.start,
            children: [
              Icon(icon, size: 20, color: color),
              if (!collapsed) ...[
                const SizedBox(width: 12),
                Text(
                  label,
                  style: TextStyle(
                    color: color,
                    fontSize: SealType.body,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    return collapsed ? Tooltip(message: label, child: content) : content;
  }
}
