import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_ce/hive.dart';
import 'package:path/path.dart' as p;

import '../../core/emby/emby_client.dart';
import '../../core/emby/models/media_source_info.dart';
import '../../core/log/app_log.dart';
import '../../core/net/proxy.dart';
import '../../core/servers/servers.dart';
import '../../core/storage/app_storage.dart';
import '../../player/playback_session.dart';
import '../beacon/beacon.dart';
import '../trakt/trakt.dart';
import 'offline_downloader.dart';
import 'offline_paths.dart';
import 'offline_record.dart';

final offlineProvider =
    NotifierProvider<OfflineManager, Map<String, OfflineRecord>>(
      OfflineManager.new,
    );

/// The library follows the same temporary private-server visibility as Home.
final visibleDownloadsProvider = Provider<Iterable<OfflineRecord>>((ref) {
  final rows = ref.watch(offlineProvider).values;
  if (ref.watch(showPrivateServersProvider)) return rows;
  final hidden = {
    for (final server in ref.watch(serversProvider))
      if (server.isPrivate) server.id,
  };
  return rows.where((row) => !row.isPrivate && !hidden.contains(row.serverId));
});

/// Private downloads revealed only on the downloads page stay out of rooms.
final roomDownloadsProvider = Provider<List<OfflineRecord>>((ref) {
  final accounts = {
    for (final account in ref.watch(visibleServersProvider))
      account.id: account,
  };
  final copies = <OfflineRecord>[];
  for (final copy in ref.watch(visibleDownloadsProvider)) {
    final account = accounts[copy.serverId];
    if (account == null ||
        copy.status != DownloadStatus.completed ||
        copy.nativeId != null &&
            account.nativeId != null &&
            copy.nativeId != account.nativeId) {
      continue;
    }
    copies.add(
      copy.nativeId == null && account.nativeId != null
          ? copy.copyWith(nativeId: account.nativeId)
          : copy,
    );
  }
  return copies;
});

/// One durable outbox entry per version, co-located with its Hive index entry.
/// Only acknowledge the revision that was actually sent.
Future<bool> sendOfflineProgress(
  EmbyClient client,
  OfflineRecord row, {
  required bool Function() current,
}) async {
  final remote = await client.getItem(row.item.id);
  if (remote.id != row.item.id || !current()) {
    throw StateError('Offline progress changed');
  }
  final last = remote.userData?.lastPlayedDate;
  if (last != null && !row.progressUpdatedAt!.isAfter(last)) return false;
  if (row.localPlayed) {
    await client.setPlayed(row.item.id, true);
  } else {
    await client.setPlaybackPosition(
      row.item.id,
      positionTicks: row.localPositionTicks,
      mediaSourceId: row.source.id,
    );
  }
  return true;
}

class OfflineManager extends Notifier<Map<String, OfflineRecord>> {
  late Box<Object?> _box;
  final _active = <String, OfflineDownloader>{};
  final _jobs = <String, Future<void>>{};
  final _initializing = <String>{};
  final _volumes = <String, String>{};
  final _removing = <String>{};
  Future<void> _writes = Future.value();
  Future<void>? _syncing;
  Timer? _retry;
  late Future<void> ready;
  late final _budget = DownloadBudget(
    () => ref.read(prefDownloadLimit.provider)
        ? ref.read(prefDownloadRate.provider).clamp(1, 1000) << 20
        : 0,
  );

  @override
  Map<String, OfflineRecord> build() {
    _box = ref.watch(stateBoxProvider);
    final rows = <String, OfflineRecord>{};
    for (final key in _box.keys.whereType<String>().where(
      (k) => k.startsWith('downloads.item.'),
    )) {
      try {
        var row = OfflineRecord.decode(_box.get(key) as String);
        if (row.key != key) continue;
        if (row.running || row.status == DownloadStatus.queued) {
          row = row.copyWith(status: DownloadStatus.paused);
        }
        rows[row.id] = row;
      } catch (e) {
        AppLog.error('Invalid offline index entry', e);
      }
    }
    ready = Future.microtask(() => _restore(rows));
    ref.listen(prefDownloadSlots.provider, (_, _) => _pump());
    ref.listen(prefCurrentServer.provider, (_, _) => sync());
    final changes = coreChanges.listen((_) {
      if (coreReady) unawaited(sync());
    });
    ref.onDispose(() {
      _retry?.cancel();
      unawaited(changes.cancel());
      for (final task in _active.values) {
        task.cancel();
      }
    });
    return rows;
  }

  // A drive can come back after startup. Always recover the full snapshot
  // before another progress write, keeping any newer revision from Hive.
  Future<OfflineRecord> _readCopy(OfflineRecord index) async {
    final copy = await (await index.load()).reconcile();
    final updated = index.progressUpdatedAt;
    if (updated == null) return copy;
    final saved = copy.progressUpdatedAt;
    if (saved == null || updated.isAfter(saved)) {
      return copy.copyWith(
        localPositionTicks: index.localPositionTicks,
        localPlayed: index.localPlayed,
        progressUpdatedAt: updated,
        syncedAt: index.syncedAt,
      );
    }
    if (saved == updated && copy.pending && !index.pending) {
      return copy.copyWith(syncedAt: index.syncedAt);
    }
    return copy;
  }

  Future<void> _restore(Map<String, OfflineRecord> rows) async {
    for (final old in rows.values) {
      if (!ref.mounted) return;
      OfflineRecord restored;
      try {
        restored = await _readCopy(old);
      } catch (e) {
        restored = old.copyWith(
          status: old.done ? DownloadStatus.missing : DownloadStatus.failed,
          error: DownloadError.disk,
        );
        AppLog.error('Cannot read download manifest', e);
      }
      if (ref.mounted && identical(state[old.id], old)) _publish(restored);
    }
    if (ref.mounted) unawaited(sync());
  }

  void _publish(OfflineRecord row) {
    if (!ref.mounted) return;
    state = {...state, row.id: row};
    unawaited(
      _box
          .put(row.key, jsonEncode(row.toJson(index: true)))
          .catchError(
            (Object e) => AppLog.error('Download index write failed', e),
          ),
    );
  }

  Future<void> _save(OfflineRecord row) {
    _publish(row);
    _writes = _writes.then((_) => row.save()).catchError((Object e) {
      AppLog.error('Download manifest write failed', e);
      if (ref.mounted && !row.done && identical(state[row.id], row)) {
        _publish(
          row.copyWith(
            status: DownloadStatus.failed,
            error: DownloadError.disk,
          ),
        );
      }
    });
    return _writes;
  }

  Future<void> enqueue(OfflineRecord row) async {
    await ready;
    if (!ref.mounted ||
        state.containsKey(row.id) ||
        _removing.contains(row.id)) {
      return;
    }
    _initializing.add(row.id);
    try {
      await _save(row);
    } finally {
      _initializing.remove(row.id);
    }
    _pump();
  }

  Iterable<OfflineRecord> roomCopies(String accountId) => ref.mounted
      ? ref.container
            .read(roomDownloadsProvider)
            .where((r) => r.serverId == accountId && !_removing.contains(r.id))
      : const [];

  bool roomAccountAvailable(String accountId, String nativeId) {
    final account = ref.mounted
        ? ref.read(savedAccountProvider(accountId))
        : null;
    return account != null &&
        (account.nativeId == null || account.nativeId == nativeId);
  }

  /// Automatic matches stay within one explicitly selected account. A manual
  /// choice may differ in version, but still has to belong to the same item.
  Future<OfflineRecord?> roomDownload(
    String accountId, {
    required Json? media,
    OfflineRecord? selected,
  }) async {
    await ready;
    bool current(OfflineRecord row) => roomCopies(accountId).any(
      (r) => r.id == row.id && r.createdAt == row.createdAt && r.dir == row.dir,
    );
    var candidate = selected;
    if (candidate == null) {
      if (media == null) return null;
      candidate = roomCopies(accountId)
          .where(
            (r) =>
                r.item.id == media['itemId'] &&
                r.source.id == media['mediaSourceId'] &&
                (r.nativeId == null || r.nativeId == media['serverId']),
          )
          .firstOrNull;
      if (candidate == null) return null;
    } else if (!current(candidate)) {
      throw const BeaconError('offline_missing');
    }
    final copy = await _identify(candidate);
    if (media != null && !copy.sameRoomItem(media)) {
      throw const BeaconError('wrong_server');
    }
    if (media != null && !copy.sameRoomVersion(media)) {
      if (selected == null) return null;
      // The primary action was rendered as an exact match. A refreshed
      // manifest must not silently turn it into a different cut.
      if (selected.sameRoomVersion(media)) {
        throw const BeaconError('stale_media');
      }
    }
    if (!await copy.readable()) {
      if (selected == null) return null;
      throw const BeaconError('offline_missing');
    }
    if (!current(copy)) throw const BeaconError('stale_media');
    return copy;
  }

  /// Only an explicit room action can upgrade a legacy record. The account key
  /// and download key never change, even if the server now offers another cut.
  Future<OfflineRecord> _identify(OfflineRecord row) async {
    OfflineRecord current() {
      final copy = ref.mounted ? state[row.id] : null;
      if (copy == null ||
          copy.createdAt != row.createdAt ||
          copy.status != DownloadStatus.completed ||
          _removing.contains(row.id)) {
        throw const BeaconError('offline_missing');
      }
      return copy;
    }

    final copy = current();
    final account = ref.read(savedAccountProvider(copy.serverId));
    if (account == null ||
        copy.nativeId != null &&
            account.nativeId != null &&
            copy.nativeId != account.nativeId) {
      throw const BeaconError('wrong_server');
    }
    var native = copy.nativeId ?? account.nativeId;
    var ticks = copy.runTimeTicks;
    try {
      if (native == null || ticks <= 0) {
        final lease = ref.container.listen(
          accountClientProvider(account.id),
          (_, _) {},
        );
        try {
          final client = lease.read();
          if (client == null ||
              !client.credentials.isAuthenticated ||
              client.credentials.userId != account.userId) {
            throw const BeaconError('offline_identity');
          }
          if (native == null) {
            native = await nativeServerId(client, null);
            final user = await client.validateCredentials();
            if (user.id != account.userId ||
                (user.serverId ?? native) != native) {
              throw const BeaconError('wrong_server');
            }
          }
          final media = embyMedia(native, copy.item.id, copy.source.id);
          final version = await matchEmby(client, native, media);
          if (!ref.mounted || !identical(lease.read(), client)) {
            throw const BeaconError('stale_media');
          }
          if (ticks <= 0) ticks = version.runTimeTicks ?? 0;
        } finally {
          lease.close();
        }
      }
      embyMedia(native, copy.item.id, copy.source.id);
      if (copy.item.type == 'TvChannel' || ticks <= 0) {
        throw const BeaconError('offline_identity');
      }
    } on Object {
      throw const BeaconError('offline_identity');
    }
    // Preserve progress written while identity checks were in flight.
    final latest = current();
    if (latest.nativeId == native && latest.runTimeTicks == ticks) {
      return latest;
    }
    final updated = latest.copyWith(
      nativeId: native,
      source: latest.runTimeTicks > 0
          ? null
          : MediaSourceInfo.fromJson({
              ...latest.source.toJson(),
              'RunTimeTicks': ticks,
            }),
    );
    await _save(updated);
    return current();
  }

  void _pump() {
    if (!ref.mounted) return;
    final slots = ref.read(prefDownloadSlots.provider).clamp(1, 3);
    for (final row in state.values) {
      if (_jobs.length >= slots) break;
      if (row.status != DownloadStatus.queued ||
          _jobs.containsKey(row.id) ||
          _initializing.contains(row.id) ||
          _removing.contains(row.id)) {
        continue;
      }
      _jobs[row.id] = _run(row).whenComplete(() {
        _jobs.remove(row.id);
        _active.remove(row.id);
        _volumes.remove(row.id);
        if (ref.mounted) {
          ref.invalidate(freeSpaceProvider);
          _pump();
        }
      });
    }
  }

  Future<DiskSpace> _spaceFor(String id, String directory) async {
    final disk = await ref.read(diskProbeProvider)(directory);
    final volume = (disk.volume ?? p.rootPrefix(directory)).toLowerCase();
    _volumes[id] = volume;
    var free = disk.free;
    // Each simultaneous transfer must leave space for the unfilled portion of
    // its peers. The OS has already accounted for the part files on disk.
    for (final entry in _active.entries) {
      if (entry.key == id || _volumes[entry.key] != volume) continue;
      final peer = entry.value.record;
      if (peer.expectedBytes > peer.bytes) {
        free -= peer.expectedBytes - peer.bytes;
      }
    }
    return DiskSpace(free, fat32: disk.fat32, volume: volume);
  }

  Future<void> _run(OfflineRecord row) async {
    final lease = ref.container.listen(
      accountClientProvider(row.serverId),
      (_, _) => _active[row.id]?.reconnect(),
    );
    try {
      final task = OfflineDownloader(
        () => (
          client: lease.read() ?? (throw DownloadError.source),
          strmDirect:
              ref.read(savedAccountProvider(row.serverId))?.strmDirect ?? false,
        ),
        row,
        disk: (dir) => _spaceFor(row.id, dir),
        budget: _budget,
        onChange: (next) {
          if (!ref.mounted) return;
          if (next.status != state[next.id]?.status) {
            _publish(next);
          } else {
            state = {...state, next.id: next};
          }
        },
      );
      _active[row.id] = task;
      final result = await task.run();
      if (ref.mounted) await _save(result);
    } catch (e) {
      AppLog.error('Offline download failed', e);
      final error = e is DownloadError
          ? e
          : e is FileSystemException
          ? DownloadError.disk
          : DownloadError.network;
      if (ref.mounted) {
        await _save(
          (state[row.id] ?? row).copyWith(
            status: DownloadStatus.failed,
            error: error,
          ),
        );
      }
    } finally {
      lease.close();
    }
  }

  Future<void> pause(String id) async {
    // Index entries start paused. Cancel live transfers immediately, before
    // a free slot can start the next queued item during pauseAll().
    final row = state[id];
    if (row == null) return;
    final task = _active[id];
    if (task != null) {
      task.cancel();
    } else if (row.status == DownloadStatus.queued) {
      await _save(row.copyWith(status: DownloadStatus.paused));
    }
    await _jobs[id];
  }

  Future<void> pauseAll() async {
    await Future.wait(state.keys.map(pause));
    await _writes;
    await _box.flush();
  }

  Future<void> resume(String id) async {
    await ready;
    if (!ref.mounted) return;
    final row = state[id];
    if (row == null || row.done || row.running || _removing.contains(id)) {
      return;
    }
    _publish(row.copyWith(status: DownloadStatus.queued));
    _pump();
  }

  Future<void> resumeAll(Iterable<OfflineRecord> rows) async {
    await Future.wait(rows.map((row) => resume(row.id)));
  }

  Future<void> remove(String id, {OfflineRecord? confirmed}) async {
    // Re-downloads reuse the ID. Only unfinished states share a cancel action.
    bool matches(OfflineRecord row) =>
        confirmed == null ||
        (row.id == confirmed.id &&
            row.createdAt == confirmed.createdAt &&
            row.dir == confirmed.dir &&
            (row.status == confirmed.status || (!row.done && !confirmed.done)));

    if (confirmed != null) await ready;
    if (!ref.mounted) return;
    final current = state[id];
    if (current == null || !matches(current) || !_removing.add(id)) return;
    try {
      await pause(id);
      await _writes;
      final row = state[id];
      if (row == null || !matches(row)) return;
      if (PlaybackSession.active?.downloadId == id) throw DownloadError.busy;
      if (row.status != DownloadStatus.missing) {
        final folder = Directory(row.dir);
        if (await folder.exists()) {
          if (await FileSystemEntity.isLink(row.dir) ||
              !p.basename(row.dir).endsWith('_$id')) {
            throw DownloadError.disk;
          }
          await folder.delete(recursive: true);
        }
      }
      await _box.delete(row.key);
      state = {...state}..remove(id);
      ref.invalidate(freeSpaceProvider);
    } finally {
      _removing.remove(id);
    }
  }

  Future<void> checkFiles() async {
    await ready;
    for (final row in state.values.where((r) => r.done)) {
      if (!ref.mounted) return;
      var checked = row.copyWith(status: DownloadStatus.missing);
      try {
        if (await row.manifest.exists()) {
          checked = row.status == DownloadStatus.missing
              ? await _readCopy(row)
              : await row.reconcile();
        }
      } catch (error) {
        AppLog.error('Cannot check local video', error);
      }
      if (ref.mounted &&
          identical(row, state[row.id]) &&
          checked.status != row.status) {
        _publish(checked);
      }
    }
  }

  Future<void> progress(String id, int ticks, bool played) async {
    await ready;
    if (!ref.mounted) return;
    final row = state[id];
    if (row == null || _removing.contains(id)) return;
    final next = row.copyWith(
      localPositionTicks: ticks,
      localPlayed: played,
      progressUpdatedAt: DateTime.now().toUtc(),
    );
    if (row.status == DownloadStatus.missing) {
      _publish(next);
    } else {
      await _save(next);
    }
    _schedule();
  }

  void _schedule() {
    if (!ref.mounted || _retry != null || !state.values.any((r) => r.pending)) {
      return;
    }
    _retry = Timer(const Duration(minutes: 1), () {
      _retry = null;
      unawaited(sync());
    });
  }

  Future<void> sync() => _syncing ??= _flush().whenComplete(() {
    _syncing = null;
    _schedule();
  });
  Future<void> _flush() async {
    await ready;
    if (!ref.mounted || !coreReady) return;
    final queue = state.values.where((r) => r.pending).toList()
      ..sort((a, b) => b.progressUpdatedAt!.compareTo(a.progressUpdatedAt!));
    final seen = <(String, String)>{};
    for (final row in queue) {
      if (!ref.mounted || !coreReady) return;
      if (!seen.add((row.serverId, row.item.id)) ||
          !identical(state[row.id], row)) {
        continue;
      }
      final lease = ref.container.listen(
        accountClientProvider(row.serverId),
        (_, _) {},
      );
      try {
        final client = lease.read();
        if (client == null) continue;
        final sent = await sendOfflineProgress(
          client,
          row,
          current: () =>
              ref.mounted &&
              identical(lease.read(), client) &&
              identical(state[row.id], row) &&
              !_removing.contains(row.id),
        );
        if (!ref.mounted) return;
        if (sent && row.localPlayed) {
          await Future.wait([
            for (final service in historyServices)
              ref
                  .read(service.provider.notifier)
                  .watched(
                    row.item,
                    source: client,
                    watchedAt: row.progressUpdatedAt,
                  ),
          ]);
        }
        for (final entry in queue.where(
          (r) => r.serverId == row.serverId && r.item.id == row.item.id,
        )) {
          if (!ref.mounted) return;
          if (identical(state[entry.id], entry) &&
              !_removing.contains(entry.id)) {
            final updated = entry.copyWith(syncedAt: DateTime.now().toUtc());
            if (entry.status == DownloadStatus.missing) {
              _publish(updated);
            } else {
              await _save(updated);
            }
          }
        }
      } catch (e) {
        AppLog.error('Offline progress sync deferred', e);
      } finally {
        lease.close();
      }
    }
  }
}
