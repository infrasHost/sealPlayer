import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/emby/emby_client.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/servers/servers.dart';
import '../../core/theme/tokens.dart';
import 'login_page.dart' show ServerText;
import 'server_dialog.dart';

Future<void> showLibraryStats(BuildContext context, Server server) =>
    showDialog<void>(context: context, builder: (_) => _StatsDialog(server.id));

typedef _Stats = ({
  Map<String, int> counts,
  Map<String, int?> versions,
  bool failed,
});

const _types = ['Movie', 'Series', 'Episode'];

final _stats = StreamProvider.autoDispose.family<_Stats, String>((
  ref,
  accountId,
) async* {
  final client = ref.watch(accountClientProvider(accountId));
  if (client == null) {
    yield (
      counts: const <String, int>{},
      versions: const <String, int?>{},
      failed: true,
    );
    return;
  }
  final counts = await client.getItemCounts();
  if (!ref.mounted) return;
  final versions = <String, int?>{};
  var failed = false;
  yield (counts: counts, versions: const <String, int?>{}, failed: false);
  for (final type in _types) {
    if (!ref.mounted) return;
    final count = counts[type];
    try {
      versions[type] = count == null
          ? null
          : await _countVersions(ref, client, type, count);
    } on Object {
      versions[type] = null;
      failed = true;
    }
    if (!ref.mounted) return;
    if (versions.length == _types.length && !failed) {
      final link = ref.keepAlive();
      final expiry = Timer(const Duration(minutes: 5), link.close);
      ref.onDispose(expiry.cancel);
    }
    yield (counts: counts, versions: {...versions}, failed: failed);
  }
}, retry: (_, _) => null);

Future<int?> _countVersions(
  Ref ref,
  EmbyClient client,
  String type,
  int expected,
) async {
  if (expected == 0) return 0;
  final seen = <String>{};
  var offset = 0;
  var versions = 0;
  while (ref.mounted) {
    final page = await client.getItems(
      includeItemTypes: [type],
      recursive: true,
      fields: const ['MediaSources'],
      startIndex: offset,
      limit: 100,
    );
    if (!ref.mounted || page.items.isEmpty) return null;
    final before = seen.length;
    for (final item in page.items) {
      if (item.id.isEmpty || item.type != null && item.type != type) {
        return null;
      }
      if (!seen.add(item.id)) continue;
      final sources = item.mediaSources.map((source) => source.id).toSet();
      if (sources.isEmpty || sources.contains('')) return null;
      versions += sources.length;
    }
    offset += page.items.length;
    if (offset >=
        (page.totalRecordCount > 0 ? page.totalRecordCount : expected)) {
      return seen.length == expected ? versions : null;
    }
    if (before == seen.length || seen.length > expected) return null;
  }
  return null;
}

class _StatsDialog extends ConsumerWidget {
  const _StatsDialog(this.accountId);
  final String accountId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final labels = AppLocalizations.of(context);
    final server = ref.watch(savedAccountProvider(accountId));
    final result = ref.watch(_stats(accountId));
    final data = result.asData?.value;
    final loading =
        result.isLoading ||
        data != null &&
            data.counts.isNotEmpty &&
            data.versions.length < _types.length;
    void close() => Navigator.pop(context);
    return ServerDialog(
      title: context.text('媒体库统计', 'Library statistics'),
      onClose: close,
      content: server == null
          ? Text(labels.accountUnavailable)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              spacing: SealSpace.md,
              children: [
                Text(
                  '${server.displayName} · ${server.username}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (loading) const ProgressBar(),
                if (result.hasError || data?.failed == true)
                  InfoBar(
                    title: Text(
                      context.text(
                        '部分统计获取失败，请刷新重试。',
                        'Some counts could not be loaded. Refresh to try again.',
                      ),
                    ),
                    severity: InfoBarSeverity.warning,
                  ),
                for (final type in _types)
                  _StatsPanel(
                    type: type,
                    count: data?.counts[type],
                    versions: data?.versions[type],
                  ),
              ],
            ),
      actions: [
        if (server != null)
          Button(
            key: const Key('refreshLibraryStats'),
            onPressed: loading ? null : () => ref.invalidate(_stats(accountId)),
            child: Text(context.text('刷新', 'Refresh')),
          ),
        FilledButton(onPressed: close, child: Text(labels.close)),
      ],
    );
  }
}

class _StatsPanel extends StatelessWidget {
  const _StatsPanel({
    required this.type,
    required this.count,
    required this.versions,
  });
  final String type;
  final int? count;
  final int? versions;

  @override
  Widget build(BuildContext context) {
    final labels = AppLocalizations.of(context);
    final (icon, title) = switch (type) {
      'Movie' => (FluentIcons.video, labels.kindMovies),
      'Series' => (FluentIcons.t_v_monitor, labels.kindSeries),
      _ => (FluentIcons.stack, labels.kindEpisodes),
    };
    final numbers = NumberFormat.decimalPattern(labels.localeName);
    Widget value(String key, String label, int? number) => Expanded(
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              number == null ? '—' : numbers.format(number),
              key: Key('libraryStats.$type.$key'),
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 30,
                color: SealColors.textPrimary,
              ),
            ),
          ),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: SealColors.textSecondary,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.all(SealSpace.lg),
      decoration: BoxDecoration(
        color: SealColors.card,
        borderRadius: BorderRadius.circular(SealRadius.lg),
        border: Border.all(color: SealColors.divider),
      ),
      child: Column(
        spacing: SealSpace.md,
        children: [
          Row(
            spacing: SealSpace.sm,
            children: [
              Icon(icon, size: 17),
              Flexible(
                child: Text(
                  title,
                  style: FluentTheme.of(context).typography.bodyStrong,
                ),
              ),
            ],
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              value(
                'count',
                context.text('不含多个版本', 'Without multiple versions'),
                count,
              ),
              value(
                'versions',
                context.text('含多个版本', 'Including multiple versions'),
                versions,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
