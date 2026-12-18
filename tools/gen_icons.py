#!/usr/bin/env python3
"""Generate committed monochrome #FFFFFF RGBA PNG icons for ya-twf.

Uses only the Python standard library so output is deterministic everywhere.
Monochrome icons render in pure white with supersampled anti-aliased alpha so
Connect IQ can tint them at runtime via Dc.drawBitmap2(:tintColor => ...).
"""

from __future__ import annotations

import math
import pathlib
import struct
import sys
import zlib

SUPERSAMPLE = 4


def _point_seg_dist(
    px: float, py: float, ax: float, ay: float, bx: float, by: float
) -> float:
    abx = bx - ax
    aby = by - ay
    denom = abx * abx + aby * aby
    if denom <= 0.0:
        return math.hypot(px - ax, py - ay)
    t = ((px - ax) * abx + (py - ay) * aby) / denom
    if t < 0.0:
        t = 0.0
    elif t > 1.0:
        t = 1.0
    return math.hypot(px - (ax + t * abx), py - (ay + t * aby))


def _write_png_rgba(path: pathlib.Path, width: int, height: int, rgba: bytearray) -> None:
    stride = width * 4
    raw = bytearray((stride + 1) * height)
    dst = 0
    for y in range(height):
        raw[dst] = 0  # Filter type 0 (None)
        dst += 1
        src = y * stride
        raw[dst : dst + stride] = rgba[src : src + stride]
        dst += stride

    def chunk(tag: bytes, payload: bytes) -> bytes:
        crc = zlib.crc32(tag)
        crc = zlib.crc32(payload, crc) & 0xFFFFFFFF
        return struct.pack(">I", len(payload)) + tag + payload + struct.pack(">I", crc)

    ihdr = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    idat = zlib.compress(bytes(raw), level=9)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", idat) + chunk(b"IEND", b"")
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(png)


def _rasterize_segments(
    width: int,
    height: int,
    segments: tuple[tuple[float, float, float, float], ...],
    half_width: float,
) -> bytearray:
    rgba = bytearray(width * height * 4)
    step = 1.0 / SUPERSAMPLE
    offset0 = 0.5 * step
    samples_total = SUPERSAMPLE * SUPERSAMPLE

    for y in range(height):
        for x in range(width):
            hits = 0
            for sy in range(SUPERSAMPLE):
                py = y + offset0 + sy * step
                for sx in range(SUPERSAMPLE):
                    px = x + offset0 + sx * step
                    for ax, ay, bx, by in segments:
                        if _point_seg_dist(px, py, ax, ay, bx, by) <= half_width:
                            hits += 1
                            break
            if hits > 0:
                alpha = int((hits * 255) / samples_total + 0.5)
                idx = (y * width + x) * 4
                rgba[idx] = 255
                rgba[idx + 1] = 255
                rgba[idx + 2] = 255
                rgba[idx + 3] = min(255, alpha)
    return rgba


def render_bluetooth_icon(out_path: pathlib.Path) -> None:
    """Render 20x28 anti-aliased Bluetooth rune (25px ink height, +25% over valMd)."""
    width, height = 20, 28
    segments = (
        (10.0, 2.75, 10.0, 25.25),  # Spine
        (10.0, 2.75, 16.0, 8.0),    # Top-right chevron edge
        (10.0, 25.25, 16.0, 20.0),  # Bottom-right chevron edge
        (4.0, 8.0, 16.0, 20.0),     # Upper-left to lower-right diagonal
        (4.0, 20.0, 16.0, 8.0),     # Lower-left to upper-right diagonal
    )
    rgba = _rasterize_segments(width, height, segments, half_width=1.25)
    _write_png_rgba(out_path, width, height, rgba)
    print(f"Wrote {out_path} ({width}x{height}, {out_path.stat().st_size} bytes)")


def main() -> int:
    repo_root = pathlib.Path(__file__).resolve().parent.parent
    out_dir = (
        pathlib.Path(sys.argv[1])
        if len(sys.argv) > 1
        else repo_root / "resources" / "drawables" / "icons" / "mono"
    )
    render_bluetooth_icon(out_dir / "ic_bluetooth.png")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
