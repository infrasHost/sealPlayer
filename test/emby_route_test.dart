import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer2/core/emby/emby_auth.dart';
import 'package:sealplayer2/core/emby/emby_client.dart';
import 'package:sealplayer2/core/net/network_profile.dart';
import 'package:sealplayer2/core/net/proxy.dart';
import 'package:sealplayer2/core/widgets/image_cache.dart';
import 'package:sealplayer2/features/backup/backup.dart';
import 'package:sealplayer2/player/media_relay.dart';

void main() {
  for (final route in NetworkRoute.values) {
    test('Emby keeps $route on CDN hops without sharing host exceptions', () async {
      final core = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => core.close(force: true));
      publishCore('seal:fixture@127.0.0.1:${core.port}');
      addTearDown(() => publishCore(null));
      const origin = 'http://emby.test';
      const cdn = 'http://cdn.test';
      const auth = EmbyCredentials(deviceId: 'fixture', version: 'test', token: 'fixture-token');
      final requests = <HttpRequest>[];
      core.listen((request) async {
        requests.add(request);
        final response = request.response;
        final path = request.uri.path;
        if (request.requestedUri.host == 'emby.test') {
          final resource = path.contains('/Images/')
              ? 'cover.png'
              : path.endsWith('.m3u8')
              ? 'live.m3u8?api_key=${auth.token}&sig=42'
              : 'info';
          response.statusCode = HttpStatus.found;
          response.headers.set('location', '$cdn/$resource');
        } else if (path == '/info') {
          response.headers.contentType = ContentType.json;
          response.write('{"ServerName":"Fixture"}');
        } else if (path == '/live.m3u8') {
          response.write('#EXTM3U\n#EXTINF:3,\nfragment.ts\n#EXT-X-ENDLIST\n');
        } else {
          response.write('payload');
        }
        await response.close();
      });

      final client = EmbyClient(
        serverUrl: origin,
        credentials: auth,
        proxyPrivate: true,
        routeOverride: route,
      );
      addTearDown(client.close);
      expect((await client.getPublicSystemInfo())['ServerName'], 'Fixture');
      final artwork = await EmbyImageService().get(
        client.imageUrl('show', 'Primary'),
        headers: {
          ...client.imageHeaders,
          imageServerOrigin: origin,
          imageProxyPrivate: '1',
          imageRouteOverride: client.routeOverride.name,
        },
      );
      expect(await artwork.content.transform(utf8.decoder).join(), 'payload');

      final relay = await MediaRelay.bind(
        currentCoreAuthority,
        Uri.parse(origin),
        auth,
        allowBadCert: true,
        proxyPrivate: true,
        routeOverride: route,
      );
      addTearDown(relay.close);
      await relay.prepare('$origin/master.m3u8');
      final local = HttpClient()..findProxy = (_) => 'DIRECT';
      addTearDown(() => local.close(force: true));
      Future<String> read(String url) async {
        final result = await (await local.getUrl(Uri.parse(url))).close();
        expect(result.statusCode, HttpStatus.ok);
        return result.transform(utf8.decoder).join();
      }

      final manifest = await read(relay.root);
      final fragment = manifest.split('\n').singleWhere((line) => line.startsWith(relay.address));
      expect(await read(fragment), 'payload');
      await webdavDownload(Uri.parse('$cdn/other'), '', '');
      expect(requests, hasLength(8));
      for (final request in requests) {
        final headers = request.headers;
        final own = request.requestedUri.host == 'emby.test';
        final user = request.uri.path == '/other' ? 'seal' : embyUser(route, own);
        expect(headers.value('proxy-authorization'), 'Basic ${base64Encode(utf8.encode('$user:fixture'))}');
        expect(headers.value('x-emby-token'), own ? auth.token : null);
        expect(headers.value('x-emby-authorization'), own ? auth.authorizationHeader : null);
        expect(headers.value(imageRouteOverride), isNull);
        expect(headers.value(imageProxyPrivate), isNull);
        if (request.uri.path == '/live.m3u8') {
          expect(request.uri.query, 'sig=42');
        }
      }
    });
  }
}
