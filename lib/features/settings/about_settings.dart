import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart' show OptionalMethodChannel;
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/net/network_boot.dart';
import '../../core/net/network_format.dart';
import '../../core/router/router.dart' show licensesPath;
import '../../core/servers/servers.dart' show appVersion;
import '../../core/theme/theme.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/smooth_scroll.dart';
import '../../player/playback_session.dart';
import '../../player/player_prefs.dart';
import '../beacon/beacon.dart';
import '../detail/detail_sections.dart' show isSafeExternalUrl, openExternalUrl;
import '../offline/offline_manager.dart';
import '../offline/offline_record.dart';
import '../tray/window_controller.dart';
import 'about_identity.dart';
import 'about_releases.dart';
import 'playback_settings.dart';
import 'settings_widgets.dart';
import 'update_download.dart';
import 'update_windows.dart';

part 'about_update.dart';

const _warning = Color(0xFFF0B84D);
const _mono = 'Consolas';
const _window = OptionalMethodChannel('sealplayer/window');

class AboutSettings extends ConsumerWidget {
  const AboutSettings({super.key, this.onOpen = openExternalUrl});

  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return ButtonTheme.merge(
      data: ButtonThemeData(
        defaultButtonStyle: sealButtons.defaultButtonStyle!.copyWith(
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.isDisabled
                ? SealColors.textFaint
                : SealColors.textPrimary,
          ),
        ),
      ),
      child: SettingsColumn(
        spacing: 26,
        children: [
          AboutIdentity(
            logoLabel: l10n.aboutProject,
            onOpen: () => onOpen(repositoryUrl),
            versions: const _Versions(),
          ),
          if (ref.watch(storeUpdatesProvider))
            SettingsSection(
              title: l10n.aboutUpdates,
              children: [
                SettingsRow(
                  label: l10n.aboutStoreUpdates,
                  child: Button(
                    onPressed: () async {
                      final opened = await _window.invokeMethod<bool>(
                        'openStoreUpdates',
                      );
                      if (opened == true || !context.mounted) return;
                      displayInfoBar(
                        context,
                        builder: (_, _) =>
                            InfoBar.error(title: Text(l10n.aboutStoreFailed)),
                      );
                    },
                    child: Text(l10n.aboutOpenStore),
                  ),
                ),
                SettingsRow(
                  label: l10n.aboutChanges,
                  child: _link(
                    l10n.aboutVisitReleases,
                    () => onOpen(releasesUrl),
                  ),
                ),
              ],
            )
          else ...[
            SettingsSection(
              title: l10n.aboutUpdates,
              children: [_UpdateCheck(onOpen)],
            ),
            SettingsSection(
              title: l10n.aboutChanges,
              children: [_ReleaseNotes(onOpen)],
            ),
          ],
          SettingsSection(
            children: [
              SettingsRow(
                label: l10n.settingsLogs,
                hint: l10n.settingsLogsHint,
                icon: FluentIcons.folder_open,
                controlWidth: 160,
                child: const LogsButton(),
              ),
              SettingsRow(
                label: l10n.settingsLicenses,
                hint: l10n.settingsLicensesHint,
                icon: FluentIcons.document,
                controlWidth: 220,
                child: Button(
                  onPressed: () => context.push(licensesPath),
                  child: Text(l10n.settingsViewLicenses),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// The Windows runner gets FLUTTER_VERSION_BUILD from pubspec.yaml via CMake.
final _buildNumberProvider = FutureProvider(
  (ref) => _window.invokeMethod<int>('buildNumber'),
  retry: (_, _) => null,
);

class _Versions extends ConsumerWidget {
  const _Versions();

  static const _gitHash = String.fromEnvironment('SEAL_GIT_HASH');
  // libmpv reports e.g. "mpv v0.42.0-5-g55d3feb45".
  static final _mpvVersion = RegExp(
    r'^(?:mpv )?v?(\d+\.\d+\.\d+)(?:-(?:\d+-)?g([0-9a-fA-F]+))?\b',
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final build = ref.watch(_buildNumberProvider).value;
    final mpv = _mpvVersion.firstMatch(
      ref.watch(mpvVersionProvider).value ?? '',
    );
    TextSpan revision(String hash) => TextSpan(
      text: l10n.aboutRevision(hash),
      style: const TextStyle(
        fontFamily: _mono,
        fontFamilyFallback: ['MiSans'],
        fontSize: 12,
        color: SealColors.textFaint,
      ),
    );
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Text.rich(
        TextSpan(
          text: l10n.aboutVersion(
            build == null ? appVersion : '$appVersion+$build',
          ),
          children: [
            if (_gitHash.isNotEmpty) revision(_gitHash),
            if (mpv != null) ...[
              const TextSpan(
                text: ' · ',
                style: TextStyle(color: SealColors.textFaint),
              ),
              TextSpan(text: l10n.aboutPlayer(mpv[1]!)),
              if (mpv[2] case final hash?) revision(hash),
            ],
          ],
        ),
        maxLines: 1,
      ),
    );
  }
}

class _UpdateCheck extends ConsumerWidget {
  const _UpdateCheck(this.onOpen);

  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final result = ref.watch(availableUpdateProvider);
    final checking = result.isLoading;
    final failed = result.hasError && !checking;
    void check() {
      ref.invalidate(installModeProvider);
      ref.invalidate(availableUpdateProvider);
      final notes = ref.read(currentReleaseProvider);
      if (!notes.isLoading && (notes.value?.body.trim().isEmpty ?? true)) {
        ref.invalidate(currentReleaseProvider);
      }
    }

    final Widget icon, message;
    if (checking) {
      icon = const SizedBox.square(
        dimension: 14,
        child: ProgressRing(strokeWidth: 2, backgroundColor: Color(0x38FFFFFF)),
      );
      message = Text(l10n.aboutChecking);
    } else if (failed) {
      icon = const Icon(
        FluentIcons.info,
        size: 16,
        color: SealColors.textFaint,
      );
      message = Text(l10n.aboutCheckUnknown);
    } else if (result.value case final update?) {
      return _UpdateRow(update, check, () => onOpen(update.url));
    } else {
      icon = const Icon(
        FluentIcons.check_mark,
        size: 16,
        color: SealColors.success,
      );
      message = Text(l10n.aboutLatest);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runAlignment: WrapAlignment.center,
            spacing: SealSpace.lg,
            runSpacing: SealSpace.sm,
            children: [
              Semantics(
                liveRegion: true,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: SealSpace.sm,
                  children: [
                    icon,
                    Flexible(
                      child: DefaultTextStyle.merge(
                        style: const TextStyle(color: SealColors.textPrimary),
                        child: message,
                      ),
                    ),
                  ],
                ),
              ),
              Button(
                onPressed: checking ? null : check,
                child: Text(
                  checking ? l10n.aboutCheckingButton : l10n.aboutCheck,
                ),
              ),
            ],
          ),
        ),
        if (failed)
          Padding(
            padding: const EdgeInsets.only(
              top: SealSpace.sm,
              bottom: SealSpace.xs,
            ),
            child: InfoBar.warning(
              style: InfoBarThemeData(
                icon: (_) => FluentIcons.warning,
                iconColor: (_) => _warning,
                padding: const EdgeInsets.symmetric(
                  horizontal: SealSpace.md,
                  vertical: 9,
                ),
                decoration: (_) => BoxDecoration(
                  color: _warning.withValues(alpha: .12),
                  border: Border.all(color: _warning.withValues(alpha: .35)),
                  borderRadius: BorderRadius.circular(SealRadius.md),
                ),
              ),
              title: Text(
                l10n.aboutCheckFailed,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.normal,
                  color: SealColors.textPrimary,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

Widget _link(String label, VoidCallback open) => Semantics(
  link: true,
  child: HoverButton(
    cursor: SystemMouseCursors.click,
    onPressed: open,
    builder: (context, states) => Text(
      label,
      style: TextStyle(
        color: SealColors.textPrimary,
        decoration: TextDecoration.underline,
        decorationColor: states.isHovered || states.isFocused
            ? SealColors.accent
            : const Color(0x59FFFFFF),
      ),
    ),
  ),
);

class _ReleaseNotes extends ConsumerWidget {
  const _ReleaseNotes(this.onOpen);

  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final release = ref.watch(currentReleaseProvider);
    final notes = release.value?.body.trim() ?? '';
    final status = release.isLoading
        ? l10n.aboutChangesLoading
        : release.hasError
        ? l10n.aboutChangesFailed
        : notes.isEmpty
        ? l10n.aboutChangesEmpty
        : null;
    return Padding(
      padding: const EdgeInsets.only(
        top: 14 - SealSpace.sm,
        bottom: SealSpace.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: SealSpace.md,
        children: [
          Container(
            height: 216,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: const Color(0xFF0F141B),
              borderRadius: BorderRadius.circular(SealRadius.md),
              border: Border.all(color: settingsHairline),
            ),
            child: status != null
                ? Center(
                    child: Text(
                      status,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 13.5,
                        color: SealColors.textFaint,
                      ),
                    ),
                  )
                : ScrollbarTheme(
                    data: const ScrollbarThemeData(
                      thickness: SealSpace.xs,
                      scrollbarColor: Color(0x2EFFFFFF),
                      scrollbarPressingColor: SealColors.glassBorder,
                      backgroundColor: Colors.transparent,
                    ),
                    child: SmoothScroll(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 14,
                        ),
                        child: MarkdownBody(
                          data: notes,
                          styleSheet: _notesStyle,
                          imageBuilder: (_, _, _) => const SizedBox.shrink(),
                          builders: {'a': _NoteLink(onOpen)},
                        ),
                      ),
                    ),
                  ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: Button(
              onPressed: () => onOpen(release.value?.url ?? releasesUrl),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: SealSpace.sm,
                children: [
                  const Icon(FluentIcons.open_in_new_window, size: 14),
                  Flexible(child: Text(l10n.aboutVisitReleases)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

const _body = TextStyle(
  fontFamily: 'MiSans',
  color: SealColors.textSecondary,
  fontSize: 14,
  height: 1.45,
  letterSpacing: 0,
);
final _heading = _body.copyWith(
  color: SealColors.textPrimary,
  fontWeight: FontWeight.w600,
);
final _notesStyle = MarkdownStyleSheet(
  h1: _heading.copyWith(fontSize: 16),
  h2: _heading.copyWith(fontSize: 16),
  h3: _heading,
  h3Padding: const EdgeInsets.only(top: 10, bottom: 2),
  p: _body,
  strong: const TextStyle(
    color: SealColors.textPrimary,
    fontWeight: FontWeight.w600,
  ),
  code: _body.copyWith(fontFamily: _mono, fontFamilyFallback: ['MiSans']),
  blockSpacing: SealSpace.xs,
  listBullet: _body,
  listIndent: 18,
  listBulletPadding: EdgeInsets.zero,
  blockquote: _body,
  blockquoteDecoration: const BoxDecoration(
    border: Border(left: BorderSide(color: settingsHairline)),
  ),
  codeblockDecoration: const BoxDecoration(color: settingsCard),
  tableHead: _heading,
  tableBody: _body,
);

class _NoteLink extends MarkdownElementBuilder {
  _NoteLink(this.onOpen);
  final ValueChanged<String> onOpen;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final url = element.attributes['href'];
    final label = element.textContent;
    if (label.isEmpty) return const SizedBox.shrink();
    if (url == null || !isSafeExternalUrl(url)) {
      return Text(label, style: _body);
    }
    return _link(label, () => onOpen(url));
  }
}
