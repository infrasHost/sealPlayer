import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:ffi/ffi.dart';
import 'package:flutter_udid/flutter_udid.dart';
import 'package:hive_ce/hive.dart';
import 'package:win32/win32.dart';

import '../log/app_log.dart';
import '../servers/servers.dart';

const _timeout = Duration(seconds: 2);

Future<String> deviceIdFor(
  Box<Object?> state, {
  Future<String> Function() readHardwareId = _readHardwareId,
  Duration timeout = _timeout,
}) async {
  final stored = state.get('deviceId');
  if (stored is String && RegExp(r'^[0-9a-f]{64}$').hasMatch(stored)) {
    return stored;
  }

  String id;
  try {
    final raw = await readHardwareId().timeout(timeout);
    if (raw.trim().isEmpty) throw StateError('Empty hardware id');
    id = sha256.convert(utf8.encode(raw)).toString();
  } on Object catch (error, stack) {
    AppLog.error('hardware id unavailable, using a random id', error, stack);
    if (stored is String && RegExp(r'^[0-9a-f]{32}$').hasMatch(stored)) {
      return stored;
    }
    id = randomDeviceId();
  }
  try {
    await state.put('deviceId', id);
  } on Object catch (error, stack) {
    AppLog.error('device id cache write failed', error, stack);
  }
  return id;
}

Future<String> _readHardwareId() =>
    Platform.isWindows ? Isolate.run(_windowsUuid) : FlutterUdid.udid;

String _windowsUuid() {
  final initialized = CoInitializeEx(COINIT_MULTITHREADED);
  if (initialized.isError) throw WindowsException(initialized);
  try {
    return using((arena) {
      const wbemFlagConnectUseMaxWait = 0x80;
      final locator = arena.com<IWbemLocator>(WbemLocator);
      final empty = BSTR(nullptr);
      final services = arena.adopt(
        locator.connectServer(
          arena.bstr(r'ROOT\CIMV2'),
          empty,
          empty,
          empty,
          wbemFlagConnectUseMaxWait,
          empty,
          null,
        )!,
      );
      CoSetProxyBlanket(
        services,
        RPC_C_AUTHN_WINNT,
        RPC_C_AUTHZ_NONE,
        null,
        RPC_C_AUTHN_LEVEL_CALL,
        RPC_C_IMP_LEVEL_IMPERSONATE,
        null,
        EOAC_NONE,
      );
      final rows = arena.adopt(
        services.execQuery(
          arena.bstr('WQL'),
          arena.bstr('SELECT UUID FROM Win32_ComputerSystemProduct'),
          WBEM_FLAG_FORWARD_ONLY | WBEM_FLAG_RETURN_IMMEDIATELY,
          null,
        )!,
      );
      final row = arena<VTablePointer>();
      final count = arena<Uint32>();
      final result = rows.next(_timeout.inMilliseconds, 1, row, count);
      if (result.isError) throw WindowsException(result);
      if (count.value != 1 || row.value == nullptr) {
        throw StateError('No computer system product');
      }
      final product = arena.adopt(IWbemClassObject(row.value));
      final uuid = arena.using(Variant<String>(), (value) => value.free());
      product.get(arena.pcwstr('UUID'), 0, uuid, null, null);
      return uuid.value;
    });
  } finally {
    CoUninitialize();
  }
}
