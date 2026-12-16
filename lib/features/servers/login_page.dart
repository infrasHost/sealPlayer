// Full-screen sign-in. Shown on first launch, and again to add another server.
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../core/emby/emby_client.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/log/app_log.dart';
import '../../core/net/network_boot.dart';
import '../../core/net/network_profile.dart';
import '../../core/router/router.dart';
import '../../core/servers/servers.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/glass_menu.dart';
import '../../core/widgets/media.dart';
import '../../core/widgets/windows_ime.dart';
import '../settings/network_notice.dart';
import '../settings/network_setup.dart';
import 'server_dialog.dart';

Future<bool> confirmServerCertificate(BuildContext context, String server) async {
  final l = AppLocalizations.of(context);
  return await showDialog<bool>(
        context: context,
        builder: (ctx) => ContentDialog(
          title: Text(l.certificatesConfirmTitle),
          content: Text('$server\n\n${l.certificatesConfirmBody}'),
          actions: [
            Button(onPressed: () => Navigator.pop(ctx, true), child: Text(l.certificatesConfirm)),
            FilledButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l.cancel)),
          ],
        ),
      ) ??
      false;
}

/// Adds the scheme people leave out. Emby's own default is plain HTTP.
String normalizeServerUrl(String input) {
  final url = input.trim();
  return url.isEmpty || url.contains('://') ? url : 'http://$url';
}

class LoginPage extends StatelessWidget {
  const LoginPage({super.key});
  @override
  Widget build(BuildContext context) => const ServerLoginForm();
}

class ServerExitField extends ConsumerWidget {
  const ServerExitField({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final NetworkRoute value;
  final ValueChanged<NetworkRoute>? onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final labels = AppLocalizations.of(context);
    final boot = ref.watch(networkBootProvider);
    final field = InfoLabel(
      label: labels.netServerExit,
      child: GlassCombo<NetworkRoute>(
        key: const Key('serverExit'),
        isExpanded: true,
        value: value,
        onChanged: onChanged == null ? null : (route) => onChanged!(route!),
        items: [
          for (final route in NetworkRoute.values)
            ComboBoxItem(
              value: route,
              child: Text(switch (route) {
                NetworkRoute.inherit => labels.netEmbyDefault,
                NetworkRoute.direct => labels.netDirect,
                NetworkRoute.subscription => labels.netSubscription,
                NetworkRoute.system => labels.netSystem,
              }),
            ),
        ],
      ),
    );
    if (boot == null) return field;
    return ListenableBuilder(
      listenable: boot,
      child: field,
      builder: (context, child) {
        final profile = boot.profile;
        if (profile == null) return child!;
        final mode = profile.serverMode(value);
        final hint = switch (mode) {
          NetworkMode.subscription when profile.active == null => labels.netNeedNode,
          NetworkMode.system when boot.systemUnavailable => systemProxyWarning(labels),
          NetworkMode.system when boot.systemOff => labels.netSystemOff,
          _ => null,
        };
        if (hint == null) return child!;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: SealSpace.xs,
          children: [
            child!,
            Text(hint, style: const TextStyle(color: SealColors.textSecondary)),
          ],
        );
      },
    );
  }
}

class ServerPrivateProxyField extends StatelessWidget {
  const ServerPrivateProxyField({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => Checkbox(
    key: const Key('serverProxyPrivate'),
    checked: value,
    content: Flexible(child: Text(AppLocalizations.of(context).serverProxyPrivate)),
    onChanged: onChanged == null ? null : (checked) => onChanged!(checked == true),
  );
}

class ServerLoginForm extends ConsumerStatefulWidget {
  const ServerLoginForm({super.key, this.dialog = false});
  final bool dialog;
  @override
  ConsumerState<ServerLoginForm> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<ServerLoginForm> {
  final _url = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  var _busy = false;
  Object? _error;
  String? _failedUrl;
  NetworkRoute? _routeOverride;
  bool? _proxyPrivate;

  @override
  void dispose() {
    _url.dispose();
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit({bool ignoreCertificateErrors = false}) async {
    final url = normalizeServerUrl(_url.text);
    if (_busy || url.isEmpty || _username.text.trim().isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(serversProvider.notifier)
          .login(
            url,
            _username.text.trim(),
            _password.text,
            ignoreCertificateErrors: ignoreCertificateErrors,
            routeOverride: _routeOverride,
            proxyPrivate: _proxyPrivate,
            makeCurrent: !widget.dialog,
          );
      if (!mounted) return;
      if (widget.dialog) {
        Navigator.pop(context);
      } else {
        ref.read(routerProvider).go(AppDestination.home.path);
      }
    } on Object catch (error, stack) {
      AppLog.error('sign-in failed', error, stack);
      if (mounted) {
        setState(() {
          _error = error;
          _failedUrl = url;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// The only place where a first server's certificate can be accepted: the settings are out
  /// of reach until a server exists.
  Future<void> _acceptCertificate() async {
    final url = normalizeServerUrl(_url.text);
    if (_failedUrl != url) return;
    if (await confirmServerCertificate(context, url) && mounted && normalizeServerUrl(_url.text) == url) {
      await _submit(ignoreCertificateErrors: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final typography = FluentTheme.of(context).typography;
    final hasServers = ref.watch(serversProvider).isNotEmpty;
    Server? matchingAccount() => hasServers
        ? ref.read(serversProvider.notifier).matchingLogin(
            normalizeServerUrl(_url.text),
            _username.text.trim(),
          )
        : null;
    final saved = matchingAccount();
    void accountChanged(String _) {
      if (_error == null && !hasServers) return;
      setState(() {
        _error = null;
        if (saved?.id != matchingAccount()?.id) {
          _routeOverride = null;
          _proxyPrivate = null;
        }
      });
    }

    final error = _error;
    final untrusted = error is EmbyApiException && error.badCertificate;
    final fields = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!widget.dialog) ...[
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
        ],
        InfoLabel(
          label: l10n.loginServerUrl,
          child: TextBox(
            decoration: widget.dialog ? serverFieldDecoration : null,
            foregroundDecoration: widget.dialog ? serverFieldForegroundDecoration : null,
            controller: _url,
            enabled: !_busy,
            onChanged: accountChanged,
            autofocus: true,
            placeholder: 'https://emby.example.com',
            onSubmitted: (_) => _submit(),
          ),
        ),
        const SizedBox(height: SealSpace.md),
        InfoLabel(
          label: l10n.loginUsername,
          child: TextBox(
            decoration: widget.dialog ? serverFieldDecoration : null,
            foregroundDecoration: widget.dialog ? serverFieldForegroundDecoration : null,
            controller: _username,
            enabled: !_busy,
            onChanged: accountChanged,
            onSubmitted: (_) => _submit(),
          ),
        ),
        const SizedBox(height: SealSpace.md),
        InfoLabel(
          label: l10n.loginPassword,
          child: PasswordImeScope(
            child: PasswordBox(decoration: widget.dialog ? serverFieldDecoration : null, foregroundDecoration: widget.dialog ? serverFieldForegroundDecoration : null, controller: _password, onSubmitted: (_) => _submit()),
          ),
        ),
        const SizedBox(height: SealSpace.md),
        ServerExitField(
          value: _routeOverride ?? saved?.routeOverride ?? NetworkRoute.inherit,
          onChanged: _busy ? null : (route) => setState(() => _routeOverride = route),
        ),
        const SizedBox(height: SealSpace.md),
        ServerPrivateProxyField(
          value: _proxyPrivate ?? saved?.proxyPrivate ?? false,
          onChanged: _busy ? null : (value) => setState(() => _proxyPrivate = value),
        ),
        if (error != null) ...[
          const SizedBox(height: SealSpace.lg),
          InfoBar(
            title: Text(l10n.loginFailed),
            content: Text(untrusted ? l10n.loginCertificate : describeLoginError(l10n, error)),
            severity: InfoBarSeverity.error,
            isLong: untrusted,
            action: untrusted
                ? Button(onPressed: _busy ? null : _acceptCertificate, child: Text(l10n.loginIgnoreCertificate))
                : null,
          ),
        ],
      ],
    );
    final submit = FilledButton(
      onPressed: _busy ? null : _submit,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: SealSpace.xs),
        child: _busy
            ? const SizedBox.square(dimension: 16, child: ProgressRing(strokeWidth: 2))
            : Text(l10n.loginAction),
      ),
    );
    if (widget.dialog) {
      return PopScope(
        canPop: !_busy,
        child: ServerDialog(
          title: l10n.serverAdd,
          onClose: _busy ? null : () => Navigator.pop(context),
          content: fields,
          actions: [
            Button(onPressed: _busy ? null : () => Navigator.pop(context), child: Text(l10n.cancel)),
            submit,
          ],
        ),
      );
    }
    return ColoredBox(
      color: SealColors.backgroundDeep,
      child: Stack(
        children: [
          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(SealSpace.xxl),
              child: SizedBox(
                width: 420,
                child: Card(padding: const EdgeInsets.all(SealSpace.xl), child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    fields,
                    const SizedBox(height: SealSpace.xl),
                    submit,
                    if (!hasServers &&
                        ref.watch(networkBootProvider) != null) ...[
                      const SizedBox(height: SealSpace.sm),
                      Button(
                        key: const Key('loginNetworkSettings'),
                        onPressed: _busy ? null : () => showNetworkSettingsDialog(context),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          spacing: SealSpace.sm,
                          children: [
                            const Icon(FluentIcons.globe, size: 15),
                            Text(l10n.settingsNetwork),
                          ],
                        ),
                      ),
                    ],
                  ],
                )),
              ),
            ),
          ),
          if (hasServers)
            Positioned(
              top: SealSpace.lg,
              left: SealSpace.lg,
              child: BackButton(
                onPressed: () => context.canPop() ? context.pop() : context.go(AppDestination.home.path),
              ),
            ),
        ],
      ),
    );
  }
}

/// A wrong password is the usual cause of 401 here, not an expired session.
String describeLoginError(AppLocalizations l10n, Object error) {
  if (error is SubscriptionFailure) return networkNotice(l10n, error.code);
  final message = describeError(l10n, error);
  return message == l10n.errorUnauthorized ? l10n.loginWrongCredentials : message;
}
