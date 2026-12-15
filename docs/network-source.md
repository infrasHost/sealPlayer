# Seal Player 2.3.2 — network component source companion

Keep `SealPlayer-2.3.2-network-source.zip` beside the Windows setup and portable ZIP, with the same release checksums. Third-party components remain subject to their respective licenses.

- `mihomo.tar.gz`: source tree of `MetaCubeX/mihomo` at `faf5a5e0a2d72a31bac4de4f50e4f2250312fd23`. Includes its license, Makefile and `.github/workflows/build.yml`. The tree reconstructed from the archive matches Git tree `f58d843c0a84ced0a91be6287a7c235be7fe93b3`.
- `mihomo-build.commit`: exact signed commit object (without Git's storage header) for offline VCS stamping. It is not a private key. The original build used a modified checkout.
- `vendor.tar.gz` and `toolchain.tar.gz`: the vendor tree and patched Go distribution from the upstream Alpha release, verified against the fixed asset IDs and SHA-256 in `lock.json`. Vendor includes third-party notices. Do not substitute a newer rolling Alpha. The compiler targets Windows; it runs on a Linux x86_64 build host.
- `ca-certificates.crt`: the public PEM data actually embedded as `component/ca._CaCertificates` in the verified Windows EXE. Upstream replaced the empty source file with the build runner's CA bundle. The preparer checks the pinned binary, PEM digest and the exact pointer, length and capacity of the embedded Go byte slice. Nothing is installed into the host certificate store.
- `rebuild-mihomo.sh`: recreates the Git tree, adds the CA and vendor inputs and runs the supplied Go toolchain with offline module resolution and the Windows amd64-v1 flags and link-time metadata used by the pinned build. On a disposable Linux x86_64 host, verify the companion against the external release checksum, unpack it into a fresh directory and run `sh rebuild-mihomo.sh`. The script prints the output digest; including the inputs is not evidence of a successful byte-identical rebuild.

This companion covers the bundled mihomo executable. The player and libmpv have separate source and license information in the Windows package. Before publication, verify the applicable third-party distribution terms and release checklist.
