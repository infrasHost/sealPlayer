/// Debounced global search across every authenticated server.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app/app_state.dart';
import '../app/server_profile.dart';
import '../l10n/app_localizations.dart';
import 'theme.dart';
import 'widgets/adaptive_horizontal_scroller.dart';
import 'widgets/adaptive_state_view.dart';
import 'widgets/page_header.dart';
import 'widgets/scoped_media_grid.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key, this.initialQuery = ''});

  final String initialQuery;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initialQuery);
  Timer? _debounce;
  int _queryToken = 0;
  String _term = '';
  String? _type;
  String? _serverId;
  bool _loading = false;
  Object? _error;
  MultiServerItems? _result;

  static const _allTypes = [
    'Movie',
    'Series',
    'Episode',
    'Video',
    'BoxSet',
    'Person',
  ];

  @override
  void initState() {
    super.initState();
    if (widget.initialQuery.trim().isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _run(widget.initialQuery.trim()),
      );
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(
      const Duration(milliseconds: 350),
      () => _run(value.trim()),
    );
  }

  Future<void> _run(String term) async {
    _term = term;
    if (term.isEmpty) {
      setState(() {
        _result = null;
        _error = null;
        _loading = false;
      });
      return;
    }
    final token = ++_queryToken;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await context.read<AppState>().searchAll(
            term,
            includeItemTypes: _type == null ? _allTypes : [_type!],
          );
      if (!mounted || token != _queryToken) return;
      setState(() {
        _result = result;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || token != _queryToken) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  void _setType(String? type) {
    if (_type == type) return;
    setState(() => _type = type);
    if (_term.isNotEmpty) _run(_term);
  }

  /// Resets the optional type / server scope and re-runs the current query.
  void _clearFilters() {
    setState(() {
      _type = null;
      _serverId = null;
    });
    if (_term.isNotEmpty) _run(_term);
  }

  List<ScopedMediaItem> get _items => (_result?.items ?? const [])
      .where((item) => _serverId == null || item.serverId == _serverId)
      .toList();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final app = context.watch<AppState>();
    final items = _items;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageHeader(
          title: l10n.search,
          subtitle: _term.isEmpty
              ? l10n.searchAcrossServers
              : '${items.length} ${l10n.items}',
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 0, 28, 12),
          // The server scope sits in front of the search field, on the same
          // line. A bounded row lets both children stretch to the same height
          // without hard-coding the input field's intrinsic content size.
          child: SizedBox(
            height: 50,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _ServerFilterButton(
                  app: app,
                  serverId: _serverId,
                  onChanged: (value) => setState(() => _serverId = value),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    key: const ValueKey('search-input'),
                    controller: _controller,
                    autofocus: widget.initialQuery.isEmpty,
                    onChanged: _onChanged,
                    onSubmitted: (value) => _run(value.trim()),
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: l10n.searchHint,
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: _controller.text.isEmpty
                          ? null
                          : IconButton(
                              onPressed: () {
                                _controller.clear();
                                _run('');
                              },
                              icon: const Icon(Icons.close_rounded),
                            ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        SizedBox(
          height: 44,
          child: AdaptiveHorizontalScroller(
            compactControls: true,
            builder: (context, controller) => ListView(
              controller: controller,
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 28),
              children: [
                _TypeChip(
                  label: l10n.all,
                  selected: _type == null,
                  onTap: () => _setType(null),
                ),
                _TypeChip(
                  label: l10n.movies,
                  selected: _type == 'Movie',
                  onTap: () => _setType('Movie'),
                ),
                _TypeChip(
                  label: l10n.series,
                  selected: _type == 'Series',
                  onTap: () => _setType('Series'),
                ),
                _TypeChip(
                  label: l10n.episodes,
                  selected: _type == 'Episode',
                  onTap: () => _setType('Episode'),
                ),
                _TypeChip(
                  label: l10n.videos,
                  selected: _type == 'Video',
                  onTap: () => _setType('Video'),
                ),
                _TypeChip(
                  label: l10n.collections,
                  selected: _type == 'BoxSet',
                  onTap: () => _setType('BoxSet'),
                ),
                _TypeChip(
                  label: l10n.people,
                  selected: _type == 'Person',
                  onTap: () => _setType('Person'),
                ),
              ],
            ),
          ),
        ),
        if (_result?.hasPartialFailure == true)
          PartialResultBanner(message: l10n.partialFailure),
        if (_result?.hasStaleData == true)
          PartialResultBanner(
            message: l10n.staleCacheNotice,
            warning: true,
          ),
        Expanded(child: _body(l10n, items)),
      ],
    );
  }

  Widget _body(AppLocalizations l10n, List<ScopedMediaItem> items) {
    if (_loading && _result == null) {
      return const MediaGridSkeleton();
    }
    if (_error != null && _result == null) {
      return AdaptiveStateView(
        icon: Icons.cloud_off_outlined,
        title: l10n.errorTitle,
        message: l10n.errorGeneric,
        actionLabel: l10n.retry,
        onAction: () {
          _run(_term);
        },
        details: _error.toString(),
        detailsLabel: l10n.errorDetails,
      );
    }
    if (_term.isEmpty) {
      return _SearchHint(icon: Icons.search_rounded, text: l10n.enterSearch);
    }
    if (items.isEmpty) {
      final filtersActive = _type != null || _serverId != null;
      return _SearchHint(
        icon: Icons.search_off_rounded,
        text: l10n.noSearchResults,
        actionLabel:
            filtersActive ? l10n.emptyClearFilters : l10n.retry,
        onAction: filtersActive
            ? _clearFilters
            : () {
                _run(_term);
              },
      );
    }
    return Stack(
      children: [
        ScopedMediaGrid(items: items),
        if (_loading)
          const Positioned(
              left: 0, right: 0, top: 0, child: LinearProgressIndicator()),
      ],
    );
  }
}

/// Server scope for the search results, placed in front of the search field.
///
/// Reuses the input theme's fill, border and corner radius so the two controls
/// read as one row. Long server names are capped rather than squeezing the
/// text field.
class _ServerFilterButton extends StatelessWidget {
  const _ServerFilterButton({
    required this.app,
    required this.serverId,
    required this.onChanged,
  });

  final AppState app;
  final String? serverId;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 190),
      child: PopupMenuButton<String>(
        key: const ValueKey('search-server-filter'),
        tooltip: l10n.serverFilter,
        onSelected: (value) => onChanged(value == '_all' ? null : value),
        itemBuilder: (_) => [
          PopupMenuItem(value: '_all', child: Text(l10n.all)),
          for (final session in app.visibleSessions)
            PopupMenuItem(
              value: session.profile.id,
              child: Text(session.profile.displayName),
            ),
        ],
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
          decoration: BoxDecoration(
            color: context.seal.surfaceHigh,
            border: Border.all(color: context.seal.divider),
            borderRadius: BorderRadius.circular(SealRadius.control),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.dns_outlined, size: 16),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  serverId == null
                      ? l10n.all
                      : app.sessionFor(serverId!)?.profile.displayName ??
                          l10n.serverFilter,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: SealType.label),
                ),
              ),
              const Icon(Icons.arrow_drop_down, size: 18),
            ],
          ),
        ),
      ),
    );
  }
}

class _TypeChip extends StatelessWidget {
  const _TypeChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: SealSpace.sm),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        checkmarkColor: context.seal.onAccent,
        onSelected: (_) => onTap(),
      ),
    );
  }
}

class _SearchHint extends StatelessWidget {
  const _SearchHint({
    required this.icon,
    required this.text,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 48, color: context.seal.textFaint),
          const SizedBox(height: SealSpace.md),
          Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(color: context.seal.textSecondary),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: SealSpace.lg),
            OutlinedButton(
              onPressed: onAction,
              child: Text(actionLabel!),
            ),
          ],
        ],
      ),
    );
  }
}
