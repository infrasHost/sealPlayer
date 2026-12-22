// Phase 5 logic: proxy choice, live stream address, Trakt entries, backup files, WebDAV address.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/core/emby/emby_client.dart';
import 'package:sealplayer2/core/emby/models/base_item.dart';
import 'package:sealplayer2/core/emby/models/enums.dart';
import 'package:sealplayer2/core/emby/models/media_source_info.dart';
import 'package:sealplayer2/core/net/proxy.dart';
import 'package:sealplayer2/core/storage/app_storage.dart';
import 'package:sealplayer2/core/storage/secret.dart';
import 'package:sealplayer2/features/backup/backup.dart';
import 'package:sealplayer2/features/live/live_page.dart';
import 'package:sealplayer2/features/trakt/trakt.dart';

import 'support/fake_emby.dart';

/// An empty settings box in a directory of its own, removed after the test.
Future<Box<Object?>> tempState() async {
  final directory = Directory.systemTemp.createTempSync('seal_test');
  Hive.init(directory.path);
  final state = await Hive.openBox<Object?>('state');
  addTearDown(() async {
    await state.close();
    directory.deleteSync(recursive: true);
  });
  return state;
}

void main() {
  group('proxy', () {
    test('a typed address becomes host:port, with the sign-in kept', () {
      expect(parseProxyAddress(' 127.0.0.1:7890 '), '127.0.0.1:7890');
      expect(parseProxyAddress('http://proxy.lan:3128/'), 'proxy.lan:3128');
      expect(parseProxyAddress('user:pass@10.0.0.2:8080'), 'user:pass@10.0.0.2:8080');
      expect(parseProxyAddress('proxy.lan'), 'proxy.lan:80');
      expect(parseProxyAddress('socks5://127.0.0.1:1080'), isNull);
      expect(parseProxyAddress(''), isNull);
    });

    test('the Windows setting is followed per scheme, with its bypass list', () {
      final https = Uri.parse('https://emby.example.com/x');
      expect(systemProxyFor(https, '127.0.0.1:7890', ''), '127.0.0.1:7890');
      expect(systemProxyFor(https, 'http=10.0.0.1:80;https=10.0.0.2:443', ''), '10.0.0.2:443');
      expect(systemProxyFor(https, 'socks=127.0.0.1:1080', ''), isNull);
      expect(systemProxyFor(https, '127.0.0.1:7890', 'localhost;*.example.com'), isNull);
      expect(systemProxyFor(Uri.parse('http://nas/x'), '127.0.0.1:7890', '<local>'), isNull);
      expect(systemProxyFor(Uri.parse('http://nas.lan/x'), '127.0.0.1:7890', '<local>'), '127.0.0.1:7890');
    });

    test('each kind of traffic follows its own switch', () {
      final url = Uri.parse('https://api.trakt.tv/sync/history');
      ProxyConfig config({String mode = 'manual', bool emby = true, bool others = true}) =>
          (mode: mode, address: '127.0.0.1:7890', emby: emby, others: others);
      ({String server, String bypass})? system() => (server: '10.0.0.1:8080', bypass: '');
      ({String server, String bypass})? noSystem() => null;

      expect(proxyFor(url, config(), emby: false, system: noSystem), '127.0.0.1:7890');
      expect(proxyFor(url, config(others: false), emby: false, system: noSystem), isNull);
      expect(proxyFor(url, config(others: false), emby: true, system: noSystem), '127.0.0.1:7890');
      expect(proxyFor(url, config(emby: false), emby: true, system: noSystem), isNull);
      expect(proxyFor(url, config(mode: 'direct'), emby: false, system: system), isNull);
      expect(proxyFor(url, config(mode: 'system'), emby: false, system: system), '10.0.0.1:8080');
      expect(proxyFor(url, config(mode: 'system'), emby: false, system: noSystem), isNull);
      for (final local in ['http://127.0.0.1:8096/emby', 'http://localhost:5244/dav', 'http://[::1]:8096/']) {
        expect(proxyFor(Uri.parse(local), config(), emby: false, system: noSystem), isNull, reason: local);
      }
    });

    test('an Emby client owns its origin, not every service on the host', () {
      final client = stubClient(StubHttpAdapter((_) => emptyItems()), server: 'https://Emby.Home.example:8920/emby');
      addTearDown(client.close);
      final origin = Uri.parse(client.serverUrl);
      expect(sameHttpOrigin(origin, origin.resolve('/Items')), isTrue);
      expect(sameHttpOrigin(origin, origin.replace(port: 443)), isFalse);
      expect(sameHttpOrigin(origin, origin.replace(scheme: 'http')), isFalse);
    });
  });

  test('certificate exceptions are opt-in per client and HTTPS origin', () {
    final strict = stubClient(StubHttpAdapter((_) => emptyItems()), server: 'https://emby.example.com');
    final allowed = EmbyClient(serverUrl: strict.serverUrl, credentials: strict.credentials, ignoreCertificateErrors: true);
    addTearDown(allowed.close);
    expect(strict.allowsUntrustedCertificate('https://emby.example.com/stream'), isFalse);
    expect(allowed.allowsUntrustedCertificate('https://emby.example.com:443/stream'), isTrue);
    for (final url in ['https://emby.example.com:8920', 'https://tv.example.org', 'http://emby.example.com']) {
      expect(allowed.allowsUntrustedCertificate(url), isFalse);
    }
  });

  test('a refused certificate is told apart from a server that cannot be reached', () async {
    Future<EmbyApiException> failure(Object cause) async {
      try {
        await stubClient(StubHttpAdapter((request) => throw cause)).getPublicSystemInfo();
      } on EmbyApiException catch (error) {
        return error;
      }
      fail('the request went through');
    }

    const refused = 'Handshake error in client (OS Error: CERTIFICATE_VERIFY_FAILED: self signed certificate)';
    expect((await failure(const HandshakeException(refused))).badCertificate, isTrue);
    expect((await failure(const HandshakeException('WRONG_VERSION_NUMBER'))).badCertificate, isFalse);
    expect((await failure(const SocketException('no route to host'))).badCertificate, isFalse);
  });

  group('live stream', () {
    final client = stubClient(StubHttpAdapter((_) => emptyItems()));
    final iptv = MediaSourceInfo(
      id: 'source-1',
      protocol: MediaProtocol.http,
      path: 'http://iptv.example/ch1.m3u8',
      directStreamUrl: '/Videos/ch1/stream.ts?MediaSourceId=source-1',
      transcodingUrl: '/Videos/ch1/master.m3u8?api_key=abc',
    );

    test('the direct switch picks the channel\'s own address', () {
      final stream = client.liveStream('ch1', iptv, direct: true);
      expect(stream.url, 'http://iptv.example/ch1.m3u8');
      expect(stream.method, PlayMethod.directPlay);
    });

    test('without the switch the stream comes through the server, with the token added once', () {
      final stream = client.liveStream('ch1', iptv, direct: false);
      expect(stream.url, 'http://example.test/Videos/ch1/stream.ts?MediaSourceId=source-1&api_key=token-1');
      expect(stream.method, PlayMethod.directStream);
    });

    test('a channel the server can only convert uses the transcode address as given', () {
      final source = MediaSourceInfo(id: 'source-1', transcodingUrl: '/Videos/ch1/master.m3u8?api_key=abc');
      final stream = client.liveStream('ch1', source, direct: true);
      expect(stream.url, 'http://example.test/Videos/ch1/master.m3u8?api_key=abc');
      expect(stream.method, PlayMethod.transcode);
    });

    test('the progress of the programme on air stays between 0 and 1', () {
      final start = DateTime.utc(2026, 1, 1, 20), end = DateTime.utc(2026, 1, 1, 21);
      expect(programmeProgress(start, end, DateTime.utc(2026, 1, 1, 20, 15)), 0.25);
      expect(programmeProgress(start, end, DateTime.utc(2026, 1, 1, 22)), 1);
      expect(programmeProgress(start, end, DateTime.utc(2026, 1, 1, 19)), 0);
      expect(programmeProgress(null, end, start), 0);
      expect(programmeProgress(end, start, start), 0);
    });
  });

  group('trakt', () {
    final at = DateTime.utc(2026, 11, 28, 12, 30, 45, 123);
    BaseItem item(Map<String, Object?> json) => BaseItem.fromJson({'Id': 'i', 'Name': 'n', ...json});

    test('provider ids are read whatever their spelling', () {
      expect(
        traktIds({'Imdb': 'tt0111161', 'TheMovieDb': '278', 'TVDB': '81189', 'Other': 'x', 'Tmdb': 'bad'}),
        {'imdb': 'tt0111161', 'tmdb': 278, 'tvdb': 81189},
      );
      expect(traktIds({'IMDB': ''}), isEmpty);
    });

    test('a movie and an episode with ids go to their own lists', () {
      final movie = traktEntry(item({'Type': 'Movie', 'ProviderIds': {'Imdb': 'tt1'}}), at)!;
      expect(movie.kind, 'movies');
      expect(movie.entry, {
        'ids': {'imdb': 'tt1'},
        'watched_at': '2026-11-28T12:30:45.000Z',
      });
      final episode = traktEntry(item({'Type': 'Episode', 'ProviderIds': {'Tvdb': '5'}}), at)!;
      expect(episode.kind, 'episodes');
      expect(traktEntry(item({'Type': 'Series', 'ProviderIds': {'Tmdb': '9'}}), at)!.kind, 'shows');
    });

    test('an episode without ids is found through its show', () {
      final episode = item({'Type': 'Episode', 'ParentIndexNumber': 2, 'IndexNumber': 7});
      expect(traktEntry(episode, at), isNull);
      final series = item({'Type': 'Series', 'ProviderIds': {'Tvdb': '81189'}});
      final entry = traktEntry(episode, at, series: series)!;
      expect(entry.kind, 'shows');
      expect(entry.entry, {
        'ids': {'tvdb': 81189},
        'seasons': [
          {
            'number': 2,
            'episodes': [
              {'number': 7, 'watched_at': '2026-11-28T12:30:45.000Z'},
            ],
          },
        ],
      });
    });

    test('what Trakt cannot identify is left out', () {
      expect(traktEntry(item({'Type': 'Movie'}), at), isNull);
      expect(traktEntry(item({'Type': 'TvChannel', 'ProviderIds': {'Imdb': 'tt1'}}), at), isNull);
      expect(traktEntry(item({'Type': 'Episode'}), at, series: item({'Type': 'Series'})), isNull);
    });

    test('the queue becomes one request body, grouped by list', () {
      final body = traktHistoryBody([
        {'kind': 'movies', 'entry': {'ids': {'imdb': 'tt1'}}},
        {'kind': 'episodes', 'entry': {'ids': {'tvdb': 5}}},
        {'kind': 'movies', 'entry': {'ids': {'imdb': 'tt2'}}},
      ]);
      expect(jsonDecode(jsonEncode(body)), {
        'movies': [
          {'ids': {'imdb': 'tt1'}},
          {'ids': {'imdb': 'tt2'}},
        ],
        'episodes': [
          {'ids': {'tvdb': 5}},
        ],
      });
    });

    /// A signed-in notifier whose requests [adapter] answers in Trakt's place.
    Future<ProviderContainer> signedIn(StubHttpAdapter adapter) async {
      final state = await tempState();
      FlutterSecureStorage.setMockInitialValues({});
      final container = ProviderContainer(overrides: [
        stateBoxProvider.overrideWithValue(state),
        initialSecretsProvider.overrideWithValue({
          'secret.trakt.clientId': 'client',
          'secret.trakt.token': jsonEncode({
            'access': 'old',
            'refresh': 'r1',
            'expires': DateTime.now().add(const Duration(days: 30)).millisecondsSinceEpoch,
            'username': 'me',
          }),
        }),
      ]);
      addTearDown(container.dispose);
      container.read(traktDioProvider).httpClientAdapter = adapter;
      return container;
    }

    BaseItem movie(String imdb) => item({'Type': 'Movie', 'ProviderIds': {'Imdb': imdb}});
    List<Object?> movies(RequestOptions request) => (request.data as Map)['movies'] as List<Object?>;

    /// A signed-out notifier whose requests [adapter] answers in Trakt's place.
    Future<ProviderContainer> signedOut(StubHttpAdapter adapter) async {
      final state = await tempState();
      FlutterSecureStorage.setMockInitialValues({});
      final container = ProviderContainer(overrides: [
        stateBoxProvider.overrideWithValue(state),
        initialSecretsProvider.overrideWithValue({'secret.trakt.clientId': 'client'}),
      ]);
      addTearDown(container.dispose);
      container.read(traktDioProvider).httpClientAdapter = adapter;
      return container;
    }

    test('Simkl only exchanges a code from its own issuer', () {
      for (final issuer in [null, 'https://simkl.com.invalid', 'https://simkl.com']) {
        final uri = Uri(queryParameters: {'state': 'state', 'code': 'value', 'iss': ?issuer});
        final reply = parseCallback(uri, 'state', service: simkl);
        expect(reply.code, issuer == 'https://simkl.com' ? 'value' : null);
      }
    });

    for (final service in [simkl, weTrakr]) {
      final sim = service == simkl;
      final key = service.key;
      final clientId = sim ? simklClientId : 'test-build';
      final profilePath = sim ? '/users/settings' : '/account/settings';
      final tokenPath = sim ? '/oauth2/token' : '/oauth/token';
      final result = {'access_token': 'access', 'refresh_token': 'initial', 'expires_in': 604800};
      final profile = sim
          ? {
              'user': {'name': 'Alice'},
            }
          : {
              'info': {'username': 'Alice'},
            };

      Future<ProviderContainer> setup(StubHttpAdapter adapter) async {
        final box = await tempState();
        FlutterSecureStorage.setMockInitialValues({});
        final c = ProviderContainer(
          overrides: [stateBoxProvider.overrideWithValue(box), weTrakr.buildId.overrideWithValue('test-build')],
        );
        addTearDown(c.dispose);
        c.read(service.http).httpClientAdapter = adapter;
        return c;
      }

      test('$key PKCE verifies state, sends S256 and reads the account', () async {
        final adapter = StubHttpAdapter((req) => req.uri.path == profilePath ? profile : result);
        final c = await setup(adapter);
        late Uri consent;
        final signedIn = await c
            .read(service.provider.notifier)
            .signInWithBrowser(
              port: 0,
              open: (uri) async {
                consent = uri;
                final query = uri.queryParameters;
                final redirect = Uri.parse(query['redirect_uri']!);
                unawaited(() async {
                  final http = HttpClient();
                  final req = await http.getUrl(
                    redirect.replace(
                      queryParameters: {
                        'state': query['state'],
                        'code': 'test',
                        if (sim) 'iss': 'https://simkl.com',
                      },
                    ),
                  );
                  await (await req.close()).drain<void>();
                  http.close();
                }());
              },
            );
        expect(service.port, sim ? 45874 : 45875);
        expect(
          consent.origin + consent.path,
          sim ? 'https://simkl.com/oauth2/authorize' : 'https://api.wetrakr.com/oauth/authorize',
        );
        final query = consent.queryParameters;
        expect(query['client_id'], clientId);
        if (sim) expect(query['scope'], 'media:read media:write');
        expect(query['code_challenge_method'], 'S256');
        final exchange = adapter.requests.first;
        expect(exchange.uri.path, tokenPath);
        if (sim) {
          final profileRequest = adapter.requests.last;
          expect(profileRequest.queryParameters['app-name'], 'sealplayer');
          expect(profileRequest.queryParameters['app-version'], isNotEmpty);
        }
        final body = exchange.data as Map;
        expect(body.containsKey('client_secret'), isFalse);
        expect(codeChallenge(body['code_verifier'] as String), query['code_challenge']);
        expect(signedIn, TraktSignIn.done);
        expect(c.read(service.provider).username, 'Alice');
      });

      test('$key device approval, rotated refresh, retry, movie and episode history, sign-out', () async {
        var polls = 0;
        var reports = 0;
        final adapter = StubHttpAdapter((req) {
          final path = req.uri.path;
          if (path == profilePath) return profile;
          if (path == (sim ? '/oauth2/device' : '/oauth/device/code')) {
            return {
              'device_code': 'private',
              'user_code': 'visible',
              'verification_url': 'https://wetrakr.com/activate',
              'interval': 0,
              'expires_in': 30,
            };
          }
          if (path.startsWith('/oauth') && (req.data as Map)['refresh_token'] == 'initial') {
            return {'access_token': 'fresh', if (!sim) 'new_refresh_token': 'rotated'};
          }
          if (path == (sim ? '/oauth2/token' : '/oauth/device/token')) {
            if (++polls == 1) return (400, {'error': 'authorization_pending'});
            return result;
          }
          if (path == '/media/external/imdb/tt1') return {'id': 123, 'type': 'movie'};
          if (path == '/media/external/tmdb/99') return {'id': 456, 'type': 'show'};
          if (path == (sim ? '/sync/history' : '/scrobble/stop')) {
            if (++reports == 1) return (401, {});
            if (reports == 2) return (503, {});
            return (201, {});
          }
          return {};
        });
        final c = await setup(adapter);
        final n = c.read(service.provider.notifier);
        final code = await n.requestCode();
        expect(code.userCode, 'visible');
        if (sim) expect(code.url, 'https://simkl.com/pin');
        expect(await n.waitForApproval(code, cancelled: () => false), TraktSignIn.done);
        final poll = adapter.requests[1];
        expect(poll.data[sim ? 'device_code' : 'code'], 'private');
        if (sim) {
          expect(poll.data['grant_type'], 'urn:ietf:params:oauth:grant-type:device_code');
          expect(poll.contentType, Headers.formUrlEncodedContentType);
        }
        await n.watched(movie('tt1'));
        expect(c.read(service.provider).pending, 1);
        expect(isSetting('$key.queue'), isFalse);
        expect(c.read(traktProvider).pending, 0);
        expect(jsonDecode(c.read(service.token.provider))['refresh'], sim ? 'initial' : 'rotated');
        expect(
          adapter.requests.where(
            (r) =>
                r.uri.path == (sim ? tokenPath : '/oauth/token/refresh') && r.data['refresh_token'] == 'initial',
          ),
          hasLength(1),
        );
        await n.flush();
        final report = adapter.requests.last;
        expect(report.headers['Authorization'], 'Bearer fresh');
        expect(c.read(service.provider).pending, 0);
        if (sim) {
          expect(report.queryParameters['app-name'], 'sealplayer');
          expect(report.data['movies'][0]['ids'], {'imdb': 'tt1'});
        } else {
          expect(report.data['movie'], {'id': 123});
          expect(report.data['progress'], 100);
        }
        await n.watched(
          item({
            'Type': 'Episode',
            'ProviderIds': {'Tvdb': '777', 'Imdb': 'tt2'},
          }),
        );
        final episode = adapter.requests.last;
        expect(episode.uri.path, sim ? '/sync/history' : '/sync/tracking');
        expect(episode.data['episodes'][0]['ids']['tvdb'], 777);
        final emby = stubClient(
          StubHttpAdapter(
            (r) => {
              'Id': 'show',
              'Name': 'Series',
              'Type': 'Series',
              'ProviderIds': {'Tmdb': '99'},
            },
          ),
        );
        await n.watched(
          item({'Type': 'Episode', 'SeriesId': 'show', 'ParentIndexNumber': 2, 'IndexNumber': 8}),
          source: emby,
        );
        final nested = adapter.requests.last;
        if (sim) {
          final show = nested.data['shows'][0];
          expect(show['ids'], {'tmdb': 99});
          expect(show['seasons'][0]['number'], 2);
          expect(show['seasons'][0]['episodes'][0]['number'], 8);
        } else {
          expect(nested.uri.path, '/scrobble/stop');
          expect(nested.data['show'], {'id': 456});
          expect(nested.data['episode'], {'season': 2, 'number': 8});
        }
        c.read(service.enabled.provider.notifier).set(false);
        await n.watched(movie('tt3'));
        expect(adapter.requests.last, nested);
        await n.signOut();
        final logout = adapter.requests.last;
        expect(logout.uri.path, sim ? '/oauth2/revoke' : '/oauth/logout');
        expect(logout.data[sim ? 'token' : 'refresh_token'], sim ? 'fresh' : 'rotated');
        expect(c.read(service.provider).signedIn, isFalse);
        for (final r in adapter.requests) {
          expect(r.headers['$key-api-key'], clientId);
          if (!sim) expect(r.headers['wetrakr-api-version'], '1');
          expect(r.data.toString(), isNot(contains('client_secret')));
        }
      });
    }

    test('the PKCE verifier stays in the allowed set and hashes to the challenge', () {
      final verifier = codeVerifier(Random(1));
      expect(verifier, hasLength(64));
      expect(RegExp(r'^[A-Za-z0-9\-._~]+$').hasMatch(verifier), isTrue);
      // The example verifier of RFC 7636, appendix B.
      expect(
        codeChallenge('dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk'),
        'E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM',
      );
    });

    test('the authorize address asks for S256 and the registered callback', () {
      final url = authorizeUrl(clientId: 'id', redirect: redirectUri(45873), challenge: 'ch', state: 'st');
      expect((url.host, url.path), ('auth.trakt.tv', '/oauth/authorize'));
      expect(url.queryParameters, {
        'response_type': 'code',
        'client_id': 'id',
        'redirect_uri': 'http://127.0.0.1:45873/callback',
        'code_challenge': 'ch',
        'code_challenge_method': 'S256',
        'state': 'st',
      });
    });

    test('the callback only counts with the state of this attempt', () {
      const state = 's1';
      expect(parseCallback(Uri.parse('http://127.0.0.1/callback?code=c&state=s1'), state).code, 'c');
      expect(
        parseCallback(Uri.parse('http://127.0.0.1/callback?code=c&state=other'), state),
        (code: null, error: 'state'),
      );
      expect(
        parseCallback(Uri.parse('http://127.0.0.1/callback?error=access_denied&state=s1'), state),
        (code: null, error: 'access_denied'),
      );
    });

    test('browser sign-in sends the code back with the verifier and no secret', () async {
      final adapter = StubHttpAdapter((request) => switch (request.uri.path) {
            '/oauth/token' => (200, {'access_token': 'a', 'refresh_token': 'r', 'expires_in': 900}),
            '/users/me' => (200, {'username': 'me'}),
            _ => (200, <String, Object?>{}),
          });
      final container = await signedOut(adapter);
      final result = await container.read(traktProvider.notifier).signInWithBrowser(
        port: 0,
        open: (url) async {
          final redirect = Uri.parse(url.queryParameters['redirect_uri']!);
          final state = url.queryParameters['state']!;
          // The flow waits on the callback, so the browser must not be awaited here.
          unawaited(() async {
            final client = HttpClient();
            final request = await client.getUrl(
              redirect.replace(queryParameters: {'code': 'the-code', 'state': state}),
            );
            await (await request.close()).drain<void>();
            client.close();
          }());
        },
      );

      expect(result, TraktSignIn.done);
      final body = adapter.requests.singleWhere((request) => request.uri.path == '/oauth/token').data as Map;
      expect(body['grant_type'], 'authorization_code');
      expect(body['code'], 'the-code');
      expect(body['code_verifier'], hasLength(64));
      expect(body['redirect_uri'], startsWith('http://127.0.0.1:'));
      expect(body.containsKey('client_secret'), isFalse);
      expect(container.read(traktProvider).signedIn, isTrue);
    });

    test('a callback with another state is not exchanged', () async {
      final adapter = StubHttpAdapter((request) => (200, <String, Object?>{}));
      final container = await signedOut(adapter);
      final result = await container.read(traktProvider.notifier).signInWithBrowser(
        port: 0,
        open: (url) async {
          final redirect = Uri.parse(url.queryParameters['redirect_uri']!);
          unawaited(() async {
            final client = HttpClient();
            final request = await client.getUrl(
              redirect.replace(queryParameters: {'code': 'the-code', 'state': 'wrong'}),
            );
            await (await request.close()).drain<void>();
            client.close();
          }());
        },
      );

      expect(result, TraktSignIn.expired);
      expect(adapter.requests.where((request) => request.uri.path == '/oauth/token'), isEmpty);
    });

    test('a dialog closed while the listener is still coming up opens no browser', () async {
      final adapter = StubHttpAdapter((request) => (200, <String, Object?>{}));
      final container = await signedOut(adapter);
      final notifier = container.read(traktProvider.notifier);
      var opened = false;
      final result = notifier.signInWithBrowser(port: 0, open: (url) async => opened = true);

      notifier.cancelBrowserSignIn();

      expect(await result, TraktSignIn.cancelled);
      expect(opened, isFalse);
    });

    test('a token from an older Client ID keeps refreshing and revoking with that ID', () async {
      final state = await tempState();
      FlutterSecureStorage.setMockInitialValues({});
      final container = ProviderContainer(overrides: [
        stateBoxProvider.overrideWithValue(state),
        initialSecretsProvider.overrideWithValue({
          'secret.trakt.clientId': 'old',
          'secret.trakt.token': jsonEncode({
            'access': 'a1',
            'refresh': 'r1',
            'expires': DateTime.now().subtract(const Duration(minutes: 1)).millisecondsSinceEpoch,
            'username': 'me',
          }),
        }),
        // The build now carries another ID; the stored token is still good.
        traktBuildClientIdProvider.overrideWithValue('new'),
      ]);
      addTearDown(container.dispose);
      final adapter = StubHttpAdapter((request) => switch (request.uri.path) {
            '/oauth/token' => (200, {'access_token': 'a2', 'refresh_token': 'r2', 'expires_in': 900}),
            _ => (201, <String, Object?>{}),
          });
      container.read(traktDioProvider).httpClientAdapter = adapter;
      final notifier = container.read(traktProvider.notifier);

      await notifier.watched(movie('tt1'));
      await notifier.signOut();

      final tokenRequests = adapter.requests.where((request) => request.uri.path == '/oauth/token');
      expect((tokenRequests.single.data as Map)['client_id'], 'old');
      final revoke = adapter.requests.singleWhere((request) => request.uri.path == '/oauth/revoke');
      expect((revoke.data as Map)['client_id'], 'old');
      expect(revoke.headers['trakt-api-key'], 'old');
      expect(adapter.requests.first.headers['trakt-api-key'], 'old');
    });

    test('a new sign-in uses the ID of the build and keeps it for later', () async {
      final state = await tempState();
      FlutterSecureStorage.setMockInitialValues({});
      final container = ProviderContainer(overrides: [
        stateBoxProvider.overrideWithValue(state),
        initialSecretsProvider.overrideWithValue({'secret.trakt.clientId': 'old'}),
        traktBuildClientIdProvider.overrideWithValue('new'),
      ]);
      addTearDown(container.dispose);
      final adapter = StubHttpAdapter((request) => switch (request.uri.path) {
            '/oauth/token' => (200, {'access_token': 'a', 'refresh_token': 'r', 'expires_in': 900}),
            '/users/me' => (200, {'username': 'me'}),
            _ => (200, <String, Object?>{}),
          });
      container.read(traktDioProvider).httpClientAdapter = adapter;

      final result = await container.read(traktProvider.notifier).signInWithBrowser(
        port: 0,
        open: (url) async {
          final redirect = Uri.parse(url.queryParameters['redirect_uri']!);
          unawaited(() async {
            final client = HttpClient();
            final request = await client.getUrl(
              redirect.replace(queryParameters: {'code': 'c', 'state': url.queryParameters['state']}),
            );
            await (await request.close()).drain<void>();
            client.close();
          }());
        },
      );

      expect(result, TraktSignIn.done);
      final exchange = adapter.requests.singleWhere((request) => request.uri.path == '/oauth/token');
      expect((exchange.data as Map)['client_id'], 'new');
      expect(container.read(secretTraktClientId.provider), 'new');
    });

    test('the device code exchange no longer sends a secret', () async {
      final adapter = StubHttpAdapter((request) => switch (request.uri.path) {
            '/oauth/device/code' => (200, {
                'device_code': 'd',
                'user_code': 'u',
                'verification_url': 'https://auth.trakt.tv/activate',
                'interval': 0,
                'expires_in': 60,
              }),
            '/oauth/device/token' => (200, {'access_token': 'a', 'refresh_token': 'r', 'expires_in': 900}),
            '/users/me' => (200, {'username': 'me'}),
            _ => (200, <String, Object?>{}),
          });
      final container = await signedOut(adapter);
      final notifier = container.read(traktProvider.notifier);
      final code = await notifier.requestCode();

      expect(await notifier.waitForApproval(code, cancelled: () => false), TraktSignIn.done);
      final body = adapter.requests.singleWhere((request) => request.uri.path == '/oauth/device/token').data as Map;
      expect(body.containsKey('client_secret'), isFalse);
    });

    test('turning sync off preserves the sign-in and blocks both recording and flush', () async {
      final adapter = StubHttpAdapter((_) => (201, <String,Object?>{}));
      final container = await signedIn(adapter);
      final notifier = container.read(traktProvider.notifier);
      container.read(prefTraktEnabled.provider.notifier).set(false);
      await notifier.watched(movie('tt1'));
      await notifier.flush();
      expect(container.read(traktProvider), (signedIn:true,username:'me',pending:0));
      expect(adapter.requests,isEmpty);
      container.read(prefTraktEnabled.provider.notifier).set(true);
      await notifier.watched(movie('tt2'));
      expect(movies(adapter.requests.single),hasLength(1));
    });

    test('a refused access token is renewed once, and the history is sent again', () async {
      final adapter = StubHttpAdapter((request) {
        if (request.uri.path == '/oauth/token') {
          return (200, {'access_token': 'new', 'refresh_token': 'r2', 'expires_in': 7776000});
        }
        return request.headers['Authorization'] == 'Bearer new' ? (201, <String, Object?>{}) : (401, null);
      });
      final container = await signedIn(adapter);

      await container.read(traktProvider.notifier).watched(movie('tt1'));

      expect(adapter.requests.map((request) => request.uri.toString()), [
        'https://api.trakt.tv/sync/history',
        'https://auth.trakt.tv/oauth/token',
        'https://api.trakt.tv/sync/history',
      ]);
      expect((adapter.requests[1].data as Map)['refresh_token'], 'r1');
      expect((adapter.requests[1].data as Map).containsKey('client_secret'), isFalse);
      expect((adapter.requests[1].data as Map).containsKey('redirect_uri'), isFalse);
      expect(adapter.requests.last.headers['trakt-api-key'], 'client');
      expect(movies(adapter.requests.last), hasLength(1));
      expect(container.read(traktProvider), (signedIn: true, username: 'me', pending: 0));
      final token = jsonDecode(container.read(secretTraktToken.provider)) as Map<String, dynamic>;
      expect((token['access'], token['refresh']), ('new', 'r2'));
    });

    test('a malformed refresh result keeps the previous sign-in and queued item', () async {
      final adapter = StubHttpAdapter((request) => request.uri.path == '/oauth/token' ? {} : (401, {}));
      final container = await signedIn(adapter);
      await container.read(traktProvider.notifier).watched(movie('tt1'));
      expect(container.read(traktProvider).pending, 1);
      expect(jsonDecode(container.read(secretTraktToken.provider))['access'], 'old');
    });

    test('a refresh Trakt refuses signs out and keeps the queue for the next sign-in', () async {
      final adapter = StubHttpAdapter((request) => (401, null));
      final container = await signedIn(adapter);

      await container.read(traktProvider.notifier).watched(movie('tt1'));

      expect(container.read(traktProvider), (signedIn: false, username: '', pending: 1));
      expect(container.read(secretTraktToken.provider), isEmpty);
    });

    test('what cannot be sent stays queued; what is added during a request goes out after it', () async {
      var online = false;
      final held = Completer<void>();
      final adapter = StubHttpAdapter((request) async {
        if (!online) throw const SocketException('offline');
        await held.future;
        return (201, <String, Object?>{});
      });
      final container = await signedIn(adapter);
      final notifier = container.read(traktProvider.notifier);

      await notifier.watched(movie('tt1'));
      expect(container.read(traktProvider).pending, 1);

      online = true;
      final second = notifier.watched(movie('tt2'));
      final third = notifier.watched(movie('tt3'));
      held.complete();
      await Future.wait([second, third]);

      expect(container.read(traktProvider).pending, 0);
      expect(adapter.requests.map((request) => movies(request).length), [1, 2, 1]);
      expect(jsonEncode(movies(adapter.requests.last)), contains('tt3'));
    });

    test('a body Trakt will never take is dropped, so it cannot block what comes later', () async {
      final adapter = StubHttpAdapter((request) => (422, null));
      final container = await signedIn(adapter);

      await container.read(traktProvider.notifier).watched(movie('tt1'));

      expect(container.read(traktProvider).pending, 0);
    });
  });

  group('backup', () {
    final data = <String, Object?>{
      'format': 'sealplayer2-backup',
      'version': 1,
      'createdAt': '2026-11-28T00:00:00.000Z',
      'servers': [
        {
          'id': 's1:u1',
          'name': 'Home',
          'username': 'me',
          'userId': 'u1',
          'routes': [
            {'name': '', 'url': 'https://emby.example'},
          ],
          'route': 0,
        },
      ],
      'currentServer': 's1:u1',
      'tokens': {'s1:u1': 'token-abc'},
      'settings': {'locale': 'en', 'sub.fontSize': 42.0, 'deviceId': 'forged', 'version.item1': 'x'},
      'secrets': {'trakt.clientId': 'client'},
    };

    test('a backup survives the file, with and without a password', () {
      expect(decodeBackup(encodeBackup(data)), data);
      final encrypted = encodeBackup(data, password: 'p@ss 密码');
      expect(utf8.decode(encrypted, allowMalformed: true), isNot(contains('token-abc')));
      expect(decodeBackup(encrypted, password: 'p@ss 密码'), data);
    });

    BackupError? errorOf(void Function() run) {
      try {
        run();
      } on BackupException catch (exception) {
        return exception.error;
      }
      return null;
    }

    test('a missing or wrong password is told apart from a broken file', () {
      final encrypted = encodeBackup(data, password: 'right');
      expect(errorOf(() => decodeBackup(encrypted)), BackupError.passwordNeeded);
      expect(errorOf(() => decodeBackup(encrypted, password: 'wrong')), BackupError.wrongPassword);
      expect(errorOf(() => decodeBackup(utf8.encode('not a zip'))), BackupError.invalid);
      expect(errorOf(() => decodeBackup(encodeBackup({'format': 'other'}))), BackupError.invalid);
      expect(errorOf(() => decodeBackup(encodeBackup({...data, 'version': 2}))), BackupError.newer);
      // A server entry the app cannot read must never reach the settings file.
      final broken = {
        ...data,
        'servers': [
          {'id': 's1', 'routes': <Object?>[]},
        ],
      };
      expect(errorOf(() => decodeBackup(encodeBackup(broken))), BackupError.invalid);
    });

    test('only settings are settings', () {
      expect(isSetting('locale'), isTrue);
      expect(isSetting('proxy.mode'), isTrue);
      for (final key in ['servers', 'currentServer', 'deviceId', 'trakt.queue', 'version.1', 'danmaku.match.1.2']) {
        expect(isSetting(key), isFalse, reason: key);
      }
    });

    test('restoring replaces servers, settings and keys, and nothing else', () async {
      final state = await tempState();
      await state.putAll({
        'deviceId': 'this-machine',
        'locale': 'zh',
        'mpvConf': 'deband=yes',
        'servers': '[]',
        'trakt.queue': '[1]',
      });
      FlutterSecureStorage.setMockInitialValues({
        'token.old': 'old-token',
        'secret.assrt.token': 'old-key',
        'unrelated': 'kept',
      });
      const storage = FlutterSecureStorage();

      await restoreBackup(decodeBackup(encodeBackup(data)), state, storage);

      expect(state.get('locale'), 'en');
      expect(state.get('sub.fontSize'), 42.0);
      expect(state.get('mpvConf'), isNull, reason: 'a setting the backup does not hold goes back to its default');
      expect(state.get('deviceId'), 'this-machine', reason: 'a backup cannot change this install\'s identity');
      expect(state.get('version.item1'), isNull);
      expect(state.get('trakt.queue'), '[1]');
      expect(state.get('currentServer'), 's1:u1');
      expect(jsonDecode(state.get('servers')! as String), data['servers']);
      expect(await storage.readAll(), {
        'token.s1:u1': 'token-abc',
        'secret.trakt.clientId': 'client',
        'unrelated': 'kept',
      });

      // What was restored is what the next backup holds.
      final again = collectBackup(state, await storage.readAll());
      expect(again['tokens'], data['tokens']);
      expect(again['secrets'], data['secrets']);
      expect(again['settings'], {'locale': 'en', 'sub.fontSize': 42.0});
    });

    test('the backup file sits inside the WebDAV folder', () {
      expect('${webdavFile('https://dav.example.com/dav/SealPlayer/')}',
          'https://dav.example.com/dav/SealPlayer/sealplayer-backup.zip');
      expect('${webdavFile(' http://nas:5005 ')}', 'http://nas:5005/sealplayer-backup.zip');
      expect(webdavFile('dav.example.com/dav'), isNull);
      expect(webdavFile('ftp://dav.example.com/dav'), isNull);
      expect(webdavFile(''), isNull);
    });
  });
}
