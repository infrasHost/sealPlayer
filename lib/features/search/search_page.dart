// Search as you type, grouped by kind; and the favorites page, which has the same shape.
import 'package:flutter_riverpod/legacy.dart';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/emby/cached.dart';
import '../../core/emby/models/base_item.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/servers/account_scope.dart';
import '../../core/servers/servers.dart';
import '../../core/storage/app_storage.dart';
import '../../core/storage/library_prefs.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/media.dart';
import '../servers/server_editor.dart';

final searchAccount = currentServerProvider.select((server) => server?.id);

/// Whether search covers every signed-in server instead of the current one.
final searchAllProvider = StateProvider<bool>((ref) {
  ref.watch(searchAccount);
  return false;
});

/// Bumped to re-run the live search. A query inside an account scope cannot be
/// invalidated from the root, so every query watches this instead.
final _searchRefresh = StateProvider<int>((ref) => 0);

final _searchProvider = FutureProvider.autoDispose
    .family<List<BaseItem>, ({String account, String term})>((
      ref,
      query,
    ) async {
      final term = query.term;
      ref.watch(_searchRefresh);
      final client = ref.watch(accountClientProvider(query.account));
      if (client == null || term.isEmpty) return const [];
      // People are asked for separately: a common name matches so many that they crowd out titles.
      final results = await Future.wait([
        client.search(
          term,
          limit: 60,
          includeItemTypes: const ['Movie', 'Series', 'Episode', 'BoxSet'],
        ),
        client.search(term, limit: 24, includeItemTypes: const ['Person']),
      ]);
      return [...results[0].items, ...results[1].items];
    });

final _favoritesProvider = StreamProvider.autoDispose
    .family<List<BaseItem>, String?>(
      (ref, account) => cachedItems(ref, 'favorites', (client) async {
        final results = await Future.wait([
          client.getFavorites(limit: 300),
          client.getFavoritePersons(limit: 100),
        ]);
        return [...results[0].items, ...results[1].items];
      }),
      dependencies: [embyProvider, currentServerProvider],
    );

/// One row per kind, in a fixed order; kinds with no items are left out.
class _GroupedRows extends StatelessWidget {
  const _GroupedRows({
    required this.items,
    required this.empty,
    this.scrollable = true,
    this.showSpecs = false,
  });
  final List<BaseItem> items;
  final String empty;

  /// False when an outer list already scrolls, as on the all-servers page.
  final bool scrollable;
  final bool showSpecs;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (items.isEmpty) {
      return scrollable
          ? EmptyView(message: empty)
          : Padding(
              padding: const EdgeInsets.fromLTRB(
                pageInset,
                0,
                pageInset,
                SealSpace.md,
              ),
              child: Text(
                empty,
                style: const TextStyle(color: SealColors.textSecondary),
              ),
            );
    }
    List<BaseItem> of(Set<String> types) => [
      for (final item in items)
        if (types.contains(item.type)) item,
    ];
    final rows = [
      MediaRow(
        showSpecs: showSpecs,
        title: l10n.kindMovies,
        items: of(const {'Movie', 'Video'}),
      ),
      MediaRow(
        showSpecs: showSpecs,
        title: l10n.kindSeries,
        items: of(const {'Series'}),
      ),
      MediaRow(
        title: l10n.kindEpisodes,
        showSpecs: showSpecs,
        items: of(const {'Episode'}),
        wide: true,
      ),
      MediaRow(title: l10n.kindCollections, items: of(const {'BoxSet'})),
      MediaRow(title: l10n.kindPeople, items: of(const {'Person'})),
    ];
    return scrollable
        ? ListView(
            key: const PageStorageKey('searchResults'),
            padding: EdgeInsets.only(
              bottom: MediaQuery.paddingOf(context).bottom + SealSpace.xxl,
            ),
            children: rows,
          )
        : Column(crossAxisAlignment: CrossAxisAlignment.start, children: rows);
  }
}

/// One server's slice of an all-servers search: its own client, load state and
/// retry, so a slow or failing server never holds up the others.
class _ServerResults extends ConsumerWidget {
  const _ServerResults({required this.server, required this.term});
  final Server server;
  final String term;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final specs = ref.watch(prefSearchSpecs.provider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle('${server.displayName} · ${server.username}'),
        AsyncItems(
          value: ref.watch(_searchProvider((account: server.id, term: term))),
          onRetry: () =>
              ref.invalidate(_searchProvider((account: server.id, term: term))),
          builder: (items) => _GroupedRows(
            items: items,
            empty: l10n.searchEmpty(term),
            scrollable: false,
            showSpecs: specs,
          ),
        ),
      ],
    );
  }
}

/// The shell owns the single text field. Only committed IME text reaches here.
final searchTermProvider = StateProvider<String>((ref) {
  ref.watch(searchAccount);
  return '';
});

/// Re-runs only the queries currently on screen: the current server, or every
/// server block when searching all.
void refreshSearch(WidgetRef ref) => ref.read(_searchRefresh.notifier).state++;
void refreshFavorites(WidgetRef ref) => ref.invalidate(_favoritesProvider);

/// A detail route may be browsing B while the default favorites page shows A.
void notifyFavoriteChanged(WidgetRef ref) {
  final root = ref.read(appContainerProvider);
  if (root.read(currentServerProvider)?.id ==
      ref.read(currentServerProvider)?.id) {
    root.invalidate(_favoritesProvider);
  }
}

final recentSearchesProvider = StateProvider<List<String>>((ref) {
  final account = ref.watch(searchAccount);
  final saved = ref.watch(stateBoxProvider).get('search.history.$account');
  return saved is List ? saved.whereType<String>().take(12).toList() : [];
});

void submitSearch(WidgetRef ref, String term) {
  ref.read(searchTermProvider.notifier).state = term;
  if (term.isEmpty || !ref.read(prefSearchHistory.provider)) return;
  final history = ref.read(recentSearchesProvider);
  _saveHistory(ref, [term, ...history.where((t) => t != term).take(11)]);
}

void _saveHistory(WidgetRef ref, List<String> terms) {
  ref.read(recentSearchesProvider.notifier).state = terms;
  ref
      .read(stateBoxProvider)
      .put('search.history.${ref.read(searchAccount)}', terms);
}

class SearchPage extends ConsumerStatefulWidget {
  const SearchPage({super.key});

  @override
  ConsumerState<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends ConsumerState<SearchPage> {
  String term = '';
  bool allServers = false;
  String? account;

  @override
  Widget build(BuildContext context) {
    if (ModalRoute.isCurrentOf(context) != false) {
      term = ref.watch(searchTermProvider);
      allServers = ref.watch(searchAllProvider);
      account = ref.watch(searchAccount);
    } else if (account != ref.watch(searchAccount)) {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context);
    final specs = ref.watch(prefSearchSpecs.provider);
    if (term.isEmpty) {
      final history = ref.watch(prefSearchHistory.provider)
          ? ref.watch(recentSearchesProvider)
          : const <String>[];
      if (history.isNotEmpty) {
        return ListView(
          padding: const EdgeInsets.all(pageInset),
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.recentSearches,
                    style: FluentTheme.of(context).typography.subtitle,
                  ),
                ),
                Button(
                  onPressed: () => _saveHistory(ref, []),
                  child: Text(l10n.clear),
                ),
              ],
            ),
            const SizedBox(height: SealSpace.lg),
            Wrap(
              spacing: SealSpace.sm,
              runSpacing: SealSpace.sm,
              children: [
                for (final query in history)
                  Button(
                    onPressed: () => submitSearch(ref, query),
                    child: Text(
                      query,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
            ),
          ],
        );
      }
      return EmptyView(message: l10n.searchPrompt, icon: FluentIcons.search);
    }
    if (!allServers) {
      final id = account;
      if (id == null) return EmptyView(message: l10n.accountUnavailable);
      return AsyncItems(
        value: ref.watch(_searchProvider((account: id, term: term))),
        onRetry: () => refreshSearch(ref),
        builder: (items) => _GroupedRows(
          items: items,
          empty: l10n.searchEmpty(term),
          showSpecs: specs,
        ),
      );
    }
    final servers = ref.watch(visibleServersProvider);
    if (servers.isEmpty) {
      return EmptyView(
        message: l10n.searchEmpty(term),
        icon: FluentIcons.search,
      );
    }
    return SingleChildScrollView(
      key: PageStorageKey('searchAll:$term'),
      padding: EdgeInsets.only(
        bottom: MediaQuery.paddingOf(context).bottom + SealSpace.xxl,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final server in servers)
            AccountScope(
              key: ValueKey(server.id),
              accountId: server.id,
              child: _ServerResults(server: server, term: term),
            ),
        ],
      ),
    );
  }
}

class FavoritesPage extends ConsumerWidget {
  const FavoritesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final server = ref.watch(currentServerProvider);
    if (server == null && ref.watch(serversProvider).isNotEmpty) {
      return const RevealPrivateServers();
    }
    final favorites = ref.watch(_favoritesProvider(server?.id));
    final content = AsyncItems(
      value: favorites,
      onRetry: () => ref.invalidate(_favoritesProvider),
      builder: (items) =>
          _GroupedRows(items: items, empty: l10n.favoritesEmpty),
    );
    if (server != null && favorites.hasValue && needsSignIn(favorites.error)) {
      return Column(
        children: [
          AccountSignInNotice(
            server: server,
            error: favorites.error!,
            cachedLabel: l10n.cachedHomeItems,
          ),
          Expanded(child: content),
        ],
      );
    }
    return content;
  }
}
