// Saved servers: pick the current one, pick its route, add or remove routes and servers.
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/emby/emby_client.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/servers/servers.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/media.dart';
import 'login_page.dart';

class ServersPage extends ConsumerWidget {
  const ServersPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final servers = ref.watch(serversProvider);
    final current = ref.watch(currentServerProvider);
    return ScaffoldPage(
      padding: EdgeInsets.zero,
      header: SealHeader(
        title: l10n.navServers,
        trailing: Align(
          alignment: Alignment.centerRight,
          child: FilledButton(
            onPressed: () => showDialog<void>(
              context: context,
              barrierDismissible: false,
              builder: (_) => const ServerLoginForm(dialog: true),
            ),
            child: Text(l10n.serverAdd),
          ),
        ),
      ),
      content: ListView.separated(
        padding: const EdgeInsets.fromLTRB(pageInset, 0, pageInset, pageInset),
        itemCount: servers.length,
        separatorBuilder: (context, index) =>
            const SizedBox(height: SealSpace.md),
        itemBuilder: (context, index) => _ServerCard(
          server: servers[index],
          current: servers[index].id == current?.id,
        ),
      ),
    );
  }
}

class _ServerCard extends ConsumerWidget {
  const _ServerCard({required this.server, required this.current});
  final Server server;
  final bool current;

  Future<void> _addRoute(BuildContext context, WidgetRef ref) async {
    final route = await showDialog<ServerRoute>(
      context: context,
      builder: (context) => _RouteDialog(server: server),
    );
    if (route == null) return;
    ref
        .read(serversProvider.notifier)
        .put(server.copyWith(routes: [...server.routes, route]));
  }

  Future<void> _remove(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => ContentDialog(
        title: Text(l10n.serverRemoveTitle(server.name)),
        content: Text(l10n.serverRemoveBody),
        actions: [
          Button(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.serverRemove),
          ),
        ],
      ),
    );
    if (confirmed ?? false) {
      await ref.read(serversProvider.notifier).remove(server.id);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final typography = FluentTheme.of(context).typography;
    final notifier = ref.read(serversProvider.notifier);
    return Card(
      padding: const EdgeInsets.all(SealSpace.lg),
      borderColor: current ? SealColors.accent : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            spacing: SealSpace.sm,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(server.name, style: typography.bodyStrong),
                    Text(
                      server.username,
                      style: const TextStyle(color: SealColors.textSecondary),
                    ),
                  ],
                ),
              ),
              if (current)
                Text(
                  l10n.serverCurrent,
                  style: const TextStyle(color: SealColors.accent),
                )
              else
                Button(
                  onPressed: () => ref
                      .read(prefCurrentServer.provider.notifier)
                      .set(server.id),
                  child: Text(l10n.serverUse),
                ),
              Button(
                onPressed: () => _remove(context, ref),
                child: Text(l10n.serverRemove),
              ),
            ],
          ),
          const SizedBox(height: SealSpace.lg),
          Text(
            l10n.serverRoutes,
            style: const TextStyle(color: SealColors.textSecondary),
          ),
          const SizedBox(height: SealSpace.sm),
          RadioGroup<int>(
            groupValue: server.route,
            onChanged: (index) => notifier.put(server.copyWith(route: index)),
            child: Column(
              children: [
                for (final (index, route) in server.routes.indexed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: SealSpace.sm),
                    child: Row(
                      children: [
                        Expanded(
                          child: RadioButton<int>(
                            value: index,
                            content: Text(
                              route.name.isEmpty
                                  ? route.url
                                  : '${route.name}  ·  ${route.url}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        // The route in use and the last route cannot be removed.
                        if (index != server.route)
                          Tooltip(
                            message: l10n.routeRemove,
                            child: IconButton(
                              icon: const Icon(FluentIcons.delete, size: 14),
                              onPressed: () => notifier.put(
                                server.copyWith(
                                  routes: [...server.routes]..removeAt(index),
                                  route: server.route > index
                                      ? server.route - 1
                                      : server.route,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          HyperlinkButton(
            onPressed: () => _addRoute(context, ref),
            child: Text(l10n.routeAdd),
          ),
          const SizedBox(height: SealSpace.md),
          Wrap(
            spacing: SealSpace.lg,
            runSpacing: SealSpace.sm,
            children: [
              Checkbox(
                checked: server.ignoreCertificateErrors,
                content: Text(l10n.certificatesIgnore),
                onChanged: (value) async {
                  final ignore = value == true;
                  if (ignore &&
                      !await confirmServerCertificate(context, server.name)) {
                    return;
                  }
                  if (!context.mounted) {
                    return;
                  }
                  final latest = ref
                      .read(serversProvider)
                      .where((s) => s.id == server.id)
                      .firstOrNull;
                  if (latest != null) {
                    notifier.put(
                      latest.copyWith(ignoreCertificateErrors: ignore),
                    );
                  }
                },
              ),
              Checkbox(
                checked: server.proxyPrivate,
                content: Text(l10n.serverProxyPrivate),
                onChanged: (value) {
                  final latest = ref
                      .read(serversProvider)
                      .where((s) => s.id == server.id)
                      .firstOrNull;
                  if (latest != null) {
                    notifier.put(latest.copyWith(proxyPrivate: value == true));
                  }
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Asks for a route and checks that it reaches the same server with the saved sign-in.
class _RouteDialog extends ConsumerStatefulWidget {
  const _RouteDialog({required this.server});
  final Server server;

  @override
  ConsumerState<_RouteDialog> createState() => _RouteDialogState();
}

class _RouteDialogState extends ConsumerState<_RouteDialog> {
  final _name = TextEditingController();
  final _url = TextEditingController();
  var _busy = false;
  Object? _error;

  @override
  void dispose() {
    _name.dispose();
    _url.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final url = normalizeServerUrl(_url.text);
    if (url.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final current = ref.read(embyProvider)!.credentials;
      final client = EmbyClient(
        serverUrl: url,
        ignoreCertificateErrors: widget.server.ignoreCertificateErrors,
        proxyPrivate: widget.server.proxyPrivate,
        credentials: current.copyWith(
          userId: widget.server.userId,
          token: ref.read(tokensProvider)[widget.server.id] ?? '',
        ),
      );
      try {
        await client.validateCredentials();
      } finally {
        client.close();
      }
      if (mounted) {
        Navigator.pop(
          context,
          ServerRoute(name: _name.text.trim(), url: client.serverUrl),
        );
      }
    } on Object catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ContentDialog(
      title: Text(l10n.routeAdd),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: SealSpace.md,
        children: [
          InfoLabel(
            label: l10n.routeName,
            child: TextBox(
              controller: _name,
              placeholder: l10n.routeNameHint,
              autofocus: true,
            ),
          ),
          InfoLabel(
            label: l10n.loginServerUrl,
            child: TextBox(
              controller: _url,
              placeholder: 'https://emby.example.com',
              onSubmitted: (_) => _submit(),
            ),
          ),
          if (_error != null)
            InfoBar(
              title: Text(l10n.routeCheckFailed),
              content: Text(describeError(l10n, _error!)),
              severity: InfoBarSeverity.error,
            ),
        ],
      ),
      actions: [
        Button(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: _busy
              ? const SizedBox.square(
                  dimension: 16,
                  child: ProgressRing(strokeWidth: 2),
                )
              : Text(l10n.routeAdd),
        ),
      ],
    );
  }
}
