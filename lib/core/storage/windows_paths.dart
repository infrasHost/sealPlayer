import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:path_provider_windows/path_provider_windows.dart';
import 'package:win32/win32.dart';

final String? packageLocalCache = _packageLocalCache();

String? _packageLocalCache() {
  if (!Platform.isWindows) return null;
  return using((arena) {
    final length = arena<Uint32>()..value = 0;
    final query = GetCurrentPackageFullName(length, null);
    if (query == APPMODEL_ERROR_NO_PACKAGE) return null;
    if (query != ERROR_INSUFFICIENT_BUFFER) {
      throw WindowsException(query.toHRESULT());
    }

    final fullName = arena.pwstrBuffer(length.value);
    final status = GetCurrentPackageFullName(length, fullName);
    if (status.isError) throw WindowsException(status.toHRESULT());

    // The family name omits the version and is shorter than the full name.
    final family = arena.pwstrBuffer(length.value);
    final result = PackageFamilyNameFromFullName(
      PCWSTR(fullName),
      length,
      family,
    );
    if (result.isError) throw WindowsException(result.toHRESULT());

    final local = SHGetKnownFolderPath(
      FOLDERID_LocalAppData.toNative(allocator: arena),
      KF_FLAG_NO_PACKAGE_REDIRECTION,
      null,
    );
    try {
      return p.join(
        local.toDartString(),
        'Packages',
        family.toDartString(),
        'LocalCache',
      );
    } finally {
      CoTaskMemFree(local);
    }
  });
}

// flutter_secure_storage asks path_provider for this directory on every access.
// It must use the same directory as Hive and the startup file guard.
class _PackagePaths extends PathProviderWindows {
  _PackagePaths(this.support);
  final String support;

  @override
  Future<String> getApplicationSupportPath() async => support;
}

Future<String> initializeSupportDirectory() async {
  final cache = packageLocalCache;
  if (cache != null) {
    // Keep existing MSIX data. Opening the virtual Roaming path can fall
    // through to a portable install's files when they were created first.
    final support = p.join(cache, 'Roaming', 'infrasHost', 'Seal Player');
    await Directory(support).create(recursive: true);
    PathProviderPlatform.instance = _PackagePaths(support);
  }
  return (await getApplicationSupportDirectory()).path;
}
