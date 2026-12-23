#!/usr/bin/env python3
"""Bake the recessed watchface panels for each screen size, with and without a center split."""

from __future__ import annotations

import math
import pathlib
import struct
import sys
import zlib
from dataclasses import dataclass

BASE_SIZE = 454  # The lights below use 454x454 coordinates and scale out from the screen center.
AOD_DIM_SIZE = 4
AOD_DIM_ALPHA = 128  # Black overlay leaves about 50% of normal-mode brightness.


@dataclass(frozen=True)
class Edges:
    """Heights where the panels meet (ADR-0007)."""

    top: int
    middle_outer: int
    middle_inner: int
    bottom: int


EDGES = {
    454: Edges(top=92, middle_outer=193, middle_inner=225, bottom=358),
    466: Edges(top=95, middle_outer=199, middle_inner=231, bottom=370),
}

# Each surface has a base color and elliptical lights (x, y, rx, ry, RGB).
CAPS = ((7, 19, 32), (108, 37, 306, 222, (34, 78, 103)), (353, 374, 261, 231, (38, 101, 133)))
CLOCK = ((2, 8, 15), (85, 182, 214, 129, (22, 64, 90)), (425, 114, 169, 112, (16, 43, 64)))
LEFT = ((3, 10, 19), (83, 266, 155, 122, (19, 59, 83)))
RIGHT = ((4, 12, 22), (378, 289, 152, 115, (25, 71, 98)), (223, 289, 104, 121, (16, 46, 67)))
SINGLE = (LEFT[0], LEFT[1], RIGHT[1], (227, 289, 168, 121, (10, 29, 43)))
SHADOW = (0, 4, 11)


def _mix(base, color, alpha):
    return tuple(a + (b - a) * alpha for a, b in zip(base, color))


def _shadow(distance, blur):
    return (242 / 255) * 0.5 * math.erfc(distance * math.sqrt(2) / blur)


def _cast(edge, u, y, blur, direction):
    # Integrate the Gaussian vertically, sampling horizontally to round the shadow at corners.
    if abs(y - edge(u)) > 3 * blur:
        return 0
    return sum(weight * _shadow(direction * (y - edge(u + i * blur / 2)), blur)
               for i, weight in zip(range(-2, 3), (1, 4, 6, 4, 1))) / 16


class Backdrop:
    def __init__(self, size: int):
        self.size = size
        self.cx = size // 2
        self.edges = EDGES[size]
        self.scale = size / BASE_SIZE
        self.shift = self.cx - BASE_SIZE // 2

    def _light(self, surface, x, y):
        rgb = surface[0]
        x = (x - self.cx) / self.scale + BASE_SIZE // 2
        y = (y - self.cx) / self.scale + BASE_SIZE // 2
        for cx, cy, rx, ry, color in surface[1:]:
            r = math.hypot((x - cx) / rx, (y - cy) / ry)
            if r < 1:
                # Opacity stops from the prototype: 100% at center, 45% at 52% radius.
                alpha = 1 - 0.55 * r / 0.52 if r < 0.52 else 0.45 * (1 - r) / 0.48
                rgb = _mix(rgb, color, alpha)
        return rgb

    # Fold the symmetric panel outlines at the center line. Keep lighting in screen coordinates.
    def _top(self, u):
        return min(self.edges.top, u - 16)

    def _middle(self, u):
        outer, inner = self.edges.middle_outer, self.edges.middle_inner
        return max(outer, min(inner, outer + (u - 132 - self.shift) * 4 / 3))

    def _bottom(self, u):
        return self.edges.bottom + max(0, 125 + self.shift - u) * 8 / 9

    def _shade(self, x, y, split):
        u = min(x, self.size - x)
        if y < self._top(u):
            return self._light(CAPS, x, y)
        if y >= self._bottom(u):
            return _mix(self._light(CAPS, x, y), SHADOW, _cast(self._bottom, u - 5, y + 5, 20, 1))
        if y < self._middle(u):
            rgb = self._light(CLOCK, x, y)
            rgb = _mix(rgb, SHADOW, _cast(self._top, u, y - 9, 24, 1))
            return _mix(rgb, SHADOW, _cast(self._middle, u - 5, y + 5, 20, -1))

        if not split:
            rgb = self._light(SINGLE, x, y)
        elif x < self.cx:
            rgb = self._light(LEFT, x, y)
            rgb = _mix(rgb, SHADOW, _shadow(self.cx - x - 5, 20))
        else:
            rgb = self._light(RIGHT, x, y)
        return _mix(rgb, SHADOW, _cast(self._bottom, u, y + 7, 28, -1))

    def render(self, split: bool = True) -> bytearray:
        size, cx = self.size, self.cx
        rgb = bytearray(size * size * 3)
        for row in range(size):
            y = row + 0.5
            for col in range(size):
                x = col + 0.5
                r = math.hypot(x - cx, y - cx)
                if r >= cx + 0.5:
                    continue
                # Average subpixels along diagonal cuts without softening horizontal edges.
                u = min(x, size - x)
                if any(abs(y - edge(u)) < 1.2 for edge in (self._top, self._middle, self._bottom)):
                    samples = [self._shade(x + dx, y + dy, split)
                               for dx in (-0.25, 0.25) for dy in (-0.25, 0.25)]
                    color = tuple(sum(channel) / 4 for channel in zip(*samples))
                else:
                    color = self._shade(x, y, split)

                # Bezel vignette, darkest over the last 11 pixels.
                t = max(0, (r - (cx - 36)) / 36)
                dim = 0.13 * t / 0.7 if t < 0.7 else 0.13 + 0.49 * (t - 0.7) / 0.3
                scale = (1 - dim) * min(1, cx + 0.5 - r)
                i = (row * size + col) * 3
                rgb[i:i + 3] = bytes(round(c * scale) for c in color)
        return rgb


def _write_png(path: pathlib.Path, width: int, height: int, data: bytearray, color_type: int, bpp: int) -> None:
    stride = width * bpp
    raw = bytearray((stride + 1) * height)
    dst = 0
    for y in range(height):
        raw[dst] = 0  # Filter type 0 (None)
        dst += 1
        src = y * stride
        raw[dst : dst + stride] = data[src : src + stride]
        dst += stride

    def chunk(tag: bytes, payload: bytes) -> bytes:
        crc = zlib.crc32(tag)
        crc = zlib.crc32(payload, crc) & 0xFFFFFFFF
        return struct.pack(">I", len(payload)) + tag + payload + struct.pack(">I", crc)

    ihdr = struct.pack(">IIBBBBB", width, height, 8, color_type, 0, 0, 0)
    idat = zlib.compress(bytes(raw), level=9)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", idat) + chunk(b"IEND", b"")
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(png)


def _write_png_rgb(path: pathlib.Path, width: int, height: int, rgb: bytearray) -> None:
    _write_png(path, width, height, rgb, color_type=2, bpp=3)


def main() -> None:
    root = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else pathlib.Path(__file__).resolve().parents[1]
    for size in EDGES:
        backdrop = Backdrop(size)
        drawables = root / f"resources-round-{size}x{size}" / "drawables"
        for name, split in (("bg_backdrop.png", True), ("bg_backdrop_single.png", False)):
            _write_png_rgb(drawables / name, size, size, backdrop.render(split))
            print(f"Wrote {drawables / name}")
    aod_dim = root / "resources" / "drawables" / "aod_dim.png"
    rgba = bytearray([0, 0, 0, AOD_DIM_ALPHA] * (AOD_DIM_SIZE * AOD_DIM_SIZE))
    _write_png(aod_dim, AOD_DIM_SIZE, AOD_DIM_SIZE, rgba, color_type=6, bpp=4)
    print(f"Wrote {aod_dim}")


if __name__ == "__main__":
    main()
