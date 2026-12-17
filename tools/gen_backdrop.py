#!/usr/bin/env python3
"""Generate the 454x454 pre-baked high-power backdrop (resources/drawables/bg_backdrop.png).

Renders the dark steel-blue radial glow behind the clock and the invariant outer
chrome polylines locked in docs/architecture.md and ADR-0001. Uses only the
Python standard library so output is deterministic and reproducible everywhere.
Connect IQ applies 8-bit Floyd-Steinberg dithering at resource compile time via
resources/drawables/drawables.xml.
"""

from __future__ import annotations

import math
import pathlib
import struct
import sys
import zlib

SIZE = 454
CX = 227.0
CY = 227.0
BEZEL_R = 227.0

# Invariant outer chrome polylines locked in ADR-0001 / docs/architecture.md.
# Conditional inner dividers are drawn dynamically by CoreRenderer.
CHROME_POLYLINES: tuple[tuple[tuple[float, float], ...], ...] = (
    # Top bezel
    ((74.0, 58.0), (108.0, 92.0), (346.0, 92.0), (380.0, 58.0)),
    # Mid divider (left + sub-clock dip + right outer wing around core_seconds_dial)
    ((2.0, 193.0), (136.0, 193.0), (160.0, 220.0), (294.0, 220.0), (318.0, 193.0), (355.0, 193.0)),
    ((423.0, 193.0), (452.0, 193.0)),
    # Bottom arch outer wings (bridge across bottom_dial is drawn conditionally)
    ((80.0, 398.0), (125.0, 358.0), (181.0, 358.0)),
    ((273.0, 358.0), (329.0, 358.0), (374.0, 398.0)),
)

# Palette and Gaussian radial glow lobes sampled from reference/watchface-reference.jpeg.
# Each lobe is (cx, cy, rx, ry, (r, g, b)).
BASE_RGB = (1.5, 8.0, 15.0)
GLOW_LOBES: tuple[tuple[float, float, float, float, tuple[float, float, float]], ...] = (
    (130.0, 148.0, 165.0, 125.0, (2.5, 40.0, 55.0)),  # Upper-left / behind clock steel-blue pool
    (227.0, 152.0, 175.0, 115.0, (1.5, 16.0, 26.0)),  # Broad clock backdrop wash
    (375.0, 315.0, 135.0, 120.0, (0.0, 14.0, 26.0)),  # Subtle lower-right ambient balance
)
CHROME_RGB = (43.0, 92.0, 118.0)       # Crisp steel-blue outer chrome stroke
SHADOW_RGB = (0.0, 7.0, 14.0)          # Subtle drop shadow below chrome lines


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


def _clamp_byte(v: float) -> int:
    iv = int(v + 0.5)
    if iv < 0:
        return 0
    if iv > 255:
        return 255
    return iv


def _write_png_rgb(path: pathlib.Path, width: int, height: int, rgb: bytearray) -> None:
    stride = width * 3
    raw = bytearray((stride + 1) * height)
    dst = 0
    for y in range(height):
        raw[dst] = 0  # Filter type 0 (None)
        dst += 1
        src = y * stride
        raw[dst : dst + stride] = rgb[src : src + stride]
        dst += stride

    def chunk(tag: bytes, payload: bytes) -> bytes:
        crc = zlib.crc32(tag)
        crc = zlib.crc32(payload, crc) & 0xFFFFFFFF
        return struct.pack(">I", len(payload)) + tag + payload + struct.pack(">I", crc)

    ihdr = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    idat = zlib.compress(bytes(raw), level=9)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", idat) + chunk(b"IEND", b"")
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(png)


def render_backdrop() -> bytearray:
    rgb = bytearray(SIZE * SIZE * 3)

    # Precompute reciprocal squared radii per glow lobe.
    lobes = [
        (cx, cy, 1.0 / (rx * rx), 1.0 / (ry * ry), color[0], color[1], color[2])
        for cx, cy, rx, ry, color in GLOW_LOBES
    ]

    exp = math.exp
    sqrt = math.sqrt
    base_r, base_g, base_b = BASE_RGB
    max_r2 = (BEZEL_R + 0.5) * (BEZEL_R + 0.5)

    for y in range(SIZE):
        py = y + 0.5
        dy_center = py - CY
        dy_center2 = dy_center * dy_center
        row_lobes = [
            (cx, irx2, (py - cy) * (py - cy) * iry2, lr, lg, lb)
            for cx, cy, irx2, iry2, lr, lg, lb in lobes
        ]
        row_off = y * SIZE * 3

        for x in range(SIZE):
            px = x + 0.5
            dx_center = px - CX
            r2 = dx_center * dx_center + dy_center2
            if r2 >= max_r2:
                continue

            dist = sqrt(r2)
            mask = 1.0 if dist <= BEZEL_R - 0.5 else max(0.0, BEZEL_R + 0.5 - dist)

            rr = base_r
            gg = base_g
            bb = base_b
            for cx, irx2, dy_term, lr, lg, lb in row_lobes:
                w = exp(-((px - cx) * (px - cx) * irx2 + dy_term))
                rr += lr * w
                gg += lg * w
                bb += lb * w

            # Gentle outer vignette near bezel edge
            vig = 1.0
            if dist > 185.0:
                t = (dist - 185.0) / (BEZEL_R - 185.0)
                vig = 1.0 - 0.35 * t * t

            scale = vig * mask
            idx = row_off + x * 3
            rgb[idx] = _clamp_byte(rr * scale)
            rgb[idx + 1] = _clamp_byte(gg * scale)
            rgb[idx + 2] = _clamp_byte(bb * scale)

    # Flatten polylines into segments for fast local bounding-box anti-aliasing.
    segments: list[tuple[float, float, float, float]] = []
    for poly in CHROME_POLYLINES:
        for i in range(len(poly) - 1):
            segments.append((poly[i][0], poly[i][1], poly[i + 1][0], poly[i + 1][1]))

    def paint_strokes(
        stroke_rgb: tuple[float, float, float],
        half_width: float,
        aa_width: float,
        alpha_scale: float,
        y_offset: float,
    ) -> None:
        sr, sg, sb = stroke_rgb
        pad = half_width + aa_width + 1.5
        # Track max coverage per touched pixel so polyline vertices don't double-blend.
        coverage: dict[int, float] = {}
        for ax, ay, bx, by in segments:
            ay_o = ay + y_offset
            by_o = by + y_offset
            x0 = max(0, int(math.floor(min(ax, bx) - pad)))
            x1 = min(SIZE - 1, int(math.ceil(max(ax, bx) + pad)))
            y0 = max(0, int(math.floor(min(ay_o, by_o) - pad)))
            y1 = min(SIZE - 1, int(math.ceil(max(ay_o, by_o) + pad)))
            for y in range(y0, y1 + 1):
                py = y + 0.5
                for x in range(x0, x1 + 1):
                    px = x + 0.5
                    bezel_d = math.hypot(px - CX, py - CY)
                    if bezel_d >= BEZEL_R - 0.5:
                        continue
                    d = _point_seg_dist(px, py, ax, ay_o, bx, by_o)
                    if d >= half_width + aa_width:
                        continue
                    cov = 1.0 if d <= half_width else (half_width + aa_width - d) / aa_width
                    if bezel_d > BEZEL_R - 2.0:
                        cov *= max(0.0, (BEZEL_R - 0.5 - bezel_d) / 1.5)
                    key = y * SIZE + x
                    prev = coverage.get(key, 0.0)
                    if cov > prev:
                        coverage[key] = cov

        for key, cov in coverage.items():
            a = cov * alpha_scale
            inv = 1.0 - a
            idx = key * 3
            rgb[idx] = _clamp_byte(rgb[idx] * inv + sr * a)
            rgb[idx + 1] = _clamp_byte(rgb[idx + 1] * inv + sg * a)
            rgb[idx + 2] = _clamp_byte(rgb[idx + 2] * inv + sb * a)

    # Subtle shadow below chrome line, then crisp anti-aliased steel-blue stroke.
    paint_strokes(SHADOW_RGB, half_width=0.65, aa_width=0.9, alpha_scale=0.55, y_offset=1.3)
    paint_strokes(CHROME_RGB, half_width=0.65, aa_width=0.85, alpha_scale=0.95, y_offset=0.0)
    return rgb


def main() -> int:
    repo_root = pathlib.Path(__file__).resolve().parent.parent
    out_path = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else repo_root / "resources" / "drawables" / "bg_backdrop.png"
    rgb = render_backdrop()
    _write_png_rgb(out_path, SIZE, SIZE, rgb)
    print(f"Wrote {out_path} ({SIZE}x{SIZE}, {out_path.stat().st_size} bytes)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
