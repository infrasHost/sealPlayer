import 'dart:ffi';
import 'dart:isolate';

import 'package:ffi/ffi.dart';
import 'package:win32/win32.dart' show GetLastError;

final _winHttp = DynamicLibrary.open('winhttp.dll');
final _open = _winHttp
    .lookupFunction<
      Pointer<Void> Function(
        Pointer<Utf16>,
        Uint32,
        Pointer<Utf16>,
        Pointer<Utf16>,
        Uint32,
      ),
      Pointer<Void> Function(
        Pointer<Utf16>,
        int,
        Pointer<Utf16>,
        Pointer<Utf16>,
        int,
      )
    >('WinHttpOpen');
final _connect = _winHttp
    .lookupFunction<
      Pointer<Void> Function(Pointer<Void>, Pointer<Utf16>, Uint16, Uint32),
      Pointer<Void> Function(Pointer<Void>, Pointer<Utf16>, int, int)
    >('WinHttpConnect');
final _openRequest = _winHttp
    .lookupFunction<
      Pointer<Void> Function(
        Pointer<Void>,
        Pointer<Utf16>,
        Pointer<Utf16>,
        Pointer<Utf16>,
        Pointer<Utf16>,
        Pointer<Pointer<Utf16>>,
        Uint32,
      ),
      Pointer<Void> Function(
        Pointer<Void>,
        Pointer<Utf16>,
        Pointer<Utf16>,
        Pointer<Utf16>,
        Pointer<Utf16>,
        Pointer<Pointer<Utf16>>,
        int,
      )
    >('WinHttpOpenRequest');
final _setTimeouts = _winHttp
    .lookupFunction<
      Int32 Function(Pointer<Void>, Int32, Int32, Int32, Int32),
      int Function(Pointer<Void>, int, int, int, int)
    >('WinHttpSetTimeouts');
final _setOption = _winHttp
    .lookupFunction<
      Int32 Function(Pointer<Void>, Uint32, Pointer<Void>, Uint32),
      int Function(Pointer<Void>, int, Pointer<Void>, int)
    >('WinHttpSetOption');
final _setCredentials = _winHttp
    .lookupFunction<
      Int32 Function(
        Pointer<Void>,
        Uint32,
        Uint32,
        Pointer<Utf16>,
        Pointer<Utf16>,
        Pointer<Void>,
      ),
      int Function(
        Pointer<Void>,
        int,
        int,
        Pointer<Utf16>,
        Pointer<Utf16>,
        Pointer<Void>,
      )
    >('WinHttpSetCredentials');
final _send = _winHttp
    .lookupFunction<
      Int32 Function(
        Pointer<Void>,
        Pointer<Utf16>,
        Uint32,
        Pointer<Void>,
        Uint32,
        Uint32,
        UintPtr,
      ),
      int Function(
        Pointer<Void>,
        Pointer<Utf16>,
        int,
        Pointer<Void>,
        int,
        int,
        int,
      )
    >('WinHttpSendRequest');
final _receive = _winHttp
    .lookupFunction<
      Int32 Function(Pointer<Void>, Pointer<Void>),
      int Function(Pointer<Void>, Pointer<Void>)
    >('WinHttpReceiveResponse');
final _queryOption = _winHttp
    .lookupFunction<
      Int32 Function(Pointer<Void>, Uint32, Pointer<Void>, Pointer<Uint32>),
      int Function(Pointer<Void>, int, Pointer<Void>, Pointer<Uint32>)
    >('WinHttpQueryOption');
final _close = _winHttp
    .lookupFunction<Int32 Function(Pointer<Void>), int Function(Pointer<Void>)>(
      'WinHttpCloseHandle',
    );

const _namedProxy = 3;
const _secureRequest = 0x00800000;
const _receiveResponseTimeout = 7;
const _securityKeyBitness = 36;
const _clientCertificate = 47;
const _disableFeatures = 63, _disableCookiesAndRedirects = 3;
const _autoLogonPolicy = 77, _neverAutoLogon = 2;
const _secureProtocols = 84, _tls12 = 0x0800, _tls13 = 0x2000;
const _proxyCredentials = 1, _basic = 1;
const _resendRequest = 12032;

/// Give Windows one opportunity to build the chain. The original request
/// still needs a successful Dart TLS handshake before sending any data.
/// Returns zero after a verified handshake, a WinHTTP error, or -1 if the
/// route or response cannot be verified as an HTTPS connection.
Future<int> refreshWindowsTls(Uri target, Uri proxy, Duration timeout) {
  final budget = timeout > const Duration(milliseconds: 500)
      ? timeout - const Duration(milliseconds: 500)
      : timeout;
  final milliseconds = budget.inMilliseconds.clamp(1, 5000);
  // Only the origin goes to the worker. The request never carries app data.
  final origin = Uri(
    scheme: target.scheme,
    host: target.host,
    port: target.port,
  );
  return Isolate.run(() => _probe(origin, proxy, milliseconds)).timeout(
    Duration(milliseconds: milliseconds),
    onTimeout: () => 12002, // ERROR_WINHTTP_TIMEOUT
  );
}

int _probe(Uri target, Uri proxy, int milliseconds) => using((arena) {
  if (target.scheme != 'https' || proxy.host != '127.0.0.1') return -1;
  final split = proxy.userInfo.indexOf(':');
  if (split < 1 || split == proxy.userInfo.length - 1) return -1;

  int failure() {
    final code = GetLastError().code;
    return code == 0 ? -1 : code;
  }

  // Warm the helper and its FFI binding in this isolate. Lazy compilation
  // or symbol lookup after a WinHTTP failure can clear the thread error.
  failure();

  Pointer<Utf16> wide(String value) => value.toNativeUtf16(allocator: arena);
  bool own(Pointer<Void> handle) {
    if (handle == nullptr) return false;
    arena.using(handle, _close);
    return true;
  }

  final value = arena<Uint32>();
  bool option(Pointer<Void> handle, int name, int flag) {
    value.value = flag;
    return _setOption(handle, name, value.cast(), sizeOf<Uint32>()) != 0;
  }

  final session = _open(
    wide('Seal Player'),
    _namedProxy,
    wide('127.0.0.1:${proxy.port}'),
    nullptr,
    0,
  );
  if (!own(session) ||
      _setTimeouts(
            session,
            milliseconds,
            milliseconds,
            milliseconds,
            milliseconds,
          ) ==
          0 ||
      !(option(session, _secureProtocols, _tls12 | _tls13) ||
          option(session, _secureProtocols, _tls12))) {
    return failure();
  }
  final connection = _connect(session, wide(target.host), target.port, 0);
  if (!own(connection)) return failure();
  final request = _openRequest(
    connection,
    wide('HEAD'),
    wide('/'),
    nullptr,
    nullptr,
    nullptr,
    _secureRequest,
  );
  if (!(own(request) &&
      option(request, _receiveResponseTimeout, milliseconds) &&
      option(request, _disableFeatures, _disableCookiesAndRedirects) &&
      option(request, _autoLogonPolicy, _neverAutoLogon) &&
      _setOption(request, _clientCertificate, nullptr, 0) != 0 &&
      _setCredentials(
            request,
            _proxyCredentials,
            _basic,
            wide(proxy.userInfo.substring(0, split)),
            wide(proxy.userInfo.substring(split + 1)),
            nullptr,
          ) !=
          0)) {
    return failure();
  }
  int send() {
    if (_send(request, nullptr, 0, nullptr, 0, 0, 0) == 0) return failure();
    return 0;
  }

  var result = send();
  if (result == _resendRequest) result = send();
  if (result != 0) return result;

  // A response from the plaintext proxy does not provide a TLS session key.
  // The handshake is enough; there is no need to wait for the HEAD response.
  final length = arena<Uint32>()..value = sizeOf<Uint32>();
  if (_queryOption(request, _securityKeyBitness, value.cast(), length) != 0 &&
      value.value > 0) {
    return 0;
  }
  if (_receive(request, nullptr) == 0) return failure();
  length.value = sizeOf<Uint32>();
  if (_queryOption(request, _securityKeyBitness, value.cast(), length) == 0) {
    return failure();
  }
  return value.value > 0 ? 0 : -1;
});
