// Full-screen sign-in. Shown on first launch, and again to add another server.
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../core/emby/emby_client.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/log/app_log.dart';
import '../../core/router/router.dart';
import '../../core/servers/servers.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/media.dart';
import '../../core/widgets/windows_ime.dart';
import '../settings/network_settings.dart';

/// Adds the scheme people leave out. Emby's own default is plain HTTP.
String normalizeServerUrl(String input) {
  final url = input.trim();
  return url.isEmpty || url.contains('://') ? url : 'http://$url';
}

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _url = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  var _busy = false;
  Object? _error;

  @override
  void dispose() {
    _url.dispose();
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final url = normalizeServerUrl(_url.text);
    if (_busy || url.isEmpty || _username.text.trim().isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(serversProvider.notifier).login(url, _username.text.trim(), _password.text);
      if (mounted) context.go(AppDestination.home.path);
    } on Object catch (error, stack) {
      AppLog.error('sign-in failed', error, stack);
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// The only place where a first server's certificate can be accepted: the settings are out
  /// of reach until a server exists.
  Future<void> _acceptCertificate() async {
    if (await setIgnoreCertificates(context, ref, true)) await _submit();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final typography = FluentTheme.of(context).typography;
    final hasServers = ref.watch(serversProvider).isNotEmpty;
    final error = _error;
    final untrusted = error is EmbyApiException && error.badCertificate;
    return ColoredBox(
      color: SealColors.backgroundDeep,
      child: Stack(
        children: [
          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(SealSpace.xxl),
              child: SizedBox(
                width: 340,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(child: SvgPicture.asset('assets/logo.svg', width: 88, height: 88)),
                    const SizedBox(height: SealSpace.lg),
                    Text(l10n.appTitle, textAlign: TextAlign.center, style: typography.title),
                    const SizedBox(height: SealSpace.xs),
                    Text(
                      l10n.loginSubtitle,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: SealColors.textSecondary),
                    ),
                    const SizedBox(height: SealSpace.xxl),
                    InfoLabel(
                      label: l10n.loginServerUrl,
                      child: TextBox(
                        controller: _url,
                        autofocus: true,
                        placeholder: 'https://emby.example.com',
                        onSubmitted: (_) => _submit(),
                      ),
                    ),
                    const SizedBox(height: SealSpace.md),
                    InfoLabel(
                      label: l10n.loginUsername,
                      child: TextBox(controller: _username, onSubmitted: (_) => _submit()),
                    ),
                    const SizedBox(height: SealSpace.md),
                    InfoLabel(
                      label: l10n.loginPassword,
                      child: PasswordImeScope(
                        child: PasswordBox(controller: _password, onSubmitted: (_) => _submit()),
                      ),
                    ),
                    if (error != null) ...[
                      const SizedBox(height: SealSpace.lg),
                      InfoBar(
                        title: Text(l10n.loginFailed),
                        content: Text(untrusted ? l10n.loginCertificate : describeLoginError(l10n, error)),
                        severity: InfoBarSeverity.error,
                        isLong: untrusted,
                        action: untrusted
                            ? Button(
                                onPressed: _busy ? null : _acceptCertificate,
                                child: Text(l10n.loginIgnoreCertificate),
                              )
                            : null,
                      ),
                    ],
                    const SizedBox(height: SealSpace.xl),
                    FilledButton(
                      onPressed: _busy ? null : _submit,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: SealSpace.xs),
                        child: _busy
                            ? const SizedBox.square(dimension: 16, child: ProgressRing(strokeWidth: 2))
                            : Text(l10n.loginAction),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (hasServers)
            Positioned(
              top: SealSpace.lg,
              left: SealSpace.lg,
              child: BackButton(
                onPressed: () =>
                    context.canPop() ? context.pop() : context.go(AppDestination.servers.path),
              ),
            ),
        ],
      ),
    );
  }
}

/// A wrong password is the usual cause of 401 here, not an expired session.
String describeLoginError(AppLocalizations l10n, Object error) =>
    describeError(l10n, error) == l10n.errorUnauthorized ? l10n.loginWrongCredentials : describeError(l10n, error);
