import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/emby/emby_client.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/net/network_boot.dart';
import '../../core/net/network_profile.dart';
import '../../core/servers/servers.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/windows_ime.dart';
import 'login_page.dart';
import 'server_dialog.dart';

Uri? parseServerAddress(String text) {
  try {
    final uri = Uri.parse(normalizeServerUrl(text));
    if (!{'http', 'https'}.contains(uri.scheme) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        RegExp(r'[\s\\]').hasMatch(text.trim()) ||
        uri.port < 1 ||
        uri.port > 65535) {
      return null;
    }
    return uri;
  } on FormatException {
    return null;
  }
}

Future<void> editServer(
  BuildContext context,
  Server server, {
  bool addRoute = false,
}) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _Editor(server: server, addRoute: addRoute),
);

/// One local account. A new endpoint is authenticated with newly entered
/// credentials, never the saved access token. No changes on Cancel.
class _Editor extends ConsumerStatefulWidget {
  const _Editor({required this.server, required this.addRoute});
  final Server server;
  final bool addRoute;
  @override
  ConsumerState<_Editor> createState() => _EditorState();
}

class _EditorState extends ConsumerState<_Editor> {
  late final _alias = TextEditingController(
    text: widget.addRoute ? '' : widget.server.alias,
  );
  late final _user = TextEditingController(text: widget.server.username);
  final _host = TextEditingController(),
      _port = TextEditingController(),
      _path = TextEditingController(),
      _password = TextEditingController();
  bool _busy = false;
  late bool _proxyPrivate = widget.server.proxyPrivate;
  late NetworkRoute _routeOverride = widget.server.routeOverride;
  String? _trustedOrigin;
  String _lastHost = '';
  String? _error;

  @override
  void initState() {
    super.initState();
    if (!widget.addRoute) {
      final uri = parseServerAddress(widget.server.url);
      if (uri != null) {
        if (widget.server.ignoreCertificateErrors) _trustedOrigin = uri.origin;
        _split(uri);
      } else {
        _host.text = widget.server.url;
      }
    }
  }

  void _split(Uri uri) {
    _host.text = Uri(scheme: uri.scheme, host: uri.host).toString();
    _lastHost = _host.text;
    _port.text = uri.hasPort ? '${uri.port}' : '';
    _path.text = uri.path == '/' ? '' : uri.path;
  }

  Uri? _address() {
    final base = parseServerAddress(_host.text);
    final port = base?.hasPort == true
        ? base!.port
        : int.tryParse(_port.text.trim());
    if (base == null ||
        (_port.text.trim().isNotEmpty &&
            (port == null || port < 1 || port > 65535))) {
      return null;
    }
    final path = base.path.isNotEmpty ? base.path : _path.text.trim();
    if (RegExp(r'[?#\\]').hasMatch(path)) return null;
    return parseServerAddress(
      '${Uri(scheme: base.scheme, host: base.host, port: port)}${path.isEmpty || path.startsWith('/') ? path : '/$path'}',
    );
  }

  bool get _trustAddress {
    final origin = _address()?.origin;
    return origin != null && origin == _trustedOrigin;
  }

  Future<void> _trust(bool? checked) async {
    final origin = _address()?.origin;
    if (checked != true) {
      setState(() => _trustedOrigin = null);
    } else if (origin != null &&
        await confirmServerCertificate(context, origin) &&
        mounted &&
        _address()?.origin == origin) {
      setState(() => _trustedOrigin = origin);
    }
  }

  Future<void> _save() async {
    if (_busy) return;
    final l = AppLocalizations.of(context),
        old = widget.server,
        address = _address();
    final username = _user.text.trim();
    if (address == null || username.isEmpty) {
      setState(() => _error = l.serverUrlInvalid);
      return;
    }
    final store = ref.read(serversProvider.notifier);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final localOnly =
          !widget.addRoute &&
          address == parseServerAddress(old.url) &&
          username == old.username &&
          _password.text.isEmpty;
      if (localOnly && _routeOverride == NetworkRoute.system && _routeOverride != old.routeOverride) {
        await ref.read(networkBootProvider)?.refreshSystem(forServer: true);
        if (!mounted) return;
      }
      if (!identical(ref.read(savedAccountProvider(old.id)), old)) {
        throw const ServerEditConflict();
      }
      if (localOnly) {
        store.put(
          old.copyWith(
            alias: _alias.text.trim(),
            proxyPrivate: _proxyPrivate,
            routeOverride: _routeOverride,
            ignoreCertificateErrors: _trustAddress,
          ),
        );
      } else {
        await store.login(
          address.toString(),
          username,
          _password.text,
          editing: old,
          alias: widget.addRoute ? old.alias : _alias.text,
          makeCurrent: false,
          additionalRouteName: widget.addRoute ? _alias.text.trim() : null,
          proxyPrivate: _proxyPrivate,
          routeOverride: _routeOverride,
          ignoreCertificateErrors: _trustAddress,
        );
      }
      if (mounted) Navigator.pop(context);
    } on ServerEditConflict {
      if (mounted) setState(() => _error = l.serverEditConflict);
    } on Object catch (error) {
      if (!mounted) return;
      if (error is EmbyApiException && error.badCertificate && !_trustAddress) {
        if (await confirmServerCertificate(context, address.origin) &&
            mounted) {
          _busy = false;
          _trustedOrigin = address.origin;
          await _save();
        } else if (mounted) {
          setState(() => _error = l.loginCertificate);
        }
      } else {
        setState(() => _error = describeLoginError(l, error));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    for (final c in [_alias, _user, _host, _port, _path, _password]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    Widget field(
      String label,
      TextEditingController c, {
      String? hint,
      bool enabled = true,
      ValueChanged<String>? changed,
    }) => InfoLabel(
      label: label,
      child: TextBox(
        decoration: serverFieldDecoration,
        foregroundDecoration: serverFieldForegroundDecoration,
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 9),
        controller: c,
        placeholder: hint,
        enabled: enabled && !_busy,
        onChanged: changed,
      ),
    );
    return PopScope(
      canPop: !_busy,
      child: ServerDialog(
        title: widget.addRoute ? l.routeAdd : l.serverEdit,
        onClose: _busy ? null : () => Navigator.pop(context),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: SealSpace.md,
          children: [
            field(
              widget.addRoute ? l.routeName : l.serverAlias,
              _alias,
              hint: widget.addRoute ? l.routeNameHint : widget.server.name,
            ),
            field(
              l.loginServerUrl,
              _host,
              changed: (v) {
                // Split pasted full URLs, not characters being typed one by one.
                final pasted = (v.length - _lastHost.length).abs() > 1;
                _lastHost = v;
                final uri = parseServerAddress(v);
                if (pasted &&
                    uri != null &&
                    (uri.hasPort || uri.path.isNotEmpty)) {
                  _split(uri);
                }
                setState(() {});
              },
            ),
            Row(
              spacing: SealSpace.md,
              children: [
                Expanded(
                  child: field(
                    l.serverPort,
                    _port,
                    changed: (_) => setState(() {}),
                  ),
                ),
                Expanded(flex: 2, child: field(l.serverPath, _path)),
              ],
            ),
            field(l.loginUsername, _user, enabled: !widget.addRoute),
            InfoLabel(
              label: l.loginPassword,
              child: PasswordImeScope(
                child: PasswordBox(
                  decoration: serverFieldDecoration,
                  foregroundDecoration: serverFieldForegroundDecoration,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 15,
                    vertical: 9,
                  ),
                  controller: _password,
                  enabled: !_busy,
                  onSubmitted: (_) => _save(),
                ),
              ),
            ),
            Text(
              l.serverLoginHint,
              style: const TextStyle(color: SealColors.textSecondary),
            ),
            if (!widget.addRoute) ...[
              ServerExitField(
                value: _routeOverride,
                onChanged: _busy
                    ? null
                    : (route) => setState(() => _routeOverride = route),
              ),
              Checkbox(
                key: const Key('serverTrust'),
                checked: _trustAddress,
                content: Flexible(child: Text(l.certificatesIgnore)),
                onChanged: _busy || _address() == null ? null : _trust,
              ),
              ServerPrivateProxyField(
                value: _proxyPrivate,
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _proxyPrivate = value),
              ),
            ],
            if (_error != null)
              InfoBar(title: Text(_error!), severity: InfoBarSeverity.error),
          ],
        ),
        actions: [
          Button(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: _busy ? null : () => _save(),
            child: _busy
                ? const SizedBox.square(
                    dimension: 16,
                    child: ProgressRing(strokeWidth: 2),
                  )
                : Text(l.netSave),
          ),
        ],
      ),
    );
  }
}
