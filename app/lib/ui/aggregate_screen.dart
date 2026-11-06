library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app/app_state.dart';
import '../app/server_profile.dart';
import '../emby/models/base_item.dart';
import '../l10n/app_localizations.dart';
import 'library_screen.dart';
import 'theme.dart';
import 'widgets/adaptive_horizontal_scroller.dart';
import 'widgets/media_image.dart';
import 'widgets/page_header.dart';

class AggregateScreen extends StatefulWidget {
  const AggregateScreen({super.key});

  @override
  State<AggregateScreen> createState() => _AggregateScreenState();
}

class _AggregateData {
  const _AggregateData(this.groups);

  final List<_ServerLibraries> groups;

  int get libraryCount =>
      groups.fold(0, (count, group) => count + group.libraries.length);
}

class _ServerLibraries {
  const _ServerLibraries({
    required this.session,
    required this.libraries,
    required this.failed,
    required this.stale,
  });

  final ServerSession session;
  final List<BaseItem> libraries;
  final bool failed;
  final bool stale;
}

class _AggregateScreenState extends State<AggregateScreen> {
  late Future<_AggregateData> _future;
  String _sessionSignature = '';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final app = context.watch<AppState>();
    final signature = app.visibleSessions
        .map(
          (session) => [
            session.profile.id,
            session.client == null ? 'disconnected' : 'available',
            ...session.profile.enabledLibraryIds,
          ].join(':'),
        )
        .join('|');
    if (signature != _sessionSignature) {
      _sessionSignature = signature;
      _future = _load();
    }
  }

  Future<_AggregateData> _load() async {
    final app = context.read<AppState>();
    final sessions = app.visibleSessions;
    final groups = await Future.wait([
      for (final session in sessions) _loadServer(app, session),
    ]);
    return _AggregateData(groups);
  }

  Future<_ServerLibraries> _loadServer(
    AppState app,
    ServerSession session,
  ) async {
    final serverId = session.profile.id;
    final result = await app.loadServerItems(
      serverId,
      cacheNamespace: 'aggregate|libraries',
      loader: (client) async => ItemsResult(items: await client.getUserViews()),
    );
    final enabled = session.profile.enabledLibraryIds;
    final libraries = result.items
        .map((item) => item.item)
        .where((item) => enabled.isEmpty || enabled.contains(item.id))
        .toList();
    return _ServerLibraries(
      session: session,
      libraries: libraries,
      failed: result.failedServerIds.contains(serverId),
      stale: result.staleServerIds.contains(serverId),
    );
  }

  Future<void> _refresh() async {
    final next = _load();
    setState(() => _future = next);
    await next;
  }

  void _openLibrary(_ServerLibraries group, BaseItem library) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: libraryPageRouteName),
        builder: (_) => LibraryScreen(
          serverId: group.session.profile.id,
          initialLibrary: library,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return FutureBuilder<_AggregateData>(
      future: _future,
      builder: (context, snapshot) {
        final data = snapshot.data;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PageHeader(
              title: l10n.aggregate,
              subtitle: data == null
                  ? l10n.servers
                  : '${data.groups.length} ${l10n.servers} · '
                      '${data.libraryCount} ${l10n.libraries}',
              actions: [
                IconButton(
                  tooltip: l10n.retry,
                  onPressed: _refresh,
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ],
            ),
            Expanded(
              child: _body(l10n, snapshot),
            ),
          ],
        );
      },
    );
  }

  Widget _body(
    AppLocalizations l10n,
    AsyncSnapshot<_AggregateData> snapshot,
  ) {
    if (snapshot.connectionState != ConnectionState.done &&
        snapshot.data == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (snapshot.hasError && snapshot.data == null) {
      return _AggregateEmpty(
        icon: Icons.cloud_off_outlined,
        message: '${l10n.loadingFailed}: ${snapshot.error}',
        onRetry: _refresh,
      );
    }
    final groups = snapshot.data?.groups ?? const <_ServerLibraries>[];
    if (groups.isEmpty) {
      return _AggregateEmpty(
        icon: Icons.dns_outlined,
        message: l10n.noServers,
        onRetry: _refresh,
      );
    }
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView.separated(
        key: const ValueKey('aggregate-server-list'),
        padding: const EdgeInsets.fromLTRB(28, 0, 28, 48),
        itemCount: groups.length,
        separatorBuilder: (_, __) => const SizedBox(height: 34),
        itemBuilder: (context, index) {
          final group = groups[index];
          return _ServerLibrarySection(
            key: ValueKey('aggregate-server:${group.session.profile.id}'),
            group: group,
            onOpen: (library) => _openLibrary(group, library),
          );
        },
      ),
    );
  }
}

class _ServerLibrarySection extends StatelessWidget {
  const _ServerLibrarySection({
    super.key,
    required this.group,
    required this.onOpen,
  });

  final _ServerLibraries group;
  final ValueChanged<BaseItem> onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final profile = group.session.profile;
    final statusColor = group.stale || group.failed
        ? context.seal.warning
        : group.session.isOnline
            ? context.seal.success
            : context.seal.textFaint;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: statusColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                profile.displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 23,
                  height: 1.15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (group.stale)
              _StatusPill(
                icon: Icons.cloud_off_outlined,
                label: l10n.offline,
                color: context.seal.warning,
              )
            else if (group.failed)
              _StatusPill(
                icon: Icons.error_outline_rounded,
                label: l10n.loadingFailed,
                color: context.seal.warning,
              )
            else
              Text(
                '${group.libraries.length} ${l10n.libraries}',
                style: TextStyle(
                  color: context.seal.textFaint,
                  fontSize: 12,
                ),
              ),
          ],
        ),
        const SizedBox(height: 15),
        if (group.libraries.isEmpty)
          _ServerMessage(
            message: group.failed
                ? (group.session.client == null
                    ? l10n.reauthRequired
                    : l10n.partialFailure)
                : l10n.noLibraries,
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              final visibleCards = switch (constraints.maxWidth) {
                >= 980 => 4,
                >= 700 => 3,
                >= 440 => 2,
                _ => 1,
              };
              const gap = 18.0;
              final cardWidth =
                  (constraints.maxWidth - gap * (visibleCards - 1)) /
                      visibleCards;
              return SizedBox(
                height: cardWidth * 9 / 16 + 34,
                child: AdaptiveHorizontalScroller(
                  builder: (context, controller) => ListView.separated(
                    controller: controller,
                    key: ValueKey('aggregate-library-row:${profile.id}'),
                    scrollDirection: Axis.horizontal,
                    itemCount: group.libraries.length,
                    separatorBuilder: (_, __) => const SizedBox(width: gap),
                    itemBuilder: (context, index) {
                      final library = group.libraries[index];
                      return SizedBox(
                        width: cardWidth,
                        child: _LibraryCard(
                          key: ValueKey(
                            'aggregate-library:${profile.id}:${library.id}',
                          ),
                          library: library,
                          session: group.session,
                          onTap: () => onOpen(library),
                        ),
                      );
                    },
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}

class _LibraryCard extends StatelessWidget {
  const _LibraryCard({
    super.key,
    required this.library,
    required this.session,
    required this.onTap,
  });

  final BaseItem library;
  final ServerSession session;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final client = session.client;
    final imageUrl = client == null
        ? null
        : client.primaryImageUrl(library, maxWidth: 720) ??
            client.backdropUrl(library, maxWidth: 720);
    return Semantics(
      button: true,
      label: '${session.profile.displayName} · ${library.name}',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(SealRadius.card),
        child: Column(
          children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(SealRadius.card),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    MediaImage(
                      url: imageUrl,
                      headers: client?.imageHeaders ?? const {},
                      icon: Icons.video_library_outlined,
                    ),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.transparent, Color(0x52000000)],
                          stops: [.55, 1],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              library.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: context.seal.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: color.withValues(alpha: .12),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 5),
            Text(label, style: TextStyle(color: color, fontSize: 11)),
          ],
        ),
      );
}

class _ServerMessage extends StatelessWidget {
  const _ServerMessage({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
        decoration: BoxDecoration(
          color: context.seal.surface,
          border: Border.all(color: context.seal.divider),
          borderRadius: BorderRadius.circular(SealRadius.card),
        ),
        child: Text(
          message,
          style: TextStyle(
            color: context.seal.textSecondary,
            fontSize: 13,
          ),
        ),
      );
}

class _AggregateEmpty extends StatelessWidget {
  const _AggregateEmpty({
    required this.icon,
    required this.message,
    required this.onRetry,
  });

  final IconData icon;
  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 42, color: context.seal.textFaint),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: context.seal.textSecondary),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: Text(AppLocalizations.of(context).retry),
            ),
          ],
        ),
      );
}
