#!/usr/bin/env python3
"""Rebuild the SealPlayer logo assets from the two supplied design files.

The source files are SVGs that wrap a single 1254x1254 RGB PNG (they are
bitmaps, not vectors). Only the rounded square in the middle is wanted: the
surrounding white (day) / black (night) background is removed and the four
corners outside the squircle become transparent.

Outputs (paths relative to the repository root):

    app/assets/logo/sealplayer_logo_day.png      512x512 RGBA
    app/assets/logo/sealplayer_logo_night.png    512x512 RGBA
    app/windows/runner/resources/app_icon.ico    multi-size, night artwork

The Windows shell icon cannot follow the app theme, so the ICO always uses
the night artwork. The day artwork is used by the About page in light theme.

Pure standard library (no Pillow, no network). Usage:

    python tool/build_logo_assets.py
    python tool/build_logo_assets.py --day <svg> --night <svg>

The default sources are the two files in the current user's Downloads folder.
Keep the generated assets in sync by rerunning this script after replacing the
source artwork, then rebuild the Windows shell.
"""

from __future__ import annotations

import argparse
import base64
import math
import pathlib
import re
import struct
import zlib

# Measured once from the supplied 1254x1254 bitmaps: the rounded square spans
# (79, 82) .. (1171, 1174) with a ~280 px corner radius. BOX is exclusive on
# the right/bottom. Adjust only if the source artwork is redesigned.
BOX = (79, 82, 1171, 1174)
RADIUS = 280.0

LOGO_SIZE = 512
ICO_SIZES = (16, 32, 48, 64, 128, 256)
# Small entries use classic 32bpp DIBs (the format Windows resources have
# always used); large entries use PNG-compressed images to keep the ICO small.
ICO_DIB_MAX = 48

REPO_ROOT = pathlib.Path(__file__).resolve().parent.parent
DAY_DEFAULT = pathlib.Path.home() / "Downloads" / "海豹播放器_日间.svg"
NIGHT_DEFAULT = pathlib.Path.home() / "Downloads" / "海豹播放器_夜间.svg"


# --- PNG reading -----------------------------------------------------------

def decode_rgb_png(data: bytes):
    """Decode a non-interlaced 8-bit RGB PNG into a list of bytearray rows."""
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError("not a PNG file")
    pos, idat, ihdr = 8, [], None
    while pos < len(data):
        length = struct.unpack(">I", data[pos:pos + 4])[0]
        kind = data[pos + 4:pos + 8]
        chunk = data[pos + 8:pos + 8 + length]
        pos += 12 + length
        if kind == b"IHDR":
            ihdr = struct.unpack(">IIBBBBB", chunk)
        elif kind == b"IDAT":
            idat.append(chunk)
        elif kind == b"IEND":
            break
    if ihdr is None:
        raise ValueError("PNG has no IHDR")
    w, h, depth, color_type, _, _, interlace = ihdr
    if (depth, color_type, interlace) != (8, 2, 0):
        raise ValueError("expected non-interlaced 8-bit RGB PNG, got %r" % (ihdr,))
    raw = zlib.decompress(b"".join(idat))
    stride, bpp = w * 3, 3
    rows, prev, p = [], bytes(stride), 0
    for _ in range(h):
        filt = raw[p]
        p += 1
        line = bytearray(raw[p:p + stride])
        p += stride
        if filt == 1:
            for i in range(bpp, stride):
                line[i] = (line[i] + line[i - bpp]) & 255
        elif filt == 2:
            for i in range(stride):
                line[i] = (line[i] + prev[i]) & 255
        elif filt == 3:
            for i in range(stride):
                a = line[i - bpp] if i >= bpp else 0
                line[i] = (line[i] + ((a + prev[i]) >> 1)) & 255
        elif filt == 4:
            for i in range(stride):
                a = line[i - bpp] if i >= bpp else 0
                b = prev[i]
                c = prev[i - bpp] if i >= bpp else 0
                pp = a + b - c
                pa, pb, pc = abs(pp - a), abs(pp - b), abs(pp - c)
                predictor = a if (pa <= pb and pa <= pc) else (b if pb <= pc else c)
                line[i] = (line[i] + predictor) & 255
        elif filt != 0:
            raise ValueError("unsupported PNG filter %d" % filt)
        rows.append(line)
        prev = line
    return w, h, rows


def embedded_png(svg_path: pathlib.Path) -> bytes:
    text = svg_path.read_text(encoding="utf-8")
    found = re.findall(r'href="data:image/png;base64,([A-Za-z0-9+/=\s]+)"', text)
    if len(found) != 1:
        raise ValueError("%s: expected exactly one embedded PNG, found %d"
                         % (svg_path, len(found)))
    return base64.b64decode(re.sub(r"\s+", "", found[0]))


# --- PNG writing -----------------------------------------------------------

def png_chunk(kind: bytes, data: bytes) -> bytes:
    return (struct.pack(">I", len(data)) + kind + data
            + struct.pack(">I", zlib.crc32(kind + data) & 0xFFFFFFFF))


def encode_rgba_png(w: int, h: int, rows) -> bytes:
    ihdr = struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)
    raw = b"".join(b"\x00" + bytes(row) for row in rows)
    return (b"\x89PNG\r\n\x1a\n" + png_chunk(b"IHDR", ihdr)
            + png_chunk(b"IDAT", zlib.compress(raw, 9))
            + png_chunk(b"IEND", b""))


# --- Geometry --------------------------------------------------------------

def rounded_rect_sdf(x: float, y: float, w: float, h: float, r: float) -> float:
    """Signed distance to a rounded rectangle; negative means inside."""
    qx = abs(x - w / 2.0) - (w / 2.0 - r)
    qy = abs(y - h / 2.0) - (h / 2.0 - r)
    return math.hypot(max(qx, 0.0), max(qy, 0.0)) + min(max(qx, qy), 0.0) - r


def cut_squircle(rows, box, radius):
    """Crop to the rounded square and give everything outside it alpha=0."""
    left, top, right, bottom = box
    w, h = right - left, bottom - top
    out = []
    for y in range(h):
        row = bytearray(w * 4)
        src = rows[top + y]
        for x in range(w):
            distance = rounded_rect_sdf(x + 0.5, y + 0.5, w, h, radius)
            alpha = int(round(max(0.0, min(1.0, 0.5 - distance)) * 255))
            dst, off = x * 4, (left + x) * 3
            row[dst:dst + 3] = src[off:off + 3]
            row[dst + 3] = alpha
        out.append(row)
    return w, h, out


def resize_rgba(w: int, h: int, rows, size: int):
    """Box filter on premultiplied RGBA so transparent edges stay clean."""
    out = []
    scale = w / float(size)
    for dy in range(size):
        y0 = int(dy * scale)
        y1 = min(h, max(y0 + 1, int((dy + 1) * scale)))
        row = bytearray(size * 4)
        for dx in range(size):
            x0 = int(dx * scale)
            x1 = min(w, max(x0 + 1, int((dx + 1) * scale)))
            sr = sg = sb = sa = count = 0
            for y in range(y0, y1):
                src = rows[y]
                for x in range(x0, x1):
                    i = x * 4
                    a = src[i + 3]
                    sr += src[i] * a
                    sg += src[i + 1] * a
                    sb += src[i + 2] * a
                    sa += a
                    count += 1
            i = dx * 4
            if sa:
                row[i] = min(255, sr // sa)
                row[i + 1] = min(255, sg // sa)
                row[i + 2] = min(255, sb // sa)
            row[i + 3] = sa // count if count else 0
        out.append(row)
    return size, size, out


# --- ICO -------------------------------------------------------------------

def encode_dib(w: int, h: int, rows) -> bytes:
    """32bpp BMP-in-ICO: BITMAPINFOHEADER + bottom-up BGRA + empty AND mask."""
    header = struct.pack("<IiiHHIIiiII", 40, w, h * 2, 1, 32, 0, 0, 0, 0, 0, 0)
    xor = bytearray()
    for y in range(h - 1, -1, -1):
        src = rows[y]
        for x in range(w):
            i = x * 4
            xor += bytes((src[i + 2], src[i + 1], src[i], src[i + 3]))
    mask_stride = ((w + 31) // 32) * 4
    return header + bytes(xor) + bytes(mask_stride * h)


def build_ico(cut_rows, cut_w, cut_h) -> bytes:
    images = []
    for size in ICO_SIZES:
        w, h, rows = resize_rgba(cut_w, cut_h, cut_rows, size)
        blob = (encode_dib(w, h, rows) if size <= ICO_DIB_MAX
                else encode_rgba_png(w, h, rows))
        images.append((size, blob))
    header = struct.pack("<HHH", 0, 1, len(images))
    entries, blobs, offset = [], [], 6 + 16 * len(images)
    for size, blob in images:
        dimension = 0 if size == 256 else size
        entries.append(struct.pack("<BBBBHHII", dimension, dimension, 0, 0,
                                   1, 32, len(blob), offset))
        blobs.append(blob)
        offset += len(blob)
    return header + b"".join(entries) + b"".join(blobs)


# --- Main ------------------------------------------------------------------

def build_one(svg_path: pathlib.Path, with_ico: bool = False):
    w, h, rows = decode_rgb_png(embedded_png(svg_path))
    cw, ch, cut_rows = cut_squircle(rows, BOX, RADIUS)
    lw, lh, logo = resize_rgba(cw, ch, cut_rows, LOGO_SIZE)
    png = encode_rgba_png(lw, lh, logo)
    return png, build_ico(cut_rows, cw, ch) if with_ico else None


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--day", type=pathlib.Path, default=DAY_DEFAULT)
    parser.add_argument("--night", type=pathlib.Path, default=NIGHT_DEFAULT)
    args = parser.parse_args()

    logo_dir = REPO_ROOT / "app" / "assets" / "logo"
    ico_path = REPO_ROOT / "app" / "windows" / "runner" / "resources" / "app_icon.ico"
    logo_dir.mkdir(parents=True, exist_ok=True)

    day_png, _ = build_one(args.day)
    night_png, ico = build_one(args.night, with_ico=True)
    (logo_dir / "sealplayer_logo_day.png").write_bytes(day_png)
    (logo_dir / "sealplayer_logo_night.png").write_bytes(night_png)
    ico_path.write_bytes(ico)
    print("LOGO_ASSETS_OK")
    print("  %s (%d bytes)" % (logo_dir / "sealplayer_logo_day.png", len(day_png)))
    print("  %s (%d bytes)" % (logo_dir / "sealplayer_logo_night.png", len(night_png)))
    print("  %s (%d bytes, %d sizes)" % (ico_path, len(ico), len(ICO_SIZES)))


if __name__ == "__main__":
    main()
