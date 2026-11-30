// A poster wall that loads 100 items at a time as the user scrolls.
import 'dart:convert';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../emby/emby_client.dart';
import '../emby/models/base_item.dart';
import '../l10n/app_localizations.dart';
import '../servers/servers.dart';
import '../storage/app_storage.dart';
import 'media.dart';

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
    this.year,
  });

  final String? parentId;
  final String? personId;
  final List<String>? types;
  final bool recursive;
  final String sortBy;
  final bool descending;

  /// Null shows both played and unplayed items.
  final bool? played;
  final String? genre;
  final int? year;

  String get key => [parentId, personId, types?.join(','), recursive, sortBy, descending, played, genre, year].join('|');

  Future<ItemsResult> fetch(EmbyClient client, int startIndex) => client.getItems(
        parentId: parentId,
        personIds: personId,
        includeItemTypes: types,
        recursive: recursive,
        sortBy: sortBy,
        sortOrder: descending ? 'Descending' : 'Ascending',
        isPlayed: played,
        genres: genre == null ? null : [genre!],
        years: year == null ? null : [year!],
        startIndex: startIndex,
        limit: _pageSize,
        fields: const ['PrimaryImageAspectRatio', 'ProductionYear'],
      );
}

class ItemGrid extends ConsumerStatefulWidget {
  const ItemGrid({super.key, required this.query, this.header});

  final ItemQuery query;

  /// Scrolls away with the grid (title, filters).
  final Widget? header;

  @override
  ConsumerState<ItemGrid> createState() => _ItemGridState();
}

class _ItemGridState extends ConsumerState<ItemGrid> {
  var _items = <BaseItem>[];
  var _hasMore = true;
  var _loading = false;
  Object? _error;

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

  String get _cacheKey => '${ref.read(currentServerProvider)?.id}|grid|${widget.query.key}';

  void _reset() {
    _generation++;
    _items = [];
    _hasMore = true;
    _loading = false;
    _error = null;
    // The first page comes from the cache at once and is replaced when the server answers.
    final raw = ref.read(cacheBoxProvider).get(_cacheKey);
    if (raw is String) {
      try {
        _items = [
          for (final item in jsonDecode(raw) as List<dynamic>) BaseItem.fromJson(item as Map<String, dynamic>),
        ];
      } on Object {
        _items = [];
      }
    }
    _load(first: true);
  }

  Future<void> _load({bool first = false}) async {
    final client = ref.read(embyProvider);
    if (client == null || _loading || !_hasMore) return;
    final generation = _generation;
    _loading = true;
    try {
      final result = await widget.query.fetch(client, first ? 0 : _items.length);
      if (!mounted || generation != _generation) return;
      if (first) {
        ref.read(cacheBoxProvider).put(_cacheKey, jsonEncode([for (final i in result.items) i.toJson()]));
      }
      setState(() {
        _items = first ? result.items : [..._items, ...result.items];
        _hasMore = result.items.length == _pageSize;
        _error = null;
        _loading = false;
      });
    } on Object catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final Widget body;
    if (_items.isEmpty && _error != null) {
      body = SliverFillRemaining(
        hasScrollBody: false,
        child: ErrorView(error: _error!, onRetry: () => setState(() => _load(first: true))),
      );
    } else if (_items.isEmpty) {
      body = SliverFillRemaining(
        hasScrollBody: false,
        child: _hasMore ? const LoadingView() : EmptyView(message: l10n.emptyList),
      );
    } else {
      body = SliverLayoutBuilder(
        builder: (context, constraints) => SliverPadding(
          padding: const EdgeInsets.fromLTRB(pageInset, 0, pageInset, pageInset),
          sliver: SliverGrid.builder(
            gridDelegate: posterGridDelegate(constraints.crossAxisExtent),
            itemCount: _items.length,
            itemBuilder: (context, index) => MediaCard(item: _items[index]),
          ),
        ),
      );
    }
    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification.metrics.extentAfter < 900) _load();
        return false;
      },
      child: CustomScrollView(
        slivers: [
          if (widget.header != null) SliverToBoxAdapter(child: widget.header),
          body,
          if (_items.isNotEmpty && (_loading || _error != null))
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(bottom: pageInset),
                child: Center(
                  child: _error == null
                      ? const ProgressRing()
                      : Button(onPressed: _load, child: Text(l10n.retry)),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
