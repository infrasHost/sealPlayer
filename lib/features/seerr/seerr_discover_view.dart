import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/skeleton.dart';
import 'seerr_models.dart';
import 'seerr_posters.dart';
import 'seerr_providers.dart';
import 'seerr_requests_view.dart';
import 'seerr_widgets.dart';

enum _Shelf { recent, trending, movies, upcomingMovies, tv, upcomingTv }

final _shelf = FutureProvider.autoDispose.family<List<SeerrMedia>, _Shelf>((
  ref,
  shelf,
) async {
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
}, dependencies: [seerrApiProvider]);

final _latestRequests = FutureProvider.autoDispose<List<SeerrRequest>>((
  ref,
) async {
  ref.watch(seerrRefreshProvider);
  final page = await ref.watch(seerrApiProvider).requests(take: 2);
  return page.results;
}, dependencies: [seerrApiProvider]);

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
      if (entries.hasError) {
        return SeerrMessage(
          title: title,
          description: l.seerrLoadFailed,
          onRetry: () => ref.invalidate(provider),
        );
      }
      if (!entries.hasValue) {
        return const SeerrPosterGrid(null, loadingRows: 1);
      }
      if (entries.requireValue.isEmpty) {
        return SeerrMessage(title: title, description: l.seerrNoTitles);
      }
      return SeerrRail(title: title, items: entries.requireValue);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 24,
      children: [
        if (permissions.viewRecent) shelf(_Shelf.recent, l.seerrRecentMedia),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            Row(
              spacing: 8,
              children: [
                Expanded(
                  child: Text(
                    l.seerrRecentRequests,
                    style: const TextStyle(
                      color: SealColors.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Flexible(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: HyperlinkButton(
                      onPressed: onRequests,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 5,
                        children: [
                          Flexible(
                            child: Text(
                              l.seerrSeeRequests,
                              style: const TextStyle(
                                fontSize: 12,
                                color: SealColors.textSecondary,
                              ),
                            ),
                          ),
                          const Icon(
                            FluentIcons.chevron_right,
                            size: 11,
                            color: SealColors.textSecondary,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            if (requests.hasError)
              SeerrMessage(
                title: l.seerrLoadFailed,
                onRetry: () => ref.invalidate(_latestRequests),
              )
            else if (!requests.hasValue)
              const SkeletonBox(
                width: double.infinity,
                height: 144,
                borderRadius: 12,
              )
            else if (requests.requireValue.isEmpty)
              SeerrMessage(
                title: l.seerrRequestEmpty,
                description: l.seerrRequestEmptyHint,
                icon: FluentIcons.clock,
              )
            else
              SeerrRequestGrid(
                requests: requests.requireValue.take(2).toList(),
              ),
          ],
        ),
        shelf(_Shelf.trending, l.seerrTrending),
        shelf(_Shelf.movies, l.seerrPopularMovies),
        shelf(_Shelf.upcomingMovies, l.seerrUpcomingMovies),
        shelf(_Shelf.tv, l.seerrPopularShows),
        shelf(_Shelf.upcomingTv, l.seerrUpcomingShows),
      ],
    );
  }
}
