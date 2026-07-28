/// Locale-aware display formatters shared by media detail surfaces.
library;

import '../emby/ticks.dart';
import '../l10n/app_localizations.dart';

String formatRuntime(AppLocalizations l10n, int ticks) {
  final duration = ticksToDuration(ticks);
  if (duration.inHours > 0) {
    return l10n.runtimeHoursMinutes(
      duration.inHours,
      duration.inMinutes % 60,
    );
  }
  if (duration.inMinutes > 0) {
    return l10n.runtimeMinutes(duration.inMinutes);
  }
  return l10n.runtimeSeconds(duration.inSeconds);
}
