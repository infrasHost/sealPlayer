import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer2/core/servers/servers.dart';

Server _server({bool proxyPrivate = false}) => Server(
  id: 's1:u1',
  name: 'Home',
  username: 'me',
  userId: 'u1',
  routes: const [ServerRoute(name: '', url: 'http://192.168.1.2:8096')],
  proxyPrivate: proxyPrivate,
);

void main() {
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
