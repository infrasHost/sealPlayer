import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/theme/tokens.dart';
import '../library/library_menu.dart';
import 'seerr_models.dart';
import 'seerr_posters.dart';
import 'seerr_providers.dart';
import 'seerr_widgets.dart';

typedef _Query = ({
  String term,
  SeerrType? type,
  int page,
  String sortBy,
  int? genre,
});

final _results = FutureProvider.autoDispose
    .family<SeerrPageResult<SeerrMedia>, _Query>(
      (ref, query) {
        ref.watch(seerrRefreshProvider);
        final api = ref.watch(seerrApiProvider);
        if (query.term.isNotEmpty) {
          return api.search(query.term, page: query.page);
        }
        return api.browse(
          query.type!,
          page: query.page,
          sortBy: query.sortBy,
          genre: query.genre,
        );
      },
      dependencies: [seerrApiProvider],
      retry: (_, _) => null,
    );

final _genres = FutureProvider.autoDispose.family<List<SeerrGenre>, SeerrType>(
  (ref, type) {
    ref.watch(seerrRefreshProvider);
    return ref.watch(seerrApiProvider).genres(type);
  },
  dependencies: [seerrApiProvider],
  retry: (_, _) => null,
);

class SeerrBrowseView extends ConsumerStatefulWidget {
  const SeerrBrowseView({super.key, this.type, this.term = ''})
    : assert((type == null) != (term == ''));
  final SeerrType? type;
  final String term;

  @override
  ConsumerState<SeerrBrowseView> createState() => _SeerrBrowseViewState();
}

class _SeerrBrowseViewState extends ConsumerState<SeerrBrowseView> {
  int _page = 1;
  String _sort = 'popularity.desc';
  int? _genre;
  int _lastPage = 1;

  void _go(int page, int totalPages) {
    setState(() {
      _page = page;
      _lastPage = totalPages;
    });
    seerrScrollToStart(context);
  }

  @override
  Widget build(BuildContext context) {
    final type = widget.type;
    final l = AppLocalizations.of(context);
    final date = type == SeerrType.movie
        ? 'primary_release_date'
        : 'first_air_date';
    final query = _results((
      term: widget.term,
      type: type,
      page: _page,
      sortBy: _sort,
      genre: _genre,
    ));
    final result = ref.watch(query);
    final pages = result.value?.totalPages ?? _lastPage;
    final genres = type == null ? null : ref.watch(_genres(type));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 10,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (type == null)
              Text(
                l.seerrSearchTitle(widget.term),
                style: FluentTheme.of(context).typography.subtitle,
              )
            else
              Wrap(
                spacing: SealSpace.sm,
                runSpacing: SealSpace.sm,
                children: [
                  LibraryMenu<String>(
                    key: const Key('seerrSort'),
                    value: _sort,
                    label: l.sortMenu,
                    options: {
                      'popularity.desc': l.seerrSortPopularity,
                      'vote_average.desc': l.seerrSortRating,
                      '$date.desc': l.seerrSortNew,
                      '$date.asc': l.seerrSortOld,
                    },
                    onSelected: (sort) => setState(() {
                      _sort = sort;
                      _page = _lastPage = 1;
                    }),
                  ),
                  ExcludeFocus(
                    excluding: !genres!.hasValue,
                    child: IgnorePointer(
                      ignoring: !genres.hasValue,
                      child: LibraryMenu<int?>(
                        key: const Key('seerrGenre'),
                        value: _genre,
                        label: l.filterAllGenres,
                        options: {
                          null: l.filterAllGenres,
                          for (final genre
                              in genres.value ?? const <SeerrGenre>[])
                            genre.id: genre.name,
                        },
                        onSelected: (genre) => setState(() {
                          _genre = genre;
                          _page = _lastPage = 1;
                        }),
                      ),
                    ),
                  ),
                ],
              ),
            if (pages > 1)
              SeerrPager(
                page: _page,
                totalPages: pages,
                onPage: (page) => _go(page, pages),
              ),
          ],
        ),
        if (type != null && genres!.hasError)
          SeerrRetry(() => ref.invalidate(_genres(type))),
        if (result.hasError) SeerrRetry(() => ref.invalidate(query)),
        if (result.value?.results.isEmpty == true)
          SeerrMessage(
            title: type == null ? l.searchEmpty(widget.term) : l.seerrNoTitles,
            description: type == null ? l.seerrTryQuery : l.seerrTryFilters,
            icon: FluentIcons.search,
          )
        else if (result.hasValue || !result.hasError)
          SeerrPosterGrid(result.value?.results),
        if (pages > 1 && (result.value?.results.length ?? 0) > 5)
          Center(
            child: SeerrPager(
              page: _page,
              totalPages: pages,
              onPage: (page) => _go(page, pages),
            ),
          ),
      ],
    );
  }
}
