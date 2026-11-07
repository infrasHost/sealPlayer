#!/usr/bin/env python3
"""Prepare the three bundled MiSans variable fonts for a build.

The official zip archives are downloaded by a human and dropped, unextracted,
into ``MiSans Global _ALL/`` (see the README in that directory). Nothing in
this directory or the generated font files is committed: outputs go to ignored
build-time directories. This script is called automatically by
``tool/package.sh`` and ``tool/build_windows.ps1`` before any build step, and
can also be run manually from the repository root.

Only the file names are changed (spaces removed for cross-platform tooling).
The font bytes, glyphs and name tables are copied verbatim.
"""

from __future__ import annotations

import argparse
import hashlib
import sys
import zipfile
from pathlib import Path

DOWNLOAD_URL = "https://hyperos.mi.com/font/zh/download/"

# (zip filename, exact archive member, exact uncompressed size, stable output name)
FONTS: tuple[tuple[str, str, int, str], ...] = (
    ("MiSans.zip", "MiSans/MiSans VF.ttf", 20_000_736, "MiSansVF.ttf"),
    (
        "MiSans Latin.zip",
        "MiSans Latin/MiSans Latin VF.ttf",
        382_760,
        "MiSansLatinVF.ttf",
    ),
    (
        "MiSans TC.zip",
        "MiSans TC/Misans TC VF.ttf",
        9_831_792,
        "MiSansTCVF.ttf",
    ),
)

NOTICE = """\
MiSans VF / MiSans Latin VF / Misans TC VF
Copyright (c) Xiaomi Inc. All rights reserved.

This software uses MiSans fonts. These font files are bundled unmodified as
part of this application under the "MiSans Font Intellectual Property License
Agreement". They are not offered as a standalone download and must not be
redistributed separately from the application.

License (full text, official): <https://hyperos.mi.com/font/zh/download/>
License PDF: <https://hyperos.mi.com/font-download/MiSans字体知识产权许可协议.pdf>

This notice is a copyright and attribution statement, not the license text.
"""


def fatal(message: str) -> None:
    """Abort the build with actionable instructions (no silent font fallback)."""
    print(f"FATAL: {message}", file=sys.stderr)
    print("", file=sys.stderr)
    print("Bundled MiSans fonts are required for this build.", file=sys.stderr)
    print(f"1. Download all official zips from {DOWNLOAD_URL}", file=sys.stderr)
    print(
        "2. Place them, unextracted and unrenamed, into 'MiSans Global _ALL/'",
        file=sys.stderr,
    )
    print("3. See 'MiSans Global _ALL/README.md' for details.", file=sys.stderr)
    raise SystemExit(1)


def write_if_changed(path: Path, data: bytes) -> bool:
    """Write only when the content differs, so repeat builds are idempotent."""
    digest = hashlib.sha256(data).digest()
    if path.is_file():
        try:
            if hashlib.sha256(path.read_bytes()).digest() == digest:
                return False
        except OSError:
            pass
    path.write_bytes(data)
    return True


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--root",
        type=Path,
        default=None,
        help="Repository root (defaults to the parent of tool/).",
    )
    args = parser.parse_args()
    root = (args.root or Path(__file__).resolve().parent.parent).resolve()
    if not root.is_dir():
        fatal(f"repository root does not exist: {root}")

    drop = root / "MiSans Global _ALL"
    if not drop.is_dir():
        fatal(f"missing font drop directory: {drop}")

    # Read and validate everything before writing anything, so a broken drop
    # directory never leaves a half-prepared build tree behind.
    extracted: dict[str, bytes] = {}
    for zip_name, member, expected, output_name in FONTS:
        archive = drop / zip_name
        if not archive.is_file():
            fatal(f"missing official archive: {archive.name}")
        try:
            with zipfile.ZipFile(archive) as zf:
                try:
                    zf.getinfo(member)
                except KeyError:
                    fatal(f"{zip_name} does not contain '{member}'")
                data = zf.read(member)
        except (zipfile.BadZipFile, OSError) as exc:
            fatal(f"cannot read {zip_name}: {exc}")
        if len(data) != expected:
            fatal(f"{member}: expected {expected} bytes, got {len(data)}")
        extracted[output_name] = data
        print(f"OK   {zip_name} -> {output_name} ({len(data):,} bytes)")

    targets = (
        root / "app" / "assets" / "fonts",
        root / "player" / "build" / "Release" / "fonts",
    )
    notice = NOTICE.encode("utf-8")
    for target in targets:
        target.mkdir(parents=True, exist_ok=True)
        changed = False
        for output_name, data in extracted.items():
            changed |= write_if_changed(target / output_name, data)
        changed |= write_if_changed(target / "NOTICE.txt", notice)
        print(f"{'updated' if changed else 'unchanged'}  {target}")

    print("Bundled MiSans VF fonts ready.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
