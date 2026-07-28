library;

import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app/app_state.dart';
import '../app/server_profile.dart';
import '../l10n/app_localizations.dart';
import 'theme.dart';

Future<bool?> showAddServerDialog(
  BuildContext context, {
  bool required = false,
  ServerSession? reconnect,
}) =>
    showDialog<bool>(
      context: context,
      barrierDismissible: !required,
      builder: (_) => _ServerLoginDialog(
        requiredLogin: required,
        reconnect: reconnect,
      ),
    );

Future<void> showEditServerDialog(
  BuildContext context,
  ServerSession session,
) =>
    showDialog<void>(
      context: context,
      builder: (_) => _EditServerDialog(session: session),
    );

Future<bool> confirmRemoveServer(
  BuildContext context,
  ServerSession session,
) async {
  final l10n = AppLocalizations.of(context);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.removeServerTitle),
      content: Text(l10n.removeServerMessage(session.profile.displayName)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(l10n.cancel),
        ),
        FilledButton.tonal(
          onPressed: () => Navigator.pop(context, true),
          child: Text(l10n.remove),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}

class _ServerLoginDialog extends StatefulWidget {
  const _ServerLoginDialog({
    required this.requiredLogin,
    this.reconnect,
  });

  final bool requiredLogin;
  final ServerSession? reconnect;

  @override
  State<_ServerLoginDialog> createState() => _ServerLoginDialogState();
}

class _ServerLoginDialogState extends State<_ServerLoginDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _server;
  late final TextEditingController _username;
  final _password = TextEditingController();
  late final TextEditingController _note;
  bool _obscure = true;

  bool get _isReconnect => widget.reconnect != null;

  @override
  void initState() {
    super.initState();
    final profile = widget.reconnect?.profile;
    _name = TextEditingController(text: profile?.displayName ?? '');
    _server = TextEditingController(text: profile?.serverUrl ?? 'http://');
    _username = TextEditingController(text: profile?.username ?? '');
    _note = TextEditingController(text: profile?.note ?? '');
  }

  @override
  void dispose() {
    _name.dispose();
    _server.dispose();
    _username.dispose();
    _password.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final app = context.read<AppState>();
    final ok = _isReconnect
        ? await app.reconnectServer(
            widget.reconnect!.profile.id,
            username: _username.text.trim(),
            password: _password.text,
          )
        : await app.addServer(
            displayName: _name.text,
            serverUrl: _server.text,
            username: _username.text,
            password: _password.text,
            note: _note.text,
          );
    if (ok && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final l10n = AppLocalizations.of(context);
    return PopScope(
      canPop: !widget.requiredLogin,
      child: Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Padding(
            padding: const EdgeInsets.all(SealSpace.xl),
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: Theme.of(context)
                              .colorScheme
                              .primary
                              .withValues(alpha: .16),
                          borderRadius: BorderRadius.circular(SealRadius.card),
                        ),
                        child: Icon(
                          Icons.dns_rounded,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                      const SizedBox(width: SealSpace.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _isReconnect ? l10n.reconnect : l10n.addServer,
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            const SizedBox(height: 3),
                            Text(
                              _isReconnect
                                  ? l10n.reconnectDescription
                                  : l10n.addServerDescription,
                              style: const TextStyle(
                                color: SealColors.textSecondary,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: SealSpace.xl),
                  if (!_isReconnect) ...[
                    TextFormField(
                      controller: _name,
                      decoration: InputDecoration(
                        labelText: l10n.displayName,
                        hintText: l10n.displayNameHint,
                      ),
                    ),
                    const SizedBox(height: SealSpace.md),
                  ],
                  TextFormField(
                    controller: _server,
                    readOnly: _isReconnect,
                    decoration: InputDecoration(
                      labelText: l10n.serverAddress,
                      hintText: 'http://host:8096',
                      prefixIcon: const Icon(Icons.link_rounded),
                    ),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? l10n.requiredField
                        : null,
                  ),
                  const SizedBox(height: SealSpace.md),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _username,
                          decoration: InputDecoration(
                            labelText: l10n.username,
                            prefixIcon: const Icon(Icons.person_outline),
                          ),
                          validator: (value) =>
                              value == null || value.trim().isEmpty
                                  ? l10n.requiredField
                                  : null,
                        ),
                      ),
                      const SizedBox(width: SealSpace.md),
                      Expanded(
                        child: TextFormField(
                          controller: _password,
                          obscureText: _obscure,
                          autofocus: _isReconnect,
                          decoration: InputDecoration(
                            labelText: l10n.password,
                            prefixIcon: const Icon(Icons.lock_outline),
                            suffixIcon: IconButton(
                              onPressed: () =>
                                  setState(() => _obscure = !_obscure),
                              icon: Icon(
                                _obscure
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                              ),
                            ),
                          ),
                          onFieldSubmitted: (_) => _submit(),
                        ),
                      ),
                    ],
                  ),
                  if (!_isReconnect) ...[
                    const SizedBox(height: SealSpace.md),
                    TextField(
                      controller: _note,
                      maxLines: 2,
                      decoration: InputDecoration(
                        labelText: l10n.note,
                        hintText: l10n.noteHint,
                      ),
                    ),
                  ],
                  if (app.lastError != null) ...[
                    const SizedBox(height: SealSpace.md),
                    Text(
                      app.lastError!,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: SealColors.warning,
                        fontSize: 12,
                      ),
                    ),
                  ],
                  const SizedBox(height: SealSpace.xl),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (!widget.requiredLogin)
                        TextButton(
                          onPressed:
                              app.busy ? null : () => Navigator.pop(context),
                          child: Text(l10n.cancel),
                        ),
                      const SizedBox(width: SealSpace.sm),
                      FilledButton(
                        onPressed: app.busy ? null : _submit,
                        child: app.busy
                            ? const SizedBox.square(
                                dimension: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.black,
                                ),
                              )
                            : Text(l10n.login),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EditServerDialog extends StatefulWidget {
  const _EditServerDialog({required this.session});

  final ServerSession session;

  @override
  State<_EditServerDialog> createState() => _EditServerDialogState();
}

class _EditServerDialogState extends State<_EditServerDialog> {
  late final TextEditingController _name;
  late final TextEditingController _note;
  String? _iconPath;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.session.profile.displayName);
    _note = TextEditingController(text: widget.session.profile.note);
    _iconPath = widget.session.profile.iconPath;
  }

  @override
  void dispose() {
    _name.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickIcon() async {
    final result = await FilePicker.pickFiles(type: FileType.image);
    if (result?.files.single.path != null) {
      setState(() => _iconPath = result!.files.single.path);
    }
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    await context.read<AppState>().updateProfile(
          widget.session.profile.copyWith(
            displayName: name,
            note: _note.text.trim(),
            iconPath: _iconPath,
            clearIcon: _iconPath == null,
          ),
        );
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.editServer),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                _ProfileAvatar(
                  profile: widget.session.profile.copyWith(
                    iconPath: _iconPath,
                    clearIcon: _iconPath == null,
                  ),
                  radius: 28,
                ),
                const SizedBox(width: SealSpace.md),
                OutlinedButton.icon(
                  onPressed: _pickIcon,
                  icon: const Icon(Icons.image_outlined),
                  label: Text(l10n.chooseIcon),
                ),
                if (_iconPath != null)
                  IconButton(
                    tooltip: l10n.remove,
                    onPressed: () => setState(() => _iconPath = null),
                    icon: const Icon(Icons.close),
                  ),
              ],
            ),
            const SizedBox(height: SealSpace.lg),
            TextField(
              controller: _name,
              decoration: InputDecoration(labelText: l10n.displayName),
            ),
            const SizedBox(height: SealSpace.md),
            TextField(
              controller: _note,
              maxLines: 3,
              decoration: InputDecoration(labelText: l10n.note),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(onPressed: _save, child: Text(l10n.save)),
      ],
    );
  }
}

class ServerAvatar extends StatelessWidget {
  const ServerAvatar({
    super.key,
    required this.profile,
    this.radius = 18,
  });

  final ServerProfile profile;
  final double radius;

  @override
  Widget build(BuildContext context) =>
      _ProfileAvatar(profile: profile, radius: radius);
}

class _ProfileAvatar extends StatelessWidget {
  const _ProfileAvatar({required this.profile, required this.radius});

  final ServerProfile profile;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final path = profile.iconPath;
    final file = path == null ? null : File(path);
    final image = file != null && file.existsSync() ? FileImage(file) : null;
    return CircleAvatar(
      radius: radius,
      backgroundColor:
          Theme.of(context).colorScheme.primary.withValues(alpha: .20),
      backgroundImage: image,
      child: image == null
          ? Text(
              profile.displayName.trim().isEmpty
                  ? 'S'
                  : profile.displayName.trim()[0].toUpperCase(),
              style: TextStyle(
                color: Theme.of(context).colorScheme.primary,
                fontWeight: FontWeight.w700,
                fontSize: radius * .75,
              ),
            )
          : null,
    );
  }
}
