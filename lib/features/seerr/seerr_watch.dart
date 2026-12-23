import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/emby/emby_client.dart';
import '../../core/emby/models/base_item.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/router/router.dart';
import '../../core/servers/account_scope.dart';
import '../../core/servers/servers.dart';
import 'seerr_models.dart';

void openSeerrDetail(BuildContext context, SeerrMedia media) =>
    context.push('/seerr/${media.type.name}/${media.tmdbId}');

String? _tmdb(BaseItem item) => item.providerIds.entries
    .where((pair) => pair.key.toLowerCase() == 'tmdb')
    .firstOrNull
    ?.value;

/// A Seerr installation may refer to a different library, or an old Emby ID
/// that has since been reassigned. Never open a mismatched title by accident.
Future<({BaseItem? item, bool fallback})> resolveSeerrItem(
  EmbyClient client,
  SeerrMedia media, {
  bool is4k = false,
}) async {
  final prefer4k = is4k || !media.status.canWatch;
  final id = prefer4k
      ? media.jellyfinMediaId4k ?? media.jellyfinMediaId
      : media.jellyfinMediaId ?? media.jellyfinMediaId4k;
  final type = media.type == SeerrType.movie ? 'Movie' : 'Series';
  final tmdb = media.tmdbId.toString();
  if (id != null && RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(id)) {
    try {
      final item = await client.getItem(id);
      if (item.id == id && item.type == type && (_tmdb(item) ?? tmdb) == tmdb) {
        return (item: item, fallback: false);
      }
    } on EmbyApiException catch (error) {
      if (!const [400, 401, 403, 404, 410].contains(error.statusCode)) rethrow;
    }
  }
  final title = (media.title.isNotEmpty ? media.title : media.originalTitle)
      .trim();
  if (title.isEmpty) return (item: null, fallback: true);
  final result = await client.getItems(
    searchTerm: title,
    includeItemTypes: [type],
    recursive: true,
    fields: const ['ProviderIds', 'ProductionYear'],
    limit: 40,
  );
  final candidates = result.items.where(
    (i) => i.type == type && i.id.isNotEmpty,
  );
  final exact = candidates.where((i) => _tmdb(i) == tmdb).firstOrNull;
  final names = candidates.where(
    (i) =>
        _tmdb(i) == null &&
        i.name.trim().toLowerCase() == title.toLowerCase() &&
        (media.year.isEmpty ||
            i.productionYear == null ||
            i.productionYear.toString() == media.year),
  );
  return (
    item: exact ?? (names.length == 1 ? names.first : null),
    fallback: true,
  );
}

Future<void> watchInSeal(
  BuildContext context,
  WidgetRef ref,
  SeerrMedia media, {
  bool is4k = false,
}) async {
  final l = AppLocalizations.of(context);
  final client = ref.read(embyProvider);
  if (client != null) {
    ({BaseItem? item, bool fallback})? match;
    try {
      match = await resolveSeerrItem(client, media, is4k: is4k);
    } on EmbyApiException {
      // Missing and inaccessible items share the same localized notice below.
    }
    if (!context.mounted ||
        !ref.context.mounted ||
        ref.read(embyProvider) != client ||
        ModalRoute.isCurrentOf(context) == false) {
      return;
    }
    if (match?.item case final item?) {
      if (match!.fallback) {
        displayInfoBar(
          context,
          builder: (_, _) => InfoBar(title: Text(l.seerrWatchFound)),
        );
      }
      context.pushMedia(itemPath(item.id), extra: item);
      return;
    }
  }
  if (context.mounted) {
    displayInfoBar(
      context,
      builder: (_, _) => InfoBar.warning(title: Text(l.seerrWatchNotFound)),
    );
  }
}
