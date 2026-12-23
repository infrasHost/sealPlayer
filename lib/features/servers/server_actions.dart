import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/emby/emby_client.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/net/network_profile.dart';
import '../../core/servers/servers.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/content_motion.dart';
import '../../core/widgets/glass_menu.dart';
import '../../core/widgets/media.dart' show describeError;
import '../../core/widgets/windows_ime.dart';
import 'login_page.dart';
import 'server_dialog.dart';

Future<void> editServerNote(BuildContext context, Server server) =>
    showDialog<void>(context: context, builder: (_) => _NoteDialog(server));

class _NoteDialog extends ConsumerStatefulWidget {
  const _NoteDialog(this.server);
  final Server server;

  @override
  ConsumerState<_NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends ConsumerState<_NoteDialog> {
  late final _note = TextEditingController(text: widget.server.note);

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final server = widget.server;
    final labels = AppLocalizations.of(context);
    final saved = ref.watch(savedAccountProvider(server.id));
    void close() => Navigator.pop(context);
    void save() {
      if (saved == null) return;
      ref
          .read(serversProvider.notifier)
          .put(saved.copyWith(note: _note.text.trim()));
      close();
    }

    return ServerDialog(
      title: AppLocalizations.of(context).editServerNote,
      onClose: close,
      content: saved == null
          ? Text(labels.accountUnavailable)
          : InfoLabel(
              label: '${saved.displayName} · ${saved.username}',
              child: TextBox(
                key: const Key('editServerNote'),
                controller: _note,
                autofocus: true,
                decoration: serverFieldDecoration,
                foregroundDecoration: serverFieldForegroundDecoration,
                placeholder: AppLocalizations.of(context).serverNote,
                onSubmitted: (_) => save(),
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
  }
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
  // PasswordBox disposes the supplied focus node when the field unmounts.
  final _nextFocus = FocusNode();
  final _repeatFocus = FocusNode();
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
      _warn(AppLocalizations.of(context).passwordRequired);
      return;
    }
    if (_next.text != _repeat.text) {
      _warn(AppLocalizations.of(context).passwordMismatch);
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
      await ref
          .read(serversProvider.notifier)
          .syncSeerr(widget.server, _next.text);
      if (!mounted) return;
      _current.clear();
      _next.clear();
      _repeat.clear();
      setState(() => _done = true);
    } on Object catch (error) {
      if (!mounted) return;
      _warn(switch (error) {
        EmbyApiException(statusCode: 401 || 403) => AppLocalizations.of(
          context,
        ).passwordIncorrect,
        EmbyApiException(statusCode: 400) => AppLocalizations.of(
          context,
        ).passwordRejected,
        EmbyApiException(statusCode: 404 || 405) => AppLocalizations.of(
          context,
        ).passwordUnavailable,
        EmbyApiException() => describeError(labels, error),
        _ => AppLocalizations.of(context).passwordChangeFailed,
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
    final title = AppLocalizations.of(context).changePassword;
    void close() => Navigator.pop(context);
    Widget field(String label, TextEditingController controller) => InfoLabel(
      label: label,
      child: PasswordImeScope(
        child: PasswordBox(
          controller: controller,
          autofocus: controller == _current,
          focusNode: controller == _current
              ? null
              : controller == _next
              ? _nextFocus
              : _repeatFocus,
          onSubmitted: (_) {
            if (controller == _repeat) {
              _submit();
            } else {
              (controller == _current ? _nextFocus : _repeatFocus)
                  .requestFocus();
            }
          },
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
                title: Text(AppLocalizations.of(context).passwordChanged),
                severity: InfoBarSeverity.success,
              )
            else if (client == null)
              Text(labels.accountUnavailable)
            else ...[
              field(AppLocalizations.of(context).currentPassword, _current),
              field(AppLocalizations.of(context).newPassword, _next),
              field(AppLocalizations.of(context).repeatPassword, _repeat),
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
    builder: (context) => ServerDialog(
      onClose: () => Navigator.pop(context, false),
      title: l10n.serverRemoveTitle(
        '${server.displayName} · ${server.username}',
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
        builder: (dialog) => ServerDialog(
          title: l10n.serverRemovalIncomplete,
          onClose: () => Navigator.pop(dialog),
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
Future<void> manageServerRoutes(BuildContext context, Server server) =>
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _RoutesDialog(server.id),
    );

class _RoutesDialog extends ConsumerStatefulWidget {
  const _RoutesDialog(this.id);
  final String id;

  @override
  ConsumerState<_RoutesDialog> createState() => _RoutesDialogState();
}

class _RoutesDialogState extends ConsumerState<_RoutesDialog> {
  // A late result belongs to this exact route and exit, even if rows move.
  final _delays = <(ServerRoute, NetworkRoute, bool), int>{};
  final _testing = <(ServerRoute, NetworkRoute, bool)>{};
  ServerRoute? _deleting;
  Server? _editing;
  int? _index;
  bool _busy = false;
  String? _error;

  void _edit(Server? server, [int? index]) {
    setState(() {
      _editing = server;
      _index = index;
      _deleting = null;
      _error = null;
    });
  }

  Future<void> _probe(Server server, ServerRoute route) async {
    final key = (route, server.routeOverride, server.proxyPrivate);
    if (_testing.contains(key)) return;
    setState(() => _testing.add(key));
    int delay;
    try {
      delay = await ref
          .read(serversProvider.notifier)
          .probeRoute(server, route);
    } on Object {
      delay = -1;
    }
    if (!mounted) return;
    setState(() {
      _testing.remove(key);
      _delays[key] = delay;
    });
  }

  Future<void> _update(Server saved, int index, {bool remove = false}) async {
    if (_busy ||
        index == saved.route ||
        !identical(saved, ref.read(savedAccountProvider(widget.id)))) {
      return;
    }
    setState(() {
      _busy = true;
      _deleting = null;
      _error = null;
    });
    try {
      final next = remove
          ? saved.copyWith(
              routes: [...saved.routes]..removeAt(index),
              route: saved.route > index ? saved.route - 1 : saved.route,
            )
          : saved.copyWith(route: index);
      await ref.read(serversProvider.notifier).put(next);
    } on Object catch (error) {
      if (mounted) _error = describeError(AppLocalizations.of(context), error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final saved = ref.watch(savedAccountProvider(widget.id));
    final editing = _editing;
    final index = _index;
    final labels = AppLocalizations.of(context);
    void close() => Navigator.pop(context);
    return ContentMotion(
      index: editing == null ? 0 : 1,
      directional: true,
      child: editing != null
          ? ServerLoginForm(
              dialog: true,
              editing: editing,
              addRoute: index == null,
              routeIndex: index,
              originalRoute: index == null ? null : editing.routes[index],
              onRouteBack: () => _edit(null),
            )
          : PopScope(
              canPop: !_busy,
              child: ServerDialog(
                title: labels.routeManage,
                onClose: _busy ? null : close,
                content: saved == null
                    ? Text(labels.accountUnavailable)
                    : _list(saved, labels),
                notice: _error == null
                    ? null
                    : InfoBar.error(title: Text(_error!)),
                actions: [
                  Button(
                    onPressed: _busy ? null : close,
                    child: Text(labels.close),
                  ),
                  FilledButton(
                    onPressed: saved == null || _busy
                        ? null
                        : () => _edit(saved),
                    child: Text(labels.routeAdd),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _list(Server server, AppLocalizations labels) {
    final routes = server.routes;
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return LayoutBuilder(
      builder: (context, box) {
        final narrow = box.maxWidth < 410 * scale;
        return RadioGroup<int>(
          groupValue: server.route,
          onChanged: (index) {
            if (index != null) _update(server, index);
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: SealSpace.sm,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: SealSpace.sm,
                runSpacing: SealSpace.sm,
                children: [
                  Text(
                    labels.routeAccount(server.displayName, server.username),
                    style: const TextStyle(color: SealColors.textSecondary),
                  ),
                  Button(
                    onPressed: _testing.isNotEmpty
                        ? null
                        : () {
                            for (final route in routes) {
                              _probe(server, route);
                            }
                          },
                    child: Text(labels.netTestAll),
                  ),
                ],
              ),
              for (final (index, route) in routes.indexed)
                _card(server, index, route, labels, narrow),
            ],
          ),
        );
      },
    );
  }

  Widget _card(
    Server server,
    int index,
    ServerRoute route,
    AppLocalizations labels,
    bool narrow,
  ) {
    final selected = server.route == index;
    final key = (route, server.routeOverride, server.proxyPrivate);
    final testing = _testing.contains(key);
    final delay = _delays[key];
    final name = route.name.isNotEmpty
        ? route.name
        : Uri.tryParse(route.url)?.host ?? route.url;
    final actions = <(String, IconData, VoidCallback?)>[
      (
        labels.routeProbe,
        FluentIcons.speed_high,
        testing ? null : () => _probe(server, route),
      ),
      (labels.routeEdit, FluentIcons.edit, () => _edit(server, index)),
      if (!selected)
        (
          labels.routeRemove,
          FluentIcons.delete,
          () => setState(() => _deleting = route),
        ),
    ];
    return Container(
      key: ObjectKey(route),
      padding: const EdgeInsets.all(SealSpace.sm),
      decoration: BoxDecoration(
        color: selected ? SealColors.glassHover : SealColors.glassTint,
        border: Border.all(
          color: selected ? SealColors.glassBorder : SealColors.divider,
        ),
        borderRadius: BorderRadius.circular(SealRadius.lg),
      ),
      child: Column(
        spacing: SealSpace.sm,
        children: [
          Row(
            spacing: SealSpace.xs,
            children: [
              Expanded(
                child: RadioButton<int>(
                  value: index,
                  enabled: !_busy,
                  content: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: SealSpace.xs,
                    children: [
                      Wrap(
                        spacing: SealSpace.xs,
                        runSpacing: SealSpace.xs,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          if (selected)
                            _badge(labels.routeCurrent, SealColors.textPrimary),
                          if (testing)
                            const SizedBox.square(
                              dimension: 14,
                              child: ProgressRing(strokeWidth: 2),
                            )
                          else if (delay != null)
                            _badge(
                              delay < 0
                                  ? labels.routeUnreachable
                                  : labels.netDelayMs(delay.toString()),
                              switch (delay) {
                                < 0 => SealColors.star,
                                > 400 => SealColors.ratingStar,
                                _ => SealColors.success,
                              },
                            ),
                          if (route.ignoreCertificateErrors)
                            _badge(
                              labels.routeIgnoreCert,
                              SealColors.ratingStar,
                            ),
                        ],
                      ),
                      Tooltip(
                        message: route.url,
                        child: Text(
                          route.url,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: SealColors.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (narrow)
                _RouteMenu(actions, disabled: _busy)
              else
                for (final (label, icon, action) in actions)
                  _command(label, icon, _busy ? null : action),
            ],
          ),
          if (!selected && identical(_deleting, route))
            Wrap(
              spacing: SealSpace.sm,
              runSpacing: SealSpace.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(labels.routeConfirmRemove),
                Button(
                  onPressed: () => setState(() => _deleting = null),
                  child: Text(labels.cancel),
                ),
                Button(
                  onPressed: () => _update(server, index, remove: true),
                  child: Text(
                    labels.delete,
                    style: const TextStyle(color: SealColors.star),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

Widget _badge(String text, Color color) => Container(
  padding: const EdgeInsets.symmetric(horizontal: SealSpace.sm, vertical: 2),
  decoration: BoxDecoration(
    color: color.withValues(alpha: .12),
    borderRadius: BorderRadius.circular(SealRadius.lg),
  ),
  child: Text(
    text,
    style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600),
  ),
);

Widget _command(String label, IconData icon, VoidCallback? action) => Tooltip(
  message: label,
  excludeFromSemantics: true,
  child: SizedBox.square(
    dimension: 32,
    child: IconButton(
      iconButtonMode: IconButtonMode.small,
      style: const ButtonStyle(
        padding: WidgetStatePropertyAll(EdgeInsets.zero),
        shape: WidgetStatePropertyAll(CircleBorder()),
      ),
      icon: Icon(icon, size: 15, semanticLabel: label),
      onPressed: action,
    ),
  ),
);

class _RouteMenu extends StatefulWidget {
  const _RouteMenu(this.actions, {required this.disabled});
  final List<(String, IconData, VoidCallback?)> actions;
  final bool disabled;

  @override
  State<_RouteMenu> createState() => _RouteMenuState();
}

class _RouteMenuState extends State<_RouteMenu> {
  final _controller = FlyoutController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FlyoutTarget(
    controller: _controller,
    child: _command(
      AppLocalizations.of(context).serverMore,
      FluentIcons.more,
      widget.disabled
          ? null
          : () => _controller.showChoices([
              for (final (label, icon, action) in widget.actions)
                MenuFlyoutItem(
                  leading: Icon(icon, size: 15),
                  text: Text(label),
                  onPressed: action,
                ),
            ], compact: true),
    ),
  );
}
