// Watch history services share the playback threshold and sign-in UI.
import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/log/app_log.dart';
import '../../core/theme/tokens.dart';
import '../servers/server_dialog.dart';
import '../settings/settings_widgets.dart';
import '../../player/player_prefs.dart';
import '../../player/ui/side_panels.dart';
import 'trakt.dart';

class TraktSettings extends StatelessWidget {
  const TraktSettings({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SettingsColumn(
      children: [
        SettingsSection(
          children: [
            PrefSlider(
              label: l10n.settingsWatchedAt,
              pref: prefWatchedPercent,
              min: 70,
              max: 95,
              divisions: 25,
              format: (v) => '${v.round()}%',
            ),
          ],
        ),
        for (final service in historyServices) _ServiceCard(service),
      ],
    );
  }
}

class _ServiceCard extends ConsumerWidget {
  const _ServiceCard(this.service);
  final HistoryService service;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final account = ref.watch(service.provider);
    final canSignIn =
        ref.watch(service.buildId).isNotEmpty ||
        ref.watch(service.client.provider).isNotEmpty;
    final disabled = !canSignIn && service == weTrakr;
    final enabled = ref.watch(service.enabled.provider);
    final card = SettingsSection(
      key: ValueKey(service.key),
      title: service.name,
      children: [
        Check(
          label: l10n.settingsTraktEnabled(service.name),
          pref: service.enabled,
          enabled: !disabled,
          hint: disabled ? l10n.syncRegistrationPending : l10n.traktHint,
        ),
        if (account.signedIn)
          Wrap(
            runSpacing: SealSpace.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: SealSpace.md,
            children: [
              const Icon(
                FluentIcons.completed,
                size: 16,
                color: SealColors.success,
              ),
              Text(
                account.username.isEmpty
                    ? l10n.traktSignedIn(service.name)
                    : l10n.traktSignedInAs(account.username),
              ),
              Button(
                onPressed: disabled
                    ? null
                    : () => ref.read(service.provider.notifier).signOut(),
                child: Text(l10n.traktSignOut),
              ),
            ],
          )
        else ...[
          Wrap(
            runSpacing: SealSpace.sm,
            spacing: SealSpace.sm,
            children: [
              FilledButton(
                onPressed: canSignIn
                    ? () => showDialog<void>(
                        context: context,
                        builder: (context) =>
                            _BrowserSignInDialog(service, l10n.syncReturnToApp),
                      )
                    : null,
                child: Text(l10n.traktBrowserSignIn),
              ),
              Button(
                onPressed: canSignIn
                    ? () => showDialog<void>(
                        context: context,
                        builder: (context) => _SignInDialog(service),
                      )
                    : null,
                child: Text(l10n.traktDeviceSignIn),
              ),
            ],
          ),
          if (!canSignIn && !disabled) Hint(l10n.traktNeedsClientId),
        ],
        if (account.signedIn || account.pending > 0)
          SettingsSub(
            Wrap(
              runSpacing: SealSpace.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: SealSpace.md,
              children: [
                Text(l10n.traktPending(account.pending)),
                if (account.signedIn)
                  Button(
                    onPressed: enabled && account.pending > 0 && !disabled
                        ? () => ref.read(service.provider.notifier).flush()
                        : null,
                    child: Text(l10n.traktSyncNow),
                  ),
              ],
            ),
          ),
      ],
    );
    return disabled ? Opacity(opacity: .65, child: card) : card;
  }
}

/// Opens the browser on the service page and waits for the loopback answer.
class _BrowserSignInDialog extends ConsumerStatefulWidget {
  const _BrowserSignInDialog(this.service, this.returnMessage);
  final HistoryService service;
  final String returnMessage;

  @override
  ConsumerState<_BrowserSignInDialog> createState() =>
      _BrowserSignInDialogState();
}

class _BrowserSignInDialogState extends ConsumerState<_BrowserSignInDialog> {
  // Kept so dispose does not read the ref.
  late final _notifier = ref.read(widget.service.provider.notifier);
  String? _problem;

  @override
  void initState() {
    super.initState();
    _signIn();
  }

  @override
  void dispose() {
    // Also on Escape or a click outside: the listener must not stay behind.
    _notifier.cancelBrowserSignIn();
    super.dispose();
  }

  void _retry() {
    setState(() => _problem = null);
    _signIn();
  }

  Future<void> _signIn() async {
    try {
      final result = await _notifier.signInWithBrowser(
        returnMessage: widget.returnMessage,
      );
      if (!mounted || result == TraktSignIn.cancelled) return;
      if (result == TraktSignIn.done) return Navigator.pop(context);
      final l10n = AppLocalizations.of(context);
      setState(
        () => _problem = switch (result) {
          TraktSignIn.denied => l10n.traktDenied,
          TraktSignIn.expired => l10n.traktBrowserTimeout,
          _ => l10n.traktSignInUnavailable,
        },
      );
    } on Object catch (error, stack) {
      AppLog.error(
        '${widget.service.key}: browser sign-in failed',
        error,
        stack,
      );
      if (mounted) {
        setState(() => _problem = AppLocalizations.of(context).traktFailed);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final problem = _problem;
    return ServerDialog(
      title: l10n.traktBrowserSignIn,
      onClose: () => Navigator.pop(context),
      content: problem != null
          ? InfoBar(title: Text(problem), severity: InfoBarSeverity.error)
          : _Waiting(l10n.traktBrowserSteps),
      actions: [
        Button(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        if (problem != null)
          FilledButton(onPressed: _retry, child: Text(l10n.retry)),
      ],
    );
  }
}

/// Shows the code to type on the service page and waits for the user to confirm it there.
class _SignInDialog extends ConsumerStatefulWidget {
  const _SignInDialog(this.service);
  final HistoryService service;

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
    final notifier = ref.read(widget.service.provider.notifier);
    try {
      final code = await notifier.requestCode();
      if (!mounted) return;
      setState(() => _code = code);
      final result = await notifier.waitForApproval(
        code,
        cancelled: () => !mounted,
      );
      if (!mounted) return;
      if (result == TraktSignIn.done) return Navigator.pop(context);
      final l10n = AppLocalizations.of(context);
      setState(
        () => _problem = result == TraktSignIn.denied
            ? l10n.traktDenied
            : l10n.traktExpired,
      );
    } on Object catch (error, stack) {
      AppLog.error('${widget.service.key}: sign-in failed', error, stack);
      if (mounted) {
        setState(() => _problem = AppLocalizations.of(context).traktFailed);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final code = _code, problem = _problem;
    return ServerDialog(
      title: l10n.traktSignIn(widget.service.name),
      onClose: () => Navigator.pop(context),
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
            SelectableText(
              code.url,
              style: const TextStyle(color: SealColors.accentBright),
            ),
            SelectableText(
              code.userCode,
              style: const TextStyle(
                fontFamily: 'Consolas',
                fontSize: 28,
                fontWeight: FontWeight.w600,
                letterSpacing: 3,
              ),
            ),
            Wrap(
              runSpacing: SealSpace.sm,
              spacing: SealSpace.sm,
              children: [
                FilledButton(
                  // The address comes from the network: only a web page may be opened.
                  onPressed: Uri.tryParse(code.url)?.scheme == 'https'
                      ? () => Process.run('rundll32', [
                          'url.dll,FileProtocolHandler',
                          code.url,
                        ])
                      : null,
                  child: Text(l10n.traktOpenPage),
                ),
                Button(
                  onPressed: () =>
                      Clipboard.setData(ClipboardData(text: code.userCode)),
                  child: Text(l10n.traktCopyCode),
                ),
              ],
            ),
            _Waiting(l10n.traktWaiting),
          ],
        ],
      ),
      actions: [
        Button(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        if (problem != null)
          FilledButton(onPressed: _retry, child: Text(l10n.retry)),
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
      const SizedBox(
        width: 16,
        height: 16,
        child: ProgressRing(strokeWidth: 2),
      ),
      Expanded(
        child: Text(
          text,
          style: const TextStyle(color: SealColors.textSecondary),
        ),
      ),
    ],
  );
}
