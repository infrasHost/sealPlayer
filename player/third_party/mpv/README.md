# libmpv (shinchiro dev build)

This directory holds the libmpv development files consumed by the player subprocess. They are
**not** checked into the repo (see root `.gitignore`) — download them and drop them here.

## What to download

Grab a **mpv-dev** package (not the player build) from the shinchiro mpv-winbuild releases:

- https://github.com/shinchiro/mpv-winbuild-cmake/releases

Pick an `mpv-dev-x86_64-*.7z` (64-bit, MSVC-compatible). Extract it so this folder looks like:

```
player/third_party/mpv/
├─ include/
│  └─ mpv/
│     ├─ client.h
│     ├─ render.h
│     ├─ render_gl.h
│     └─ stream_cb.h
├─ libmpv-2.dll      # runtime DLL — copied next to the player .exe at build time
├─ libmpv.dll.a      # (mingw import lib) OR
└─ mpv.lib           # (MSVC import lib — generate from the .def if only .dll is shipped)
```

## Generating `mpv.lib` for MSVC (if the package ships only a .def / .dll)

The shinchiro dev package ships a `mpv.def`. From a VS2022 x64 developer prompt:

```bat
lib /def:mpv.def /name:libmpv-2.dll /out:mpv.lib /machine:x64
```

`CMakeLists.txt` looks for `include/mpv/client.h` and links against `mpv.lib` (falling back to
`libmpv.dll.a`) in this directory.
