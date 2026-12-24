// A poster wall that loads 100 items at a time as the user scrolls.
import 'dart:async';
import 'dart:convert';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/servers/server_editor.dart';
import '../emby/cached.dart';
import '../servers/account_scope.dart';
import '../emby/emby_client.dart';
import '../emby/models/base_item.dart';
import '../l10n/app_localizations.dart';
import '../servers/servers.dart';
import '../storage/app_storage.dart';
import '../storage/library_prefs.dart';
import 'media.dart';
import 'skeleton.dart';

const _pageSize = 100;

/// What a poster wall shows. Two equal queries have equal [key]s.
class ItemQuery {
  const ItemQuery({
    this.parentId,
    this.personId,
    this.types,
    this.recursive = true,
    this.sortBy = 'SortName',
    this.descending = false,
    this.played,
    this.genre,
    this.tag,
    this.favorite = false,
    this.resume = false,
    this.year,
    this.randomSeed,
  });

  final String? parentId;
  final String? personId;
  final List<String>? types;
  final bool recursive;
  final String sortBy;
  final bool descending;

  /// Null shows both played and unplayed items.
  final bool? played;
  final String? genre, tag;
  final bool resume, favorite;
  final int? year, randomSeed;

  String get key => jsonEncode([
    parentId,
    personId,
    types,
    recursive,
    sortBy,
    descending,
    played,
    genre,
    year,
    tag,
    favorite,
    resume,
    if (randomSeed != null) randomSeed,
  ]);

  Future<ItemsResult> fetch(EmbyClient client, int startIndex) =>
      client.getItems(
        parentId: parentId,
        personIds: personId,
        includeItemTypes: types,
        recursive: recursive,
        sortBy: sortBy,
        randomSeed: randomSeed,
        sortOrder: descending ? 'Descending' : 'Ascending',
        isPlayed: played,
        resume: resume,
        isFavorite: favorite ? true : null,
        tags: tag == null ? null : [tag!],
        genres: genre == null ? null : [genre!],
        years: year == null ? null : [year!],
        startIndex: startIndex,
        limit: _pageSize,
        fields: const [
          'PrimaryImageAspectRatio',
          'ProductionYear',
          'CommunityRating',
        ],
      );
}

class ItemGrid extends ConsumerStatefulWidget {
  const ItemGrid({
    super.key,
    required this.query,
    this.wall = false,
    this.headerBuilder,
  });

  final ItemQuery query;
  final bool wall;

  /// Scrolls away with the grid (title, filters).
  final Widget Function(int? total)? headerBuilder;

  @override
  ConsumerState<ItemGrid> createState() => _ItemGridState();
}

class _ItemGridState extends ConsumerState<ItemGrid> {
  var _items = <BaseItem>[];
  var _hasMore = true;
  var _loading = false;
  bool _firstPagePending = false;
  Object? _error;
  int? _failedStartIndex;
  int? _total;

  /// Bumped on every reset, so a slow response for an old query is dropped.
  var _generation = 0;

  @override
  void initState() {
    super.initState();
    _reset();
  }

  @override
  void didUpdateWidget(ItemGrid old) {
    super.didUpdateWidget(old);
    if (old.query.key != widget.query.key) _reset();
  }

  String get _cacheKey =>
      '${ref.read(currentServerProvider)?.id}|grid|${widget.query.key}';

  void _reset() {
    _generation++;
    _items = [];
    _total = null;
    _hasMore = true;
    _loading = false;
    _error = null;
    _failedStartIndex = null;
    // The first page comes from the cache at once and is replaced when the server answers.
    if (widget.query.randomSeed == null && ref.read(prefCacheData.provider)) {
      _items =
          readItemList(
            ref.read(cacheBoxProvider),
            _cacheKey,
            ref.read(prefCacheDays.provider),
          ) ??
          [];
    }
    final cached = _items;
    warmMediaCards(ref, cached, isCurrent: () => _items == cached);
    _load(first: true);
  }

  void _retry() =>
      _load(first: _failedStartIndex == 0, startIndex: _failedStartIndex);

  Future<void> _load({bool first = false, int? startIndex}) async {
    final client = ref.read(embyProvider);
    if (client == null || _loading || !_hasMore) return;
    final generation = _generation;
    final requestStartIndex = first ? 0 : startIndex ?? _items.length;
    _firstPagePending = first;
    _error = null;
    if (first && _failedStartIndex == null) {
      _loading = true;
    } else {
      setState(() => _loading = true);
    }
    try {
      final result = await widget.query.fetch(client, requestStartIndex);
      if (!mounted || generation != _generation) return;
      warmMediaCards(
        ref,
        result.items,
        isCurrent: () => _generation == generation,
      );
      if (first &&
          widget.query.randomSeed == null &&
          ref.read(prefCacheData.provider)) {
        unawaited(
          cacheItemList(ref.read(cacheBoxProvider), _cacheKey, result.items),
        );
      }
      setState(() {
        _items = first ? result.items : [..._items, ...result.items];
        _total = result.totalRecordCount >= _items.length
            ? result.totalRecordCount
            : null;
        _hasMore = _total != null
            ? result.items.isNotEmpty && _items.length < _total!
            : result.items.length == _pageSize;
        _error = null;
        _failedStartIndex = null;
        _loading = false;
      });
    } on Object catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _error = error;
        _failedStartIndex = requestStartIndex;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    ref.listen(embyProvider, (_, _) => setState(_reset));
    if (ref.watch(embyProvider) == null) return const AccountUnavailable();
    final server = ref.watch(currentServerProvider);
    final cachedError = _items.isNotEmpty && _failedStartIndex == 0
        ? _error
        : null;
    final Widget body;
    if (_items.isEmpty && _error != null) {
      body = SliverFillRemaining(
        hasScrollBody: false,
        child: ErrorView(error: _error!, onRetry: _retry),
      );
    } else if (_items.isEmpty && !_hasMore) {
      body = SliverFillRemaining(
        hasScrollBody: false,
        child: EmptyView(message: l10n.emptyList),
      );
    } else {
      body = SliverLayoutBuilder(
        builder: (context, constraints) {
          final grid = posterGridDelegate(
            context,
            constraints.crossAxisExtent,
            wall: widget.wall,
          );
          final columns = grid.crossAxisCount;
          final loadingCount = _loading
              ? columns *
                    (_items.isEmpty
                        ? (constraints.viewportMainAxisExtent /
                                  grid.mainAxisExtent!)
                              .ceil()
                              .clamp(1, 6)
                        : _firstPagePending
                        ? 0
                        : 1)
              : 0;
          if (_items.isEmpty && loadingCount > 0) {
            final width =
                (constraints.crossAxisExtent -
                    2 * pageInset -
                    (columns - 1) * grid.crossAxisSpacing) /
                columns;
            return SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: pageInset),
                child: SkeletonGroup(
                  child: Column(
                    spacing: grid.mainAxisSpacing,
                    children: [
                      for (var i = 0; i < loadingCount; i += columns)
                        Row(
                          spacing: grid.crossAxisSpacing,
                          children: [
                            for (var column = 0; column < columns; column++)
                              SizedBox(
                                width: width,
                                height: grid.mainAxisExtent,
                                child: SkeletonCard(width: width),
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            );
          }
          return SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              pageInset,
              0,
              pageInset,
              pageInset,
            ),
            sliver: SliverGrid.builder(
              gridDelegate: grid,
              itemCount: _items.length + loadingCount,
              itemBuilder: (context, index) => index < _items.length
                  ? ContentReveal(
                      key: ValueKey(_items[index].id),
                      child: MediaCard(item: _items[index], wall: widget.wall),
                    )
                  : LayoutBuilder(
                      builder: (_, box) => SkeletonCard(width: box.maxWidth),
                    ),
            ),
          );
        },
      );
    }
    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (_error == null && notification.metrics.extentAfter < 900) _load();
        return false;
      },
      child: CustomScrollView(
        slivers: [
          if (widget.headerBuilder != null)
            SliverToBoxAdapter(child: widget.headerBuilder!(_total)),
          if (cachedError != null)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(bottom: pageInset),
                child: needsSignIn(cachedError) && server != null
                    ? AccountSignInNotice(
                        server: server,
                        error: cachedError,
                        cachedLabel: l10n.cachedHomeItems,
                      )
                    : Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: pageInset,
                        ),
                        child: InfoBar(
                          title: Text(l10n.cachedHomeItems),
                          content: Text(describeError(l10n, cachedError)),
                          severity: InfoBarSeverity.warning,
                          action: Button(
                            onPressed: _retry,
                            child: Text(l10n.retry),
                          ),
                        ),
                      ),
              ),
            ),
          body,
          if (_items.isNotEmpty && _error != null && _failedStartIndex != 0)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(bottom: pageInset),
                child: Center(
                  child: Button(onPressed: _retry, child: Text(l10n.retry)),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
