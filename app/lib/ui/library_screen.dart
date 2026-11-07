/// Server-scoped media library browser with tabs, filtering, sorting,
/// category cards and incremental loading.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app/app_state.dart';
import '../app/server_profile.dart';
import '../emby/emby_client.dart';
import '../emby/models/base_item.dart';
import '../l10n/app_localizations.dart';
import 'theme.dart';
import 'widgets/adaptive_horizontal_scroller.dart';
import 'widgets/adaptive_state_view.dart';
import 'widgets/media_image.dart';
import 'widgets/page_header.dart';
import 'widgets/scoped_media_grid.dart';

/// Route name used when a scoped LibraryScreen is pushed from home or
/// aggregate. HomeShell watches it to highlight the libraries entry in the
/// sidebar without changing the active destination (and the back stack).
const String libraryPageRouteName = '/library';

enum _LibraryTab { all, resume, favorites, genres, tags, collections, folders }

enum _PlaybackFilter { any, unplayed, played, resumable }

enum _LibrarySort {
  dateAdded('DateCreated', false),
  title('SortName', true),
  imdbRating('CommunityRating', false),
  criticRating('CriticRating', false),
  productionYear('ProductionYear', false),
  premiereDate('PremiereDate', false),
  officialRating('OfficialRating', true),
  datePlayed('DatePlayed', false),
  runtime('Runtime', false),
  bitrate('Bitrate', false),
  size('Size', false);

  const _LibrarySort(this.embyKey, this.defaultAscending);

  final String embyKey;
  final bool defaultAscending;
}

const _filterUnset = Object();

class _LibraryFilterState {
  const _LibraryFilterState({
    this.playback = _PlaybackFilter.any,
    this.favorite = false,
    this.type,
    this.year,
    this.studioId,
    this.officialRating,
  });

  final _PlaybackFilter playback;
  final bool favorite;
  final String? type;
  final int? year;
  final String? studioId;
  final String? officialRating;

  bool get hasActive =>
      playback != _PlaybackFilter.any ||
      favorite ||
      type != null ||
      year != null ||
      studioId != null ||
      officialRating != null;

  String get signature {
    String value(Object? input) => Uri.encodeComponent('${input ?? 'any'}');
    return [
      playback.name,
      favorite,
      value(type),
      value(year),
      value(studioId),
      value(officialRating),
    ].join('|');
  }

  _LibraryFilterState copyWith({
    _PlaybackFilter? playback,
    bool? favorite,
    Object? type = _filterUnset,
    Object? year = _filterUnset,
    Object? studioId = _filterUnset,
    Object? officialRating = _filterUnset,
  }) =>
      _LibraryFilterState(
        playback: playback ?? this.playback,
        favorite: favorite ?? this.favorite,
        type: identical(type, _filterUnset) ? this.type : type as String?,
        year: identical(year, _filterUnset) ? this.year : year as int?,
        studioId: identical(studioId, _filterUnset)
            ? this.studioId
            : studioId as String?,
        officialRating: identical(officialRating, _filterUnset)
            ? this.officialRating
            : officialRating as String?,
      );
}

class _FilterCatalog {
  const _FilterCatalog({
    this.years = const [],
    this.studios = const [],
    this.officialRatings = const [],
    this.stale = false,
  });

  final List<int> years;
  final List<BaseItem> studios;
  final List<String> officialRatings;
  final bool stale;
}

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({
    super.key,
    this.serverId,
    this.initialLibrary,
  });

  final String? serverId;
  final BaseItem? initialLibrary;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  static const _pageSize = 60;

  final _scrollController = ScrollController();
  final Map<String, Future<List<ScopedMediaItem>>> _facetPreviewFutures = {};

  late final String _serverId;
  late final Future<List<BaseItem>> _viewsFuture;
  List<BaseItem> _views = const [];
  BaseItem? _view;
  _LibraryTab _tab = _LibraryTab.all;
  _LibrarySort _sort = _LibrarySort.dateAdded;
  bool _ascending = false;
  _LibraryFilterState _filters = const _LibraryFilterState();
  BaseItem? _facet;
  List<BaseItem> _facets = const [];
  List<ScopedMediaItem> _items = const [];
  bool _loading = false;
  bool _loadingMore = false;
  bool _facetsLoading = false;
  bool _hasMore = true;
  bool _viewsStale = false;
  bool _contentStale = false;
  bool _facetsStale = false;
  bool _filterMetadataStale = false;
  Object? _error;
  int _total = 0;
  double _posterWidth = 170;
  int _queryRevision = 0;
  int _facetRevision = 0;
  Future<_FilterCatalog>? _catalogFuture;
  String? _catalogKey;

  bool get _isFacetRoot =>
      (_tab == _LibraryTab.genres || _tab == _LibraryTab.tags) &&
      _facet == null;

  bool get _showMediaToolbar =>
      _tab == _LibraryTab.all ||
      _tab == _LibraryTab.resume ||
      _tab == _LibraryTab.favorites ||
      ((_tab == _LibraryTab.genres || _tab == _LibraryTab.tags) &&
          _facet != null);

  bool get _isStale =>
      _viewsStale || _contentStale || _facetsStale || _filterMetadataStale;

  @override
  void initState() {
    super.initState();
    final app = context.read<AppState>();
    _serverId = widget.serverId ?? app.activeServerId ?? '';
    _view = widget.initialLibrary;
    _viewsFuture = _loadViews();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients || _isFacetRoot) return;
    if (_scrollController.position.extentAfter < 650) {
      unawaited(_loadPage());
    }
  }

  void _scrollToTop() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scrollController.hasClients) {
        _scrollController.jumpTo(0);
      }
    });
  }

  Future<List<BaseItem>> _loadViews() async {
    final app = context.read<AppState>();
    final session = app.sessionFor(_serverId);
    if (session == null) {
      if (mounted) setState(() => _error = StateError('server unavailable'));
      return const [];
    }
    final result = await app.loadServerItems(
      _serverId,
      cacheNamespace: 'libraries|views',
      loader: (client) async => ItemsResult(items: await client.getUserViews()),
    );
    final enabled = session.profile.enabledLibraryIds;
    final views = result.items
        .map((scoped) => scoped.item)
        .where((item) => enabled.isEmpty || enabled.contains(item.id))
        .toList();
    final initial = widget.initialLibrary;
    if (initial != null && !views.any((item) => item.id == initial.id)) {
      views.insert(0, initial);
    }

    BaseItem? selected;
    final preferredId = initial?.id ?? _view?.id;
    if (preferredId != null) {
      for (final view in views) {
        if (view.id == preferredId) {
          selected = view;
          break;
        }
      }
    }
    selected ??= views.isEmpty ? null : views.first;

    if (mounted) {
      setState(() {
        _views = views;
        _view = selected;
        _viewsStale = result.hasStaleData;
        _error = result.items.isEmpty && result.hasPartialFailure
            ? StateError('server unavailable')
            : null;
      });
      if (selected != null) unawaited(_reloadCurrent());
    }
    return views;
  }

  Future<void> _reloadCurrent() =>
      _isFacetRoot ? _loadFacets() : _loadPage(reset: true);

  Future<void> _refresh() async {
    _facetPreviewFutures.clear();
    _catalogFuture = null;
    _catalogKey = null;
    if (_isFacetRoot) {
      await _loadFacets();
    } else {
      await _loadPage(reset: true);
    }
  }

  Future<void> _loadFacets() async {
    final view = _view;
    if (view == null || !_isFacetRoot) return;
    final tab = _tab;
    final revision = ++_facetRevision;
    ++_queryRevision;
    setState(() {
      _facetsLoading = true;
      _loading = false;
      _loadingMore = false;
      _items = const [];
      _total = 0;
      _error = null;
      _facetsStale = false;
    });
    final app = context.read<AppState>();
    final types = _baseTypes(view);
    final result = await app.loadServerItems(
      _serverId,
      cacheNamespace:
          'library|${view.id}|${tab.name}|facets|${types.join(',')}',
      loader: (client) async => ItemsResult(
        items: tab == _LibraryTab.genres
            ? await client.getGenres(
                parentId: view.id,
                includeItemTypes: types,
              )
            : await client.getTags(
                parentId: view.id,
                includeItemTypes: types,
              ),
      ),
    );
    if (!mounted ||
        revision != _facetRevision ||
        view.id != _view?.id ||
        tab != _tab) {
      return;
    }
    final facets = result.items.map((scoped) => scoped.item).toList();
    setState(() {
      _facets = facets;
      _total = facets.length;
      _facetsLoading = false;
      _facetsStale = result.hasStaleData;
      _error = facets.isEmpty && result.hasPartialFailure
          ? StateError('server unavailable')
          : null;
    });
  }

  Future<void> _loadPage({bool reset = false}) async {
    final view = _view;
    if (view == null || _isFacetRoot) return;
    if (!reset && (_loading || _loadingMore || !_hasMore)) return;

    final revision = reset ? ++_queryRevision : _queryRevision;
    if (reset) {
      setState(() {
        _items = const [];
        _total = 0;
        _loading = true;
        _loadingMore = false;
        _hasMore = true;
        _error = null;
        _contentStale = false;
      });
    } else {
      setState(() => _loadingMore = true);
    }

    final tab = _tab;
    final facet = _facet;
    final filters = _filters;
    final sort = _sort;
    final ascending = _ascending;
    final start = reset ? 0 : _items.length;
    final supportsFilters = _showMediaToolbar;
    final effectiveTypes = _effectiveTypes(view, filters.type);
    final includeItemTypes = switch (tab) {
      _LibraryTab.collections => const ['BoxSet'],
      _LibraryTab.folders => const ['Folder', 'CollectionFolder'],
      _ => effectiveTypes,
    };

    final itemFilters = <String>[];
    if (supportsFilters) {
      final playback = tab == _LibraryTab.resume
          ? _PlaybackFilter.resumable
          : filters.playback;
      switch (playback) {
        case _PlaybackFilter.unplayed:
          itemFilters.add('IsUnplayed');
        case _PlaybackFilter.played:
          itemFilters.add('IsPlayed');
        case _PlaybackFilter.resumable:
          itemFilters.add('IsResumable');
        case _PlaybackFilter.any:
          break;
      }
    }

    final namespace = [
      'library',
      view.id,
      tab.name,
      facet?.id ?? 'root',
      sort.embyKey,
      ascending ? 'asc' : 'desc',
      supportsFilters ? filters.signature : 'no-filter',
      start,
    ].join('|');
    final app = context.read<AppState>();
    final page = await app.loadServerPage(
      _serverId,
      cacheNamespace: namespace,
      loader: (client) => client.getItems(
        parentId: view.id,
        recursive: tab != _LibraryTab.folders,
        includeItemTypes: includeItemTypes,
        startIndex: start,
        limit: _pageSize,
        sortBy: sort.embyKey,
        sortOrder: ascending ? 'Ascending' : 'Descending',
        filters: itemFilters.isEmpty ? null : itemFilters,
        genres:
            tab == _LibraryTab.genres && facet != null ? [facet.name] : null,
        tags: tab == _LibraryTab.tags && facet != null ? [facet.name] : null,
        years: supportsFilters && filters.year != null ? [filters.year!] : null,
        officialRatings: supportsFilters && filters.officialRating != null
            ? [filters.officialRating!]
            : null,
        studioIds: supportsFilters && filters.studioId != null
            ? [filters.studioId!]
            : null,
        isFavorite: supportsFilters &&
                (tab == _LibraryTab.favorites || filters.favorite)
            ? true
            : null,
      ),
    );
    if (!mounted ||
        revision != _queryRevision ||
        view.id != _view?.id ||
        tab != _tab ||
        facet?.id != _facet?.id) {
      return;
    }

    final combined = reset ? page.items : [..._items, ...page.items];
    final total =
        page.totalRecordCount > 0 ? page.totalRecordCount : combined.length;
    setState(() {
      _items = combined;
      _total = total;
      _hasMore = page.error == null &&
          (page.totalRecordCount > 0
              ? combined.length < page.totalRecordCount
              : page.items.length == _pageSize);
      _contentStale = page.stale;
      _error = page.error;
      _loading = false;
      _loadingMore = false;
    });
  }

  List<String> _baseTypes(BaseItem view) => switch (view.collectionType) {
        'movies' => const ['Movie'],
        'tvshows' => const ['Series'],
        'homevideos' => const ['Video'],
        _ => const ['Movie', 'Series', 'Episode', 'Video'],
      };

  List<String> _availableTypes(BaseItem view) => switch (view.collectionType) {
        'movies' => const ['Movie'],
        'tvshows' => const ['Series', 'Episode'],
        'homevideos' => const ['Video'],
        _ => const ['Movie', 'Series', 'Episode', 'Video'],
      };

  List<String> _effectiveTypes(BaseItem view, String? selectedType) =>
      selectedType == null ? _baseTypes(view) : [selectedType];

  void _selectView(BaseItem view) {
    if (_view?.id == view.id) return;
    ++_queryRevision;
    ++_facetRevision;
    setState(() {
      _view = view;
      _tab = _LibraryTab.all;
      _sort = _LibrarySort.dateAdded;
      _ascending = false;
      _filters = const _LibraryFilterState();
      _facet = null;
      _facets = const [];
      _items = const [];
      _total = 0;
      _error = null;
      _viewsStale = false;
      _contentStale = false;
      _facetsStale = false;
      _filterMetadataStale = false;
      _catalogFuture = null;
      _catalogKey = null;
      _facetPreviewFutures.clear();
    });
    _scrollToTop();
    unawaited(_loadPage(reset: true));
  }

  void _selectTab(_LibraryTab tab) {
    if (_tab == tab) return;
    ++_queryRevision;
    ++_facetRevision;
    setState(() {
      _tab = tab;
      _facet = null;
      _facets = const [];
      _items = const [];
      _total = 0;
      _error = null;
      _contentStale = false;
      _facetsStale = false;
      _facetPreviewFutures.clear();
    });
    _scrollToTop();
    unawaited(_reloadCurrent());
  }

  void _selectFacet(BaseItem facet) {
    setState(() {
      _facet = facet;
      _items = const [];
      _total = 0;
      _error = null;
      _contentStale = false;
    });
    _scrollToTop();
    unawaited(_loadPage(reset: true));
  }

  void _backToFacets() {
    ++_queryRevision;
    setState(() {
      _facet = null;
      _items = const [];
      _total = _facets.length;
      _error = null;
      _contentStale = false;
      _loading = false;
      _loadingMore = false;
    });
    _scrollToTop();
  }

  void _selectSort(_LibrarySort sort) {
    setState(() {
      if (_sort == sort) {
        _ascending = !_ascending;
      } else {
        _sort = sort;
        _ascending = sort.defaultAscending;
      }
    });
    _scrollToTop();
    unawaited(_loadPage(reset: true));
  }

  void _applyFilter(_LibraryFilterState next) {
    if (next.signature == _filters.signature) return;
    setState(() => _filters = next);
    _scrollToTop();
    unawaited(_loadPage(reset: true));
  }

  Future<_FilterCatalog> _filterCatalog(BaseItem view) {
    final types = _availableTypes(view);
    final key = '${view.id}|${types.join(',')}';
    if (_catalogKey == key && _catalogFuture != null) return _catalogFuture!;
    _catalogKey = key;
    final future = _loadFilterCatalog(view, types);
    _catalogFuture = future;
    unawaited(
      future.then((catalog) {
        if (mounted && _view?.id == view.id) {
          setState(() => _filterMetadataStale = catalog.stale);
        }
      }),
    );
    return future;
  }

  Future<_FilterCatalog> _loadFilterCatalog(
    BaseItem view,
    List<String> types,
  ) async {
    final app = context.read<AppState>();
    Future<MultiServerItems> load(
      String name,
      Future<List<BaseItem>> Function(EmbyClient client) loader,
    ) =>
        app.loadServerItems(
          _serverId,
          cacheNamespace: 'library|${view.id}|filters|$name|${types.join(',')}',
          loader: (client) async => ItemsResult(items: await loader(client)),
        );

    final results = await Future.wait([
      load(
        'years',
        (client) => client.getYears(
          parentId: view.id,
          includeItemTypes: types,
        ),
      ),
      load(
        'studios',
        (client) => client.getStudios(
          parentId: view.id,
          includeItemTypes: types,
        ),
      ),
      load(
        'ratings',
        (client) => client.getOfficialRatings(
          parentId: view.id,
          includeItemTypes: types,
        ),
      ),
    ]);

    final years = results[0]
        .items
        .map((scoped) => int.tryParse(scoped.item.name))
        .whereType<int>()
        .toSet()
        .toList()
      ..sort((a, b) => b.compareTo(a));
    final studios = results[1].items.map((scoped) => scoped.item).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final ratings = results[2]
        .items
        .map((scoped) => scoped.item.name)
        .where((name) => name.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    return _FilterCatalog(
      years: years,
      studios: studios,
      officialRatings: ratings,
      stale: results.any((result) => result.hasStaleData),
    );
  }

  void _showFilters() {
    final view = _view;
    if (view == null) return;
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: .72),
      builder: (_) => _LibraryFilterDialog(
        value: _filters,
        catalog: _filterCatalog(view),
        availableTypes: _availableTypes(view),
        forceResume: _tab == _LibraryTab.resume,
        forceFavorite: _tab == _LibraryTab.favorites,
        onChanged: _applyFilter,
      ),
    );
  }

  Future<List<ScopedMediaItem>> _facetPreview(BaseItem facet) {
    final view = _view!;
    final key = '${view.id}|${_tab.name}|${facet.id}';
    return _facetPreviewFutures.putIfAbsent(key, () async {
      final app = context.read<AppState>();
      final page = await app.loadServerItems(
        _serverId,
        cacheNamespace: 'library|$key|preview',
        loader: (client) => client.getItems(
          parentId: view.id,
          recursive: true,
          includeItemTypes: _baseTypes(view),
          limit: 4,
          sortBy: 'DateCreated',
          sortOrder: 'Descending',
          genres: _tab == _LibraryTab.genres ? [facet.name] : null,
          tags: _tab == _LibraryTab.tags ? [facet.name] : null,
        ),
      );
      return page.items.take(4).toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final session = context.watch<AppState>().sessionFor(_serverId);
    return Material(
      color: Colors.transparent,
      child: FutureBuilder<List<BaseItem>>(
        future: _viewsFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done &&
              _views.isEmpty) {
            return const Center(child: CircularProgressIndicator());
          }
          if (_views.isEmpty || session == null) {
            return AdaptiveStateView(
              icon: _error == null
                  ? Icons.video_library_outlined
                  : Icons.cloud_off_outlined,
              title: _error == null ? l10n.noLibraries : l10n.errorTitle,
              message: _error == null ? null : l10n.errorGeneric,
              actionLabel: l10n.retry,
              onAction: _refresh,
              details: _error?.toString(),
              detailsLabel: l10n.errorDetails,
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PageHeader(
                title: _view?.name ?? l10n.libraries,
                subtitle: session.profile.displayName,
                actions: [
                  PopupMenuButton<String>(
                    key: const ValueKey('library-selector'),
                    tooltip: l10n.selectLibrary,
                    onSelected: (id) => _selectView(
                      _views.firstWhere((view) => view.id == id),
                    ),
                    itemBuilder: (_) => [
                      for (final view in _views)
                        PopupMenuItem(value: view.id, child: Text(view.name)),
                    ],
                    child: Container(
                      constraints: const BoxConstraints(minWidth: 180),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 13,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: context.seal.surfaceHigh,
                        border: Border.all(color: context.seal.divider),
                        borderRadius: BorderRadius.circular(SealRadius.control),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.folder_outlined, size: 18),
                          const SizedBox(width: 8),
                          Flexible(
                              child: Text(_view?.name ?? l10n.selectLibrary)),
                          const SizedBox(width: 8),
                          const Icon(Icons.keyboard_arrow_down, size: 18),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: l10n.retry,
                    onPressed: _refresh,
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                ],
              ),
              _LibraryTabs(selected: _tab, onSelected: _selectTab),
              if (_facet != null)
                _FacetBreadcrumb(
                  facet: _facet!,
                  onBack: _backToFacets,
                ),
              if (_showMediaToolbar)
                _LibraryToolbar(
                  sort: _sort,
                  ascending: _ascending,
                  posterWidth: _posterWidth,
                  total: _total,
                  filterActive: _filters.hasActive,
                  onSort: _selectSort,
                  onDensity: (value) => setState(() => _posterWidth = value),
                  onFilter: _showFilters,
                )
              else
                _CategoryCount(total: _total),
              if (_isStale)
                PartialResultBanner(
                  message: l10n.staleCacheNotice,
                  warning: true,
                ),
              Expanded(child: _body(l10n, session.client)),
            ],
          );
        },
      ),
    );
  }

  Widget _body(AppLocalizations l10n, EmbyClient? client) {
    if (_isFacetRoot) {
      if (_facetsLoading && _facets.isEmpty) {
        return const MediaGridSkeleton();
      }
      if (_error != null && _facets.isEmpty) {
        return _ErrorMessage(error: _error!, onRetry: _refresh);
      }
      if (_facets.isEmpty) {
        return AdaptiveStateView(
          icon: Icons.category_outlined,
          title: l10n.noContent,
          actionLabel: l10n.retry,
          onAction: _refresh,
        );
      }
      return _FacetGrid(
        controller: _scrollController,
        facets: _facets,
        client: client,
        preview: _facetPreview,
        onTap: _selectFacet,
        tab: _tab,
      );
    }
    if (_loading && _items.isEmpty) {
      return const MediaGridSkeleton();
    }
    if (_error != null && _items.isEmpty) {
      return _ErrorMessage(error: _error!, onRetry: _refresh);
    }
    return Stack(
      children: [
        ScopedMediaGrid(
          controller: _scrollController,
          items: _items,
          showServerBadge: false,
          posterWidth: _posterWidth,
          empty: _filters.hasActive
              ? AdaptiveStateView(
                  icon: Icons.filter_alt_off_outlined,
                  title: l10n.noContent,
                  actionLabel: l10n.emptyClearFilters,
                  onAction: () =>
                      _applyFilter(const _LibraryFilterState()),
                )
              : null,
        ),
        if (_loadingMore)
          const Positioned(
            left: 0,
            right: 0,
            bottom: 10,
            child: Center(child: CircularProgressIndicator()),
          ),
      ],
    );
  }
}

class _LibraryTabs extends StatelessWidget {
  const _LibraryTabs({required this.selected, required this.onSelected});

  final _LibraryTab selected;
  final ValueChanged<_LibraryTab> onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tabs = <(_LibraryTab, String)>[
      (_LibraryTab.all, l10n.all),
      (_LibraryTab.resume, l10n.continueWatching),
      (_LibraryTab.favorites, l10n.favorites),
      (_LibraryTab.genres, l10n.genres),
      (_LibraryTab.tags, l10n.tags),
      (_LibraryTab.collections, l10n.collections),
      (_LibraryTab.folders, l10n.folders),
    ];
    return Container(
      height: 58,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: context.seal.divider)),
      ),
      child: AdaptiveHorizontalScroller(
        compactControls: true,
        builder: (context, controller) => ListView.separated(
          controller: controller,
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          itemCount: tabs.length,
          separatorBuilder: (_, __) => const SizedBox(width: 4),
          itemBuilder: (context, index) {
            final tab = tabs[index];
            final active = tab.$1 == selected;
            return InkWell(
              key: ValueKey('library-tab-${tab.$1.name}'),
              onTap: () => onSelected(tab.$1),
              hoverColor: context.seal.surfaceHover,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(
                      tab.$2,
                      style: TextStyle(
                        color: active
                            ? context.seal.textPrimary
                            : context.seal.textSecondary,
                        fontSize: SealType.button,
                        fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                    const SizedBox(height: 12),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      curve: Curves.easeOutCubic,
                      width: active ? 30 : 0,
                      height: 3,
                      decoration: BoxDecoration(
                        color: context.seal.accent,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _LibraryToolbar extends StatelessWidget {
  const _LibraryToolbar({
    required this.sort,
    required this.ascending,
    required this.posterWidth,
    required this.total,
    required this.filterActive,
    required this.onSort,
    required this.onDensity,
    required this.onFilter,
  });

  final _LibrarySort sort;
  final bool ascending;
  final double posterWidth;
  final int total;
  final bool filterActive;
  final ValueChanged<_LibrarySort> onSort;
  final ValueChanged<double> onDensity;
  final VoidCallback onFilter;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Container(
      height: 58,
      padding: const EdgeInsets.symmetric(horizontal: 28),
      color: context.seal.surface,
      child: Row(
        children: [
          PopupMenuButton<_LibrarySort>(
            key: const ValueKey('library-sort'),
            initialValue: sort,
            tooltip: l10n.sort,
            onSelected: onSort,
            itemBuilder: (_) => [
              for (final value in _LibrarySort.values)
                PopupMenuItem(
                  value: value,
                  child: Row(
                    children: [
                      Expanded(child: Text(_sortLabel(l10n, value))),
                      if (value == sort)
                        Text(
                          ascending ? '↑' : '↓',
                          style: TextStyle(color: context.seal.accentBright),
                        ),
                    ],
                  ),
                ),
            ],
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.sort_rounded,
                  size: 21,
                  color: context.seal.textSecondary,
                ),
                const SizedBox(width: 9),
                Text(
                  _sortLabel(l10n, sort),
                  style: const TextStyle(fontSize: SealType.button),
                ),
                const SizedBox(width: 7),
                Text(
                  ascending ? '↑' : '↓',
                  style: TextStyle(
                    color: context.seal.textSecondary,
                    fontSize: SealType.section,
                  ),
                ),
              ],
            ),
          ),
          const Spacer(),
          _DensityButton(value: posterWidth, onChanged: onDensity),
          IconButton(
            key: const ValueKey('library-filter'),
            tooltip: l10n.filter,
            onPressed: onFilter,
            color: filterActive
                ? context.seal.accentBright
                : context.seal.textPrimary,
            icon: Icon(
              filterActive
                  ? Icons.filter_alt_rounded
                  : Icons.filter_alt_outlined,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '$total ${l10n.items}',
            key: const ValueKey('library-count'),
            style: TextStyle(
              color: context.seal.textPrimary,
              fontSize: SealType.bodyLarge,
            ),
          ),
        ],
      ),
    );
  }
}

class _DensityButton extends StatefulWidget {
  const _DensityButton({required this.value, required this.onChanged});

  final double value;
  final ValueChanged<double> onChanged;

  @override
  State<_DensityButton> createState() => _DensityButtonState();
}

class _DensityButtonState extends State<_DensityButton> {
  late double _value = widget.value;

  @override
  void didUpdateWidget(covariant _DensityButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) _value = widget.value;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return MenuAnchor(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(context.seal.surfaceHigh),
        padding: const WidgetStatePropertyAll(EdgeInsets.all(8)),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(SealRadius.card),
          ),
        ),
      ),
      menuChildren: [
        SizedBox(
          width: 220,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.gridDensity,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                Slider(
                  value: _value,
                  min: 130,
                  max: 220,
                  divisions: 9,
                  onChanged: (value) {
                    setState(() => _value = value);
                    widget.onChanged(value);
                  },
                ),
              ],
            ),
          ),
        ),
      ],
      builder: (context, controller, _) => IconButton(
        key: const ValueKey('library-density'),
        tooltip: l10n.gridDensity,
        onPressed: () =>
            controller.isOpen ? controller.close() : controller.open(),
        icon: const Icon(Icons.grid_view_rounded),
      ),
    );
  }
}

class _CategoryCount extends StatelessWidget {
  const _CategoryCount({required this.total});

  final int total;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SizedBox(
      height: 58,
      child: Align(
        alignment: Alignment.centerRight,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Text(
            '$total ${l10n.items}',
            key: const ValueKey('library-count'),
            style: const TextStyle(fontSize: SealType.bodyLarge),
          ),
        ),
      ),
    );
  }
}

class _FacetBreadcrumb extends StatelessWidget {
  const _FacetBreadcrumb({required this.facet, required this.onBack});

  final BaseItem facet;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 28, 0),
      child: Row(
        children: [
          TextButton.icon(
            key: const ValueKey('library-back-to-categories'),
            onPressed: onBack,
            icon: const Icon(Icons.arrow_back_rounded, size: 19),
            label: Text(l10n.backToCategories),
          ),
          const SizedBox(width: 8),
          Text(
            facet.name,
            style: TextStyle(
              color: context.seal.textSecondary,
              fontSize: SealType.bodyLarge,
            ),
          ),
        ],
      ),
    );
  }
}

class _FacetGrid extends StatelessWidget {
  const _FacetGrid({
    required this.controller,
    required this.facets,
    required this.client,
    required this.preview,
    required this.onTap,
    required this.tab,
  });

  final ScrollController controller;
  final List<BaseItem> facets;
  final EmbyClient? client;
  final Future<List<ScopedMediaItem>> Function(BaseItem facet) preview;
  final ValueChanged<BaseItem> onTap;
  final _LibraryTab tab;

  @override
  Widget build(BuildContext context) => GridView.builder(
        controller: controller,
        padding: const EdgeInsets.fromLTRB(28, 20, 28, 36),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 285,
          childAspectRatio: .88,
          crossAxisSpacing: 34,
          mainAxisSpacing: 28,
        ),
        itemCount: facets.length,
        itemBuilder: (context, index) {
          final facet = facets[index];
          return _FacetCard(
            key: ValueKey('library-facet-${tab.name}:${facet.id}'),
            facet: facet,
            client: client,
            preview: preview(facet),
            onTap: () => onTap(facet),
          );
        },
      );
}

class _FacetCard extends StatelessWidget {
  const _FacetCard({
    super.key,
    required this.facet,
    required this.client,
    required this.preview,
    required this.onTap,
  });

  final BaseItem facet;
  final EmbyClient? client;
  final Future<List<ScopedMediaItem>> preview;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        hoverColor: context.seal.surfaceHover,
        borderRadius: BorderRadius.circular(SealRadius.poster),
        child: Column(
          children: [
            AspectRatio(
              aspectRatio: 1,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(SealRadius.poster),
                child: FutureBuilder<List<ScopedMediaItem>>(
                  future: preview,
                  builder: (context, snapshot) => _Mosaic(
                    items: snapshot.data ?? const [],
                    client: client,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 9),
            Text(
              facet.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: SealType.button, fontWeight: FontWeight.w500),
            ),
          ],
        ),
      );
}

class _Mosaic extends StatelessWidget {
  const _Mosaic({required this.items, required this.client});

  final List<ScopedMediaItem> items;
  final EmbyClient? client;

  @override
  Widget build(BuildContext context) {
    Widget tile(int index) {
      final item = index < items.length ? items[index].item : null;
      return Expanded(
        child: Padding(
          padding: const EdgeInsets.all(.5),
          child: MediaImage(
            url: item == null ? null : client?.primaryImageUrl(item),
            headers: client?.imageHeaders ?? const {},
            icon: Icons.movie_outlined,
          ),
        ),
      );
    }

    return ColoredBox(
      color: context.seal.backgroundDeep,
      child: Column(
        children: [
          Expanded(child: Row(children: [tile(0), tile(1)])),
          Expanded(child: Row(children: [tile(2), tile(3)])),
        ],
      ),
    );
  }
}

class _LibraryFilterDialog extends StatefulWidget {
  const _LibraryFilterDialog({
    required this.value,
    required this.catalog,
    required this.availableTypes,
    required this.forceResume,
    required this.forceFavorite,
    required this.onChanged,
  });

  final _LibraryFilterState value;
  final Future<_FilterCatalog> catalog;
  final List<String> availableTypes;
  final bool forceResume;
  final bool forceFavorite;
  final ValueChanged<_LibraryFilterState> onChanged;

  @override
  State<_LibraryFilterDialog> createState() => _LibraryFilterDialogState();
}

class _LibraryFilterDialogState extends State<_LibraryFilterDialog> {
  late _LibraryFilterState _value = widget.value;

  void _update(_LibraryFilterState value) {
    setState(() => _value = value);
    widget.onChanged(value);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final maxHeight = MediaQuery.sizeOf(context).height * .84;
    return Dialog(
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 532, maxHeight: maxHeight),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 26, 28, 26),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.filter,
                style: const TextStyle(
                  fontSize: SealType.headline,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 24),
              Expanded(
                child: FutureBuilder<_FilterCatalog>(
                  future: widget.catalog,
                  builder: (context, snapshot) {
                    final loading =
                        snapshot.connectionState != ConnectionState.done;
                    final catalog = snapshot.data ?? const _FilterCatalog();
                    final years = <int>{
                      ...catalog.years,
                      if (_value.year != null) _value.year!,
                    }.toList()
                      ..sort((a, b) => b.compareTo(a));
                    final studios = <String, String>{
                      for (final studio in catalog.studios)
                        studio.id: studio.name,
                      if (_value.studioId != null &&
                          !catalog.studios
                              .any((studio) => studio.id == _value.studioId))
                        _value.studioId!: _value.studioId!,
                    };
                    final ratings = <String>{
                      ...catalog.officialRatings,
                      if (_value.officialRating != null) _value.officialRating!,
                    }.toList()
                      ..sort();
                    return SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (loading) const LinearProgressIndicator(),
                          if (loading) const SizedBox(height: 18),
                          if (snapshot.hasError)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 16),
                              child: Text(
                                l10n.errorGeneric,
                                style: TextStyle(
                                  color: context.seal.warning,
                                  fontSize: SealType.label,
                                ),
                              ),
                            ),
                          _FilterDropdown<_PlaybackFilter>(
                            fieldKey: 'library-filter-playback',
                            label: l10n.playbackStatus,
                            anyLabel: l10n.any,
                            value: widget.forceResume
                                ? _PlaybackFilter.resumable
                                : _value.playback == _PlaybackFilter.any
                                    ? null
                                    : _value.playback,
                            enabled: !widget.forceResume,
                            values: [
                              (_PlaybackFilter.unplayed, l10n.notPlayed),
                              (_PlaybackFilter.played, l10n.played),
                              (
                                _PlaybackFilter.resumable,
                                l10n.continueWatching
                              ),
                            ],
                            onChanged: (value) => _update(
                              _value.copyWith(
                                playback: value ?? _PlaybackFilter.any,
                              ),
                            ),
                          ),
                          const SizedBox(height: 15),
                          CheckboxListTile(
                            key: const ValueKey('library-filter-favorite'),
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            title: Text(l10n.favorite),
                            value: widget.forceFavorite || _value.favorite,
                            enabled: !widget.forceFavorite,
                            onChanged: widget.forceFavorite
                                ? null
                                : (value) => _update(
                                      _value.copyWith(
                                        favorite: value ?? false,
                                      ),
                                    ),
                          ),
                          const SizedBox(height: 8),
                          _FilterDropdown<String>(
                            fieldKey: 'library-filter-type',
                            label: l10n.mediaType,
                            anyLabel: l10n.any,
                            value: _value.type,
                            values: [
                              for (final type in widget.availableTypes)
                                (type, _typeLabel(l10n, type)),
                            ],
                            onChanged: (value) =>
                                _update(_value.copyWith(type: value)),
                          ),
                          const SizedBox(height: 18),
                          _FilterDropdown<int>(
                            fieldKey: 'library-filter-year',
                            label: l10n.year,
                            anyLabel: l10n.any,
                            value: _value.year,
                            enabled: !loading,
                            values: [
                              for (final year in years) (year, '$year'),
                            ],
                            onChanged: (value) =>
                                _update(_value.copyWith(year: value)),
                          ),
                          const SizedBox(height: 18),
                          _FilterDropdown<String>(
                            fieldKey: 'library-filter-studio',
                            label: l10n.studioFilter,
                            anyLabel: l10n.any,
                            value: _value.studioId,
                            enabled: !loading,
                            values: [
                              for (final studio in studios.entries)
                                (studio.key, studio.value),
                            ],
                            onChanged: (value) =>
                                _update(_value.copyWith(studioId: value)),
                          ),
                          const SizedBox(height: 18),
                          _FilterDropdown<String>(
                            fieldKey: 'library-filter-rating',
                            label: l10n.officialRating,
                            anyLabel: l10n.any,
                            value: _value.officialRating,
                            enabled: !loading,
                            values: [
                              for (final rating in ratings) (rating, rating),
                            ],
                            onChanged: (value) => _update(
                              _value.copyWith(officialRating: value),
                            ),
                          ),
                          if (catalog.stale) ...[
                            const SizedBox(height: 18),
                            Text(
                              l10n.staleCacheNotice,
                              style: TextStyle(
                                color: context.seal.warning,
                                fontSize: SealType.label,
                              ),
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilterDropdown<T extends Object> extends StatelessWidget {
  const _FilterDropdown({
    required this.fieldKey,
    required this.label,
    required this.anyLabel,
    required this.value,
    required this.values,
    required this.onChanged,
    this.enabled = true,
  });

  final String fieldKey;
  final String label;
  final String anyLabel;
  final T? value;
  final List<(T, String)> values;
  final ValueChanged<T?> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) => KeyedSubtree(
        key: ValueKey(fieldKey),
        child: DropdownButtonFormField<T>(
          key: ValueKey('$fieldKey:${value ?? 'any'}:$enabled'),
          initialValue: value,
          isExpanded: true,
          decoration: InputDecoration(labelText: label),
          items: [
            DropdownMenuItem<T>(value: null, child: Text(anyLabel)),
            for (final item in values)
              DropdownMenuItem<T>(value: item.$1, child: Text(item.$2)),
          ],
          onChanged: enabled ? onChanged : null,
        ),
      );
}

class _ErrorMessage extends StatelessWidget {
  const _ErrorMessage({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AdaptiveStateView(
      icon: Icons.cloud_off_outlined,
      title: l10n.errorTitle,
      message: l10n.errorGeneric,
      actionLabel: l10n.retry,
      onAction: onRetry,
      details: error.toString(),
      detailsLabel: l10n.errorDetails,
    );
  }
}

String _sortLabel(AppLocalizations l10n, _LibrarySort sort) => switch (sort) {
      _LibrarySort.dateAdded => l10n.dateAdded,
      _LibrarySort.title => l10n.titleSort,
      _LibrarySort.imdbRating => l10n.imdbRating,
      _LibrarySort.criticRating => l10n.criticRating,
      _LibrarySort.productionYear => l10n.productionYear,
      _LibrarySort.premiereDate => l10n.premiereDate,
      _LibrarySort.officialRating => l10n.officialRating,
      _LibrarySort.datePlayed => l10n.datePlayed,
      _LibrarySort.runtime => l10n.playbackDuration,
      _LibrarySort.bitrate => l10n.bitrate,
      _LibrarySort.size => l10n.fileSize,
    };

String _typeLabel(AppLocalizations l10n, String type) => switch (type) {
      'Movie' => l10n.movies,
      'Series' => l10n.series,
      'Episode' => l10n.episodes,
      'Video' => l10n.videos,
      _ => type,
    };
