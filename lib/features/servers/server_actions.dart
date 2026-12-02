import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/servers/servers.dart';
import '../../core/theme/tokens.dart';
import 'server_editor.dart';
import 'server_dialog.dart';

Future<void> removeServer(
  BuildContext context,
  WidgetRef ref,
  Server server,
) async {
  final l10n = AppLocalizations.of(context);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => ContentDialog(
      title: Text(
        l10n.serverRemoveTitle('${server.displayName} · ${server.username}'),
      ),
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
  if (context.mounted && (confirmed ?? false)) {
    await ref.read(serversProvider.notifier).remove(server.id);
  }
}

/// Edit routes of this exact account; switching routes never selects another login.
Future<void> manageServerRoutes(
  BuildContext context,
  Server server,
) => showDialog<void>(
  context: context,
  builder: (context) => Consumer(
    builder: (context, ref, _) {
      final saved = ref.watch(savedAccountProvider(server.id));
      final notifier = ref.read(serversProvider.notifier);
      final l10n = AppLocalizations.of(context);
      return ServerDialog(
        title: l10n.serverRoutes,
        onClose: () => Navigator.pop(context),
        content: saved == null
            ? Text(l10n.accountUnavailable)
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${saved.displayName} · ${saved.username}'),
                  const SizedBox(height: SealSpace.md),
                  RadioGroup<int>(
                    groupValue: saved.route,
                    onChanged: (index) =>
                        notifier.put(saved.copyWith(route: index)),
                    child: Column(
                      children: [
                        for (final (index, route) in saved.routes.indexed)
                          Padding(
                            padding: const EdgeInsets.only(
                              bottom: SealSpace.sm,
                            ),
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
                                if (index != saved.route)
                                  Tooltip(
                                    message: l10n.routeRemove,
                                    child: IconButton(
                                      icon: const Icon(
                                        FluentIcons.delete,
                                        size: 14,
                                      ),
                                      onPressed: () => notifier.put(
                                        saved.copyWith(
                                          routes: [...saved.routes]
                                            ..removeAt(index),
                                          route: saved.route > index
                                              ? saved.route - 1
                                              : saved.route,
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
                    onPressed: () => editServer(context, saved, addRoute: true),
                    child: Text(l10n.routeAdd),
                  ),
                ],
              ),
        actions: [
          Button(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.close),
          ),
        ],
      );
    },
  ),
);
