#!/bin/sh
# Use only after verifying the companion against the independent release sums.
# Linux x86_64, Git, tar, sha256sum. A clean disposable build environment only.
set -eu
inputs=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
(cd "$inputs" && sha256sum -c SHA256SUMS.txt)
work=$(mktemp -d); printf 'Build workspace: %s\n' "$work"
mkdir "$work/src" "$work/compiler"
tar -xzf "$inputs/mihomo.tar.gz" --strip-components=1 -C "$work/src"
tar -xzf "$inputs/toolchain.tar.gz" -C "$work/compiler"
cd "$work/src"
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
git init -q --object-format=sha1
git -c core.autocrlf=false add -f .
test "$(git write-tree)" = cd07c052af3b35000a509623f58dc7ff2247f098
revision=$(git hash-object -w -t commit "$inputs/mihomo-build.commit")
test "$revision" = af0c8cd6fe314e01cad8bb6bfbe3df717262a1a0
printf '%s\n' "$revision" > .git/shallow
git update-ref HEAD "$revision"
cp "$inputs/ca-certificates.crt" component/ca/ca-certificates.crt
tar -xzf "$inputs/vendor.tar.gz"
export GOROOT="$work/compiler/go" GOTOOLCHAIN=local GOPROXY=off GOSUMDB=off GOWORK=off GOENV=off
export GOOS=windows GOARCH=amd64 GOAMD64=v1 CGO_ENABLED=0
"$GOROOT/bin/go" version
"$GOROOT/bin/go" build -mod=vendor -tags with_gvisor -trimpath -ldflags "-extldflags --static -X 'github.com/metacubex/mihomo/constant.Version=v1.19.35' -X 'github.com/metacubex/mihomo/constant.BuildTime=Sat Dec 12 09:36:16 UTC 2026' -w -s -buildid=" -o "$work/mihomo.exe" .
sha256sum "$work/mihomo.exe"
printf 'Compare with the original pinned exe: 91252a65f22b21fe9185872f38b58e793c994bd2a3749df2327612c827eef292\n'
