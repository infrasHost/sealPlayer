import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';

import '../l10n/app_localizations.dart';
import 'router.dart';

/// Left navigation pane around the current page.
class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  /// Detail and list pages belong to no pane item; the one they were opened from stays lit.
  int? _selected;

  @override
  Widget build(BuildContext context) {
    final location = widget.location;
    final child = widget.child;
    final l10n = AppLocalizations.of(context);
    PaneItem item(AppDestination destination) => PaneItem(
          key: ValueKey(destination),
          icon: Icon(destination.icon),
          title: Text(destination.label(l10n)),
          body: const SizedBox.shrink(),
          onTap: () => context.go(destination.path),
        );
    // The pane indexes items and footer items as one list, in this order.
    final ordered = [
      ...AppDestination.values.where((d) => !d.footer),
      ...AppDestination.values.where((d) => d.footer),
    ];
    final match = ordered.indexWhere((d) => location.startsWith(d.path));
    if (match >= 0) _selected = match;
    return NavigationView(
      pane: NavigationPane(
        selected: _selected,
        items: [for (final d in ordered.where((d) => !d.footer)) item(d)],
        footerItems: [
          for (final d in ordered.where((d) => d.footer)) item(d),
          if (kDebugMode)
            PaneItemAction(
              icon: const Icon(FluentIcons.bug),
              title: Text(l10n.navDebugPlayer),
              onTap: () => context.go(debugPlayerPath),
            ),
        ],
      ),
      paneBodyBuilder: (item, body) => child,
    );
  }
}
