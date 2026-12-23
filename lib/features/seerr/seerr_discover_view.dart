import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/media.dart' show SectionTitle;
import 'seerr_models.dart';
import 'seerr_providers.dart';
import 'seerr_requests_view.dart';
import 'seerr_widgets.dart';

enum _Shelf { recent, trending, movies, upcomingMovies, tv, upcomingTv }

final _shelf = FutureProvider.autoDispose.family<List<SeerrMedia>, _Shelf>(
  (ref, shelf) async {
    ref.watch(seerrRefreshProvider);
    final api = ref.watch(seerrApiProvider);
    if (shelf == _Shelf.recent) return api.recentMedia();
    if (shelf == _Shelf.trending) return api.trending();
    final movie = shelf == _Shelf.movies || shelf == _Shelf.upcomingMovies;
    final result = await api.browse(
      movie ? SeerrType.movie : SeerrType.tv,
      upcoming: shelf == _Shelf.upcomingMovies || shelf == _Shelf.upcomingTv,
    );
    return result.results;
  },
  dependencies: [seerrApiProvider],
  retry: (_, _) => null,
);

final _latestRequests = FutureProvider.autoDispose<List<SeerrRequest>>(
  (ref) async {
    ref.watch(seerrRefreshProvider);
    final page = await ref.watch(seerrApiProvider).requests(take: 2);
    return page.results;
  },
  dependencies: [seerrApiProvider],
  retry: (_, _) => null,
);

class SeerrDiscoverView extends ConsumerWidget {
  const SeerrDiscoverView({super.key, required this.onRequests});
  final VoidCallback onRequests;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final requests = ref.watch(_latestRequests);
    final permissions = ref
        .watch(seerrSessionProvider)
        .requireValue
        .user
        .permissions;
    Widget shelf(_Shelf key, String title) {
      final provider = _shelf(key);
      final entries = ref.watch(provider);
      return SeerrRail(
        title: title,
        items: entries.value,
        onRetry: entries.hasError ? () => ref.invalidate(provider) : null,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (permissions.viewRecent) shelf(_Shelf.recent, l.seerrRecentMedia),
        SectionTitle(
          l.seerrRecentRequests,
          onOpen: onRequests,
          horizontalPadding: 0,
        ),
        if (requests.hasError)
          SeerrRetry(() => ref.invalidate(_latestRequests)),
        if (requests.value?.isEmpty == true)
          Text(
            l.seerrRequestEmpty,
            style: const TextStyle(color: SealColors.textSecondary),
          )
        else if (requests.hasValue || !requests.hasError)
          SeerrRequestGrid(requests: requests.value?.take(2).toList()),
        shelf(_Shelf.trending, l.seerrTrending),
        shelf(_Shelf.movies, l.seerrPopularMovies),
        shelf(_Shelf.upcomingMovies, l.seerrUpcomingMovies),
        shelf(_Shelf.tv, l.seerrPopularShows),
        shelf(_Shelf.upcomingTv, l.seerrUpcomingShows),
      ],
    );
  }
}
