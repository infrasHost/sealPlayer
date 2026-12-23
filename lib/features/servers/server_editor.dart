import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/emby/emby_client.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/net/network_boot.dart';
import '../../core/servers/servers.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/media.dart';
import '../../core/widgets/windows_ime.dart';
import 'login_page.dart';
import 'server_dialog.dart';

export 'server_address.dart' show parseServerAddress;

Future<void> editServer(
  BuildContext context,
  Server server, {
  bool addRoute = false,
  int? routeIndex,
}) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (_) => ServerLoginForm(
    dialog: true,
    editing: server,
    addRoute: addRoute,
    routeIndex: routeIndex,
    originalRoute: routeIndex == null ? null : server.routes[routeIndex],
  ),
);

bool needsSignIn(Object? error) =>
    error is EmbyApiException && error.statusCode == 401;

class AccountSignInNotice extends StatelessWidget {
  const AccountSignInNotice({
    super.key,
    required this.server,
    required this.error,
    this.cachedLabel,
  });

  final Server server;
  final Object error;
  final String? cachedLabel;

  @override
  Widget build(BuildContext context) {
    final labels = AppLocalizations.of(context);
    final action = FilledButton(
      key: ValueKey('signInAgain:${server.id}'),
      onPressed: () => showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _SignInAgainDialog(server),
      ),
      child: Text(labels.signInAgain),
    );
    if (cachedLabel == null) return ErrorView(error: error, action: action);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: pageInset),
      child: InfoBar(
        title: Text(cachedLabel!),
        content: Text(labels.errorUnauthorized),
        severity: InfoBarSeverity.warning,
        action: action,
      ),
    );
  }
}

class _SignInAgainDialog extends ConsumerStatefulWidget {
  const _SignInAgainDialog(this.server);
  final Server server;

  @override
  ConsumerState<_SignInAgainDialog> createState() => _SignInAgainDialogState();
}

class _SignInAgainDialogState extends ConsumerState<_SignInAgainDialog> {
  final _password = TextEditingController();
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final labels = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(serversProvider.notifier)
          .reauthenticate(widget.server, _password.text);
      if (mounted) Navigator.pop(context);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = switch (error) {
          ServerEditConflict() => labels.signInAccountChanged,
          EmbyApiException() ||
          SubscriptionFailure() => describeLoginError(labels, error),
          _ => labels.loginFailed,
        };
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final labels = AppLocalizations.of(context);
    final server = widget.server;
    final saved = ref.watch(savedAccountProvider(server.id));
    final available = identical(saved, server);
    void close() => Navigator.pop(context);
    return PopScope(
      canPop: !_busy,
      child: ServerDialog(
        title: labels.signInAgain,
        onClose: _busy ? null : close,
        content: !available
            ? Text(labels.accountUnavailable)
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: SealSpace.md,
                children: [
                  Text('${server.displayName} · ${server.username}'),
                  InfoLabel(
                    label: labels.loginPassword,
                    child: PasswordImeScope(
                      child: PasswordBox(
                        controller: _password,
                        enabled: !_busy,
                        autofocus: true,
                        placeholder: AppLocalizations.of(
                          context,
                        ).serverBlankPassword,
                        decoration: serverFieldDecoration,
                        foregroundDecoration: serverFieldForegroundDecoration,
                        onSubmitted: (_) => _submit(),
                      ),
                    ),
                  ),
                  if (_error != null)
                    InfoBar(
                      title: Text(_error!),
                      severity: InfoBarSeverity.error,
                    ),
                ],
              ),
        actions: [
          Button(onPressed: _busy ? null : close, child: Text(labels.cancel)),
          if (available)
            FilledButton(
              key: const Key('submitSignInAgain'),
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox.square(
                      dimension: 16,
                      child: ProgressRing(strokeWidth: 2),
                    )
                  : Text(labels.loginAction),
            ),
        ],
      ),
    );
  }
}
