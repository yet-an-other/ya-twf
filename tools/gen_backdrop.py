#!/usr/bin/env python3
"""Bake the recessed watchface panels with a soft center fade for each screen size."""

from __future__ import annotations

import math
import statistics
import struct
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

# Elliptical lights in painting order (x, y, rx, ry).
LIGHTS = {
    "caps": [(108, 37, 306, 222), (353, 374, 261, 231)],
    "clock": [(85, 182, 214, 129), (425, 114, 169, 112)],
    "left": [(83, 266, 155, 122)],
    "right": [(378, 289, 152, 115), (223, 289, 104, 121)],
}


def _linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


LINEAR = tuple(_linear(c / 255) for c in range(256))


def luminance(rgb):
    r, g, b = rgb
    return 0.2126 * LINEAR[r] + 0.7152 * LINEAR[g] + 0.0722 * LINEAR[b]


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
    def __init__(self, size: int, colors: dict, label: str):
        self.surfaces = {}
        for panel, lights in LIGHTS.items():
            base, *tints = [bytes.fromhex(c[1:]) for c in colors[panel]]
            self.surfaces[panel] = (base, *[(*light, tint) for light, tint in zip(lights, tints, strict=True)])
        self.shadow = bytes.fromhex(colors["shadow"][1:])
        self.rim = _mix(self.surfaces["caps"][2][-1], bytes.fromhex(label[1:]), 0.25)
        self.floor = _mix(self.surfaces["left"][0], self.shadow, 0.55)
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

    def _panel(self, x, y, u):
        if y < self._top(u):
            return 'top'
        if y >= self._bottom(u):
            return 'bottom'
        if y < self._middle(u):
            return 'clock'
        return 'left' if x < self.cx else 'right'

    def _shade(self, x, y, panel=None):
        u = min(x, self.size - x)
        panel = panel or self._panel(x, y, u)
        rgb = self._base_shade(x, y, u, panel)

        # Signed distances perpendicular to the cuts, positive on the lit side.
        e = self.edges
        top = min(e.top - y, (u - 16 - y) / math.sqrt(2))
        middle = max(y - e.middle_inner, min(y - e.middle_outer,
                     (3 * (y - e.middle_outer) - 4 * (u - 132 - self.shift)) / 5))
        bottom = min(y - e.bottom, (9 * (y - e.bottom) + 8 * (u - 125 - self.shift)) / math.sqrt(145))

        highlight, shadow = 0.11, 0.26
        if panel == 'clock':
            return _mix(rgb, (0, 0, 0), shadow * math.exp(max(top, middle) / 5))
        if panel in ('top', 'bottom'):
            # The caps are already brighter than the panels under the clock.
            distance = top if panel == 'top' else bottom
            return _mix(rgb, self.rim, highlight * 0.65 * math.exp(-distance / 14))
        rgb = _mix(rgb, self.rim, highlight * math.exp(-middle / 14))
        return _mix(rgb, (0, 0, 0), shadow * math.exp(bottom / 5))

    def _base_shade(self, x, y, u, panel):
        if panel == 'top':
            return self._light(self.surfaces["caps"], x, y)
        if panel == 'bottom':
            return _mix(self._light(self.surfaces["caps"], x, y), self.shadow, _cast(self._bottom, u - 5, y + 5, 20, 1))
        if panel == 'clock':
            rgb = self._light(self.surfaces["clock"], x, y)
            rgb = _mix(rgb, self.shadow, _cast(self._top, u, y - 9, 24, 1))
            return _mix(rgb, self.shadow, _cast(self._middle, u - 5, y + 5, 20, -1))

        rgb = self._light(self.surfaces[panel], x, y)
        d = abs(x - self.cx)
        # Reflect the extra right-hand light to balance the two sides of the fade.
        if panel == 'left' and d < 96:
            reflected = self._light(self.surfaces['right'], self.cx + d, y)
            rgb = _mix(rgb, reflected, (1 - d / 96) ** 2)
        # A 24 px dark center with a 40 px smoothstep on each side.
        t = min(1, max(0, (d - 12) / 40))
        rgb = _mix(self.floor, rgb, t * t * (3 - 2 * t))
        return _mix(rgb, self.shadow, _cast(self._bottom, u, y + 7, 28, -1))

    def render(self) -> tuple[bytearray, dict[str, float]]:
        samples_by_panel = {key: [] for key in ('top', 'bottom', 'clock', 'left', 'right')}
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
                panel = self._panel(x, y, u)
                if any(abs(y - edge(u)) < 1.2 for edge in (self._top, self._middle, self._bottom)):
                    samples = [self._shade(x + dx, y + dy)
                               for dx in (-0.25, 0.25) for dy in (-0.25, 0.25)]
                    color = tuple(sum(channel) / 4 for channel in zip(*samples))
                else:
                    color = self._shade(x, y, panel)

                # Bezel vignette, darkest over the last 11 pixels.
                t = max(0, (r - (cx - 36)) / 36)
                dim = 0.13 * t / 0.7 if t < 0.7 else 0.13 + 0.49 * (t - 0.7) / 0.3
                scale = (1 - dim) * min(1, cx + 0.5 - r)
                i = (row * size + col) * 3
                pixel = bytes(round(c * scale) for c in color)
                rgb[i:i + 3] = pixel
                if r < cx - 2:
                    samples_by_panel[panel].append(luminance(pixel))
        bright = {panel: statistics.quantiles(values, n=20, method='inclusive')[-1]
                  for panel, values in samples_by_panel.items()}
        return rgb, bright


def png(size: int, data: bytearray, *, alpha=False) -> bytes:
    width = height = size
    color_type, bpp = (6, 4) if alpha else (2, 3)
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
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", idat) + chunk(b"IEND", b"")


def same_pixels(actual: bytes, expected: bytes) -> bool:
    # The generated reference has one IDAT and no row filters.
    if len(actual) < 57 or actual[:33] != expected[:33] or actual[-12:] != expected[-12:]:
        return False
    compressed = bytearray()
    pos = 33
    while pos < len(actual) - 12:
        end = pos + 8 + int.from_bytes(actual[pos:pos + 4], 'big')
        if end + 4 > len(actual) - 12 or actual[pos + 4:pos + 8] != b'IDAT':
            return False
        if zlib.crc32(actual[pos + 4:end]) != int.from_bytes(actual[end:end + 4], 'big'):
            return False
        compressed.extend(actual[pos + 8:end])
        pos = end + 4
    wanted = zlib.decompress(expected[41:-16])
    try:
        decoder = zlib.decompressobj()
        rows = bytearray(decoder.decompress(compressed, len(wanted) + 1))
    except zlib.error:
        return False
    if not decoder.eof or decoder.unused_data or len(rows) != len(wanted):
        return False
    height = struct.unpack('>I', expected[20:24])[0]
    stride = len(wanted) // height
    bpp = 4 if expected[25] == 6 else 3  # RGBA or RGB
    for start in range(0, len(rows), stride):
        kind = rows[start]
        if kind == 0:
            continue
        if kind > 4:
            return False
        rows[start] = 0
        for i in range(start + 1, start + stride):
            left = rows[i - bpp] if i > start + bpp else 0
            above = rows[i - stride] if start else 0
            if kind == 1:
                prediction = left
            elif kind == 2:
                prediction = above
            elif kind == 3:
                prediction = (left + above) // 2
            else:  # Paeth picks the closest neighbour, resolving ties left first.
                corner = rows[i - stride - bpp] if start and i > start + bpp else 0
                estimate = left + above - corner
                prediction = min((left, above, corner), key=lambda value: abs(value - estimate))
            rows[i] = (rows[i] + prediction) & 255
    return all(abs(a - b) <= 1 for a, b in zip(rows, wanted))


def overlay() -> bytes:
    rgba = bytearray([0, 0, 0, AOD_DIM_ALPHA] * (AOD_DIM_SIZE * AOD_DIM_SIZE))
    return png(AOD_DIM_SIZE, rgba, alpha=True)
