# mihomo source and build inputs

Publish the Windows installer, portable ZIP and `SHA256SUMS.txt`. Include the following links next to the downloads in the GitHub release notes and verify that recipients can obtain the complete corresponding source. Keep the links available for as long as the binary is distributed. The packaged `licenses/mihomo.txt` also lists them.

- [mihomo v1.19.35 source and build scripts](https://github.com/MetaCubeX/mihomo/archive/af0c8cd6fe314e01cad8bb6bfbe3df717262a1a0.tar.gz)
- [Dependencies](https://github.com/MetaCubeX/mihomo/releases/download/v1.19.35/vendor.tar.gz) and [patched Go toolchain](https://github.com/MetaCubeX/mihomo/releases/download/v1.19.35/toolchain.tar.gz)
- [Upstream release](https://github.com/MetaCubeX/mihomo/releases/tag/v1.19.35) and [GPL-3.0](https://github.com/MetaCubeX/mihomo/blob/af0c8cd6fe314e01cad8bb6bfbe3df717262a1a0/LICENSE)

## Optional offline copy

For local verification, run `python -I -X utf8 tool/network_source.py docs/local/mihomo-source.zip` with Python 3.11 or newer after fetching the pinned dependencies. This archive stays out of the release and its checksums.

- `mihomo.tar.gz` contains the [v1.19.35 source](https://github.com/MetaCubeX/mihomo/tree/af0c8cd6fe314e01cad8bb6bfbe3df717262a1a0), including the license, Makefile and `.github/workflows/build.yml`. The reconstructed Git tree is `cd07c052af3b35000a509623f58dc7ff2247f098`.
- `mihomo-build.commit`: exact signed commit object (without Git's storage header) for offline VCS stamping. It is not a private key. The original build used a modified checkout.
- `vendor.tar.gz` and `toolchain.tar.gz` come from the [upstream v1.19.35 release](https://github.com/MetaCubeX/mihomo/releases/tag/v1.19.35). Their asset IDs and SHA-256 digests are in `lock.json`. Vendor includes third-party notices. The patched Go 1.26.12 compiler runs on Linux x86_64 and targets Windows.
- `ca-certificates.crt`: the public PEM data actually embedded as `component/ca._CaCertificates` in the verified Windows EXE. Upstream replaced the empty source file with the build runner's CA bundle. The preparer checks the pinned binary, PEM digest and the exact pointer, length and capacity of the embedded Go byte slice. Nothing is installed into the host certificate store.
- `rebuild-mihomo.sh`: recreates the Git tree, adds the CA and vendor inputs and runs the supplied Go toolchain with offline module resolution and the Windows amd64-v1 flags and link-time metadata used by the pinned build. On a disposable Linux x86_64 host, verify the companion against the external release checksum, unpack it into a fresh directory and run `sh rebuild-mihomo.sh`. The script prints the output digest; including the inputs is not evidence of a successful byte-identical rebuild.

This companion covers the bundled mihomo executable. The player and libmpv have separate source and license information in the Windows package. Before publication, verify the applicable third-party distribution terms and release checklist.
