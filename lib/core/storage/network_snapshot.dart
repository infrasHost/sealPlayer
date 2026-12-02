import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:path/path.dart' as p;
import 'package:win32/win32.dart';

/// Power-loss-safe, DPAPI-encrypted snapshot of the network profile.
///
/// Two fixed slots are kept in [dir]. A write always replaces the slot that is
/// *not* newest: a temporary file on the same volume is flushed, then moved
/// over the slot with `MoveFileEx(..., MOVEFILE_REPLACE_EXISTING |
/// MOVEFILE_WRITE_THROUGH)`. The newest slot therefore survives a crash during
/// any write, and [read] falls back to the older slot when the newest is
/// damaged. Both slots damaged is data loss, so [read] throws instead of
/// returning null.
///
/// Only the fixed file names below are touched, and nothing is stored as
/// plaintext: the payload is encrypted with the current user's DPAPI key.
class NetworkSnapshot {
  NetworkSnapshot(this.dir);

  final Directory dir;

  static const _slots = ['network.snapshot.a', 'network.snapshot.b'];
  static const _temp = 'network.snapshot.tmp';
  static const _magic = 0x53504e53; // "SPNS"
  static const _version = 1;
  static const _header = 13;
  static const _maxBytes = 8 << 20;
  static final _entropy = utf8.encode('seal-player/network-snapshot/v1');

  String _slot(int slot) => p.join(dir.path, _slots[slot]);

  /// Newest valid snapshot, or null when neither slot exists.
  ///
  /// Throws [FileSystemException] when at least one slot exists but none is
  /// readable.
  Future<String?> read() async {
    final best = await _newest();
    if (best != null) return best.data;
    for (final name in _slots) {
      if (await File(p.join(dir.path, name)).exists()) {
        throw FileSystemException('network snapshot is corrupt', dir.path);
      }
    }
    return null;
  }

  Future<void> write(String data) async {
    await dir.create(recursive: true);
    final newest = await _newest();
    // Replace the older slot so the newest stays readable throughout.
    final slot = newest == null ? 0 : 1 - newest.slot;
    final generation = (newest?.generation ?? 0) + 1;
    final encrypted = _protect(_payload(generation, data));
    if (encrypted.length > _maxBytes) {
      throw const FormatException('snapshot too large');
    }
    final temp = File(p.join(dir.path, _temp));
    await temp.writeAsBytes(encrypted, flush: true);
    _move(temp.path, _slot(slot));
  }

  Future<void> clear() async {
    for (final name in [..._slots, _temp]) {
      final file = File(p.join(dir.path, name));
      if (await file.exists()) await file.delete();
    }
  }

  Future<({int slot, int generation, String data})?> _newest() async {
    ({int slot, int generation, String data})? best;
    for (var slot = 0; slot < _slots.length; slot++) {
      final file = File(_slot(slot));
      if (!await file.exists()) continue;
      try {
        if (await file.length() > _maxBytes) throw const FormatException('snapshot');
        final raw = await file.readAsBytes();
        if (raw.length > _maxBytes) throw const FormatException('snapshot');
        final (generation, data) = _parse(_unprotect(raw));
        if (best == null || generation > best.generation) {
          best = (slot: slot, generation: generation, data: data);
        }
      } on Object {
        // Damaged slot: the other one still answers.
      }
    }
    return best;
  }

  static Uint8List _payload(int generation, String data) {
    final bytes = utf8.encode(data);
    final out = ByteData(_header + bytes.length)
      ..setUint32(0, _magic, Endian.big)
      ..setUint8(4, _version)
      ..setUint64(5, generation, Endian.big);
    final result = out.buffer.asUint8List();
    result.setRange(_header, result.length, bytes);
    return result;
  }

  static (int, String) _parse(Uint8List payload) {
    if (payload.length < _header) throw const FormatException('snapshot');
    final view = ByteData.sublistView(payload);
    if (view.getUint32(0, Endian.big) != _magic ||
        view.getUint8(4) != _version) {
      throw const FormatException('snapshot');
    }
    return (
      view.getUint64(5, Endian.big),
      utf8.decode(payload.sublist(_header)),
    );
  }

  static Uint8List _protect(Uint8List plain) => _dpapi(plain, protect: true);

  static Uint8List _unprotect(Uint8List encrypted) =>
      _dpapi(encrypted, protect: false);

  /// DPAPI round trip bound to this user and to [_entropy].
  static Uint8List _dpapi(Uint8List input, {required bool protect}) {
    final inBlob = calloc<CRYPT_INTEGER_BLOB>();
    final outBlob = calloc<CRYPT_INTEGER_BLOB>();
    final inBytes = calloc<Uint8>(input.length);
    final entropyBlob = calloc<CRYPT_INTEGER_BLOB>();
    final entropyBytes = calloc<Uint8>(_entropy.length);
    try {
      inBytes.asTypedList(input.length).setAll(0, input);
      inBlob.ref
        ..cbData = input.length
        ..pbData = inBytes;
      entropyBytes.asTypedList(_entropy.length).setAll(0, _entropy);
      entropyBlob.ref
        ..cbData = _entropy.length
        ..pbData = entropyBytes;
      final result = protect
          ? CryptProtectData(
              inBlob,
              null,
              entropyBlob,
              null,
              1, // CRYPTPROTECT_UI_FORBIDDEN
              outBlob,
            )
          : CryptUnprotectData(
              inBlob,
              null,
              entropyBlob,
              null,
              1, // CRYPTPROTECT_UI_FORBIDDEN
              outBlob,
            );
      if (!result.value) {
        throw FileSystemException(
          'DPAPI ${protect ? 'protect' : 'unprotect'} failed '
          '(error ${result.error.code})',
        );
      }
      return Uint8List.fromList(
        outBlob.ref.pbData.asTypedList(outBlob.ref.cbData),
      );
    } finally {
      if (outBlob.ref.pbData != nullptr) LocalFree(HLOCAL(outBlob.ref.pbData));
      calloc
        ..free(inBlob)
        ..free(outBlob)
        ..free(inBytes)
        ..free(entropyBlob)
        ..free(entropyBytes);
    }
  }

  static void _move(String from, String to) {
    final src = from.toNativeUtf16();
    final dst = to.toNativeUtf16();
    try {
      final result = MoveFileEx(
        PCWSTR(src),
        PCWSTR(dst),
        MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH,
      );
      if (!result.value) {
        throw FileSystemException(
          'move failed (error ${result.error.code})',
          from,
        );
      }
    } finally {
      malloc
        ..free(src)
        ..free(dst);
    }
  }
}
