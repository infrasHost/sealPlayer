/// Persists a small list of previously-used Emby servers/accounts so the login
/// screen can offer one-tap reconnect. Stored as JSON next to the device id in
/// the app support directory. Passwords are NOT stored — only server URL,
/// username and a display timestamp.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// One remembered server/account pairing.
class ServerEntry {
  const ServerEntry({
    required this.serverUrl,
    required this.username,
    this.lastUsed,
  });

  final String serverUrl;
  final String username;
  final DateTime? lastUsed;

  /// Identity for de-duplication: one entry per (server, user).
  String get key => '$serverUrl|$username';

  Map<String, dynamic> toJson() => {
        'serverUrl': serverUrl,
        'username': username,
        'lastUsed': lastUsed?.toIso8601String(),
      };

  factory ServerEntry.fromJson(Map<String, dynamic> json) => ServerEntry(
        serverUrl: (json['serverUrl'] as String?) ?? '',
        username: (json['username'] as String?) ?? '',
        lastUsed: json['lastUsed'] is String
            ? DateTime.tryParse(json['lastUsed'] as String)
            : null,
      );
}

/// Loads and saves the login history JSON file.
class ServerHistory {
  ServerHistory._(this._file);

  final File _file;
  static const _maxEntries = 8;

  /// Opens (or prepares) the history file in the app support directory.
  static Future<ServerHistory> open() async {
    final dir = await getApplicationSupportDirectory();
    return ServerHistory._(File(p.join(dir.path, 'servers.json')));
  }

  /// Reads the stored entries, most-recently-used first. Returns empty on any
  /// read/parse error (a corrupt file must never block login).
  Future<List<ServerEntry>> load() async {
    try {
      if (!await _file.exists()) return const [];
      final raw = await _file.readAsString();
      if (raw.trim().isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final entries = decoded
          .whereType<Map<String, dynamic>>()
          .map((e) => ServerEntry.fromJson(e.cast<String, dynamic>()))
          .where((e) => e.serverUrl.isNotEmpty)
          .toList();
      entries.sort((a, b) =>
          (b.lastUsed ?? DateTime(0)).compareTo(a.lastUsed ?? DateTime(0)));
      return entries;
    } catch (_) {
      return const [];
    }
  }

  /// Records a successful login, moving it to the front and trimming the list.
  Future<void> record(String serverUrl, String username) async {
    final entries = List<ServerEntry>.from(await load());
    final entry = ServerEntry(
      serverUrl: serverUrl,
      username: username,
      lastUsed: DateTime.now(),
    );
    entries.removeWhere((e) => e.key == entry.key);
    entries.insert(0, entry);
    if (entries.length > _maxEntries) {
      entries.removeRange(_maxEntries, entries.length);
    }
    await _save(entries);
  }

  /// Removes one remembered entry.
  Future<void> remove(ServerEntry entry) async {
    final entries = List<ServerEntry>.from(await load())
      ..removeWhere((e) => e.key == entry.key);
    await _save(entries);
  }

  Future<void> _save(List<ServerEntry> entries) async {
    try {
      await _file.writeAsString(
        jsonEncode(entries.map((e) => e.toJson()).toList()),
        flush: true,
      );
    } catch (_) {
      // Non-fatal: history is a convenience, not required state.
    }
  }
}
