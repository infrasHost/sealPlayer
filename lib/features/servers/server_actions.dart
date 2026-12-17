import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/emby/emby_client.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/servers/servers.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/media.dart' show describeError;
import '../../core/widgets/windows_ime.dart';
import 'login_page.dart' show ServerText;
import 'server_editor.dart';
import 'server_dialog.dart';

Future<void> editServerNote(BuildContext context, Server server) {
  var note = server.note;
  return showDialog<void>(
    context: context,
    builder: (dialog) => Consumer(
      builder: (context, ref, _) {
        final labels = AppLocalizations.of(context);
        final saved = ref.watch(savedAccountProvider(server.id));
        void close() => Navigator.pop(context);
        void save() {
          if (saved == null) return;
          ref
              .read(serversProvider.notifier)
              .put(saved.copyWith(note: note.trim()));
          close();
        }

        return ServerDialog(
          title: context.text('修改备注', 'Edit note'),
          onClose: close,
          content: saved == null
              ? Text(labels.accountUnavailable)
              : InfoLabel(
                  label: '${saved.displayName} · ${saved.username}',
                  child: TextFormBox(
                    key: const Key('editServerNote'),
                    initialValue: server.note,
                    autofocus: true,
                    decoration: serverFieldDecoration,
                    placeholder: context.text('备注', 'Note'),
                    onChanged: (value) => note = value,
                    onFieldSubmitted: (_) => save(),
                  ),
                ),
          actions: [
            Button(onPressed: close, child: Text(labels.cancel)),
            FilledButton(
              onPressed: saved == null ? null : save,
              child: Text(labels.netSave),
            ),
          ],
        );
      },
    ),
  );
}

Future<void> changeServerPassword(BuildContext context, Server server) =>
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _PasswordDialog(server),
    );

class _PasswordDialog extends ConsumerStatefulWidget {
  const _PasswordDialog(this.server);
  final Server server;

  @override
  ConsumerState<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends ConsumerState<_PasswordDialog> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _repeat = TextEditingController();
  final _warning = GlobalKey();
  var _busy = false;
  var _done = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _repeat.dispose();
    super.dispose();
  }

  void _warn(String message) {
    setState(() => _error = message);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final warning = _warning.currentContext;
      if (warning != null) Scrollable.ensureVisible(warning);
    });
  }

  Future<void> _submit() async {
    if (_busy || _done) return;
    final labels = AppLocalizations.of(context);
    if (_current.text.isEmpty || _next.text.isEmpty) {
      _warn(
        context.text('请输入当前密码和新密码。', 'Enter your current and new passwords.'),
      );
      return;
    }
    if (_next.text != _repeat.text) {
      _warn(context.text('两次输入的新密码不一致。', 'The new passwords do not match.'));
      return;
    }
    final client = ref.read(accountClientProvider(widget.server.id));
    if (client == null ||
        !identical(
          widget.server,
          ref.read(savedAccountProvider(widget.server.id)),
        )) {
      _warn(labels.serverEditConflict);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await client.changePassword(
        currentPassword: _current.text,
        newPassword: _next.text,
      );
      if (!mounted) return;
      _current.clear();
      _next.clear();
      _repeat.clear();
      setState(() => _done = true);
    } on Object catch (error) {
      if (!mounted) return;
      _warn(switch (error) {
        EmbyApiException(statusCode: 401 || 403) => context.text(
          '当前密码错误或登录已失效，请核对后重试。',
          'Check your current password or sign in again.',
        ),
        EmbyApiException(statusCode: 400) => context.text(
          '服务器拒绝修改，请检查当前密码和新密码要求。',
          'The server rejected the change. Check your current password and the new password requirements.',
        ),
        EmbyApiException(statusCode: 404 || 405) => context.text(
          '此服务器不支持在线修改密码。',
          'This server does not support changing passwords here.',
        ),
        EmbyApiException() => describeError(labels, error),
        _ => context.text(
          '密码修改失败。请检查连接后再试。',
          'Password change failed. Check your connection and try again.',
        ),
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final server = widget.server;
    final labels = AppLocalizations.of(context);
    final client = ref.watch(accountClientProvider(server.id));
    final title = context.text('修改密码', 'Change password');
    void close() => Navigator.pop(context);
    Widget field(String label, TextEditingController controller) => InfoLabel(
      label: label,
      child: PasswordImeScope(
        child: PasswordBox(
          controller: controller,
          enabled: !_busy,
          decoration: serverFieldDecoration,
          foregroundDecoration: serverFieldForegroundDecoration,
        ),
      ),
    );
    return PopScope(
      canPop: !_busy,
      child: ServerDialog(
        title: title,
        onClose: _busy ? null : close,
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          spacing: SealSpace.md,
          children: [
            Text('${server.displayName} · ${server.username}'),
            if (_done)
              InfoBar(
                title: Text(
                  context.text('服务器密码已修改。', 'Server password changed.'),
                ),
                severity: InfoBarSeverity.success,
              )
            else if (client == null)
              Text(labels.accountUnavailable)
            else ...[
              field(context.text('当前密码', 'Current password'), _current),
              field(context.text('新密码', 'New password'), _next),
              field(context.text('确认新密码', 'Confirm new password'), _repeat),
              if (_error != null)
                InfoBar(
                  key: _warning,
                  title: Text(_error!),
                  severity: InfoBarSeverity.error,
                ),
            ],
          ],
        ),
        actions: [
          if (_done || client == null)
            FilledButton(onPressed: close, child: Text(labels.close))
          else ...[
            Button(onPressed: _busy ? null : close, child: Text(labels.cancel)),
            FilledButton(
              key: const Key('submitServerPassword'),
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox.square(
                      dimension: 16,
                      child: ProgressRing(strokeWidth: 2),
                    )
                  : Text(title),
            ),
          ],
        ],
      ),
    );
  }
}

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
    try {
      await ref.read(serversProvider.notifier).remove(server.id);
    } on Object catch (error) {
      if (!context.mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialog) => ContentDialog(
          title: Text(
            context.text('未能完整移除账号', 'Could not fully remove account'),
          ),
          content: Text(describeError(l10n, error)),
          actions: [
            Button(
              onPressed: () => Navigator.pop(dialog),
              child: Text(l10n.close),
            ),
          ],
        ),
      );
    }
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
