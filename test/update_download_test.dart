import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sealplayer2/core/net/network_profile.dart';
import 'package:sealplayer2/core/net/proxy.dart';
import 'package:sealplayer2/core/storage/app_storage.dart';
import 'package:sealplayer2/features/offline/offline_paths.dart';
import 'package:sealplayer2/features/settings/about_releases.dart';
import 'package:sealplayer2/features/settings/update_download.dart';
import 'package:sealplayer2/features/settings/update_windows.dart';

class _Transport implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  late ResponseBody body;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return body;
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test(
    'installation markers require consistent registry and uninstaller evidence',
    () {
      const root = r'D:\海豹 播放器';
      InstallMode? mode(
        String marker,
        String? user,
        String? machine,
        bool exe,
      ) => resolveInstallMode(marker, root, user, machine, uninstaller: exe);
      expect(mode('portable', r'C:\Other', null, false), InstallMode.portable);
      expect(
        mode('installed', r'd:\海豹 播放器\', null, true),
        InstallMode.currentUser,
      );
      expect(mode('installed', null, root, true), InstallMode.allUsers);
      expect(mode('', null, null, false), isNull);
      expect(mode('portable', null, root, false), isNull);
      expect(mode('portable', null, null, true), isNull);
      expect(mode('installed', root, root, true), isNull);
      expect(mode('installed', root, null, false), isNull);
      expect(mode('installed', null, null, true), isNull);
      expect(installerArguments(InstallMode.currentUser, root), [
        '/CURRENTUSER',
        '/DIR=$root',
      ]);
      expect(installerArguments(InstallMode.allUsers, root), [
        '/ALLUSERS',
        '/DIR=$root',
      ]);
    },
  );

  late Directory support;
  late File part, package, metadata;
  late _Transport transport;
  const bytes = [1, 2, 3, 4];
  final asset = (
    version: '99.0.0',
    url:
        '$releasesUrl/download/v99.0.0/SealPlayer-99.0.0-windows-x64-setup.exe',
    size: bytes.length,
    hash: sha256.convert(bytes).toString(),
    mode: InstallMode.currentUser,
  );
  setUp(() {
    support = Directory.systemTemp.createTempSync('Seal 测试 ');
    package = File(p.join(support.path, 'updates', 'setup.exe'));
    part = File('${package.path}.part');
    metadata = File(p.join(package.parent.path, 'current.json'));
    transport = _Transport();
    addTearDown(() => support.deleteSync(recursive: true));
  });

  Future<ProviderContainer> start({int free = 1 << 30}) async {
    final container = ProviderContainer.test(
      overrides: [
        supportDirProvider.overrideWithValue(support.path),
        diskProbeProvider.overrideWithValue((_) async => DiskSpace(free)),
        availableUpdateProvider.overrideWith(
          (_) async => (
            version: asset.version,
            url: '$releasesUrl/tag/v99.0.0',
            asset: asset,
          ),
        ),
      ],
    );
    container.read(releaseDioProvider).httpClientAdapter = transport;
    await container.read(availableUpdateProvider.future);
    return container;
  }

  test(
    'insufficient disk space fails before a request and survives restart',
    () async {
      final app = await start(free: 1);
      await app.read(updateDownloadProvider.notifier).download();
      expect(app.read(updateDownloadProvider).phase, UpdatePhase.storage);
      expect(transport.requests, isEmpty);
      expect(
        (await start()).read(updateDownloadProvider).phase,
        UpdatePhase.storage,
      );
    },
  );

  test(
    'a stale part, interrupted connection and unsupported Range always retry from byte zero',
    () async {
      part.createSync(recursive: true);
      part.writeAsBytesSync([99]);
      final app = await start();
      final updater = app.read(updateDownloadProvider.notifier);
      expect(part.existsSync(), isFalse);
      transport.body = ResponseBody(
        Stream<Uint8List>.error(const SocketException('reset')),
        200,
      );
      await updater.download();
      expect(app.read(updateDownloadProvider).phase, UpdatePhase.interrupted);
      expect(part.existsSync(), isFalse);
      transport.body = ResponseBody.fromBytes(
        bytes,
        200,
        headers: {
          'accept-ranges': ['none'],
        },
      );
      await updater.download();
      expect(transport.requests, hasLength(2));
      for (final request in transport.requests) {
        expect(
          request.headers.keys.map((e) => e.toLowerCase()),
          isNot(contains('range')),
        );
        expect(request.headers['Accept-Encoding'], 'identity');
      }
      expect(
        app.read(updateDownloadProvider).phase,
        UpdatePhase.invalid,
      ); // Not a setup PE.
      expect(package.existsSync(), isFalse);
    },
  );

  test(
    'rejects unsolicited ranges, wrong sizes, digest and invalid PE without publishing a file',
    () async {
      final app = await start();
      final phases = <UpdatePhase>[];
      app.listen(updateDownloadProvider, (_, v) => phases.add(v.phase));
      final updater = app.read(updateDownloadProvider.notifier);
      for (final response in [
        ResponseBody.fromBytes(bytes, 206),
        ResponseBody.fromBytes(
          bytes,
          200,
          headers: {
            'content-range': ['bytes 0-3/4'],
          },
        ),
        ResponseBody.fromBytes(
          bytes,
          200,
          headers: {
            'content-length': ['3'],
          },
        ),
        ResponseBody.fromBytes(bytes.sublist(1), 200),
        ResponseBody.fromBytes([...bytes, 5], 200),
        ResponseBody.fromBytes([4, 3, 2, 1], 200),
        ResponseBody.fromBytes(bytes, 200),
      ]) {
        transport.body = response;
        await updater.download();
        expect(app.read(updateDownloadProvider).phase, UpdatePhase.invalid);
        expect(part.existsSync(), isFalse);
        expect(package.existsSync(), isFalse);
      }
      expect(
        phases.where((phase) => phase == UpdatePhase.verifying),
        hasLength(2),
      );
      expect(phases, isNot(contains(UpdatePhase.ready)));
    },
  );

  for (final cause in ['cancel', 'route', 'core']) {
    test(
      '$cause during a transfer stops it and persists a retryable state',
      () async {
        final app = await start();
        final listening = Completer<void>();
        final stream = StreamController<Uint8List>(
          onListen: listening.complete,
        );
        transport.body = ResponseBody(stream.stream, 200);
        final updater = app.read(updateDownloadProvider.notifier);
        final pending = updater.download();
        await listening.future.timeout(const Duration(seconds: 3));
        stream.add(Uint8List.fromList([1, 2]));
        await updater.download();
        expect(transport.requests, hasLength(1));
        switch (cause) {
          case 'cancel':
            updater.cancel();
          case 'route':
            publishRouteChange(const NetworkProfile(NetworkMode.direct));
          case 'core':
            publishCore('localhost:12345');
            addTearDown(() => publishCore(null));
        }
        await pending.timeout(const Duration(seconds: 3));
        await stream.close();
        final phase = cause == 'cancel'
            ? UpdatePhase.cancelled
            : UpdatePhase.networkChanged;
        expect(app.read(updateDownloadProvider).phase, phase);
        expect(transport.requests.single.cancelToken?.isCancelled, isTrue);
        expect(part.existsSync(), isFalse);
        expect(package.existsSync(), isFalse);
        expect((await start()).read(updateDownloadProvider).phase, phase);
      },
    );
  }

  test(
    'restart discards a torn download and invalidates every changed target field',
    () async {
      part.createSync(recursive: true);
      final target = {
        'version': asset.version,
        'url': asset.url,
        'size': asset.size,
        'sha256': asset.hash,
        'mode': asset.mode.name,
      };
      metadata.writeAsStringSync(
        jsonEncode({...target, 'state': 'downloading'}),
      );
      expect(
        (await start()).read(updateDownloadProvider).phase,
        UpdatePhase.interrupted,
      );
      expect(part.existsSync(), isFalse);
      package.writeAsBytesSync(bytes);
      for (final key in target.keys) {
        metadata.writeAsStringSync(
          jsonEncode({...target, 'state': 'ready', key: 'changed'}),
        );
        expect(
          (await start()).read(updateDownloadProvider).phase,
          UpdatePhase.available,
        );
        expect(metadata.existsSync(), isFalse);
      }
      expect(transport.requests, isEmpty);
    },
  );

  test(
    'an altered cached binary must be verified again before installation',
    () async {
      metadata.createSync(recursive: true);
      metadata.writeAsStringSync(
        jsonEncode({
          'version': asset.version,
          'url': asset.url,
          'size': asset.size,
          'sha256': asset.hash,
          'mode': asset.mode.name,
          'state': 'ready',
        }),
      );
      package.writeAsBytesSync([4, 3, 2, 1]);
      final app = await start();
      final result = Completer<UpdatePhase>();
      app.listen(updateDownloadProvider, (_, next) {
        if (!next.busy) result.complete(next.phase);
      });
      expect(app.read(updateDownloadProvider).phase, UpdatePhase.verifying);
      expect(
        await result.future.timeout(const Duration(seconds: 5)),
        UpdatePhase.invalid,
      );
      expect(transport.requests, isEmpty);
    },
  );

  test(
    'ZIP validation rejects traversal, aliases, conflicts and missing files before extraction',
    () {
      final out = support.createTempSync('out');
      final zip = File(p.join(support.path, 'test.zip'));
      final files = File('tool/release-files.txt').readAsLinesSync();
      final cases = [
        '../escape',
        r'..\escape',
        '/absolute',
        r'C:\absolute',
        r'\\server\share',
        'data/../escape',
        'data/./app.so',
        'data/app.so:stream',
        'data/app.so.',
        'sealplayer.exe',
        'data',
        r'data\app.so',
        null,
      ];
      for (final entry in cases) {
        final archive = Archive();
        for (final file in files) {
          if (entry == null && file == 'data/app.so') continue;
          archive.addFile(ArchiveFile.string(file, 'test'));
        }
        if (entry != null) archive.addFile(ArchiveFile.string(entry, 'test'));
        zip.writeAsBytesSync(ZipEncoder().encode(archive));
        expect(
          () => readPortableZip(
            zip,
            Directory('tool').absolute.path,
            out,
            '99.0.0',
            inspectOnly: false,
          ),
          throwsFormatException,
          reason: entry,
        );
        expect(out.listSync(), isEmpty, reason: entry);
        expect(File(p.join(support.path, 'escape')).existsSync(), isFalse);
      }
    },
  );
}
