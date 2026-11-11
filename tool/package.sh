#!/usr/bin/env bash
# Build a complete, distributable sealPlayer into dist/.
#
# Layout produced:
#   dist/
#   ├─ sealplayer.exe            # Flutter shell (release)
#   ├─ flutter_windows.dll, *.dll, data/   # shell runtime
#   └─ player/                   # Qt/libmpv player subprocess + its runtime
#      ├─ sealPlayer-player.exe
#      ├─ libmpv-2.dll, libcrypto-3-x64.dll, Qt6*.dll, platforms/, ...
#      └─ qml/, i18n/, fonts/
#
# The shell locates the player at player/sealPlayer-player.exe next to its own
# exe (see AppState._resolvePlayerPath). Run this whole script in ONE shell
# invocation — this machine drops freshly-created files between separate calls.
#
# Overridable toolchain paths: ROOT, FLUTTER, CMAKE, QT_DIR, OPENSSL_DIR,
# WINDEPLOYQT. Each defaults to the original build machine below; set a
# same-named environment variable to retarget another VS/Qt install, e.g.
#   QT_DIR=C:/Qt/6.11.3/msvc2022_64 FLUTTER=/d/flutter/bin/flutter ./tool/package.sh
# DIST is always derived from ROOT.
set -euo pipefail

ROOT="${ROOT:-/d/Git/sealPlayer}"
FLUTTER="${FLUTTER:-/c/flutter/bin/flutter}"
CMAKE="${CMAKE:-/c/Program Files/Microsoft Visual Studio/2022/Enterprise/Common7/IDE/CommonExtensions/Microsoft/CMake/CMake/bin/cmake.exe}"
QT_DIR="${QT_DIR:-C:/Qt/6.11.3/msvc2022_64}"
OPENSSL_DIR="${OPENSSL_DIR:-C:/Qt/Tools/OpenSSLv3_5/Win_x64}"
WINDEPLOYQT="${WINDEPLOYQT:-/c/Qt/6.11.3/msvc2022_64/bin/windeployqt.exe}"
DIST="$ROOT/dist"
# Toolchain versions asserted by tool/pe_audit.py against PE version resources.
# Keep these in sync with QT_DIR / OPENSSL_DIR (a stale toolchain must fail).
QT_EXPECT="${QT_EXPECT:-6.11}"
OPENSSL_EXPECT="${OPENSSL_EXPECT:-3.5}"

VERSION_LINE=$(grep -E '^version:[[:space:]]*[0-9]+\.[0-9]+\.[0-9]+\+[0-9]+[[:space:]]*$' \
  "$ROOT/app/pubspec.yaml" | head -n 1)
if [ -z "$VERSION_LINE" ]; then
  echo "FATAL: app/pubspec.yaml version must use MAJOR.MINOR.PATCH+BUILD"
  exit 1
fi
VERSION=${VERSION_LINE#version: }
GIT_COMMIT=$(git -C "$ROOT" rev-parse --short=8 HEAD 2>/dev/null || printf 'unknown')
if [ -n "$(git -C "$ROOT" status --porcelain)" ] && [ "$GIT_COMMIT" != "unknown" ]; then
  GIT_COMMIT="${GIT_COMMIT}-dirty"
fi

echo "=========================================="
echo " sealPlayer packaging -> $DIST"
echo " version: v$VERSION · $GIT_COMMIT"
echo "=========================================="

# --- 0. Prepare bundled MiSans VF fonts -----------------------------------
# The official zips live in "MiSans Global _ALL/" and are never committed.
# pubspec.yaml references the extracted files, so this must run before both
# the Flutter build and the player build. A missing/invalid archive is fatal
# (fail loud instead of silently shipping a system-font build).
echo "=== [0/5] Prepare bundled fonts ==="
cd "$ROOT"
python tool/prepare_fonts.py

# --- 1. Build and test the Qt/libmpv player (Release) ---------------------
echo "=== [1/5] Configure + build player ==="
"$CMAKE" -S "$ROOT/player" -B "$ROOT/player/build" \
  -G "Visual Studio 17 2022" -A x64 \
  -DCMAKE_PREFIX_PATH="$QT_DIR" \
  -DOPENSSL_ROOT_DIR="$OPENSSL_DIR" \
  -DBUILD_TESTING=ON
# Build twice. After a QML_ELEMENT class such as MpvPlayer gains, loses or
# reorders methods, signals or properties, the first incremental build with
# this generator regenerates the metatypes JSON but not
# SealPlayer/sealPlayer-player.qmltypes, so qmlcachegen compiles the QML
# against the old types. Qt 6.9 AOT code calls C++ methods by index, and that
# build calls the wrong method at run time (for example, a crash on close).
# The second pass brings the type registration and the compiled QML up to
# date; when nothing is stale it does next to nothing.
for PASS in 1 2; do
  echo "--- player build pass $PASS/2"
  "$CMAKE" --build "$ROOT/player/build" --config Release \
    --target sealPlayer-player sealPlayer-player-tests sealPlayer-player-mpv-tests -j 4
done
"$CMAKE" --build "$ROOT/player/build" --config Release \
  --target RUN_TESTS

PLAYER_OUT="$ROOT/player/build/Release"
test -f "$PLAYER_OUT/sealPlayer-player.exe" || { echo "FATAL: player exe not built"; exit 1; }

# --- 2. Stage Qt runtime for the player -----------------------------------
echo "=== [2/5] windeployqt for player ==="
"$WINDEPLOYQT" --release --compiler-runtime --qmldir "$ROOT/player/qml" \
  "$PLAYER_OUT/sealPlayer-player.exe"

# --- 3. Build the Flutter shell (release) ---------------------------------
echo "=== [3/5] Build Flutter shell (release) ==="
cd "$ROOT/app"
"$FLUTTER" build windows --release \
  --dart-define="SEALPLAYER_GIT_COMMIT=$GIT_COMMIT"
SHELL_OUT="$ROOT/app/build/windows/x64/runner/Release"
test -f "$SHELL_OUT/sealplayer.exe" || { echo "FATAL: shell exe not built"; exit 1; }

# --- 4. Assemble dist/ ----------------------------------------------------
echo "=== [4/5] Assemble dist/ ==="
# Clear the previous build. A copy of the packaged app may still be running
# from dist/, which locks the directory on Windows: deleting the folder itself
# then fails with "Device or resource busy" and kills the whole package. Clear
# the contents instead and keep the folder.
rm -rf "$DIST" 2>/dev/null || true
rm -rf "$DIST"/* "$DIST"/.[!.]* 2>/dev/null || true
mkdir -p "$DIST"
# Shell + its runtime.
cp -r "$SHELL_OUT"/. "$DIST/"
# The Flutter CMake install step already copied the deployed player under
# SHELL_OUT/player. Keep this fallback for older generated build directories.
if [ ! -f "$DIST/player/sealPlayer-player.exe" ]; then
  mkdir -p "$DIST/player"
  cp -r "$PLAYER_OUT"/. "$DIST/player/"
fi
# Idempotent fallback for the bundled runtime DLLs. install(DIRECTORY ...) in
# app/windows/CMakeLists.txt copies the player bundle but does not guarantee
# newly-added files are present in an existing build tree, and windeployqt's
# --compiler-runtime is only a secondary source for the base CRT. The shell
# exe and the player exe each search for DLLs in their OWN directory and
# dist/player/ does NOT fall back to dist/, so stage both explicitly.
# cp -n never overwrites a file already delivered by CMake / windeployqt.
RUNTIME_DIR="$ROOT/tool/runtime"
mkdir -p "$DIST/player"
for _crt in MSVCP140.dll VCRUNTIME140.dll VCRUNTIME140_1.dll; do
  cp -n "$RUNTIME_DIR/$_crt" "$DIST/"
done
cp -n "$RUNTIME_DIR"/*.dll "$DIST/player/"
# The Qt player loads the bundled MiSans VF fonts from <exe>/fonts/. The shell
# gets its own copies via data/flutter_assets (declared in pubspec.yaml), so
# stage a second set for the child process. Both are produced by [0/5].
mkdir -p "$DIST/player/fonts"
cp "$ROOT/app/assets/fonts/MiSansVF.ttf" \
   "$ROOT/app/assets/fonts/MiSansLatinVF.ttf" \
   "$ROOT/app/assets/fonts/MiSansTCVF.ttf" \
   "$ROOT/app/assets/fonts/NOTICE.txt" \
   "$DIST/player/fonts/"
# Drop debug artifacts we don't ship.
find "$DIST" -name '*.pdb' -delete 2>/dev/null || true
find "$DIST" -name '*.exp' -delete 2>/dev/null || true
find "$DIST" -name '*.lib' -delete 2>/dev/null || true
# install(DIRECTORY ...) never deletes files already in SHELL_OUT/player, so a
# stale test exe from an earlier build survives a corrected exclusion rule.
# Drop it here; the reverse check in step 5 still fails the build if anything
# unexpected remains.
find "$DIST" -type f -iname '*test*.exe' -delete 2>/dev/null || true
# The Lua event reporter is gone: install(DIRECTORY ...) also never deletes
# stale files, so an older incremental build tree could still ship a copied
# Lua reporter. The player loads no scripts, so drop the directory.
rm -rf "$DIST/player/scripts"
# Fail loudly if any Lua script still made it into the release payload.
# Capture first (no pipe: with `set -o pipefail`, grep -q closing the pipe
# early would make find fail with SIGPIPE and mask the real match).
LUA_LEFT="$(find "$DIST" -type f -iname '*.lua' -print -quit 2>/dev/null || true)"
if [ -n "$LUA_LEFT" ]; then
  echo "FAIL  unexpected Lua script in dist/: $LUA_LEFT"
  exit 1
fi

# --- 5. Verify the distributable layout -----------------------------------
echo "=== [5/5] Verify dist/ ==="
check() { if [ -e "$DIST/$1" ]; then echo "OK   $1"; else echo "MISS $1"; MISSING=1; fi; }
MISSING=0
check "sealplayer.exe"
check "flutter_windows.dll"
check "data/flutter_assets"
check "player/sealPlayer-player.exe"
check "player/libmpv-2.dll"
check "player/libcrypto-3-x64.dll"
check "player/Qt6Core.dll"
check "player/Qt6Quick.dll"
check "player/platforms/qwindows.dll"
check "player/i18n/sealplayer_en_US.qm"
check "player/i18n/sealplayer_zh_CN.qm"
# Frameless-window + Fluent UI runtime (staged by the player's CMake POST_BUILD,
# NOT by windeployqt — it can't see the vendored FluentUI plugin's deps).
check "player/QWKCore.dll"
check "player/QWKQuick.dll"
check "player/Qt6Widgets.dll"
check "player/qml/FluentUI/fluentuiplugin.dll"
# Bundled MiSans VF fonts for the player subprocess.
check "player/fonts/MiSansVF.ttf"
check "player/fonts/MiSansLatinVF.ttf"
check "player/fonts/MiSansTCVF.ttf"
check "player/fonts/NOTICE.txt"
# Bundled runtime DLLs. Two independent DLL search roots: dist/ (shell) and
# dist/player/ (player child). dist/player/ does NOT fall back to dist/, so
# both directories must be checked. See docs/clean_machine_acceptance.md.
check "player/vulkan-1.dll"
check "player/MSVCP140.dll"
check "player/VCRUNTIME140.dll"
check "player/VCRUNTIME140_1.dll"
check "MSVCP140.dll"
check "VCRUNTIME140.dll"
check "VCRUNTIME140_1.dll"
# The shell's font assets are staged by Flutter itself; verify by name rather
# than by a hard-coded path, which the toolchain is free to change.
FONT_COUNT=$(find "$DIST/data/flutter_assets" -type f -name 'MiSans*VF.ttf' 2>/dev/null | wc -l)
if [ "$FONT_COUNT" -ne 3 ]; then
  echo "FATAL: expected 3 bundled MiSans VF fonts in data/flutter_assets, found $FONT_COUNT"
  exit 1
fi
echo "OK   data/flutter_assets bundled fonts (3)"
# Theme-aware brand logos used by the About page. The static exe / tray ICO is
# compiled into the executable's resource section and needs no dist check.
check "data/flutter_assets/assets/logo/sealplayer_logo_day.png"
check "data/flutter_assets/assets/logo/sealplayer_logo_night.png"
# Reverse check: the Flutter CMake install step (and the fallback copy above)
# must not leak any test executable into the distributable. Fail hard if one
# slips through, so a broken exclusion rule can't silently ship test binaries.
TEST_EXES=$(find "$DIST" -type f -iname '*test*.exe' 2>/dev/null || true)
if [ -n "$TEST_EXES" ]; then
  echo "FATAL: test executables found in dist/ (must not ship):"
  printf '%s\n' "$TEST_EXES"
  exit 1
fi
# Guard: no Text / FluText may render external strings with Qt's AutoText.
python "$ROOT/tool/check_qml_textformat.py" "$ROOT/player/qml" || exit 1
# Guard: every obscured Flutter field must declare a password keyboard, or
# Windows raises the IME candidate window over password inputs.
python "$ROOT/tool/check_password_fields.py" || exit 1
# Static PE import-table audit: catches load-time deps the layout check above
# cannot see (libmpv's ordinary vulkan-1.dll import, both exes' VC CRT), and
# pins Qt / OpenSSL versions from PE version resources. QT_EXPECT /
# OPENSSL_EXPECT are overridable; keep them in sync with QT_DIR / OPENSSL_DIR.
python "$ROOT/tool/pe_audit.py" "$DIST" \
  --expect-qt "$QT_EXPECT" --expect-openssl "$OPENSSL_EXPECT" || exit 1
echo "------------------------------------------"
if [ "$MISSING" = "0" ]; then
  echo "PACKAGE OK -> $DIST"
  du -sh "$DIST" 2>/dev/null | awk '{print "dist size: "$1}'
else
  echo "PACKAGE INCOMPLETE — see MISS lines above"
  exit 1
fi
