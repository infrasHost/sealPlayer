// Small things shown over the picture: messages and the next-episode card.
import 'package:fluent_ui/fluent_ui.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/theme/tokens.dart';

class Pill extends StatelessWidget {
  const Pill(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        constraints: const BoxConstraints(maxWidth: 560),
        padding: const EdgeInsets.symmetric(horizontal: SealSpace.lg, vertical: SealSpace.sm),
        decoration: BoxDecoration(
          color: const Color(0xD9000000),
          borderRadius: BorderRadius.circular(SealRadius.md),
        ),
        child: Text(text, maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center),
      );
}

class NextCard extends StatelessWidget {
  const NextCard({super.key, required this.title, required this.seconds, required this.onPlay, required this.onCancel});
  final String title;
  final int seconds;
  final VoidCallback onPlay;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Container(
      width: 320,
      padding: const EdgeInsets.all(SealSpace.lg),
      decoration: BoxDecoration(
        color: const Color(0xF2202020),
        borderRadius: BorderRadius.circular(SealRadius.md),
        border: Border.all(color: SealColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.playerNextIn(seconds), style: const TextStyle(color: SealColors.textSecondary)),
          const SizedBox(height: SealSpace.xs),
          Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: FluentTheme.of(context).typography.bodyStrong,
          ),
          const SizedBox(height: SealSpace.lg),
          Row(
            spacing: SealSpace.sm,
            children: [
              FilledButton(onPressed: onPlay, child: Text(l10n.playerPlayNow)),
              Button(onPressed: onCancel, child: Text(l10n.cancel)),
            ],
          ),
        ],
      ),
    );
  }
}
