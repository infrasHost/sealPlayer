// Search as you type, grouped by kind; and the favorites page, which has the same shape.
import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/emby/cached.dart';
import '../../core/emby/models/base_item.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/servers/servers.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/media.dart';

final _searchProvider = FutureProvider.autoDispose.family<List<BaseItem>, String>((ref, term) async {
  final client = ref.watch(embyProvider);
  if (client == null || term.isEmpty) return const [];
  // People are asked for separately: a common name matches so many that they crowd out titles.
  final results = await Future.wait([
    client.search(term, limit: 60, includeItemTypes: const ['Movie', 'Series', 'Episode', 'BoxSet']),
    client.search(term, limit: 24, includeItemTypes: const ['Person']),
  ]);
  return [...results[0].items, ...results[1].items];
});

final _favoritesProvider = StreamProvider.autoDispose<List<BaseItem>>(
  (ref) => cachedItems(ref, 'favorites', (client) async {
    final results = await Future.wait([client.getFavorites(limit: 300), client.getFavoritePersons(limit: 100)]);
    return [...results[0].items, ...results[1].items];
  }),
);

/// One row per kind, in a fixed order; kinds with no items are left out.
class _GroupedRows extends StatelessWidget {
  const _GroupedRows({required this.items, required this.empty});
  final List<BaseItem> items;
  final String empty;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (items.isEmpty) return EmptyView(message: empty);
    List<BaseItem> of(Set<String> types) => [
          for (final item in items)
            if (types.contains(item.type)) item,
        ];
    return ListView(
      padding: const EdgeInsets.only(bottom: SealSpace.xxl),
      children: [
        MediaRow(title: l10n.kindMovies, items: of(const {'Movie', 'Video'})),
        MediaRow(title: l10n.kindSeries, items: of(const {'Series'})),
        MediaRow(title: l10n.kindEpisodes, items: of(const {'Episode'}), wide: true),
        MediaRow(title: l10n.kindCollections, items: of(const {'BoxSet'})),
        MediaRow(title: l10n.kindPeople, items: of(const {'Person'})),
      ],
    );
  }
}

class SearchPage extends ConsumerStatefulWidget {
  const SearchPage({super.key});

  @override
  ConsumerState<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends ConsumerState<SearchPage> {
  final _input = TextEditingController();
  Timer? _debounce;
  var _term = '';

  @override
  void dispose() {
    _input.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    // Not TextBox.onChanged: committing an input method's text as typed changes only the
    // composing range, which onChanged does not report.
    _input.addListener(_changed);
  }

  void _changed() {
    final text = _input.text;
    _debounce?.cancel();
    // Half-typed pinyin in an input method is not a search term yet.
    if (_input.value.composing.isValid || text.trim() == _term) return;
    _debounce = Timer(const Duration(milliseconds: 400), () {
      if (mounted) setState(() => _term = text.trim());
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final results = ref.watch(_searchProvider(_term));
    return ScaffoldPage(
      padding: EdgeInsets.zero,
      header: Padding(
        padding: const EdgeInsets.fromLTRB(pageInset, pageInset, pageInset, 0),
        child: Align(
          alignment: Alignment.centerLeft,
          child: SizedBox(
            width: 480,
            child: TextBox(
              controller: _input,
              autofocus: true,
              placeholder: l10n.searchHint,
              prefix: const Padding(
                padding: EdgeInsets.only(left: SealSpace.md),
                child: Icon(FluentIcons.search, size: 14),
              ),
            ),
          ),
        ),
      ),
      content: _term.isEmpty
          ? EmptyView(message: l10n.searchPrompt, icon: FluentIcons.search)
          : AsyncItems(
              value: results,
              onRetry: () => ref.invalidate(_searchProvider(_term)),
              builder: (items) => _GroupedRows(items: items, empty: l10n.searchEmpty(_term)),
            ),
    );
  }
}

class FavoritesPage extends ConsumerWidget {
  const FavoritesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return ScaffoldPage(
      padding: EdgeInsets.zero,
      header: SealHeader(title: l10n.navFavorites),
      content: AsyncItems(
        value: ref.watch(_favoritesProvider),
        onRetry: () => ref.invalidate(_favoritesProvider),
        builder: (items) => _GroupedRows(items: items, empty: l10n.favoritesEmpty),
      ),
    );
  }
}
