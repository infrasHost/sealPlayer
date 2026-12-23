import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/glass_menu.dart';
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
    .family<SeerrPageResult<SeerrMedia>, _Query>((ref, query) {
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
    }, dependencies: [seerrApiProvider]);

final _genres = FutureProvider.autoDispose.family<List<SeerrGenre>, SeerrType>((
  ref,
  type,
) {
  ref.watch(seerrRefreshProvider);
  return ref.watch(seerrApiProvider).genres(type);
}, dependencies: [seerrApiProvider]);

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

  void _go(int page) {
    setState(() => _page = page);
    Scrollable.ensureVisible(
      context,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : SealMotion.normal,
      curve: Curves.easeOut,
    );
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
    final pages = result.value?.totalPages ?? _page;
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
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  SizedBox(
                    width: 177,
                    child: GlassCombo<String>(
                      key: const Key('seerrSort'),
                      value: _sort,
                      isExpanded: true,
                      items: [
                        ComboBoxItem(
                          value: 'popularity.desc',
                          child: Text(l.seerrSortPopularity),
                        ),
                        ComboBoxItem(
                          value: 'vote_average.desc',
                          child: Text(l.seerrSortRating),
                        ),
                        ComboBoxItem(
                          value: '$date.desc',
                          child: Text(l.seerrSortNew),
                        ),
                        ComboBoxItem(
                          value: '$date.asc',
                          child: Text(l.seerrSortOld),
                        ),
                      ],
                      onChanged: (sort) => setState(() {
                        _sort = sort!;
                        _page = 1;
                      }),
                    ),
                  ),
                  if (genres!.hasError)
                    SeerrButton(
                      label: l.retry,
                      icon: FluentIcons.refresh,
                      onPressed: () => ref.invalidate(_genres(type)),
                    )
                  else
                    SizedBox(
                      width: 177,
                      child: GlassCombo<int>(
                        key: const Key('seerrGenre'),
                        value: _genre,
                        isExpanded: true,
                        items: [
                          ComboBoxItem(child: Text(l.filterAllGenres)),
                          for (final genre
                              in genres.value ?? const <SeerrGenre>[])
                            ComboBoxItem(
                              value: genre.id,
                              child: Text(genre.name),
                            ),
                        ],
                        onChanged: !genres.hasValue
                            ? null
                            : (genre) => setState(() {
                                _genre = genre;
                                _page = 1;
                              }),
                      ),
                    ),
                ],
              ),
            if (pages > 1)
              SeerrPager(page: _page, totalPages: pages, onPage: _go),
          ],
        ),
        if (result.hasError)
          SeerrMessage(
            title: l.seerrLoadFailed,
            onRetry: () => ref.invalidate(query),
          )
        else if (result.value?.results.isEmpty == true)
          SeerrMessage(
            title: type == null ? l.searchEmpty(widget.term) : l.seerrNoTitles,
            description: type == null ? l.seerrTryQuery : l.seerrTryFilters,
            icon: FluentIcons.search,
          )
        else
          SeerrPosterGrid(result.value?.results),
        if (pages > 1 && (result.value?.results.length ?? 0) > 5)
          Center(
            child: SeerrPager(page: _page, totalPages: pages, onPage: _go),
          ),
      ],
    );
  }
}
