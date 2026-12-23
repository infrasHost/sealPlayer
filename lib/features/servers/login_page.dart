// Full-screen sign-in. Shown on first launch, and again to add another server.
import 'dart:async';
import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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
import '../seerr/seerr_client.dart';
import '../settings/network_notice.dart';
import '../settings/network_setup.dart';
import '../startup/setup_page.dart';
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
        builder: (ctx) => ServerDialog(
          title: l.certificatesConfirmTitle,
          onClose: () => Navigator.pop(ctx, false),
          content: Text(
            '$server\n\n${AppLocalizations.of(context).serverCertificateWarning}',
          ),
          actions: [
            Button(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l.certificatesConfirm),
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
          NetworkMode.system when boot.systemUnavailable =>
            labels.netWindowsWarning,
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

enum _LoginAction { test, submit }

class _LoginPageState extends ConsumerState<ServerLoginForm>
    with SingleTickerProviderStateMixin {
  late final _address = ServerAddress(
    widget.addRoute ? null : widget.editing?.url,
  );
  late final _alias = TextEditingController(
    text: widget.addRoute ? '' : widget.editing?.alias,
  );
  late final _note = TextEditingController(text: widget.editing?.note);
  late final _username = TextEditingController(text: widget.editing?.username);
  final _password = TextEditingController();
  final _seerr = TextEditingController();
  Server? _seerrSource;
  Uri? _trustedSeerr;
  bool _seerrEdited = false;
  bool _seerrPassed = false;
  final _hostFocus = FocusNode();
  final _pathFocus = FocusNode();
  final _warning = GlobalKey();
  _LoginAction? _pending;
  bool get _busy => _pending != null;
  bool? _testPassed;
  String? _testError;
  Timer? _feedbackTimer;
  late final _shake = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
  );
  String? _error;
  String? _trustedOrigin;
  NetworkRoute? _routeOverride;
  bool? _proxyPrivate;
  bool? _private;

  @override
  void initState() {
    super.initState();
    if (!widget.addRoute) _loadSeerr(widget.editing);
    if (widget.editing?.ignoreCertificateErrors == true && !widget.addRoute) {
      _trustedOrigin = _address.value?.origin;
    }
    _hostFocus.addListener(() {
      if (!_hostFocus.hasFocus && mounted) setState(_address.split);
    });
    _pathFocus.addListener(() {
      if (!_pathFocus.hasFocus) _address.trimPath();
    });
  }

  @override
  void dispose() {
    _feedbackTimer?.cancel();
    _shake.dispose();
    _hostFocus.dispose();
    _pathFocus.dispose();
    _address.dispose();
    _alias.dispose();
    _note.dispose();
    _username.dispose();
    _password.dispose();
    _seerr.dispose();
    super.dispose();
  }

  bool get _trusted =>
      _address.https &&
      _trustedOrigin != null &&
      _trustedOrigin == _address.value?.origin;

  void _loadSeerr(Server? server) {
    _seerrSource = server;
    _seerr.text = server?.seerrUrl ?? '';
    _trustedSeerr = server?.seerrIgnoreCertificateErrors == true
        ? parseSeerrAddress(_seerr.text)
        : null;
  }

  Future<bool> _confirmSeerr(String username, Uri address, bool trust) async {
    final labels = AppLocalizations.of(context);
    return await showDialog<bool>(
          context: context,
          builder: (dialog) => ServerDialog(
            title: labels.seerrVerify,
            onClose: () => Navigator.pop(dialog, false),
            content: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: SealSpace.sm,
              children: [
                Text('Emby · $username'),
                Text('Seerr · $address', key: const Key('seerrLoginTarget')),
                Text(labels.seerrConfigPrivacy),
                if (trust) Text(labels.serverCertificateWarning),
              ],
            ),
            actions: [
              Button(
                onPressed: () => Navigator.pop(dialog, false),
                child: Text(labels.cancel),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialog, true),
                child: Text(labels.loginAction),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _trustSeerr(bool? checked) async {
    final target = parseSeerrAddress(_seerr.text);
    if (checked == true) {
      if (target == null || target.scheme != 'https') return;
      final confirmed = await confirmServerCertificate(
        context,
        target.toString(),
      );
      if (!confirmed || !mounted || parseSeerrAddress(_seerr.text) != target) {
        return;
      }
    }
    setState(() {
      _clearTest();
      _seerrEdited = true;
      _trustedSeerr = checked == true ? target : null;
    });
  }

  bool get _sameLogin {
    final old = widget.editing;
    final endpoint = _address.value;
    return old != null &&
        !widget.addRoute &&
        endpoint != null &&
        old.matchesCurrentLogin(endpoint.toString(), _username.text.trim());
  }

  void _clearTest() {
    _feedbackTimer?.cancel();
    if (_shake.isAnimating) _shake.reset();
    _testPassed = null;
    _testError = null;
    _seerrPassed = false;
  }

  void _tested([String? error]) {
    setState(() {
      _clearTest();
      _error = null;
      _testPassed = error == null;
      _testError = error;
      _seerrPassed = error == null && _seerr.text.isNotEmpty;
    });
    if (error != null && !MediaQuery.disableAnimationsOf(context)) {
      _shake.forward(from: 0);
    }
    if (error != null && !widget.dialog || _seerrPassed) _showWarning();
    _feedbackTimer = Timer(const Duration(milliseconds: 1500), () {
      setState(() => _testPassed = null);
      if (widget.dialog && _testError != null) {
        _feedbackTimer = Timer(const Duration(milliseconds: 1500), () {
          setState(() => _testError = null);
        });
      }
    });
  }

  void _warn(String message) {
    setState(() {
      _clearTest();
      _error = message;
    });
    _showWarning();
  }

  void _showWarning() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final warning = _warning.currentContext;
      if (warning != null) Scrollable.ensureVisible(warning);
    });
  }

  Future<void> _trust(bool? checked) async {
    final target = _address.value;
    if (checked == true) {
      if (target == null || target.scheme != 'https') return;
      final confirmed = await confirmServerCertificate(context, target.origin);
      if (!confirmed || !mounted || _address.value?.origin != target.origin) {
        return;
      }
    }
    setState(() {
      _clearTest();
      _trustedOrigin = checked == true ? target!.origin : null;
    });
  }

  Future<void> _submit({bool testOnly = false}) async {
    if (_busy) return;
    _address.split();
    _address.trimPath();
    final reportError = testOnly ? _tested : _warn;
    final labels = AppLocalizations.of(context);
    final endpoint = _address.value;
    final username = _username.text.trim();
    if (endpoint == null || username.isEmpty) {
      reportError(
        endpoint == null
            ? labels.serverUrlInvalid
            : labels.serverUsernameRequired,
      );
      return;
    }
    final old = widget.editing;
    final store = ref.read(serversProvider.notifier);
    final seerr = parseSeerrAddress(_seerr.text);
    if (_seerr.text.trim().isNotEmpty && seerr == null) {
      reportError(labels.seerrConfigInvalid);
      return;
    }
    final seerrUrl = seerr?.toString() ?? '';
    final trustSeerr = seerr != null && _trustedSeerr == seerr;
    final password = _password.text;
    final keepLogin = _sameLogin && password.isEmpty;
    final source = _seerrSource;
    _seerr.text = seerrUrl;
    setState(() {
      _clearTest();
      _pending = testOnly ? _LoginAction.test : _LoginAction.submit;
      _error = null;
    });
    try {
      // A restored address can be prefilled, even in the add-account form.
      // Check local consent before forwarding a newly entered password.
      var confirmed = false;
      if (seerr != null && !keepLogin) {
        final target = source?.seerrTarget;
        if (target != null &&
            target.base == seerr &&
            !await ref.read(seerrSessionsProvider).isApproved(target)) {
          if (!mounted || !await _confirmSeerr(username, seerr, trustSeerr)) {
            return;
          }
          confirmed = true;
        }
        if (!mounted) return;
        if (source != null &&
            !identical(ref.read(savedAccountProvider(source.id)), source)) {
          throw const ServerEditConflict();
        }
      }
      if (testOnly) {
        final verified = await store.login(
          endpoint.toString(),
          username,
          password,
          testOnly: true,
          editing: old,
          additionalRouteName: widget.addRoute ? _alias.text.trim() : null,
          ignoreCertificateErrors: _trusted,
          routeOverride: _routeOverride ?? old?.routeOverride,
          proxyPrivate: _proxyPrivate ?? old?.proxyPrivate,
        );
        if (seerr != null && mounted) {
          final target = verified
              .copyWith(
                seerrUrl: seerrUrl,
                seerrIgnoreCertificateErrors: trustSeerr,
                routeOverride: _routeOverride,
                proxyPrivate: _proxyPrivate,
              )
              .seerrTarget!;
          await ref
              .read(seerrSessionsProvider)
              .test(
                target,
                keepLogin ? null : password,
                confirmed: _seerrEdited || confirmed,
                current: () =>
                    mounted &&
                    (source == null ||
                        identical(
                          ref.read(savedAccountProvider(source.id)),
                          source,
                        )),
              );
        }
      } else if (old != null && keepLogin) {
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
          url: endpoint.toString(),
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
            seerrUrl: seerrUrl,
            seerrIgnoreCertificateErrors: trustSeerr,
          ),
        );
      } else {
        await store.loginConfigured(
          endpoint.toString(),
          username,
          password,
          seerrUrl: seerrUrl,
          seerrIgnoreCertificateErrors: trustSeerr,
          seerrConfirmed: confirmed,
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
      if (testOnly) {
        _tested();
      } else if (widget.dialog) {
        Navigator.pop(context);
      } else {
        ref.read(routerProvider).go(AppDestination.home.path);
      }
    } on ServerEditConflict {
      if (mounted) reportError(labels.serverEditConflict);
    } on SeerrPasswordRequired catch (error) {
      if (mounted) {
        reportError(
          error.rejected
              ? labels.seerrConfigRejected
              : labels.seerrConfigPassword,
        );
      }
    } on SeerrException catch (error) {
      if (mounted) {
        reportError(
          error.badCertificate
              ? labels.seerrConfigCertificate
              : labels.seerrConfigUnavailable,
        );
      }
    } on Object catch (error, stack) {
      AppLog.error('sign-in failed', error, stack);
      if (!mounted) return;
      if (testOnly) {
        _tested(switch (error) {
          EmbyApiException(badCertificate: true) => labels.loginCertificate,
          EmbyApiException() ||
          SubscriptionFailure() => describeLoginError(labels, error),
          _ => labels.serverTestError,
        });
      } else if (error is EmbyApiException &&
          error.badCertificate &&
          !_trusted) {
        await _trust(true);
        if (!mounted) return;
        if (_trusted) {
          _pending = null;
          await _submit();
        } else {
          _warn(labels.loginCertificate);
        }
      } else {
        _warn(describeLoginError(labels, error));
      }
    } finally {
      if (mounted) setState(() => _pending = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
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
    final sameLogin = _sameLogin;
    void accountChanged(String _) {
      setState(() {
        _clearTest();
        _error = null;
        if (!_trusted) _trustedOrigin = null;
        if (!addRoute && !_seerrEdited) {
          _loadSeerr(
            old == null
                ? matchingAccount()
                : _sameLogin
                ? old
                : null,
          );
        }
        if (saved?.id != matchingAccount()?.id) {
          _routeOverride = null;
          _proxyPrivate = null;
          if (saved != null) _private = null;
        }
      });
    }

    TextSpan fieldLabel(String label, {bool mandatory = false}) => TextSpan(
      text: label,
      children: [
        if (mandatory)
          TextSpan(
            text: ' *',
            semanticsLabel: l10n.fieldRequired,
            style: const TextStyle(color: SealColors.star),
          ),
      ],
    );

    Widget field(
      String key,
      String label,
      TextEditingController controller, {
      String? hint,
      FocusNode? focusNode,
      bool enabled = true,
      bool mandatory = false,
      ValueChanged<String>? changed,
    }) => InfoLabel.rich(
      label: fieldLabel(label, mandatory: mandatory),
      child: TextBox(
        key: Key(key),
        focusNode: focusNode,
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
    Widget pair(Widget first, Widget second, {bool address = false}) =>
        LayoutBuilder(
          builder: (context, box) => !address && box.maxWidth < 320
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: SealSpace.sm,
                  children: [first, second],
                )
              : Row(
                  spacing: SealSpace.md,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(flex: address ? 2 : 1, child: first),
                    Expanded(child: second),
                  ],
                ),
        );
    final fields = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: SealSpace.md,
      children: [
        if (addRoute)
          field(
            'serverAlias',
            l10n.routeName,
            _alias,
            hint: l10n.routeNameHint,
          ),
        field(
          'serverHost',
          l10n.loginServerUrl,
          _address.host,
          focusNode: _hostFocus,
          mandatory: true,
          hint: 'emby.example.com',
          changed: (input) {
            _address.hostChanged(input);
            accountChanged(input);
          },
        ),
        pair(
          field(
            'serverPath',
            l10n.serverPath,
            _address.path,
            focusNode: _pathFocus,
            hint: '/emby',
            changed: accountChanged,
          ),
          field(
            'serverPort',
            l10n.serverPort,
            _address.port,
            hint: _address.https ? '443' : '80',
            changed: accountChanged,
          ),
          address: true,
        ),
        Row(
          spacing: SealSpace.lg,
          children: [
            Flexible(
              flex: 4,
              child: Checkbox(
                key: const Key('serverHttps'),
                checked: _address.https,
                content: Flexible(child: Text(l10n.serverUseHttps)),
                onChanged: _busy
                    ? null
                    : (checked) {
                        _address.https = checked == true;
                        accountChanged('');
                      },
              ),
            ),
            Flexible(
              flex: 5,
              child: Checkbox(
                key: const Key('serverTrust'),
                checked: _trusted,
                content: Flexible(child: Text(l10n.serverIgnoreCert)),
                onChanged:
                    _busy ||
                        !_address.https ||
                        _address.value?.scheme != 'https'
                    ? null
                    : _trust,
              ),
            ),
          ],
        ),
        pair(
          field(
            'serverUsername',
            l10n.loginUsername,
            _username,
            mandatory: true,
            enabled: !addRoute,
            changed: accountChanged,
          ),
          InfoLabel.rich(
            label: fieldLabel(l10n.loginPassword, mandatory: !sameLogin),
            child: PasswordImeScope(
              child: PasswordBox(
                placeholder: sameLogin
                    ? l10n.serverKeepLogin
                    : l10n.serverBlankPassword,
                decoration: serverFieldDecoration,
                foregroundDecoration: serverFieldForegroundDecoration,
                controller: _password,
                enabled: !_busy,
                onChanged: accountChanged,
                onSubmitted: (_) => _submit(),
              ),
            ),
          ),
        ),
        if (old != null)
          Text(
            addRoute ? l10n.serverVerifyRoute : l10n.serverLoginHint,
            style: const TextStyle(color: SealColors.textSecondary),
          ),
        if (!addRoute) ...[
          _SeerrSection(
            controller: _seerr,
            enabled: !_busy,
            trusted: _trustedSeerr != null,
            onTrust: _trustSeerr,
            onChanged: (text) => setState(() {
              _clearTest();
              _error = null;
              _seerrEdited = true;
              if (_trustedSeerr != parseSeerrAddress(text)) {
                _trustedSeerr = null;
              }
            }),
            onSubmitted: (_) => _submit(),
            successKey: _seerrPassed ? _warning : null,
          ),
          pair(
            field('serverAlias', l10n.serverAlias, _alias, hint: old?.name),
            field('serverNote', l10n.serverNote, _note),
          ),
          Checkbox(
            key: const Key('serverPrivate'),
            checked: _private ?? saved?.isPrivate ?? false,
            content: Flexible(child: Text(l10n.serverPrivate)),
            onChanged: _busy
                ? null
                : (checked) => setState(() => _private = checked == true),
          ),
          ServerExitField(
            value:
                _routeOverride ?? saved?.routeOverride ?? NetworkRoute.inherit,
            onChanged: _busy
                ? null
                : (route) => setState(() {
                    _clearTest();
                    _routeOverride = route;
                  }),
          ),
          ServerPrivateProxyField(
            value: _proxyPrivate ?? saved?.proxyPrivate ?? false,
            onChanged: _busy
                ? null
                : (value) => setState(() {
                    _clearTest();
                    _proxyPrivate = value;
                  }),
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
    const spinner = SizedBox.square(
      dimension: 16,
      child: ProgressRing(strokeWidth: 2),
    );
    final passed = _testPassed;
    final testing = _pending == _LoginAction.test;
    final test = AnimatedBuilder(
      animation: _shake,
      builder: (context, child) {
        final progress = _shake.value;
        return Transform.translate(
          offset: Offset(
            4 * math.sin(progress * 6 * math.pi) * (1 - progress),
            0,
          ),
          child: child,
        );
      },
      child: Button(
        key: const Key('serverTest'),
        onPressed: _busy ? null : () => _submit(testOnly: true),
        style: ButtonStyle(
          backgroundColor: passed == null
              ? null
              : WidgetStatePropertyAll(
                  passed ? SealColors.success : SealColors.star,
                ),
        ),
        child: IndexedStack(
          index: !testing && passed == null ? 0 : 1,
          alignment: Alignment.center,
          children: [
            Text(l10n.serverTest),
            if (testing) spinner,
            if (passed != null)
              Semantics(
                liveRegion: true,
                label: passed ? l10n.serverTestOk : l10n.serverTestFailed,
                child: Icon(
                  passed ? FluentIcons.check_mark : FluentIcons.chrome_close,
                  color: SealColors.backgroundDeep,
                  size: 16,
                ),
              ),
          ],
        ),
      ),
    );
    final submit = FilledButton(
      key: const Key('serverSubmit'),
      onPressed: _busy ? null : _submit,
      child: _pending == _LoginAction.submit
          ? spinner
          : Text(
              !widget.dialog
                  ? l10n.loginAction
                  : old == null || addRoute
                  ? l10n.add
                  : l10n.netSave,
            ),
    );
    final testError = _testError;
    final popup = testError == null
        ? null
        : ConstrainedBox(
            key: _warning,
            constraints: const BoxConstraints(maxWidth: 440),
            child: InfoBar.error(
              key: const Key('serverTestError'),
              title: Text(testError),
              isIconVisible: false,
              style: const InfoBarThemeData(
                padding: EdgeInsets.symmetric(
                  horizontal: SealSpace.md,
                  vertical: SealSpace.sm,
                ),
              ),
              onClose: () => setState(() => _testError = null),
            ),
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
          notice: popup,
          actions: [
            Button(
              onPressed: _busy ? null : () => Navigator.pop(context),
              child: Text(l10n.cancel),
            ),
            test,
            submit,
          ],
        ),
      );
    }
    return SetupPage(
      library: true,
      leading: !hasServers
          ? null
          : BackButton(
              onPressed: () => context.canPop()
                  ? context.pop()
                  : context.go(AppDestination.home.path),
            ),
      notice: popup,
      actions: [
        if (!hasServers && ref.watch(networkBootProvider) != null)
          Button(
            key: const Key('loginNetworkSettings'),
            onPressed: _busy ? null : () => showNetworkSettingsDialog(context),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: SealSpace.sm,
              children: [
                const Icon(FluentIcons.globe, size: 15),
                Flexible(child: Text(l10n.settingsNetwork)),
              ],
            ),
          ),
        test,
        submit,
      ],
      child: fields,
    );
  }
}

class _SeerrSection extends StatelessWidget {
  const _SeerrSection({
    required this.controller,
    required this.enabled,
    required this.trusted,
    required this.onTrust,
    required this.onChanged,
    required this.onSubmitted,
    required this.successKey,
  });

  final TextEditingController controller;
  final bool enabled, trusted;
  final ValueChanged<bool?> onTrust;
  final ValueChanged<String> onChanged, onSubmitted;
  final Key? successKey;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final https = parseSeerrAddress(controller.text)?.scheme == 'https';
    const hint = TextStyle(fontSize: 12, color: SealColors.textSecondary);
    return CustomPaint(
      painter: const _SeerrBorder(),
      child: Padding(
        padding: const EdgeInsets.all(SealSpace.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: SealSpace.sm,
          children: [
            Wrap(
              spacing: SealSpace.sm,
              runSpacing: SealSpace.xs,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: SealSpace.sm,
                  children: [
                    const Icon(
                      FluentIcons.glimmer,
                      size: 14,
                      color: Color(0xFFE2D9FF),
                    ),
                    Flexible(
                      child: Text(
                        l.seerrConfigTitle,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFE2D9FF),
                        ),
                      ),
                    ),
                  ],
                ),
                Text(l.seerrConfigAccount, style: hint),
              ],
            ),
            Semantics(
              label: l.seerrConfigTitle,
              child: TextBox(
                key: const Key('serverSeerrUrl'),
                controller: controller,
                enabled: enabled,
                placeholder: l.seerrConfigExample,
                decoration: serverFieldDecoration,
                foregroundDecoration: serverFieldForegroundDecoration,
                onChanged: onChanged,
                onSubmitted: onSubmitted,
              ),
            ),
            Wrap(
              spacing: SealSpace.sm,
              runSpacing: SealSpace.xs,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Checkbox(
                  key: const Key('serverSeerrTrust'),
                  checked: trusted,
                  content: Flexible(
                    child: Text(l.seerrConfigTrust, style: hint),
                  ),
                  onChanged: enabled && https ? onTrust : null,
                ),
                Text(l.seerrConfigNetwork, style: hint),
              ],
            ),
            if (controller.text.trim().isNotEmpty)
              Text(l.seerrConfigPrivacy, style: hint),
            if (successKey != null)
              Container(
                key: successKey,
                padding: const EdgeInsets.all(SealSpace.sm),
                decoration: BoxDecoration(
                  color: SealColors.success.withValues(alpha: .14),
                  border: Border.all(
                    color: SealColors.success.withValues(alpha: .38),
                  ),
                  borderRadius: BorderRadius.circular(SealRadius.md),
                ),
                child: Row(
                  spacing: SealSpace.sm,
                  children: [
                    const Icon(
                      FluentIcons.check_mark,
                      color: SealColors.success,
                      size: 14,
                    ),
                    Expanded(
                      child: Text(
                        l.seerrConfigConnected,
                        style: hint.copyWith(color: const Color(0xFFA8ECC0)),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SeerrBorder extends CustomPainter {
  const _SeerrBorder();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(.5),
      const Radius.circular(10),
    );
    canvas.drawRRect(rect, Paint()..color = const Color(0x149B7BFF));
    final edge = (Path()..addRRect(rect)).computeMetrics().first;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..color = const Color(0x6B9B7BFF);
    for (var start = 0.0; start < edge.length; start += 7) {
      canvas.drawPath(edge.extractPath(start, start + 4), paint);
    }
  }

  @override
  bool shouldRepaint(_SeerrBorder oldDelegate) => false;
}

/// A wrong password is the usual cause of 401 here, not an expired session.
String describeLoginError(AppLocalizations l10n, Object error) {
  if (error is SubscriptionFailure) return networkNotice(l10n, error.code);
  if (error case EmbyApiException(statusCode: 401 || 403)) {
    return l10n.loginWrongCredentials;
  }
  return describeError(l10n, error);
}
