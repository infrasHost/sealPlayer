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
