# SealPlayer versioning standard

SealPlayer uses one public version for the complete Windows bundle: the Flutter
shell and the bundled Qt/libmpv player are released together.

## Canonical version

`app/pubspec.yaml` is the single source of truth and must use:

```yaml
version: MAJOR.MINOR.PATCH+BUILD
```

- `MAJOR`: incompatible application, data, or playback-protocol changes.
- `MINOR`: backward-compatible features and substantial UI capabilities.
- `PATCH`: backward-compatible fixes and small refinements.
- `BUILD`: a positive, monotonically increasing integer for every distributed
  binary, including rebuilds of the same semantic version.

Until 1.0, breaking changes may increment `MINOR`, but release notes must call
them out explicitly.

## Build identity

Every build also carries an eight-character lowercase Git commit hash injected
through `SEALPLAYER_GIT_COMMIT`:

```text
v0.1.0+1 · a1b2c3d4
```

Local builds from a modified worktree append `-dirty`. Direct `flutter run`
invocations that bypass the build scripts display `dev` instead of pretending
to be a reproducible release.

The About page reads the version/build number from Windows package metadata and
the commit from the compile-time define. Windows executable version resources
are generated from the same `pubspec.yaml` value.

## Release rules

1. Update `app/pubspec.yaml` once for the release.
2. Ensure `BUILD` is greater than every previously distributed build.
3. Commit all release changes and require a clean worktree.
4. Build with `tool/build_windows.ps1` or `tool/package.sh`; do not invoke a
   release build without commit injection.
5. Tag the release commit as `vMAJOR.MINOR.PATCH` and publish artifacts named
   `SealPlayer-MAJOR.MINOR.PATCH+BUILD-windows-x64`.

Only the semantic version is used for the Git tag. The build number and commit
hash remain artifact metadata so a rebuild never moves or reuses a release tag.

## Build toolchain

The player is built against a pinned, currently supported toolchain. Defaults
live in `tool/package.sh` and can be overridden with the same-named environment
variables (`QT_DIR`, `OPENSSL_DIR`, `WINDEPLOYQT`, `QT_EXPECT`,
`OPENSSL_EXPECT`).

| Component | Version | Support | Notes |
| --- | --- | --- | --- |
| Qt (MSVC 2022 x64) | 6.11.3 | standard support until 2027-03-17 | Qt LTS releases (6.8 / 6.12) are commercial-only; 6.9 / 6.10 are out of standard support |
| OpenSSL | 3.5.9 LTS | until 2030-04-08 | 3.0 reached EOL on 2026-09-07 |
| MSVC | VS2022 Enterprise, v143 (14.42) | — | CRT DLLs shipped app-local from `tool/runtime/` |

### Installing Qt 6.11.x on Windows

Qt 6.11 changed the online repository layout: archives live under
`qt6_6113/qt6_6113_msvc2022_64/`, while `aqtinstall` 3.3.0 still builds the old
`qt6_6113/qt6_6113/` path. Install through a local URL-rewrite proxy, or use the
Qt online installer. The verified command sequence was:

```bash
py -3.12 -m aqt -c <settings.ini> install-qt windows desktop 6.11.3 \
    win64_msvc2022_64 -O C:/Qt -b http://127.0.0.1:8765 \
    -m qtshadertools qt5compat
```

`settings.ini` must set `hash_algorithm = sha1` (Qt 6.11 publishes `.sha1`, not
`.sha256`) and point `[mirrors] trusted_mirrors` / `fallbacks` at the proxy,
otherwise archive checksums are fetched from the wrong mirror. Use a clean
build directory: the proxy rewrites only the 6.11.3 repository prefix.

Required modules: `qtbase`, `qtsvg`, `qtdeclarative`, `qttools`,
`qttranslations`, `qtshadertools`, `qt5compat` (`Main.qml` imports
`Qt5Compat.GraphicalEffects`), plus the bundled `d3dcompiler_47` / `opengl32sw`.

**Vendored QML/C++ submodules must be rebuilt with the same Qt** —
`player/third_party/qwindowkit` and `player/third_party/fluentui` are built with
`CMAKE_PREFIX_PATH=C:/Qt/6.11.3/msvc2022_64` and re-installed into their
`install/` trees. Binaries compiled against 6.9.3 fail at process start with
`0xC0000139` (entry point not found). Their `install/` products are local build
artifacts and are not tracked by this repository.

**Upgrading the toolchain requires a clean build tree.** Remove `player/build/`
(and `app/build/windows/x64/runner/Release/player/`) before packaging. CMake
caches `Qt6_DIR` and `OPENSSL_CRYPTO_LIBRARY`; an incremental build keeps
copying the old OpenSSL DLLs into `Release/`, and the Flutter `install(DIRECTORY)`
step then drags those stale files into `dist/`. `tool/pe_audit.py` catches the
result as `VERSION_MISMATCH`, but cleaning first is what actually fixes it.
Also reinstall `qt5compat` — `Main.qml` imports `Qt5Compat.GraphicalEffects`,
and a missing module makes the QML root fail to load.

### OpenSSL 3.5 binaries

Qt's `tools_opensslv3_x64` toolkit still ships 3.0.16, so the 3.5.9 LTS Windows
x64 binaries come from the `openssl-native` 3.5.9 NuGet package
(https://www.nuget.org/packages/openssl-native/3.5.9), which repackages upstream
OpenSSL under the Apache-2.0 / OpenSSL license. Extract `bin/`, `lib/`,
`include/` into `C:/Qt/Tools/OpenSSLv3_5/Win_x64/`. The DLL names stay
`libcrypto-3-x64.dll` / `libssl-3-x64.dll`, so CMake globs and package checks
are unchanged.

**TLS backend note**: the shipped Qt TLS plugins are `qcertonlybackend.dll` and
`qschannelbackend.dll` — HTTPS playback and subtitle downloads use Windows
Schannel, not OpenSSL. OpenSSL is retained as a supported bundled runtime (and
version-asserted by `tool/pe_audit.py`), but no shipped PE imports it. Check
`dist/player/tls/` after any toolchain upgrade: if `qopensslbackend.dll` appears,
OpenSSL becomes load-bearing for TLS and HTTPS must be re-verified.

`tool/pe_audit.py` asserts the `FileVersion` prefixes of `Qt6Core.dll`,
`Qt6Quick.dll`, `libcrypto-3-x64.dll` and `libssl-3-x64.dll` during
`tool/package.sh`, so a stale toolchain cannot silently ship.
