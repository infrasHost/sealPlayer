import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../core/net/proxy.dart';
import '../../core/storage/app_storage.dart';
import '../offline/offline_paths.dart';
import 'about_releases.dart';
import 'update_windows.dart';

enum UpdatePhase {
  available,
  downloading,
  verifying,
  ready,
  cancelled,
  interrupted,
  networkChanged,
  invalid,
  storage,
  installing,
  launchFailed,
  blocked,
  busy,
}

class UpdateDownload {
  const UpdateDownload(this.phase, {this.received = 0, this.speed = 0});
  final UpdatePhase phase;
  final int received, speed;
  bool get downloaded =>
      phase == UpdatePhase.ready ||
      phase == UpdatePhase.launchFailed ||
      phase == UpdatePhase.blocked ||
      phase == UpdatePhase.busy ||
      phase == UpdatePhase.installing;
  bool get busy =>
      phase == UpdatePhase.downloading ||
      phase == UpdatePhase.verifying ||
      phase == UpdatePhase.installing;
}

// This provider outlives the settings tab, so leaving About never starts a
// second transfer. Only the live GitHub release can authorize a cached file.
final updateDownloadProvider =
    NotifierProvider<UpdateDownloader, UpdateDownload>(UpdateDownloader.new);

class UpdateDownloader extends Notifier<UpdateDownload> {
  CancelToken? _request;
  late UpdateAsset _asset;
  late File _metadata, _package, _part;

  @override
  UpdateDownload build() {
    final result = ref.watch(availableUpdateProvider);
    final asset = result.value?.asset;
    const available = UpdateDownload(UpdatePhase.available);
    if (result.isLoading || result.hasError || asset == null) return available;
    _asset = asset;
    final dir = p.join(ref.read(supportDirProvider), 'updates');
    _metadata = File(p.join(dir, 'current.json'));
    _package = File(
      p.join(
        dir,
        asset.mode == InstallMode.portable ? 'portable.zip' : 'setup.exe',
      ),
    );
    _part = File('${_package.path}.part');
    ref.onDispose(() {
      if (_request?.isCancelled == false) _request?.cancel();
      _request = null;
    });
    try {
      if (!_metadata.parent.existsSync()) return available;
      _checkDirectory();
      if (_part.existsSync()) _part.deleteSync();
      if (!_metadata.existsSync()) return available;
      if (!regularUpdatePath(_metadata.path) || _metadata.lengthSync() > 4096) {
        throw const FormatException();
      }
      final saved = jsonDecode(_metadata.readAsStringSync());
      if (saved is! Map ||
          !_target.entries.every((e) => saved[e.key] == e.value)) {
        _metadata.deleteSync();
        return available;
      }
      for (final phase in const [
        UpdatePhase.cancelled,
        UpdatePhase.storage,
        UpdatePhase.invalid,
        UpdatePhase.networkChanged,
        UpdatePhase.interrupted,
      ]) {
        if (saved['state'] == phase.name) return UpdateDownload(phase);
      }
      if (!_package.existsSync()) {
        return const UpdateDownload(UpdatePhase.interrupted);
      }
      final token = _request = CancelToken();
      unawaited(_restore(token));
      return const UpdateDownload(UpdatePhase.verifying);
    } on FormatException {
      return const UpdateDownload(UpdatePhase.invalid);
    } on FileSystemException {
      return const UpdateDownload(UpdatePhase.storage);
    }
  }

  Map<String, Object> get _target => {
    'version': _asset.version,
    'url': _asset.url,
    'size': _asset.size,
    'sha256': _asset.hash,
    'mode': _asset.mode.name,
  };

  void _checkDirectory({bool create = false}) {
    final dir = _metadata.parent;
    final program = Directory(
      p.dirname(Platform.resolvedExecutable),
    ).resolveSymbolicLinksSync();
    final support = dir.parent.resolveSymbolicLinksSync();
    if (!p.isAbsolute(dir.path) ||
        !regularUpdatePath(dir.parent.path) ||
        p.equals(program, support) ||
        p.isWithin(program, support) ||
        p.equals(program, p.join(support, 'updates'))) {
      throw const FileSystemException('Invalid support directory');
    }
    if (create) dir.createSync();
    if (!regularUpdatePath(dir.path) ||
        !p.equals(dir.resolveSymbolicLinksSync(), p.join(support, 'updates'))) {
      throw const FileSystemException('Invalid staging directory');
    }
  }

  void _save(UpdatePhase phase) {
    final temp = File('${_metadata.path}.tmp');
    if (temp.existsSync()) temp.deleteSync();
    temp.createSync(exclusive: true);
    temp.writeAsStringSync(
      jsonEncode({..._target, 'state': phase.name}),
      flush: true,
    );
    temp.renameSync(_metadata.path);
  }

  Future<void> _restore(CancelToken token) async {
    try {
      await withVerifiedUpdate(_package, _asset);
      if (!token.isCancelled) {
        state = UpdateDownload(UpdatePhase.ready, received: _asset.size);
      }
    } on Object {
      if (!token.isCancelled) state = const UpdateDownload(UpdatePhase.invalid);
    } finally {
      if (identical(token, _request)) _request = null;
    }
  }

  void cancel() {
    if (_request?.isCancelled == false) _request?.cancel(UpdatePhase.cancelled);
  }

  Future<void> download() async {
    if (state.busy ||
        state.downloaded ||
        _request != null ||
        ref.read(availableUpdateProvider).asData?.value?.asset == null) {
      return;
    }
    final token = _request = CancelToken();
    final asset = _asset, part = _part;
    final dio = ref.read(releaseDioProvider);
    final disk = ref.read(diskProbeProvider);
    void changed(Object? _) {
      if (!token.isCancelled) token.cancel(UpdatePhase.networkChanged);
    }

    final core = coreChanges.listen(changed);
    final route = routeChanges.listen(changed);
    state = const UpdateDownload(UpdatePhase.downloading);
    void check() {
      if (token.isCancelled) throw token.cancelError!;
    }

    try {
      _checkDirectory(create: true);
      _save(UpdatePhase.downloading);
      // Start every attempt at byte zero. Neither a previous .part nor a
      // server's unsolicited partial response is a trusted prefix.
      if (part.existsSync()) part.deleteSync();
      if ((await disk(part.parent.path)).check(asset.size) != null) {
        throw DownloadError.space;
      }
      check();
      await _transfer(dio, asset, part, token);
      check();
      state = UpdateDownload(UpdatePhase.verifying, received: asset.size);
      await withVerifiedUpdate(part, asset);
      check();
      part.renameSync(_package.path);
      _save(UpdatePhase.ready);
      state = UpdateDownload(UpdatePhase.ready, received: asset.size);
    } on Object catch (error) {
      final reason = token.cancelError?.error;
      if (!identical(token, _request) || !ref.mounted) return;
      var phase = switch (error) {
        _ when reason is UpdatePhase => reason,
        FileSystemException() || DownloadError() => UpdatePhase.storage,
        FormatException() ||
        DioException(
          response: Response(statusCode: 206),
        ) => UpdatePhase.invalid,
        _ when state.phase == UpdatePhase.verifying => UpdatePhase.invalid,
        _ => UpdatePhase.interrupted,
      };
      try {
        _checkDirectory();
        if (part.existsSync()) part.deleteSync();
        _save(phase);
      } on FileSystemException {
        phase = UpdatePhase.storage;
      }
      state = UpdateDownload(phase, received: state.received);
    } finally {
      if (!token.isCancelled) token.cancel();
      if (identical(_request, token)) _request = null;
      await core.cancel();
      await route.cancel();
    }
  }

  Future<void> _transfer(
    Dio dio,
    UpdateAsset asset,
    File part,
    CancelToken token,
  ) async {
    await part.create(exclusive: true);
    final handle = await part.open(mode: FileMode.write);
    try {
      final response = await dio.get<ResponseBody>(
        asset.url,
        cancelToken: token,
        options: Options(
          responseType: ResponseType.stream,
          followRedirects: true,
          receiveTimeout: const Duration(seconds: 30),
          headers: {
            'Accept': 'application/octet-stream',
            'Accept-Encoding': 'identity',
          },
        ),
      );
      final length = response.headers.value('content-length');
      final encoding = response.headers.value('content-encoding');
      if (response.statusCode != 200 ||
          response.headers.value('content-range') != null ||
          length != null && int.tryParse(length) != asset.size ||
          encoding != null && encoding != 'identity') {
        throw const FormatException();
      }
      var received = 0, previous = 0;
      final clock = Stopwatch()..start();
      await for (final chunk in response.data!.stream) {
        if (token.isCancelled) throw token.cancelError!;
        received += chunk.length;
        if (received > asset.size) throw const FormatException();
        await handle.writeFrom(chunk);
        if (!token.isCancelled &&
            (clock.elapsedMilliseconds >= 250 || received == asset.size)) {
          final rate =
              (received - previous) *
              1000 ~/
              clock.elapsedMilliseconds.clamp(1, 1 << 31);
          state = UpdateDownload(
            UpdatePhase.downloading,
            received: received,
            speed: rate,
          );
          previous = received;
          clock.reset();
        }
      }
      if (received != asset.size) throw const FormatException();
      await handle.flush();
    } finally {
      await handle.close();
    }
  }

  Future<void> install(UpdateHandoff handoff) async {
    if (!state.downloaded || state.busy) return;
    state = UpdateDownload(UpdatePhase.installing, received: _asset.size);
    try {
      final asset = _asset;
      await installUpdate(_package, asset, (launch) {
        if (!ref.mounted ||
            ref.read(availableUpdateProvider).asData?.value?.asset != asset) {
          throw const FormatException();
        }
        // Inno may still be cancelled after the player exits. On the next
        // launch, reverify this package against the current release.
        _checkDirectory();
        _save(UpdatePhase.installing);
        return handoff(launch);
      });
    } on Object catch (error) {
      if (!ref.mounted || state.phase != UpdatePhase.installing) return;
      final phase = switch (error) {
        FormatException() => UpdatePhase.invalid,
        ProcessException() || FileSystemException() || TimeoutException()
            when _asset.mode == InstallMode.portable =>
          UpdatePhase.blocked,
        ProcessException() || FileSystemException() => UpdatePhase.launchFailed,
        _ => UpdatePhase.busy,
      };
      state = UpdateDownload(phase, received: _asset.size);
    }
  }
}
