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


def _rasterize_predicate(width: int, height: int, inside) -> bytearray:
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
                    if inside(px, py):
                        hits += 1
            if hits > 0:
                alpha = int((hits * 255) / samples_total + 0.5)
                idx = (y * width + x) * 4
                rgba[idx] = 255
                rgba[idx + 1] = 255
                rgba[idx + 2] = 255
                rgba[idx + 3] = min(255, alpha)
    return rgba


def _in_ellipse(px: float, py: float, cx: float, cy: float, rx: float, ry: float, angle_rad: float = 0.0) -> bool:
    dx = px - cx
    dy = py - cy
    if angle_rad != 0.0:
        c = math.cos(angle_rad)
        s = math.sin(angle_rad)
        rx_d = dx * c + dy * s
        ry_d = -dx * s + dy * c
        dx, dy = rx_d, ry_d
    return (dx * dx) / (rx * rx) + (dy * dy) / (ry * ry) <= 1.0


def _in_rounded_rect(px: float, py: float, x0: float, y0: float, x1: float, y1: float, r: float) -> bool:
    cx = min(max(px, x0 + r), x1 - r)
    cy = min(max(py, y0 + r), y1 - r)
    return math.hypot(px - cx, py - cy) <= r


def _rasterize_segments(
    width: int,
    height: int,
    segments: tuple[tuple[float, float, float, float], ...],
    half_width: float,
) -> bytearray:
    return _rasterize_predicate(
        width,
        height,
        lambda px, py: any(_point_seg_dist(px, py, ax, ay, bx, by) <= half_width for ax, ay, bx, by in segments),
    )


def render_bluetooth_icon(out_path: pathlib.Path) -> None:
    """Render 25x35 anti-aliased Bluetooth rune (33px ink height, +25% over 20x28)."""
    width, height = 25, 35
    segments = (
        (12.5, 3.1, 12.5, 31.9),   # Spine
        (12.5, 3.1, 20.0, 9.9),    # Top-right chevron edge
        (12.5, 31.9, 20.0, 25.1),  # Bottom-right chevron edge
        (5.0, 9.9, 20.0, 25.1),    # Upper-left to lower-right diagonal
        (5.0, 25.1, 20.0, 9.9),    # Lower-left to upper-right diagonal
    )
    rgba = _rasterize_segments(width, height, segments, half_width=1.55)
    _write_png_rgba(out_path, width, height, rgba)
    print(f"Wrote {out_path} ({width}x{height}, {out_path.stat().st_size} bytes)")


def render_body_battery_icon(out_path: pathlib.Path) -> None:
    """Render 20x20 monochrome Body Battery silhouette (raised-arms figure + mini battery)."""
    width, height = 20, 20
    figure_segs = (
        (6.0, 7.8, 6.0, 12.8),   # Torso
        (6.0, 8.6, 2.0, 4.8),    # Left raised arm
        (6.0, 8.6, 10.0, 4.8),   # Right raised arm
        (6.0, 12.6, 3.6, 18.2),  # Left leg
        (6.0, 12.6, 8.4, 18.2),  # Right leg
    )

    def inside(px: float, py: float) -> bool:
        # Head with clean neck separation above raised arms.
        if math.hypot(px - 6.0, py - 3.4) <= 1.85:
            return True
        for ax, ay, bx, by in figure_segs:
            if _point_seg_dist(px, py, ax, ay, bx, by) <= 1.0:
                return True
        # Mini upright battery shell on the right with two charge bars inside.
        in_body_outer = _in_rounded_rect(px, py, 11.4, 8.0, 18.6, 18.4, 1.2)
        in_body_inner = _in_rounded_rect(px, py, 12.7, 9.3, 17.3, 17.1, 0.4)
        in_terminal = 13.7 <= px <= 16.3 and 6.5 <= py <= 8.2
        if in_terminal or (in_body_outer and not in_body_inner):
            return True
        # Crisp interior charge bar in lower half of battery.
        if 13.7 <= px <= 16.3 and 13.5 <= py <= 16.0:
            return True
        return False

    rgba = _rasterize_predicate(width, height, inside)
    _write_png_rgba(out_path, width, height, rgba)
    print(f"Wrote {out_path} ({width}x{height}, {out_path.stat().st_size} bytes)")


def render_stress_icon(out_path: pathlib.Path) -> None:
    """Render 20x20 monochrome Stress silhouette (head, shoulders, and curved stress dome)."""
    width, height = 20, 20

    def inside(px: float, py: float) -> bool:
        # Head circle
        if math.hypot(px - 10.0, py - 9.8) <= 2.9:
            return True
        # Shoulders arch
        if 13.8 <= py <= 18.5 and _in_ellipse(px, py, 10.0, 19.1, 6.2, 5.2):
            return True
        # Smooth semi-circular stress arc framing the head (matching reference).
        dx = px - 10.0
        dy = py - 9.8
        r = math.hypot(dx, dy)
        if 5.6 <= r <= 7.1:
            ang = math.degrees(math.atan2(-dy, dx))
            if 5.0 <= ang <= 175.0:
                return True
        return False

    rgba = _rasterize_predicate(width, height, inside)
    _write_png_rgba(out_path, width, height, rgba)
    print(f"Wrote {out_path} ({width}x{height}, {out_path.stat().st_size} bytes)")


def render_heart_rate_icon(out_path: pathlib.Path) -> None:
    """Render 20x18 monochrome filled heart icon."""
    width, height = 20, 18

    def inside(px: float, py: float) -> bool:
        # Smooth analytic heart curve scaled and centered inside 20x18.
        nx = (px - 10.0) / 7.3
        ny = (9.6 - py) / 6.7
        val = nx * nx + ny * ny - 1.0
        return (val * val * val - (nx * nx) * (ny * ny * ny)) <= 0.0

    rgba = _rasterize_predicate(width, height, inside)
    _write_png_rgba(out_path, width, height, rgba)
    print(f"Wrote {out_path} ({width}x{height}, {out_path.stat().st_size} bytes)")


def render_steps_icon(out_path: pathlib.Path) -> None:
    """Render 18x20 monochrome paired footprints icon."""
    width, height = 18, 20

    def inside(px: float, py: float) -> bool:
        # Left footprint (higher): forefoot + heel separated by a crisp arch gap.
        if _in_ellipse(px, py, 4.9, 5.4, 2.55, 3.65, -0.14):
            return True
        if _in_ellipse(px, py, 5.5, 11.7, 1.95, 2.15, 0.06):
            return True
        # Right footprint (lower): forefoot + heel separated by a crisp arch gap.
        if _in_ellipse(px, py, 13.1, 9.0, 2.55, 3.65, 0.14):
            return True
        if _in_ellipse(px, py, 12.5, 15.3, 1.95, 2.15, -0.06):
            return True
        return False

    rgba = _rasterize_predicate(width, height, inside)
    _write_png_rgba(out_path, width, height, rgba)
    print(f"Wrote {out_path} ({width}x{height}, {out_path.stat().st_size} bytes)")


def _render_sun_arrow_icon(out_path: pathlib.Path, pointing_up: bool) -> None:
    """Render 20x18 monochrome Sunrise (up arrow) or Sunset (down arrow) icon."""
    width, height = 20, 18
    cx, cy = 10.0, 15.2
    side_rays = tuple(
        (
            cx + 6.0 * math.cos(math.radians(a)),
            cy - 6.0 * math.sin(math.radians(a)),
            cx + 8.4 * math.cos(math.radians(a)),
            cy - 8.4 * math.sin(math.radians(a)),
        )
        for a in (25.0, 155.0)
    )
    if pointing_up:
        arrow_segs = (
            (10.0, 8.8, 10.0, 2.2),  # Vertical stem
            (10.0, 2.2, 6.6, 5.6),   # Left chevron wing
            (10.0, 2.2, 13.4, 5.6),  # Right chevron wing
        )
    else:
        arrow_segs = (
            (10.0, 1.8, 10.0, 8.4),  # Vertical stem
            (10.0, 8.4, 6.6, 5.0),   # Left chevron wing
            (10.0, 8.4, 13.4, 5.0),  # Right chevron wing
        )

    def inside(px: float, py: float) -> bool:
        # Crisp horizon bar.
        if _point_seg_dist(px, py, 1.8, cy, 18.2, cy) <= 0.9:
            return True
        # Half-sun dome above the horizon.
        if py <= cy and math.hypot(px - cx, py - cy) <= 4.3:
            return True
        # Side rays flanking the sun dome.
        for ax, ay, bx, by in side_rays:
            if _point_seg_dist(px, py, ax, ay, bx, by) <= 0.85:
                return True
        # Direction arrow (up for sunrise, down for sunset).
        for ax, ay, bx, by in arrow_segs:
            if _point_seg_dist(px, py, ax, ay, bx, by) <= 0.95:
                return True
        return False

    rgba = _rasterize_predicate(width, height, inside)
    _write_png_rgba(out_path, width, height, rgba)
    print(f"Wrote {out_path} ({width}x{height}, {out_path.stat().st_size} bytes)")


def render_sunrise_icon(out_path: pathlib.Path) -> None:
    _render_sun_arrow_icon(out_path, pointing_up=True)


def render_sunset_icon(out_path: pathlib.Path) -> None:
    _render_sun_arrow_icon(out_path, pointing_up=False)


def main() -> int:
    repo_root = pathlib.Path(__file__).resolve().parent.parent
    out_dir = (
        pathlib.Path(sys.argv[1])
        if len(sys.argv) > 1
        else repo_root / "resources" / "drawables" / "icons" / "mono"
    )
    render_bluetooth_icon(out_dir / "ic_bluetooth.png")
    render_body_battery_icon(out_dir / "ic_body_battery.png")
    render_stress_icon(out_dir / "ic_stress.png")
    render_heart_rate_icon(out_dir / "ic_heart_rate.png")
    render_steps_icon(out_dir / "ic_steps.png")
    render_sunrise_icon(out_dir / "ic_sunrise.png")
    render_sunset_icon(out_dir / "ic_sunset.png")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
