// Settings: the Trakt application, sign-in and what waits to be synced.
import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/log/app_log.dart';
import '../../core/theme/tokens.dart';
import '../settings/settings_widgets.dart';
import 'trakt.dart';

class TraktSettings extends ConsumerWidget {
  const TraktSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final trakt = ref.watch(traktProvider);
    final hasClientId = ref.watch(secretTraktClientId.provider).isNotEmpty;
    return SettingsColumn(
      children: [
        SettingsSection(
          title: l10n.settingsTrakt,
          children: [
            Hint(l10n.traktHint),
            if (trakt.signedIn)
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: SealSpace.md,
                children: [
                  const Icon(FluentIcons.completed, size: 16, color: SealColors.success),
                  Text(trakt.username.isEmpty ? l10n.traktSignedIn : l10n.traktSignedInAs(trakt.username)),
                  Button(
                    onPressed: () => ref.read(traktProvider.notifier).signOut(),
                    child: Text(l10n.traktSignOut),
                  ),
                ],
              )
            else
              FilledButton(
                // Trakt hands out codes per application, so there is nothing to ask for yet.
                onPressed: hasClientId
                    ? () => showDialog<void>(context: context, builder: (context) => const _SignInDialog())
                    : null,
                child: Text(l10n.traktSignIn),
              ),
            if (!trakt.signedIn && !hasClientId) Hint(l10n.traktNeedsClientId),
            if (trakt.pending > 0)
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: SealSpace.md,
                children: [
                  Text(l10n.traktPending(trakt.pending)),
                  if (trakt.signedIn)
                    Button(
                      onPressed: () => ref.read(traktProvider.notifier).flush(),
                      child: Text(l10n.traktSyncNow),
                    ),
                ],
              ),
          ],
        ),
        SettingsSection(
          title: l10n.traktApp,
          children: [
            Hint(l10n.traktAppHint),
            SecretBox(label: 'Client ID', secret: secretTraktClientId, hidden: false),
            SecretBox(label: l10n.traktClientSecret, secret: secretTraktClientSecret),
            Hint(l10n.traktSecretHint),
          ],
        ),
      ],
    );
  }
}

/// Shows the code to type on Trakt's page and waits for the user to confirm it there.
class _SignInDialog extends ConsumerStatefulWidget {
  const _SignInDialog();

  @override
  ConsumerState<_SignInDialog> createState() => _SignInDialogState();
}

class _SignInDialogState extends ConsumerState<_SignInDialog> {
  TraktDeviceCode? _code;

  /// Why the attempt ended without a sign-in.
  String? _problem;

  @override
  void initState() {
    super.initState();
    _signIn();
  }

  void _retry() {
    setState(() {
      _code = null;
      _problem = null;
    });
    _signIn();
  }

  Future<void> _signIn() async {
    final notifier = ref.read(traktProvider.notifier);
    try {
      final code = await notifier.requestCode();
      if (!mounted) return;
      setState(() => _code = code);
      final result = await notifier.waitForApproval(code, cancelled: () => !mounted);
      if (!mounted) return;
      if (result == TraktSignIn.done) return Navigator.pop(context);
      final l10n = AppLocalizations.of(context);
      setState(() => _problem = result == TraktSignIn.denied ? l10n.traktDenied : l10n.traktExpired);
    } on Object catch (error, stack) {
      AppLog.error('trakt: sign-in failed', error, stack);
      if (mounted) setState(() => _problem = AppLocalizations.of(context).traktFailed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final code = _code, problem = _problem;
    return ContentDialog(
      title: Text(l10n.traktSignIn),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: SealSpace.md,
        children: [
          if (problem != null)
            InfoBar(title: Text(problem), severity: InfoBarSeverity.error)
          else if (code == null)
            _Waiting(l10n.traktRequesting)
          else ...[
            Text(l10n.traktSteps),
            SelectableText(code.url, style: const TextStyle(color: SealColors.accentBright)),
            SelectableText(
              code.userCode,
              style: const TextStyle(fontFamily: 'Consolas', fontSize: 28, fontWeight: FontWeight.w600, letterSpacing: 3),
            ),
            Row(
              spacing: SealSpace.sm,
              children: [
                FilledButton(
                  // The address comes from the network: only a web page may be opened.
                  onPressed: Uri.tryParse(code.url)?.scheme == 'https'
                      ? () => Process.run('rundll32', ['url.dll,FileProtocolHandler', code.url])
                      : null,
                  child: Text(l10n.traktOpenPage),
                ),
                Button(
                  onPressed: () => Clipboard.setData(ClipboardData(text: code.userCode)),
                  child: Text(l10n.traktCopyCode),
                ),
              ],
            ),
            _Waiting(l10n.traktWaiting),
          ],
        ],
      ),
      actions: [
        if (problem != null) FilledButton(onPressed: _retry, child: Text(l10n.retry)),
        Button(onPressed: () => Navigator.pop(context), child: Text(l10n.cancel)),
      ],
    );
  }
}

class _Waiting extends StatelessWidget {
  const _Waiting(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Row(
        spacing: SealSpace.md,
        children: [
          const SizedBox(width: 16, height: 16, child: ProgressRing(strokeWidth: 2)),
          Expanded(child: Text(text, style: const TextStyle(color: SealColors.textSecondary))),
        ],
      );
}
