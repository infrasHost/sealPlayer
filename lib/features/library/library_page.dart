// Library entry page (the user's libraries) and the filtered poster wall of one library,
// person or collection.
import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../core/emby/cached.dart';
import '../../core/emby/models/base_item.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/router/router.dart';
import '../../core/router/window_chrome.dart';
import '../../core/servers/account_scope.dart';
import '../../core/servers/servers.dart';
import '../../core/storage/app_storage.dart';
import '../../core/storage/library_prefs.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/content_motion.dart';
import '../../core/widgets/item_grid.dart';
import '../../core/widgets/media.dart';
import '../../core/widgets/content_placeholder.dart';
import '../../core/widgets/section_rail.dart';
import '../servers/server_editor.dart';
import 'library_menu.dart';
import 'facet_grid.dart';

/// Bumped to reload every library row. A row's provider lives in its account
/// scope and cannot be invalidated from the root, so the rows watch this instead.
final _librariesRefresh = StateProvider<int>((ref) => 0);

final viewsProvider = StreamProvider<List<BaseItem>>((ref) {
  ref.watch(_librariesRefresh);
  return cachedItems(ref, 'views', (client) => client.getUserViews());
}, dependencies: [currentServerProvider, embyProvider, _librariesRefresh]);

/// Reloads every account row on the library page.
void refreshLibraries(WidgetRef ref) =>
    ref.read(_librariesRefresh.notifier).state++;

class LibraryPage extends ConsumerWidget {
  const LibraryPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final servers = ref.watch(visibleServersProvider);
    if (servers.isEmpty && ref.watch(serversProvider).isNotEmpty) {
      return const SafeArea(child: RevealPrivateServers());
    }
    return servers.isEmpty
        ? SafeArea(
            child: EmptyView(message: l10n.emptyList, icon: FluentIcons.server),
          )
        : ListView(
            key: const PageStorageKey('libraryAccounts'),
            padding: EdgeInsets.only(
              top: MediaQuery.paddingOf(context).top,
              bottom: MediaQuery.paddingOf(context).bottom + SealSpace.xxl,
            ),
            children: [
              for (final server in servers)
                AccountScope(
                  key: ValueKey(server.id),
                  accountId: server.id,
                  child: _ServerLibraries(server: server),
                ),
            ],
          );
  }
}

/// One account's libraries, with its own load, cache, error and retry state.
class _ServerLibraries extends ConsumerWidget {
  const _ServerLibraries({required this.server});
  final Server server;

  static const _cardWidth = 320.0;

  /// The 16:9 card, plus room below so the rail arrows never crowd the next row.
  static const _railHeight = _cardWidth * 9 / 16 + SealSpace.lg;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final rows = ref.watch(viewsProvider);
    final signIn = !rows.isLoading && needsSignIn(rows.error);
    if (signIn && !rows.hasValue) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle('${server.displayName} · ${server.username}'),
          SizedBox(
            height: _railHeight,
            child: AccountSignInNotice(server: server, error: rows.error!),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle('${server.displayName} · ${server.username}'),
        if (signIn)
          AccountSignInNotice(
            server: server,
            error: rows.error!,
            cachedLabel: l10n.cachedLibraries,
          )
        else if (rows.hasError && rows.hasValue)
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: SealSpace.browseInset(
                MediaQuery.sizeOf(context).width,
              ),
            ),
            child: InfoBar(
              title: Text(l10n.cachedLibraries),
              content: Text(describeError(l10n, rows.error!)),
              severity: InfoBarSeverity.warning,
              action: Button(
                onPressed: () => ref.invalidate(viewsProvider),
                child: Text(l10n.retry),
              ),
            ),
          ),
        SizedBox(
          height: _railHeight,
          child: AsyncItems(
            value: rows,
            artwork: libraryArtwork,
            placeholder: const SkeletonRail(
              width: _cardWidth,
              aspectRatio: 16 / 9,
              coverOnly: true,
            ),
            onRetry: () => ref.invalidate(viewsProvider),
            builder: (views) => views.isEmpty
                ? Center(
                    child: Text(
                      l10n.emptyList,
                      style: const TextStyle(color: SealColors.textSecondary),
                    ),
                  )
                : SectionRail(
                    height: _railHeight,
                    itemCount: views.length,
                    itemBuilder: (context, index) => SizedBox(
                      width: _cardWidth,
                      child: _LibraryTile(view: views[index]),
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}

EmbyImage libraryArtwork(BaseItem view) => EmbyImage(
  itemId: view.id,
  tag: view.primaryImageTag,
  width: 640,
  icon: view.collectionType == 'livetv'
      ? FluentIcons.t_v_monitor
      : FluentIcons.library,
);

class _LibraryTile extends StatelessWidget {
  const _LibraryTile({required this.view});
  final BaseItem view;

  @override
  Widget build(BuildContext context) => HoverButton(
    onPressed: () => context.pushMedia(
      view.collectionType == 'livetv'
          ? livePath(view.name)
          : listPath(
              title: view.name,
              parentId: view.id,
              collectionType: view.collectionType,
              library: true,
            ),
    ),
    builder: (context, states) => FocusBorder(
      focused: states.isFocused,
      style: const FocusThemeData(
        borderRadius: BorderRadius.all(Radius.circular(SealRadius.md)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(SealRadius.md),
        child: Stack(
          fit: StackFit.expand,
          children: [
            AnimatedScale(
              scale: states.isHovered ? 1.04 : 1,
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : SealMotion.emphasis,
              curve: Curves.easeOutCubic,
              child: libraryArtwork(view),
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

/// Home rail of the current server's libraries, using the same cards and
/// routes as the library grid. Renders nothing when [views] is empty.
class HomeLibraryRail extends StatelessWidget {
  const HomeLibraryRail({super.key, required this.views});

  final List<BaseItem> views;

  @override
  Widget build(BuildContext context) {
    if (views.isEmpty) return const SizedBox.shrink();
    // 16:9 cards, plus room below so the arrows never crowd the next row.
    const cardWidth = 320.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(AppLocalizations.of(context).navLibrary),
        SectionRail(
          height: cardWidth * 9 / 16 + SealSpace.lg,
          itemCount: views.length,
          itemBuilder: (context, index) => SizedBox(
            width: cardWidth,
            child: _LibraryTile(view: views[index]),
          ),
        ),
      ],
    );
  }
}

/// Item types a library of [collectionType] holds.
List<String> _libraryTypes(String? collectionType) => switch (collectionType) {
  'movies' => const ['Movie'],
  'tvshows' => const ['Series'],
  'boxsets' => const ['BoxSet'],
  'musicvideos' => const ['MusicVideo'],
  _ => const ['Movie', 'Series', 'Video'],
};

/// Keeps an unavailable filter chip's footprint and blocks hit/focus without
/// changing the chip itself.
Widget _unavailableChip(Widget child) => ExcludeFocus(
  child: IgnorePointer(child: Opacity(opacity: .5, child: child)),
);

final _filterValuesProvider = FutureProvider.autoDispose
    .family<
      ({List<String> genres, List<int> years}),
      ({String parentId, String? collectionType})
    >((ref, library) async {
      final client = ref.watch(embyProvider);
      if (client == null) {
        return (genres: const <String>[], years: const <int>[]);
      }
      final types = _libraryTypes(library.collectionType);
      final results = await Future.wait([
        client.getGenres(parentId: library.parentId, includeItemTypes: types),
        client.getYears(parentId: library.parentId, includeItemTypes: types),
      ]);
      return (
        genres: [for (final genre in results[0]) genre.name],
        years: [for (final year in results[1]) ?int.tryParse(year.name)]
          ..sort((a, b) => b.compareTo(a)),
      );
    }, dependencies: [embyProvider]);

/// Poster wall of a library ([library] true), of a person's work, of a genre on
/// the current server, or of a collection's children.
class ItemListPage extends ConsumerStatefulWidget {
  const ItemListPage({
    super.key,
    required this.title,
    this.parentId,
    this.personId,
    this.genre,
    this.tag,
    this.collectionType,
    this.library = false,
  });

  final String title;
  final String? parentId;
  final String? personId;

  /// Shows only this genre, across the current server's movies and series.
  final String? genre, tag;
  final String? collectionType;
  final bool library;

  @override
  ConsumerState<ItemListPage> createState() => _ItemListPageState();
}

enum _LibraryTab {
  all,
  resume,
  favorites,
  genres,
  tags,
  collections,
  folders;

  String label(AppLocalizations l) => switch (this) {
    all => l.libraryAll,
    resume => l.continueWatching,
    favorites => l.navFavorites,
    genres => l.libraryGenres,
    tags => l.libraryTags,
    collections => l.kindCollections,
    folders => l.libraryFolders,
  };
}

final _libraryFacets = FutureProvider.autoDispose
    .family<List<BaseItem>, ({String parent, String? type, bool tags})>((
      ref,
      q,
    ) {
      final client = ref.watch(embyProvider);
      if (client == null) return const [];
      return q.tags
          ? client.getTags(
              parentId: q.parent,
              includeItemTypes: _libraryTypes(q.type),
            )
          : client.getGenres(
              parentId: q.parent,
              includeItemTypes: _libraryTypes(q.type),
            );
    }, dependencies: [embyProvider]);

class _ItemListPageState extends ConsumerState<ItemListPage> {
  _LibraryTab _tab = _LibraryTab.all;
  late String _sortBy = widget.library ? 'DateCreated' : 'SortName';
  late bool _descending = widget.library;
  bool _filterOpen = false;
  var _played = '', _genre = '';
  var _year = 0;
  int? _randomSeed;

  String? get _tabKey {
    if (!widget.library ||
        widget.parentId == null ||
        !ref.read(prefRememberTab.provider)) {
      return null;
    }
    return 'library.tab.${ref.read(currentServerProvider)?.id}|${widget.parentId}';
  }

  @override
  void initState() {
    super.initState();
    if (_tabKey case final key?) {
      final name = ref.read(stateBoxProvider).get(key);
      _resetTab(
        _LibraryTab.values.where((t) => t.name == name).firstOrNull ??
            _LibraryTab.all,
      );
    }
  }

  void _select(_LibraryTab tab) {
    if (_tabKey case final key?) ref.read(stateBoxProvider).put(key, tab.name);
    setState(() => _resetTab(tab));
  }

  void _resetTab(_LibraryTab tab) {
    _tab = tab;
    _randomSeed = null;
    _filterOpen = false;
    _played = '';
    _year = 0;
    _genre = '';
    _sortBy = tab == _LibraryTab.resume
        ? 'DatePlayed'
        : tab == _LibraryTab.all
        ? 'DateCreated'
        : 'SortName';
    _descending = _sortBy != 'SortName';
  }

  List<double> _tabWidths(AppLocalizations labels) {
    final style = FluentTheme.of(context).typography.body;
    final scaler = MediaQuery.textScalerOf(context);
    final tabs = _LibraryTab.values;
    return [
      for (final tab in tabs)
        math.max(
              42.0,
              TextPainter.computeWidth(
                text: TextSpan(text: tab.label(labels), style: style),
                textDirection: Directionality.of(context),
                textScaler: scaler,
              ).ceilToDouble(),
            ) +
            24,
    ];
  }

  Widget _tabs(AppLocalizations labels, List<double> widths) {
    final style = FluentTheme.of(context).typography.body;
    const tabs = _LibraryTab.values;
    const inset = SealSpace.xs;
    return WindowGlass(
      child: Stack(
        children: [
          AnimatedPositionedDirectional(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : SealMotion.short,
            curve: Curves.easeOutCubic,
            start: widths
                .take(_tab.index)
                .fold<double>(inset, (total, width) => total + width),
            width: widths[_tab.index] - 2 * inset,
            top: inset,
            bottom: inset,
            child: DecoratedBox(
              key: const Key('libraryIndicator'),
              decoration: navigationIndicator,
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final tab in tabs)
                Semantics(
                  selected: tab == _tab,
                  child: HoverButton(
                    key: ValueKey('library-tab-${tab.name}'),
                    onPressed: () => _select(tab),
                    builder: (context, states) => Container(
                      width: widths[tab.index],
                      constraints: const BoxConstraints(
                        minHeight: browseChromeHeight,
                      ),
                      padding: const EdgeInsets.all(inset),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: tab != _tab && states.isHovered
                              ? SealColors.glassHover
                              : Colors.transparent,
                          border: states.isFocused
                              ? Border.all(color: SealColors.accent)
                              : null,
                          borderRadius: navigationIndicator.borderRadius,
                        ),
                        child: Center(
                          heightFactor: 1,
                          child: Text(
                            tab.label(labels),
                            style: style,
                            maxLines: 1,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    if (ref.watch(embyProvider) == null) return const AccountUnavailable();
    final library = widget.library && widget.parentId?.isNotEmpty == true;
    final facets = _tab == _LibraryTab.genres || _tab == _LibraryTab.tags;
    // Watched even while the filter is closed so the first opening gets the
    // whole chip row at once instead of growing it request by request.
    final filters = library
        ? ref.watch(
            _filterValuesProvider((
              parentId: widget.parentId!,
              collectionType: widget.collectionType,
            )),
          )
        : null;
    final sorts = {
      'DateLastContentAdded': l.sortUpdated,
      'DateCreated': l.sortDateAdded,
      'SortName': l.sortName,
      'CommunityRating': l.sortRating,
      'CriticRating': l.sortCritics,
      'ProductionYear': l.sortYear,
      'PremiereDate': l.sortReleaseDate,
      'OfficialRating': l.sortOfficial,
      'DatePlayed': l.sortPlayed,
      'Runtime': l.sortRuntime,
      'Random': l.sortRandom,
    };
    final choices = filters?.value;
    final genres = choices?.genres ?? const <String>[];
    final years = choices?.years ?? const <int>[];
    // A missing option set keeps the chip in place, disabled, instead of
    // letting the row fill in one chip at a time.
    Widget chip(Widget child, bool enabled) =>
        enabled ? child : _unavailableChip(child);
    Widget toolbar(int? total) => Padding(
      padding: const EdgeInsets.fromLTRB(pageInset, 8, pageInset, 16),
      child: LayoutBuilder(
        builder: (context, box) => Row(
          spacing: 8,
          children: [
            if (!facets)
              LibraryMenu<String>(
                key: const Key('librarySort'),
                label: l.sortMenu,
                options: sorts,
                value: _sortBy,
                compact: _filterOpen && box.maxWidth < 640,
                leading: FluentIcons.sort_lines,
                direction: _sortBy == 'Random'
                    ? FluentIcons.refresh
                    : _descending
                    ? FluentIcons.down
                    : FluentIcons.up,
                hint: '${sorts[_sortBy]} · ${l.sortReverseHint}',
                onSelected: (s) => setState(() {
                  _descending = s == _sortBy
                      ? !_descending
                      : s != 'SortName' && s != 'OfficialRating';
                  _randomSeed = s == 'Random'
                      ? math.Random().nextInt(0x7fffffff)
                      : null;
                  _sortBy = s;
                }),
              ),
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: !_filterOpen
                    ? const SizedBox.shrink()
                    : SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          spacing: 6,
                          children: [
                            LibraryMenu<String>(
                              key: const Key('libraryPlayed'),
                              value: _played,
                              label: l.filterAllPlayStates,
                              options: {
                                '': l.filterAllPlayStates,
                                'unplayed': l.filterUnplayed,
                                'played': l.filterPlayed,
                              },
                              onSelected: (v) => setState(() => _played = v),
                            ),
                            if (widget.genre == null)
                              chip(
                                LibraryMenu<String>(
                                  key: const Key('libraryGenre'),
                                  value: _genre,
                                  label: l.filterAllGenres,
                                  options: {
                                    '': l.filterAllGenres,
                                    for (final g in genres) g: g,
                                  },
                                  onSelected: (v) => setState(() => _genre = v),
                                ),
                                genres.isNotEmpty,
                              ),
                            chip(
                              LibraryMenu<int>(
                                key: const Key('libraryYear'),
                                value: _year,
                                label: l.filterAllYears,
                                options: {
                                  0: l.filterAllYears,
                                  for (final y in years) y: '$y',
                                },
                                onSelected: (v) => setState(() => _year = v),
                              ),
                              years.isNotEmpty,
                            ),
                            if (filters?.hasError == true)
                              WindowRoundButton(
                                key: const Key('libraryFilterRetry'),
                                label: l.retry,
                                onPressed: () => ref.invalidate(
                                  _filterValuesProvider((
                                    parentId: widget.parentId!,
                                    collectionType: widget.collectionType,
                                  )),
                                ),
                                child: const Icon(
                                  FluentIcons.refresh,
                                  size: 14,
                                ),
                              ),
                          ],
                        ),
                      ),
              ),
            ),
            if (!facets && _tab != _LibraryTab.folders)
              WindowRoundButton(
                key: const Key('libraryFilterToggle'),
                label: l.libraryFilters,
                toggled: _filterOpen,
                onPressed: () => setState(() => _filterOpen = !_filterOpen),
                child: _played.isNotEmpty || _genre.isNotEmpty || _year != 0
                    ? const Icon(FluentIcons.filter, size: 15)
                    : const SizedBox.square(
                        key: ValueKey('filterOff'),
                        dimension: 17,
                        child: CustomPaint(painter: _FilterOffIcon()),
                      ),
              ),
            if (total != null)
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: box.maxWidth * .23),
                child: Text(
                  l.libraryItemCount(total),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: SealColors.textSecondary),
                ),
              ),
          ],
        ),
      ),
    );
    final types = switch (_tab) {
      _LibraryTab.collections => const ['BoxSet'],
      _LibraryTab.folders => null,
      _LibraryTab.resume => const ['Movie', 'Episode', 'Video', 'MusicVideo'],
      _ =>
        library ||
                widget.tag != null ||
                widget.genre != null && widget.parentId != null
            ? _libraryTypes(widget.collectionType)
            : widget.personId != null || widget.genre != null
            ? const ['Movie', 'Series']
            : null,
    };
    final query = ItemQuery(
      parentId: widget.parentId,
      personId: widget.personId,
      types: types,
      recursive:
          _tab != _LibraryTab.folders &&
          (library ||
              widget.personId != null ||
              widget.genre != null ||
              widget.tag != null),
      genre: widget.genre ?? (_genre.isEmpty ? null : _genre),
      tag: widget.tag,
      year: _year == 0 ? null : _year,
      favorite: _tab == _LibraryTab.favorites,
      resume: _tab == _LibraryTab.resume,
      played: _played.isEmpty ? null : _played == 'played',
      sortBy: _sortBy,
      randomSeed: _randomSeed,
      descending: _descending,
    );
    Widget content;
    if (library && facets) {
      final provider = _libraryFacets((
        parent: widget.parentId!,
        type: widget.collectionType,
        tags: _tab == _LibraryTab.tags,
      ));
      content = AsyncItems(
        value: ref.watch(provider),
        placeholder: Column(
          children: [
            toolbar(null),
            const Expanded(child: LoadingView()),
          ],
        ),
        onRetry: () => ref.invalidate(provider),
        builder: (items) => items.isEmpty
            ? Column(
                children: [
                  toolbar(0),
                  Expanded(child: EmptyView(message: l.emptyList)),
                ],
              )
            : FacetGrid(
                header: toolbar(items.length),
                items: items,
                tags: _tab == _LibraryTab.tags,
                onOpen: (item) => context.pushMedia(
                  listPath(
                    title: item.name,
                    parentId: widget.parentId,
                    collectionType: widget.collectionType,
                    genre: _tab == _LibraryTab.genres ? item.name : null,
                    tag: _tab == _LibraryTab.tags ? item.name : null,
                  ),
                ),
              ),
      );
    } else {
      content = ItemGrid(
        key: ValueKey(query.key),
        query: query,
        wall: library,
        headerBuilder: toolbar,
      );
    }
    if (!library) return BrowseDrilldown(title: widget.title, child: content);
    return ColoredBox(
      color: const Color(0xFF0C1117),
      child: LayoutBuilder(
        builder: (context, box) {
          final widths = _tabWidths(l);
          final wide =
              widths.reduce((a, b) => a + b) <=
              WindowChromeBar.centerWidth(box.maxWidth);
          final tabs = _tabs(l, widths);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              MediaDetailBar(
                title: widget.title,
                center: wide ? tabs : null,
                onBack: () =>
                    context.canPop() ? context.pop() : context.go('/library'),
              ),
              if (!wide)
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: pageInset),
                  child: tabs,
                ),
              Expanded(
                child: ContentMotion(
                  index: _tab.index,
                  directional: true,
                  child: content,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// The bundled Fluent font has “clear filter” (a small ×), not “filter off”.
/// Break the funnel at the slash so it remains legible at toolbar size.
class _FilterOffIcon extends CustomPainter {
  const _FilterOffIcon();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 20, size.height / 20);
    final stroke = Paint()
      ..color = SealColors.textPrimary
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(
      Path()
        ..moveTo(6.6, 3)
        ..lineTo(18, 3)
        ..lineTo(12.2, 9.5)
        ..moveTo(11, 13.5)
        ..lineTo(11, 17)
        ..lineTo(8, 15.5)
        ..lineTo(8, 10)
        ..lineTo(2.1, 3.6)
        ..moveTo(2, 1.5)
        ..lineTo(18, 17.5),
      stroke,
    );
  }

  @override
  bool shouldRepaint(_FilterOffIcon oldDelegate) => false;
}
