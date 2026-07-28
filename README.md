# sealPlayer

A Windows Emby player, built as a **two-process** application modeled on the reference
implementation analyzed under `sampleplayer/`:

- **`app/`** — Flutter main shell (Dart). Handles Emby login, library browsing, and playback
  orchestration. Spawns the player subprocess and syncs playback progress back to the server.
- **`player/`** — Qt6 + libmpv player subprocess (C++). Owns decoding, rendering, subtitles, and
  audio/subtitle track switching.

The two communicate through an **encrypted startup-payload file** (main shell writes, player reads)
and a **stdout event stream** (player emits, main shell consumes). The full contract is in
[`docs/protocol.md`](docs/protocol.md).

## Status

First milestone (in progress): Emby login/browse, direct-stream playback, progress reporting,
subtitle loading, and audio/subtitle track switching. Value-add features (online subtitles,
danmaku, Anime4K upscaling) are deferred to later iterations.

## Layout

```
sealPlayer/
├─ app/            Flutter main shell (Dart)
├─ player/         Qt6 + libmpv player subprocess (C++)
├─ docs/           protocol.md — IPC / payload / event contract
├─ Emby.SDK/       Emby official SDK (API reference; not built)
└─ sampleplayer/   Reference binary (analysis only; not built)
```

## Prerequisites (Windows)

- Visual Studio 2022 (MSVC 14.4x + Windows SDK) — provides the C++ toolchain, CMake, and Ninja.
- Flutter SDK (stable) with Windows desktop enabled: `flutter config --enable-windows-desktop`.
- Qt 6.9.x (`msvc2022_64`) with Qt Quick / QML modules.
- libmpv (shinchiro dev build) placed under `player/third_party/mpv/`
  — see [`player/third_party/mpv/README.md`](player/third_party/mpv/README.md).

Initialize the Qt UI dependencies after cloning:

```sh
git submodule update --init --recursive
```

## Build

```powershell
# Main shell with validated version metadata and embedded Git commit
.\tool\build_windows.ps1 -Mode Release
```

```sh
# Complete distributable bundle, including the Qt/libmpv player
./tool/package.sh

# Player subprocess
cd player && cmake -B build -G Ninja -DCMAKE_PREFIX_PATH="C:/Qt/6.9.1/msvc2022_64" && cmake --build build
```

See `docs/protocol.md` for how the two processes talk to each other.
See `docs/versioning.md` for version bumps, build numbers, tags, and artifact
naming.
