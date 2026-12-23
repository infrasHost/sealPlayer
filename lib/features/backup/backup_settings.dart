// Settings: back up to a file or a WebDAV folder, and restore from either.
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:file_selector/file_selector.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/log/app_log.dart';
import '../../core/net/network_boot.dart';
import '../../core/storage/network_snapshot.dart';
import '../../core/storage/app_storage.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/windows_ime.dart';
import '../servers/server_dialog.dart';
import '../settings/settings_widgets.dart';
import 'backup.dart';

const _zip = XTypeGroup(label: 'zip', extensions: ['zip']);

class BackupSettings extends ConsumerStatefulWidget {
  const BackupSettings({super.key});

  @override
  ConsumerState<BackupSettings> createState() => _BackupSettingsState();
}

class _BackupSettingsState extends ConsumerState<BackupSettings> {
  final _password = TextEditingController();
  bool _busy = false;
  ({String text, InfoBarSeverity severity})? _result;

  /// Whether the last action was started from the WebDAV section: its progress and outcome
  /// show under the buttons that were pressed, where the user is looking.
  bool _inWebdav = false;

  /// On the outcome, so that it can be scrolled into view.
  final _outcome = GlobalKey();

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  /// Runs [action] with the buttons off. It returns what to tell the user, or null when the
  /// user cancelled or the app was restarted.
  Future<void> _run(
    Future<String?> Function() action, {
    bool webdav = false,
  }) async {
    setState(() {
      _busy = true;
      _result = null;
      _inWebdav = webdav;
    });
    ({String text, InfoBarSeverity severity})? result;
    try {
      final done = await action();
      if (done != null) {
        result = (text: done, severity: InfoBarSeverity.success);
      }
    } on Object catch (error, stack) {
      AppLog.error('backup: failed', error, stack);
      if (mounted) {
        result = (
          text: _describe(AppLocalizations.of(context), error),
          severity: InfoBarSeverity.error,
        );
      }
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _result = result;
    });
    // The outcome appears under the buttons, often past the end of what is on screen. It is
    // shown with the page's bottom margin under it.
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 220);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final bar = _outcome.currentContext?.findRenderObject();
      bar?.showOnScreen(
        rect: bar.paintBounds.inflate(SealSpace.xl),
        duration: duration,
        curve: Curves.easeOutCubic,
      );
    });
  }

  String _describe(AppLocalizations l10n, Object error) => switch (error) {
    BackupException(error: BackupError.passwordNeeded) =>
      l10n.backupErrorPasswordNeeded,
    BackupException(error: BackupError.wrongPassword) =>
      l10n.backupErrorWrongPassword,
    BackupException(error: BackupError.newer) => l10n.backupErrorNewer,
    BackupException() => l10n.backupErrorInvalid,
    WebdavException(statusCode: null) => l10n.webdavErrorAddress,
    WebdavException(statusCode: 401 || 403) => l10n.webdavErrorAuth,
    WebdavException(statusCode: 404, download: true) => l10n.webdavErrorMissing,
    WebdavException(:final statusCode?) => l10n.webdavErrorStatus(statusCode),
    DioException() => l10n.webdavErrorUnreachable,
    FileSystemException() => l10n.backupErrorFile,
    _ => l10n.backupErrorOther,
  };

  Future<Uint8List> _make() async => encodeBackup(
    collectBackup(
      ref.read(stateBoxProvider),
      await ref.read(secureStorageProvider).readAll(),
    ),
    password: _password.text,
  );

  /// The WebDAV file with the sign-in for it. Throws when the address is unusable.
  ({Uri file, String user, String password}) _webdav() => (
    file:
        webdavFile(ref.read(prefWebdavUrl.provider)) ??
        (throw const WebdavException(null)),
    user: ref.read(prefWebdavUser.provider),
    password: ref.read(secretWebdavPassword.provider),
  );

  Future<String?> _saveToFile() async {
    final l10n = AppLocalizations.of(context);
    final location = await getSaveLocation(
      suggestedName: backupFileName,
      acceptedTypeGroups: const [_zip],
    );
    if (location == null) return null;
    await File(location.path).writeAsBytes(await _make(), flush: true);
    return l10n.backupSaved(location.path);
  }

  Future<String?> _upload() async {
    final l10n = AppLocalizations.of(context);
    final target = _webdav();
    await webdavUpload(
      target.file,
      target.user,
      target.password,
      await _make(),
    );
    return l10n.backupUploaded;
  }

  Future<String?> _restoreFromFile() async {
    final file = await openFile(acceptedTypeGroups: const [_zip]);
    return file == null ? null : _restore(await file.readAsBytes());
  }

  Future<String?> _restoreFromWebdav() async {
    final source = _webdav();
    return _restore(
      await webdavDownload(source.file, source.user, source.password),
    );
  }

  Future<String?> _restore(List<int> bytes) async {
    final data = decodeBackup(bytes, password: _password.text);
    if (!mounted) return null;
    final l10n = AppLocalizations.of(context);
    final created = DateTime.tryParse(
      data['createdAt'] as String? ?? '',
    )?.toLocal();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => ServerDialog(
        title: l10n.restoreConfirmTitle,
        onClose: () => Navigator.pop(context, false),
        content: Text(
          [
            if (created != null)
              l10n.restoreConfirmTime('$created'.substring(0, 16)),
            l10n.restoreConfirmBody,
          ].join('\n\n'),
        ),
        actions: [
          Button(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.restoreAction),
          ),
        ],
      ),
    );
    if (confirmed != true) return null;
    final boot = ref.read(networkBootProvider),
        restart = ref.read(restartAppProvider);
    final snapshot = data['settings'] is Map
        ? NetworkSnapshot(Directory('${ref.read(supportDirProvider)}/network'))
        : null;
    final state = ref.read(stateBoxProvider);
    final storage = ref.read(secureStorageProvider);
    var restartNeeded = snapshot != null;
    try {
      if (snapshot != null) await boot?.shutdown();
      await restoreBackup(
        data,
        state,
        storage,
        commit: snapshot == null
            ? null
            : () async {
                // Read after shutdown so the last in-flight save has settled.
                final previous = await snapshot.read();
                try {
                  await snapshot.clear();
                } on Object {
                  if (previous != null) await snapshot.write(previous);
                  rethrow;
                }
              },
      );
      restartNeeded = true;
    } finally {
      if (restartNeeded) await restart();
    }
    return null;
  }

  List<Widget> _status({required bool webdav}) {
    final result = _result;
    return [
      if (_inWebdav == webdav && _busy)
        SettingsSub(
          const SizedBox(width: settingsTextWidth, child: ProgressBar()),
        ),
      if (_inWebdav == webdav && result != null)
        SettingsSub(
          SizedBox(
            key: _outcome,
            width: settingsTextWidth,
            child: InfoBar(
              title: Text(result.text),
              severity: result.severity,
              isLong: result.text.length > 40,
            ),
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final insecure = ref
        .watch(prefWebdavUrl.provider)
        .trim()
        .toLowerCase()
        .startsWith('http://');
    return SettingsColumn(
      children: [
        SettingsSection(
          title: l10n.settingsBackup,
          children: [
            Hint(l10n.backupHint),
            SettingsRow(
              label: l10n.backupPassword,
              hint: l10n.backupPasswordHint,
              controlWidth: settingsFieldWidth,
              child: PasswordImeScope(
                child: PasswordBox(controller: _password),
              ),
            ),
          ],
        ),
        SettingsSection(
          title: l10n.backupLocal,
          children: [
            Wrap(
              runSpacing: SealSpace.sm,
              spacing: SealSpace.sm,
              children: [
                Button(
                  onPressed: _busy ? null : () => _run(_saveToFile),
                  child: Text(l10n.backupSave),
                ),
                Button(
                  onPressed: _busy ? null : () => _run(_restoreFromFile),
                  child: Text(l10n.backupRestoreFile),
                ),
              ],
            ),
            ..._status(webdav: false),
          ],
        ),
        SettingsSection(
          title: 'WebDAV',
          children: [
            Hint(l10n.webdavHint(backupFileName)),
            PrefBox(
              label: l10n.webdavUrl,
              pref: prefWebdavUrl,
              placeholder: 'https://dav.example.com/SealPlayer',
            ),
            if (insecure)
              SettingsSub(
                SizedBox(
                  width: settingsTextWidth,
                  child: InfoBar(
                    title: Text(l10n.webdavInsecure),
                    severity: InfoBarSeverity.warning,
                    isLong: true,
                  ),
                ),
              ),
            PrefBox(label: l10n.webdavUser, pref: prefWebdavUser),
            SecretBox(label: l10n.webdavPassword, secret: secretWebdavPassword),
            Wrap(
              runSpacing: SealSpace.sm,
              spacing: SealSpace.sm,
              children: [
                Button(
                  onPressed: _busy ? null : () => _run(_upload, webdav: true),
                  child: Text(l10n.webdavUpload),
                ),
                Button(
                  onPressed: _busy
                      ? null
                      : () => _run(_restoreFromWebdav, webdav: true),
                  child: Text(l10n.webdavRestore),
                ),
              ],
            ),
            ..._status(webdav: true),
          ],
        ),
      ],
    );
  }
}
