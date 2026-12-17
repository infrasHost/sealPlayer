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
import 'server_address.dart';
import 'server_dialog.dart';

export 'server_address.dart' show normalizeServerUrl;

Future<bool> confirmServerCertificate(
  BuildContext context,
  String server,
) async {
  final l = AppLocalizations.of(context);
  return await showDialog<bool>(
        context: context,
        builder: (ctx) => ContentDialog(
          title: Text(l.certificatesConfirmTitle),
          content: Text(
            '$server\n\n${context.text('仅此 HTTPS 线路将跳过证书验证。其他人可能冒充服务器并截获登录信息。', 'Only this HTTPS route will skip certificate verification. Someone could impersonate the server and intercept your sign-in.')}',
          ),
          actions: [
            Button(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l.certificatesConfirm),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l.cancel),
            ),
          ],
        ),
      ) ??
      false;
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
          NetworkMode.subscription when profile.active == null =>
            labels.netNeedNode,
          NetworkMode.system when boot.systemUnavailable => systemProxyWarning(
            labels,
          ),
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
    content: Flexible(
      child: Text(AppLocalizations.of(context).serverProxyPrivate),
    ),
    onChanged: onChanged == null
        ? null
        : (checked) => onChanged!(checked == true),
  );
}

extension ServerText on BuildContext {
  String text(String zh, String en) =>
      Localizations.localeOf(this).languageCode == 'zh' ? zh : en;
}

class ServerLoginForm extends ConsumerStatefulWidget {
  const ServerLoginForm({
    super.key,
    this.dialog = false,
    this.editing,
    this.addRoute = false,
  });
  final bool dialog;
  final Server? editing;
  final bool addRoute;

  @override
  ConsumerState<ServerLoginForm> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<ServerLoginForm> {
  late final _address = ServerAddress(
    widget.addRoute ? null : widget.editing?.url,
  );
  late final _alias = TextEditingController(
    text: widget.addRoute ? '' : widget.editing?.alias,
  );
  late final _note = TextEditingController(text: widget.editing?.note);
  late final _username = TextEditingController(text: widget.editing?.username);
  final _password = TextEditingController();
  final _hostFocus = FocusNode();
  final _warning = GlobalKey();
  var _busy = false;
  String? _error;
  String? _trustedOrigin;
  NetworkRoute? _routeOverride;
  bool? _proxyPrivate;
  bool? _private;

  @override
  void initState() {
    super.initState();
    if (widget.editing?.ignoreCertificateErrors == true && !widget.addRoute) {
      _trustedOrigin = _address.value?.origin;
    }
    _hostFocus.addListener(() {
      if (!_hostFocus.hasFocus && mounted) setState(_address.split);
    });
  }

  @override
  void dispose() {
    _hostFocus.dispose();
    _address.dispose();
    _alias.dispose();
    _note.dispose();
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  bool get _trusted =>
      _trustedOrigin != null && _trustedOrigin == _address.value?.origin;

  void _warn(String message) {
    setState(() => _error = message);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final warning = _warning.currentContext;
      if (warning != null) Scrollable.ensureVisible(warning);
    });
  }

  Future<void> _trust(bool? checked) async {
    final target = _address.value;
    if (checked != true) {
      setState(() => _trustedOrigin = null);
    } else if (target?.scheme == 'https' &&
        await confirmServerCertificate(context, target!.origin) &&
        mounted &&
        _address.value?.origin == target.origin) {
      setState(() => _trustedOrigin = target.origin);
    }
  }

  Future<void> _submit() async {
    if (_busy) return;
    final labels = AppLocalizations.of(context);
    final endpoint = _address.value;
    final username = _username.text.trim();
    if (endpoint == null || username.isEmpty) {
      _warn(
        endpoint == null
            ? labels.serverUrlInvalid
            : context.text('请输入用户名。', 'Enter a username.'),
      );
      return;
    }
    final old = widget.editing;
    final store = ref.read(serversProvider.notifier);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (old != null &&
          !widget.addRoute &&
          endpoint == parseServerAddress(old.url) &&
          username == old.username &&
          _password.text.isEmpty) {
        if (_routeOverride == NetworkRoute.system &&
            old.routeOverride != _routeOverride) {
          await ref.read(networkBootProvider)?.refreshSystem(forServer: true);
          if (!mounted) return;
        }
        if (!identical(ref.read(savedAccountProvider(old.id)), old)) {
          throw const ServerEditConflict();
        }
        final routes = [...old.routes];
        routes[old.route] = ServerRoute(
          name: old.currentRoute.name,
          url: old.url,
          ignoreCertificateErrors: _trusted,
        );
        await store.put(
          old.copyWith(
            alias: _alias.text.trim(),
            note: _note.text.trim(),
            isPrivate: _private,
            proxyPrivate: _proxyPrivate,
            routeOverride: _routeOverride,
            routes: routes,
          ),
        );
      } else {
        await store.login(
          endpoint.toString(),
          username,
          _password.text,
          editing: old,
          alias: widget.addRoute || old == null && _alias.text.trim().isEmpty
              ? null
              : _alias.text,
          note: old == null && _note.text.trim().isEmpty ? null : _note.text,
          isPrivate: _private ?? old?.isPrivate,
          additionalRouteName: widget.addRoute ? _alias.text.trim() : null,
          ignoreCertificateErrors: _trusted,
          routeOverride: _routeOverride ?? old?.routeOverride,
          proxyPrivate: _proxyPrivate ?? old?.proxyPrivate,
          makeCurrent: !widget.dialog,
        );
      }
      if (!mounted) return;
      if (widget.dialog) {
        Navigator.pop(context);
      } else {
        ref.read(routerProvider).go(AppDestination.home.path);
      }
    } on ServerEditConflict {
      if (mounted) _warn(labels.serverEditConflict);
    } on Object catch (error, stack) {
      AppLog.error('sign-in failed', error, stack);
      if (!mounted) return;
      if (error is EmbyApiException && error.badCertificate && !_trusted) {
        await _trust(true);
        if (!mounted) return;
        if (_trusted) {
          _busy = false;
          await _submit();
        } else {
          _warn(labels.loginCertificate);
        }
      } else {
        _warn(describeLoginError(labels, error));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final typography = FluentTheme.of(context).typography;
    final hasServers = ref.watch(serversProvider).isNotEmpty;
    final old = widget.editing;
    final addRoute = widget.addRoute;
    Server? matchingAccount() {
      if (old != null || !hasServers) return old;
      final endpoint = _address.value;
      if (endpoint == null) return null;
      final match = ref
          .read(serversProvider.notifier)
          .matchingLogin(endpoint.toString(), _username.text.trim());
      return match == null ? null : ref.read(savedAccountProvider(match.id));
    }

    final saved = matchingAccount();
    void accountChanged(String _) {
      setState(() {
        _error = null;
        if (!_trusted) _trustedOrigin = null;
        if (saved?.id != matchingAccount()?.id) {
          _routeOverride = null;
          _proxyPrivate = null;
          if (saved != null) _private = null;
        }
      });
    }

    Widget field(
      String key,
      String label,
      TextEditingController controller, {
      String? hint,
      bool enabled = true,
      ValueChanged<String>? changed,
    }) => InfoLabel(
      label: label,
      child: TextBox(
        key: Key(key),
        focusNode: controller == _address.host ? _hostFocus : null,
        autofocus: old == null && controller == _address.host,
        decoration: serverFieldDecoration,
        foregroundDecoration: serverFieldForegroundDecoration,
        controller: controller,
        enabled: enabled && !_busy,
        placeholder: hint,
        onChanged: changed,
        onSubmitted: (_) => _submit(),
      ),
    );
    Widget pair(Widget first, Widget second, {int flex = 1}) => LayoutBuilder(
      builder: (context, box) => box.maxWidth < 320
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: SealSpace.sm,
              children: [first, second],
            )
          : Row(
              spacing: SealSpace.md,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(flex: flex, child: first),
                Expanded(child: second),
              ],
            ),
    );
    final fields = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: SealSpace.md,
      children: [
        if (!widget.dialog) ...[
          Center(
            child: SvgPicture.asset('assets/logo.svg', width: 72, height: 72),
          ),
          Text(
            l10n.appTitle,
            textAlign: TextAlign.center,
            style: typography.title,
          ),
          Text(
            l10n.loginSubtitle,
            textAlign: TextAlign.center,
            style: const TextStyle(color: SealColors.textSecondary),
          ),
        ],
        if (addRoute)
          field(
            'serverAlias',
            l10n.routeName,
            _alias,
            hint: l10n.routeNameHint,
          ),
        pair(
          field(
            'serverHost',
            l10n.loginServerUrl,
            _address.host,
            hint: 'emby.example.com',
            changed: (input) {
              _address.hostChanged(input);
              accountChanged(input);
            },
          ),
          field(
            'serverPort',
            l10n.serverPort,
            _address.port,
            hint: _address.https ? '443' : '80',
            changed: accountChanged,
          ),
          flex: 2,
        ),
        pair(
          field(
            'serverPath',
            l10n.serverPath,
            _address.path,
            hint: '/emby',
            changed: accountChanged,
          ),
          Checkbox(
            key: const Key('serverHttps'),
            checked: _address.https,
            content: const Flexible(child: Text('SSL (HTTPS)')),
            onChanged: _busy
                ? null
                : (checked) {
                    _address.https = checked == true;
                    accountChanged('');
                  },
          ),
          flex: 2,
        ),
        if (_address.https)
          Checkbox(
            key: const Key('serverTrust'),
            checked: _trusted,
            content: Flexible(
              child: Text(
                context.text(
                  '忽略此线路的证书错误',
                  'Ignore certificate errors for this route',
                ),
              ),
            ),
            onChanged: _busy || _address.value == null ? null : _trust,
          ),
        pair(
          field(
            'serverUsername',
            l10n.loginUsername,
            _username,
            enabled: !addRoute,
            changed: accountChanged,
          ),
          InfoLabel(
            label: l10n.loginPassword,
            child: PasswordImeScope(
              child: PasswordBox(
                decoration: serverFieldDecoration,
                foregroundDecoration: serverFieldForegroundDecoration,
                controller: _password,
                enabled: !_busy,
                onSubmitted: (_) => _submit(),
              ),
            ),
          ),
        ),
        if (old != null)
          Text(
            addRoute
                ? context.text(
                    '请使用该账号的密码验证新线路。',
                    'Use this account’s password to verify the new route.',
                  )
                : l10n.serverLoginHint,
            style: const TextStyle(color: SealColors.textSecondary),
          ),
        if (!addRoute) ...[
          pair(
            field('serverAlias', l10n.serverAlias, _alias, hint: old?.name),
            field('serverNote', context.text('备注', 'Note'), _note),
          ),
          Checkbox(
            key: const Key('serverPrivate'),
            checked: _private ?? saved?.isPrivate ?? false,
            content: Flexible(
              child: Text(context.text('私密服务器', 'Private server')),
            ),
            onChanged: _busy
                ? null
                : (checked) => setState(() => _private = checked == true),
          ),
          ServerExitField(
            value:
                _routeOverride ?? saved?.routeOverride ?? NetworkRoute.inherit,
            onChanged: _busy
                ? null
                : (route) => setState(() => _routeOverride = route),
          ),
          ServerPrivateProxyField(
            value: _proxyPrivate ?? saved?.proxyPrivate ?? false,
            onChanged: _busy
                ? null
                : (value) => setState(() => _proxyPrivate = value),
          ),
        ],
        if (_error != null)
          InfoBar(
            key: _warning,
            title: Text(_error!),
            severity: InfoBarSeverity.error,
          ),
      ],
    );
    final submit = FilledButton(
      onPressed: _busy ? null : _submit,
      child: _busy
          ? const SizedBox.square(
              dimension: 16,
              child: ProgressRing(strokeWidth: 2),
            )
          : Text(old == null ? l10n.loginAction : l10n.netSave),
    );
    if (widget.dialog) {
      return PopScope(
        canPop: !_busy,
        child: ServerDialog(
          title: addRoute
              ? l10n.routeAdd
              : old == null
              ? l10n.serverAdd
              : l10n.serverEdit,
          onClose: _busy ? null : () => Navigator.pop(context),
          content: fields,
          actions: [
            Button(
              onPressed: _busy ? null : () => Navigator.pop(context),
              child: Text(l10n.cancel),
            ),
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
                width: 500,
                child: Card(
                  padding: const EdgeInsets.all(SealSpace.xl),
                  child: Column(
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
                          onPressed: _busy
                              ? null
                              : () => showNetworkSettingsDialog(context),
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
                  ),
                ),
              ),
            ),
          ),
          if (hasServers)
            Positioned(
              top: SealSpace.lg,
              left: SealSpace.lg,
              child: BackButton(
                onPressed: () => context.canPop()
                    ? context.pop()
                    : context.go(AppDestination.home.path),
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
  return message == l10n.errorUnauthorized
      ? l10n.loginWrongCredentials
      : message;
}
