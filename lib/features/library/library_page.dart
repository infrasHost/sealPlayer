// Library entry page (the user's libraries) and the filtered poster wall of one library,
// person or collection.
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/emby/cached.dart';
import '../../core/emby/models/base_item.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/router/router.dart';
import '../../core/servers/servers.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/item_grid.dart';
import '../../core/widgets/media.dart';

final viewsProvider = StreamProvider<List<BaseItem>>(
  (ref) => cachedItems(ref, 'views', (client) => client.getUserViews()),
);

class LibraryPage extends ConsumerWidget {
  const LibraryPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return ScaffoldPage(
      padding: EdgeInsets.zero,
      header: SealHeader(title: l10n.navLibrary),
      content: AsyncItems(
        value: ref.watch(viewsProvider),
        onRetry: () => ref.invalidate(viewsProvider),
        builder: (views) => views.isEmpty
            ? EmptyView(message: l10n.emptyList, icon: FluentIcons.library)
            : GridView.builder(
                padding: const EdgeInsets.fromLTRB(pageInset, 0, pageInset, pageInset),
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 320,
                  crossAxisSpacing: SealSpace.lg,
                  mainAxisSpacing: SealSpace.lg,
                  childAspectRatio: 16 / 9,
                ),
                itemCount: views.length,
                itemBuilder: (context, index) => _LibraryTile(view: views[index]),
              ),
      ),
    );
  }
}

class _LibraryTile extends StatelessWidget {
  const _LibraryTile({required this.view});
  final BaseItem view;

  @override
  Widget build(BuildContext context) => HoverButton(
        onPressed: () => context.push(
          view.collectionType == 'livetv'
              ? livePath(view.name)
              : listPath(title: view.name, parentId: view.id, collectionType: view.collectionType, library: true),
        ),
        builder: (context, states) => FocusBorder(
          focused: states.isFocused,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(SealRadius.md),
            child: Stack(
              fit: StackFit.expand,
              children: [
                AnimatedScale(
                  scale: states.isHovered ? 1.04 : 1,
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  child: EmbyImage(
                    itemId: view.id,
                    tag: view.primaryImageTag,
                    width: 640,
                    icon: view.collectionType == 'livetv' ? FluentIcons.t_v_monitor : FluentIcons.library,
                  ),
                ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x00000000), Color(0xCC000000)],
                      stops: [.45, 1],
                    ),
                  ),
                ),
                Positioned(
                  left: SealSpace.lg,
                  right: SealSpace.lg,
                  bottom: SealSpace.md,
                  child: Text(
                    view.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: FluentTheme.of(context).typography.bodyStrong,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

const _sorts = ['SortName', 'DateCreated', 'PremiereDate', 'CommunityRating'];

/// Item types a library of [collectionType] holds.
List<String> _libraryTypes(String? collectionType) => switch (collectionType) {
      'movies' => const ['Movie'],
      'tvshows' => const ['Series'],
      'boxsets' => const ['BoxSet'],
      'musicvideos' => const ['MusicVideo'],
      _ => const ['Movie', 'Series', 'Video'],
    };

final _filterValuesProvider = FutureProvider.autoDispose
    .family<({List<String> genres, List<int> years}), ({String parentId, String? collectionType})>(
  (ref, library) async {
    final client = ref.watch(embyProvider);
    if (client == null) return (genres: const <String>[], years: const <int>[]);
    final types = _libraryTypes(library.collectionType);
    final results = await Future.wait([
      client.getGenres(parentId: library.parentId, includeItemTypes: types),
      client.getYears(parentId: library.parentId, includeItemTypes: types),
    ]);
    return (
      genres: [for (final genre in results[0]) genre.name],
      years: [for (final year in results[1]) ?int.tryParse(year.name)]..sort((a, b) => b.compareTo(a)),
    );
  },
);

/// Poster wall of a library ([library] true), of a person's work, of a genre on
/// the current server, or of a collection's children.
class ItemListPage extends ConsumerStatefulWidget {
  const ItemListPage({
    super.key,
    required this.title,
    this.parentId,
    this.personId,
    this.genre,
    this.collectionType,
    this.library = false,
  });

  final String title;
  final String? parentId;
  final String? personId;

  /// Shows only this genre, across the current server's movies and series.
  final String? genre;
  final String? collectionType;
  final bool library;

  @override
  ConsumerState<ItemListPage> createState() => _ItemListPageState();
}

class _ItemListPageState extends ConsumerState<ItemListPage> {
  var _sortBy = _sorts.first;
  var _descending = false;
  // ComboBox shows nothing for a null value, so "all" is a real value in each filter.
  var _played = '';
  late var _genre = widget.genre ?? '';
  var _year = 0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final filters = widget.library
        ? ref
            .watch(_filterValuesProvider((parentId: widget.parentId!, collectionType: widget.collectionType)))
            .value
        : null;
    final query = ItemQuery(
      parentId: widget.parentId,
      personId: widget.personId,
      types: widget.library
          ? _libraryTypes(widget.collectionType)
          : widget.personId != null || widget.genre != null
              ? const ['Movie', 'Series']
              : null,
      recursive: widget.library || widget.personId != null || widget.genre != null,
      sortBy: _sortBy,
      descending: _descending,
      played: _played.isEmpty ? null : _played == 'played',
      genre: _genre.isEmpty ? null : _genre,
      year: _year == 0 ? null : _year,
    );
    String sortLabel(String sort) => switch (sort) {
          'DateCreated' => l10n.sortDateAdded,
          'PremiereDate' => l10n.sortReleaseDate,
          'CommunityRating' => l10n.sortRating,
          _ => l10n.sortName,
        };
    final bar = Padding(
      padding: const EdgeInsets.fromLTRB(pageInset, 0, pageInset, SealSpace.lg),
      child: Wrap(
        spacing: SealSpace.sm,
        runSpacing: SealSpace.sm,
        children: [
          ComboBox<String>(
            value: _sortBy,
            items: [for (final sort in _sorts) ComboBoxItem(value: sort, child: Text(sortLabel(sort)))],
            // Newest and best rated first is what people mean by those sorts.
            onChanged: (value) => setState(() {
              _sortBy = value ?? _sorts.first;
              _descending = _sortBy != 'SortName';
            }),
          ),
          Tooltip(
            message: _descending ? l10n.sortDescending : l10n.sortAscending,
            child: IconButton(
              icon: Icon(_descending ? FluentIcons.sort_down : FluentIcons.sort_up, size: 16),
              onPressed: () => setState(() => _descending = !_descending),
            ),
          ),
          ComboBox<String>(
            value: _played,
            items: [
              ComboBoxItem(value: '', child: Text(l10n.filterAllPlayStates)),
              ComboBoxItem(value: 'unplayed', child: Text(l10n.filterUnplayed)),
              ComboBoxItem(value: 'played', child: Text(l10n.filterPlayed)),
            ],
            onChanged: (value) => setState(() => _played = value ?? ''),
          ),
          if (filters != null && filters.genres.isNotEmpty)
            ComboBox<String>(
              value: _genre,
              items: [
                ComboBoxItem(value: '', child: Text(l10n.filterAllGenres)),
                for (final genre in filters.genres) ComboBoxItem(value: genre, child: Text(genre)),
              ],
              onChanged: (value) => setState(() => _genre = value ?? ''),
            ),
          if (filters != null && filters.years.isNotEmpty)
            ComboBox<int>(
              value: _year,
              items: [
                ComboBoxItem(value: 0, child: Text(l10n.filterAllYears)),
                for (final year in filters.years) ComboBoxItem(value: year, child: Text('$year')),
              ],
              onChanged: (value) => setState(() => _year = value ?? 0),
            ),
        ],
      ),
    );
    return ScaffoldPage(
      padding: EdgeInsets.zero,
      header: SealHeader(title: widget.title),
      content: ItemGrid(query: query, header: bar),
    );
  }
}
