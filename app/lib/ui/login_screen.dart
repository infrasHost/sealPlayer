/// Login: server URL + username + password. Remembers previously-used
/// server/account pairings (see [ServerHistory]) and offers one-tap fill.
///
/// On success [AppState.isLoggedIn] flips and the root widget swaps in the main
/// shell, so this screen does not navigate itself.
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app/app_state.dart';
import '../app/server_history.dart';
import 'theme.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _server = TextEditingController(text: 'http://');
  final _user = TextEditingController();
  final _pass = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  @override
  void initState() {
    super.initState();
    // Load remembered servers so we can offer one-tap reconnect.
    context.read<AppState>().loadHistory();
  }

  @override
  void dispose() {
    _server.dispose();
    _user.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _submit(AppState app) async {
    if (!_formKey.currentState!.validate()) return;
    final ok = await app.login(
      _server.text.trim(),
      _user.text.trim(),
      _pass.text,
    );
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(app.lastError ?? '登录失败')),
      );
    }
    // On success the root widget swaps in the shell automatically.
  }

  void _fill(ServerEntry entry) {
    _server.text = entry.serverUrl;
    _user.text = entry.username;
    _pass.clear();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(SealSpace.xl),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.play_circle_fill,
                    color: SealColors.accent, size: 56),
                const SizedBox(height: SealSpace.md),
                const Text(
                  'sealPlayer',
                  style: TextStyle(
                    color: SealColors.textPrimary,
                    fontSize: 30,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: SealSpace.xs),
                const Text(
                  '连接到你的 Emby 服务器',
                  style: TextStyle(color: SealColors.textSecondary),
                ),
                const SizedBox(height: SealSpace.xxl),
                Form(
                  key: _formKey,
                  child: Column(
                    children: [
                      TextFormField(
                        controller: _server,
                        decoration: const InputDecoration(
                          labelText: '服务器地址',
                          hintText: 'http://host:8096',
                          prefixIcon: Icon(Icons.dns_outlined),
                        ),
                        validator: (v) => (v == null || !v.startsWith('http'))
                            ? '请输入有效的服务器地址'
                            : null,
                      ),
                      const SizedBox(height: SealSpace.md),
                      TextFormField(
                        controller: _user,
                        decoration: const InputDecoration(
                          labelText: '用户名',
                          prefixIcon: Icon(Icons.person_outline),
                        ),
                        validator: (v) =>
                            (v == null || v.isEmpty) ? '请输入用户名' : null,
                      ),
                      const SizedBox(height: SealSpace.md),
                      TextFormField(
                        controller: _pass,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: '密码',
                          prefixIcon: Icon(Icons.lock_outline),
                        ),
                        onFieldSubmitted: (_) => _submit(app),
                      ),
                      const SizedBox(height: SealSpace.xl),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: app.busy ? null : () => _submit(app),
                          child: app.busy
                              ? const SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2, color: Colors.white),
                                )
                              : const Text('连接'),
                        ),
                      ),
                    ],
                  ),
                ),
                if (app.recentServers.isNotEmpty) ...[
                  const SizedBox(height: SealSpace.xl),
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '最近使用',
                      style: TextStyle(
                        color: SealColors.textSecondary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(height: SealSpace.sm),
                  for (final entry in app.recentServers)
                    _HistoryTile(
                      entry: entry,
                      onTap: () => _fill(entry),
                      onForget: () => app.forgetServer(entry),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A remembered server/account row with a "forget" action.
class _HistoryTile extends StatelessWidget {
  const _HistoryTile({
    required this.entry,
    required this.onTap,
    required this.onForget,
  });

  final ServerEntry entry;
  final VoidCallback onTap;
  final VoidCallback onForget;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: SealSpace.sm),
      child: ListTile(
        onTap: onTap,
        leading: const Icon(Icons.history, color: SealColors.textSecondary),
        title: Text(
          entry.username,
          style: const TextStyle(color: SealColors.textPrimary, fontSize: 14),
        ),
        subtitle: Text(
          entry.serverUrl,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: SealColors.textFaint, fontSize: 12),
        ),
        trailing: IconButton(
          icon: const Icon(Icons.close, size: 18),
          color: SealColors.textFaint,
          tooltip: '移除',
          onPressed: onForget,
        ),
      ),
    );
  }
}
