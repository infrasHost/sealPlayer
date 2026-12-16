import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sealplayer2/core/net/network_geo.dart';
import 'package:sealplayer2/core/net/network_profile.dart';

const _ip = [10, 14, 10, 2, 67, 78, 18, 8, 10, 4, 10, 0, 0, 0, 16, 8];
const _site = [10, 13, 10, 2, 67, 78, 18, 7, 8, 2, 18, 3, 102, 111, 111];

class _Client extends Fake implements HttpClient {
  _Client(this.port);
  final int port;
  final client = HttpClient()..findProxy = (_) => 'DIRECT';
  final calls = <Uri>[];
  final data = {'geoip.dat': _ip, 'geosite.dat': _site};
  bool corrupt = false, redirect = false;

  @override
  Future<HttpClientRequest> getUrl(Uri url) {
    calls.add(url);
    return client.getUrl(Uri.http('127.0.0.1:$port', url.path));
  }

  Future<void> serve(HttpRequest request) async {
    final response = request.response;
    final name = request.uri.pathSegments.last;
    if (name == 'latest') {
      response.write(
        jsonEncode({
          'assets': [
            for (final entry in data.entries)
              {
                'name': entry.key,
                'size': entry.value.length,
                'digest': 'sha256:${sha256.convert(entry.value)}',
              },
          ],
        }),
      );
    } else if (redirect) {
      response.statusCode = 302;
      response.headers.set('location', 'https://untrusted.invalid/file');
    } else if (corrupt && name == 'geosite.dat') {
      response.add([10, ...List.filled(_site.length - 1, 0)]);
    } else {
      response.add(data[name]!);
    }
    await response.close();
  }
}

Future<int> _validate(Directory home) async {
  final config = coreConfig(
    const NetworkProfile(NetworkMode.direct),
    dataPort: 32101,
    controlPort: 32102,
    password: 'local',
    secret: 'local',
  );
  expect(config['geodata-mode'], isTrue);
  expect(config['geo-auto-update'], isFalse);
  expect((config['geox-url'] as Map).values, everyElement(isEmpty));
  config['rules'] = ['GEOIP,CN,DIRECT', 'GEOSITE,CN,DIRECT', 'MATCH,REJECT'];
  final child = await Process.start(
    File('third_party/mihomo/mihomo.exe').absolute.path,
    ['-t', '-d', home.path, '-f', '-'],
  );
  final stdout = child.stdout.drain<void>(),
      stderr = child.stderr.drain<void>();
  child.stdin.add(utf8.encode(jsonEncode(config)));
  await child.stdin.close();
  final result = await child.exitCode.timeout(
    const Duration(seconds: 5),
    onTimeout: () {
      child.kill();
      throw StateError('unexpected network access');
    },
  );
  await Future.wait([stdout, stderr]);
  return result;
}

void main() {
  late Directory root;
  late NetworkGeo geo;
  late _Client fixture;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('seal-geo-');
    addTearDown(() => root.delete(recursive: true));
    geo = NetworkGeo(root);
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    fixture = _Client(server.port);
    addTearDown(() => server.close(force: true));
    addTearDown(() => fixture.client.close(force: true));
    server.listen(fixture.serve);
  });

  test('Geo data is opt-in, checksummed and replaced as a pair', () async {
    final home = await root.createTemp('session-');
    final geoIp = File(path.join(home.path, 'GeoIP.dat'));
    final geoSite = File(path.join(home.path, 'GeoSite.dat'));
    final invalid = throwsA(
      isA<FormatException>().having((error) => error.message, 'code', 'geo'),
    );
    expect(await geo.updated(), isNull);
    await prepareGeo(root, home, ip: false, site: false);
    await expectLater(prepareGeo(root, home, ip: true, site: false), invalid);
    if (Platform.isWindows) expect(await _validate(home), isNot(0));

    await geo.update(fixture);
    expect(await geo.updated(), isNotNull);
    await prepareGeo(root, home, ip: true, site: false);
    expect(await geoIp.readAsBytes(), _ip);
    expect(await geoSite.exists(), isFalse);
    fixture.data['geoip.dat'] = [..._ip, ..._ip];
    fixture.corrupt = true;
    await expectLater(geo.update(fixture), invalid);
    fixture.redirect = true;
    await expectLater(geo.update(fixture), invalid);
    expect(
      fixture.calls.map((url) => url.host),
      everyElement(isIn(['api.github.com', 'github.com'])),
    );
    await prepareGeo(root, home, ip: true, site: true);
    expect(await geoIp.readAsBytes(), _ip);
    expect(await geoSite.readAsBytes(), _site);
    if (Platform.isWindows) expect(await _validate(home), 0);
    await File(
      path.join(root.path, 'geo', '${sha256.convert(_ip)}.dat'),
    ).writeAsBytes([1]);
    await expectLater(prepareGeo(root, home, ip: true, site: false), invalid);
    fixture.redirect = fixture.corrupt = false;
    fixture.data['geoip.dat'] = _ip;
    await geo.update(fixture);
    await prepareGeo(root, home, ip: true, site: true);
    expect(await geoIp.readAsBytes(), _ip);
  });

  test('Geo validation failure preserves the last good cold start', () async {
    await geo.update(fixture);
    final replacement = fixture.data['geosite.dat'] = [..._site]
      ..[4] = 85
      ..[5] = 83;
    await expectLater(
      geo.update(
        fixture,
        validate: (hashes, publish) async {
          final trial = await root.createTemp('trial-');
          await prepareGeo(root, trial, ip: true, site: true, hashes: hashes);
          expect(
            await File(path.join(trial.path, 'GeoSite.dat')).readAsBytes(),
            replacement,
          );
          if (Platform.isWindows) expect(await _validate(trial), isNot(0));
          throw StateError('missing CN');
        },
      ),
      throwsStateError,
    );
    final home = await root.createTemp('restart-');
    await prepareGeo(root, home, ip: true, site: true);
    expect(
      await File(path.join(home.path, 'GeoSite.dat')).readAsBytes(),
      _site,
    );
    if (Platform.isWindows) expect(await _validate(home), 0);
    expect(await Directory(path.join(root.path, 'geo')).list().length, 3);
  });

  test('Geo commits both files only if the manifest rename succeeds', () async {
    await geo.update(fixture);
    final cache = Directory(path.join(root.path, 'geo'));
    final home = await root.createTemp('session-');
    final site = File(path.join(home.path, 'GeoSite.dat'));
    final replacement = fixture.data['geosite.dat'] = [..._site]..[12] = 98;
    await expectLater(
      geo.update(
        fixture,
        validate: (hashes, publish) async {
          final stage = await cache.list().firstWhere(
            (file) => file is Directory,
          );
          await File(path.join(stage.path, 'current.json')).delete();
          publish();
        },
      ),
      throwsA(isA<FileSystemException>()),
    );
    await prepareGeo(root, home, ip: true, site: true);
    expect(await site.readAsBytes(), _site);
    expect(await cache.list().length, 3);

    await geo.update(
      fixture,
      validate: (hashes, publish) async {
        await prepareGeo(root, home, ip: true, site: true, hashes: hashes);
        expect(await site.readAsBytes(), replacement);
        if (Platform.isWindows) expect(await _validate(home), 0);
        await prepareGeo(root, home, ip: true, site: true);
        expect(await site.readAsBytes(), _site);
        publish();
      },
    );
    await prepareGeo(root, home, ip: true, site: true);
    expect(await site.readAsBytes(), replacement);
    expect(await cache.list().length, 3);
  });
}
