import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer2/core/net/network_profile.dart';
import 'package:sealplayer2/core/servers/servers.dart';
import 'package:sealplayer2/features/backup/backup.dart';

Server _server({bool proxyPrivate = false}) => Server(
  id: 's1:u1',
  name: 'Home',
  username: 'me',
  userId: 'u1',
  routes: const [ServerRoute(name: '', url: 'http://192.168.1.2:8096')],
  proxyPrivate: proxyPrivate,
);

void main() {
  test('legacy servers inherit and saved overrides survive backup and edits', () {
    final legacy = _server().toJson()..remove('routeOverride');
    expect(Server.fromJson(legacy).routeOverride, NetworkRoute.inherit);
    for (final route in NetworkRoute.values) {
      final saved = _server(proxyPrivate: true).copyWith(routeOverride: route);
      final restored = decodeBackup(encodeBackup({
        'format': 'sealplayer2-backup',
        'version': 1,
        'servers': [saved.toJson()],
      }));
      final server = Server.fromJson((restored['servers'] as List).single);
      expect(server.copyWith(alias: 'New').routeOverride, route);
      expect(server.proxyPrivate, isTrue);
    }
  });

  test('unknown server override cannot silently change the restored exit', () {
    final bytes = encodeBackup({
      'format': 'sealplayer2-backup',
      'version': 1,
      'servers': [
        {..._server().toJson(), 'routeOverride': 'invalid'},
      ],
    });
    expect(() => decodeBackup(bytes), throwsA(isA<BackupException>()));
  });

  test(
    'proxyPrivate defaults to false, including for saved JSON without it',
    () {
      expect(_server().proxyPrivate, isFalse);
      final json = Map<String, dynamic>.from(_server().toJson())
        ..remove('proxyPrivate');
      expect(Server.fromJson(json).proxyPrivate, isFalse);
    },
  );

  test('proxyPrivate survives JSON and copyWith', () {
    final saved = _server(proxyPrivate: true);
    expect(
      Server.fromJson(Map<String, dynamic>.from(saved.toJson())).proxyPrivate,
      isTrue,
    );
    expect(saved.copyWith(name: 'Renamed').proxyPrivate, isTrue);
    expect(saved.copyWith(proxyPrivate: false).proxyPrivate, isFalse);
  });
}
