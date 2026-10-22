/// Persistent frameless desktop shell shared by browsing, search, details and
/// settings. Only the inner navigator changes, so native chrome and server
/// switching remain available everywhere.
library;

import 'dart:async';

import 'package:flutter/material.dart';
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

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  final _navigatorKey = GlobalKey<NavigatorState>();
  late ShellDestination _destination;
  bool _serverPromptOpen = false;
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
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
        pageBuilder: (_, __, ___) => _DestinationHost(
          destination: destination,
          searchQuery: query,
        ),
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
    return Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) {
          final collapsed =
              constraints.maxWidth < SealLayout.collapseBreakpoint;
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
                        destination: _destination,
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
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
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
                            fontSize: 15,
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
    final app = context.watch<AppState>();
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
    final primaryNavItems = navItems.take(3);
    final libraryNavItem = navItems.last;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      width: width,
      color: context.seal.backgroundDeep,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 12),
          for (final item in primaryNavItems)
            _SidebarItem(
              collapsed: collapsed,
              icon: item.$2,
              label: item.$3,
              selected: destination == item.$1,
              onTap: () => onDestination(item.$1),
            ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Divider(height: 1),
          ),
          if (!collapsed)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 12, 7),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.servers.toUpperCase(),
                      style: TextStyle(
                        color: context.seal.textFaint,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.1,
                      ),
                    ),
                  ),
                  if (app.hasPrivateServers)
                    IconButton(
                      key: const ValueKey('toggle-private-servers'),
                      tooltip: app.preferences.showPrivateServers
                          ? l10n.hidePrivateServers
                          : l10n.showPrivateServers,
                      onPressed: () => app.setShowPrivateServers(
                          !app.preferences.showPrivateServers),
                      visualDensity: VisualDensity.compact,
                      icon: Icon(
                        app.preferences.showPrivateServers
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        size: 18,
                      ),
                    ),
                  IconButton(
                    tooltip: l10n.addServer,
                    onPressed: onAddServer,
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.add_rounded, size: 19),
                  ),
                ],
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: IconButton(
                tooltip: l10n.addServer,
                onPressed: onAddServer,
                icon: const Icon(Icons.add_circle_outline_rounded),
              ),
            ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 220),
            child: ListView.builder(
              shrinkWrap: true,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              itemCount: app.visibleSessions.length,
              itemBuilder: (context, index) {
                final session = app.visibleSessions[index];
                return _ServerTile(
                  session: session,
                  collapsed: collapsed,
                  selected: session.profile.id == app.activeServerId,
                  onTap: () => onSwitchServer(session),
                  onAction: (action) => onServerAction(session, action),
                );
              },
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Divider(height: 1),
          ),
          _SidebarItem(
            collapsed: collapsed,
            icon: libraryNavItem.$2,
            label: libraryNavItem.$3,
            selected: destination == libraryNavItem.$1,
            onTap: () => onDestination(libraryNavItem.$1),
          ),
          const Spacer(),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Divider(height: 1),
          ),
          _SidebarItem(
            collapsed: collapsed,
            icon: Icons.settings_outlined,
            label: l10n.settings,
            selected: destination == ShellDestination.settings,
            onTap: () => onDestination(ShellDestination.settings),
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }
}

class _ServerTile extends StatelessWidget {
  const _ServerTile({
    required this.session,
    required this.collapsed,
    required this.selected,
    required this.onTap,
    required this.onAction,
  });

  final ServerSession session;
  final bool collapsed;
  final bool selected;
  final VoidCallback onTap;
  final ValueChanged<String> onAction;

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
      borderRadius: BorderRadius.circular(SealRadius.card),
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 4),
        padding: EdgeInsets.symmetric(
          horizontal: collapsed ? 8 : 10,
          vertical: 9,
        ),
        decoration: BoxDecoration(
          color: selected
              ? Theme.of(context).colorScheme.primary.withValues(alpha: .14)
              : null,
          borderRadius: BorderRadius.circular(SealRadius.card),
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
                        fontSize: 13,
                        fontWeight:
                            selected ? FontWeight.w600 : FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      statusText,
                      style: TextStyle(color: statusColor, fontSize: 10),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: l10n.manageServer,
                onSelected: onAction,
                itemBuilder: (_) => [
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
                    value: 'edit',
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.edit_outlined, size: 18),
                      title: Text(l10n.edit),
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
                            style: const TextStyle(fontSize: 10),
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
  });

  final bool collapsed;
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected
        ? Theme.of(context).colorScheme.primary
        : context.seal.textSecondary;
    final content = InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(SealRadius.card),
      child: Container(
        height: 42,
        margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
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
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ],
          ],
        ),
      ),
    );
    return collapsed ? Tooltip(message: label, child: content) : content;
  }
}
