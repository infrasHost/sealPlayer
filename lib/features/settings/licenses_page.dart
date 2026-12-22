// The license list: Seal Player's own terms, the bundled third-party texts, and the licenses
// Flutter registers for itself and the packages.
import '../../core/widgets/content_placeholder.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/media.dart';

class LicensesPage extends StatefulWidget {
  const LicensesPage({super.key});

  /// Bundled texts, in the order they are shown. `licenses/SealPlayer.txt` carries the
  /// copyright, the source address and the list of components.
  static const files = [
    'licenses/SealPlayer.txt',
    'licenses/GPL-3.0.txt',
    'licenses/mpv.txt',
    'licenses/mpv-GPLv2.txt',
    'licenses/FFmpeg-GPLv3.txt',
    'licenses/mihomo.txt',
    'licenses/meta-rules-dat.txt',
    'licenses/CC-BY-SA-4.0.txt',
    'licenses/Apache-2.0.txt',
    'licenses/Vulkan-Loader-LICENSE.txt',
    'licenses/VulkanRT-License.txt',
    'licenses/MiSans-License.txt',
  ];

  @override
  State<LicensesPage> createState() => _LicensesPageState();
}

class _LicensesPageState extends State<LicensesPage> {
  late final _registry = LicenseRegistry.licenses.toList();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return FluentTheme(
      data: FluentTheme.of(context).copyWith(
        scaffoldBackgroundColor: SealColors.settingsBackground,
        micaBackgroundColor: SealColors.settingsBackground,
      ),
      child: ScaffoldPage(
        padding: EdgeInsets.zero,
        header: SealHeader(windowBar: true, title: l10n.settingsLicenses),
        content: ListView(
          padding: const EdgeInsets.fromLTRB(
            pageInset,
            SealSpace.sm,
            pageInset,
            pageInset,
          ),
          children: [
            for (final file in LicensesPage.files)
              _LicenseText(file: file, open: file.endsWith('SealPlayer.txt')),
            const SizedBox(height: SealSpace.xxl),
            FutureBuilder(
              future: _registry,
              builder: (context, snapshot) {
                final entries = snapshot.data;
                if (entries == null) return const SkeletonLines();
                return Expander(
                  header: Text(l10n.settingsLicensesFlutter(entries.length)),
                  content: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final entry in entries)
                        Padding(
                          padding: const EdgeInsets.only(bottom: SealSpace.lg),
                          child: SelectableText(
                            '${entry.packages.join(', ')}\n\n${entry.paragraphs.map((p) => p.text).join('\n\n')}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: SealColors.textSecondary,
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _LicenseText extends StatefulWidget {
  const _LicenseText({required this.file, required this.open});

  final String file;
  final bool open;

  @override
  State<_LicenseText> createState() => _LicenseTextState();
}

class _LicenseTextState extends State<_LicenseText> {
  // Read once: a future made in build restarts on every rebuild.
  late final _text = rootBundle.loadString(widget.file);

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _text,
    builder: (context, snapshot) {
      final text = snapshot.data;
      if (text == null) return const SizedBox.shrink();
      return Expander(
        initiallyExpanded: widget.open,
        header: Text(widget.file.substring('licenses/'.length)),
        content: Padding(
          padding: const EdgeInsets.only(bottom: SealSpace.lg),
          child: SelectableText(text, style: const TextStyle(fontSize: 12)),
        ),
      );
    },
  );
}
