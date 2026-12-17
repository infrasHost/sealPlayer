import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../emby/models/base_item.dart';
import '../emby/ticks.dart';
import '../log/app_log.dart';
import '../servers/servers.dart';
import 'app_storage.dart';

String _digest(String id) => sha256.convert(utf8.encode(id)).toString();
String watchHistoryPrefix(String accountId) =>
    'watchHistory.${_digest(accountId)}.';

final watchHistoryProvider =
    NotifierProvider<WatchHistory, Map<String, List<BaseItem>>>(
      WatchHistory.new,
    );

final accountHistoryProvider = Provider.autoDispose
    .family<List<BaseItem>, String>((ref, accountId) {
      final prefix = watchHistoryPrefix(accountId);
      return ref.watch(
        watchHistoryProvider.select(
          (rows) => rows[prefix] ?? const <BaseItem>[],
        ),
      );
    });

final lastWatchedProvider = Provider.autoDispose.family<DateTime?, String>(
  (ref, accountId) => ref
      .watch(accountHistoryProvider(accountId))
      .firstOrNull
      ?.userData
      ?.lastPlayedDate,
);

DateTime _date(BaseItem item) => item.userData!.lastPlayedDate!;
int _newestFirst(BaseItem left, BaseItem right) =>
    _date(right).compareTo(_date(left));

BaseItem _snapshot(BaseItem item, UserItemData data, int? duration) => BaseItem(
  id: item.id,
  type: item.type,
  name: item.name,
  productionYear: item.productionYear,
  seriesId: item.seriesId,
  seriesName: item.seriesName,
  seasonId: item.seasonId,
  parentIndexNumber: item.parentIndexNumber,
  indexNumber: item.indexNumber,
  imageTags: {
    'Primary': ?item.primaryImageTag,
    'Thumb': ?item.imageTags['Thumb'],
  },
  seriesPrimaryImageTag: item.seriesPrimaryImageTag,
  backdropImageTags: [?item.backdropImageTag],
  runTimeTicks: duration,
  userData: UserItemData(
    lastPlayedDate: data.lastPlayedDate!.toUtc(),
    played: data.played,
    playbackPositionTicks: data.playbackPositionTicks,
    playedPercentage: data.playedPercentage,
  ),
);

class WatchHistory extends Notifier<Map<String, List<BaseItem>>> {
  final _epochs = <String, int>{};
  Future<void> _writes = Future.value();

  @override
  Map<String, List<BaseItem>> build() {
    final box = ref.watch(stateBoxProvider);
    final rows = <String, List<BaseItem>>{};
    for (final key in box.keys.whereType<String>()) {
      if (!key.startsWith('watchHistory.')) continue;
      final raw = box.get(key);
      if (raw is! String) continue;
      try {
        final item = BaseItem.fromJson(jsonDecode(raw) as Map<String, dynamic>);
        final prefix = key.substring(0, key.lastIndexOf('.') + 1);
        if (item.userData?.lastPlayedDate == null ||
            key != '$prefix${_digest(item.id)}') {
          continue;
        }
        (rows[prefix] ??= []).add(item);
      } on Object {
        continue;
      }
    }
    for (final items in rows.values) {
      items.sort(_newestFirst);
    }
    return rows;
  }

  Future<Result> _write<Result>(Future<Result> Function() operation) {
    final write = _writes.then((_) => operation());
    _writes = write.then<void>((_) {}, onError: (Object _) {});
    return write;
  }

  Future<int> _merge(
    String accountId,
    Iterable<BaseItem> items,
    int? epoch, {
    bool local = false,
  }) => _write(() async {
    if (!ref.mounted || epoch != _epochs[accountId]) return 0;
    final prefix = watchHistoryPrefix(accountId);
    final rows = {
      for (final item in state[prefix] ?? const <BaseItem>[]) item.id: item,
    };
    final changed = <String, String>{};
    for (final item in items) {
      final old = rows[item.id];
      if (old != null) {
        final order = _date(item).compareTo(_date(old));
        if (order < 0 || order == 0 && !local) continue;
      }
      rows[item.id] = item;
      changed['$prefix${_digest(item.id)}'] = jsonEncode(item.toJson());
    }
    if (changed.isEmpty) return 0;
    await ref.read(stateBoxProvider).putAll(changed);
    if (ref.mounted) {
      state = {...state, prefix: rows.values.toList()..sort(_newestFirst)};
    }
    return changed.length;
  });

  WatchTracker track(String accountId, {Duration Function()? elapsed}) {
    final epoch = _epochs[accountId];
    return WatchTracker._(
      (item) => _merge(accountId, [item], epoch, local: true),
      elapsed,
    );
  }

  Future<int> sync(String accountId) async {
    if (ref.read(savedAccountProvider(accountId)) == null) return 0;
    final epoch = _epochs[accountId];
    final lease = ref.container.listen(
      accountClientProvider(accountId),
      (_, _) {},
    );
    try {
      final client = lease.read();
      if (client == null) throw StateError('Account unavailable');
      final recent = <String, BaseItem>{};
      const pageSize = 100;
      var start = 0;
      while (ref.mounted && epoch == _epochs[accountId]) {
        final page = await client.getItems(
          recursive: true,
          includeItemTypes: const ['Movie', 'Episode'],
          sortBy: 'DatePlayed',
          sortOrder: 'Descending',
          startIndex: start,
          limit: pageSize,
          fields: const [
            'RunTimeTicks',
            'SeriesPrimaryImageTag',
            'ProductionYear',
          ],
        );
        if (!ref.mounted ||
            epoch != _epochs[accountId] ||
            ref.read(savedAccountProvider(accountId)) == null ||
            lease.read() != client) {
          return 0;
        }
        final previous = recent.length;
        for (final item in page.items) {
          final data = item.userData;
          if (data?.lastPlayedDate == null ||
              (item.type != 'Movie' && item.type != 'Episode')) {
            continue;
          }
          final old = recent[item.id];
          if (old == null || _date(item).isAfter(_date(old))) {
            recent[item.id] = _snapshot(item, data!, item.runTimeTicks);
          }
        }
        start += page.items.length;
        if (recent.length == previous ||
            (page.totalRecordCount > 0
                ? start >= page.totalRecordCount
                : page.items.length < pageSize)) {
          break;
        }
      }
      return _merge(accountId, recent.values, epoch);
    } finally {
      lease.close();
    }
  }

  Future<void> clearAccount(String accountId) => _remove(accountId, null);
  Future<void> remove(String accountId, String itemId) =>
      _remove(accountId, itemId);

  Future<void> _remove(String accountId, String? itemId) {
    _epochs[accountId] = (_epochs[accountId] ?? 0) + 1;
    return _write(() async {
      final prefix = watchHistoryPrefix(accountId);
      final box = ref.read(stateBoxProvider);
      final rows = {...state};
      if (itemId == null) {
        await box.deleteAll(
          box.keys
              .whereType<String>()
              .where((key) => key.startsWith(prefix))
              .toList(),
        );
        rows.remove(prefix);
      } else {
        await box.delete('$prefix${_digest(itemId)}');
        rows[prefix] = [...?rows[prefix]]
          ..removeWhere((item) => item.id == itemId);
      }
      if (ref.mounted) state = rows;
    });
  }
}

class WatchTracker {
  WatchTracker._(this._save, this._elapsed);

  final Future<void> Function(BaseItem) _save;
  final Duration Function()? _elapsed;
  final _watch = Stopwatch()..start();
  static const _interval = Duration(seconds: 10);
  Duration _played = Duration.zero;
  Duration _checkpoint = _interval;
  Duration? _previous;
  BaseItem? _item;
  double _position = 0;
  double _duration = 0;
  bool _dirty = false;
  Future<void>? pending;

  void advance(BaseItem item, double position, double duration) {
    if (!position.isFinite ||
        !duration.isFinite ||
        position < 0 ||
        item.type == 'TvChannel') {
      return;
    }
    if (_item?.id != item.id) {
      suspend();
      _played = Duration.zero;
      _checkpoint = _interval;
    }
    final now = _elapsed?.call() ?? _watch.elapsed;
    final previous = _previous;
    if (previous != null && position > _position) {
      final delta = now - previous;
      if (delta <= const Duration(seconds: 2)) _played += delta;
    }
    _previous = now;
    _position = position;
    _duration = duration;
    _item = item;
    _dirty = true;
    if (_played >= _checkpoint) {
      _checkpoint = _played + _interval;
      _persist();
    }
  }

  void suspend() {
    _previous = null;
    if (_dirty) _persist();
  }

  void finish() {
    _persist(completed: true);
    _previous = null;
    _item = null;
  }

  void _persist({bool completed = false}) {
    _dirty = false;
    final item = _item;
    if (item == null || _played < _interval) return;
    final snapshot = _snapshot(
      item,
      UserItemData(
        lastPlayedDate: DateTime.now(),
        played: completed,
        playbackPositionTicks: completed ? 0 : secondsToTicks(_position),
        playedPercentage: completed
            ? 100
            : _duration > 0
            ? (_position / _duration * 100).clamp(0, 100)
            : null,
      ),
      _duration > 0 ? secondsToTicks(_duration) : item.runTimeTicks,
    );
    pending = _save(snapshot).catchError((Object error) {
      AppLog.error('could not save local watch history', error);
    });
  }
}
