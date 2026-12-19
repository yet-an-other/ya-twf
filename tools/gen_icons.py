#!/usr/bin/env python3
"""Generate committed monochrome #FFFFFF and multicolor weather RGBA PNG icons for ya-twf.

Uses only the Python standard library so output is deterministic everywhere.
Monochrome icons render in pure white with supersampled anti-aliased alpha so
Connect IQ can tint them at runtime via Dc.drawBitmap2(:tintColor => ...).
Weather condition icons render in full RGBA with 4x4 supersampling for untinted
Dc.drawBitmap() calls.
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


def _rasterize_rgba(width: int, height: int, sample_fn) -> bytearray:
    """Supersample an RGBA sampler (returning (r, g, b, a) in 0..255, or None)."""
    rgba = bytearray(width * height * 4)
    step = 1.0 / SUPERSAMPLE
    offset0 = 0.5 * step
    samples_total = SUPERSAMPLE * SUPERSAMPLE

    for y in range(height):
        for x in range(width):
            pr = pg = pb = pa = 0.0
            for sy in range(SUPERSAMPLE):
                py = y + offset0 + sy * step
                for sx in range(SUPERSAMPLE):
                    px = x + offset0 + sx * step
                    col = sample_fn(px, py)
                    if col is not None and col[3] > 0:
                        a = col[3] / 255.0
                        pr += col[0] * a
                        pg += col[1] * a
                        pb += col[2] * a
                        pa += a
            if pa > 0.0:
                idx = (y * width + x) * 4
                rgba[idx] = min(255, int(pr / pa + 0.5))
                rgba[idx + 1] = min(255, int(pg / pa + 0.5))
                rgba[idx + 2] = min(255, int(pb / pa + 0.5))
                rgba[idx + 3] = min(255, int((pa / samples_total) * 255.0 + 0.5))
    return rgba


def _lerp_rgb(c0: tuple[int, int, int], c1: tuple[int, int, int], t: float) -> tuple[int, int, int, int]:
    t = 0.0 if t < 0.0 else (1.0 if t > 1.0 else t)
    return (
        int(c0[0] + (c1[0] - c0[0]) * t + 0.5),
        int(c0[1] + (c1[1] - c0[1]) * t + 0.5),
        int(c0[2] + (c1[2] - c0[2]) * t + 0.5),
        255,
    )


def _in_arc(
    px: float,
    py: float,
    cx: float,
    cy: float,
    radius: float,
    half_width: float,
    start_deg: float,
    end_deg: float,
) -> bool:
    """Return True if (px, py) lies on the circular arc from start_deg to end_deg (CCW math angle)."""
    dx = px - cx
    dy = cy - py  # y-up math angle
    r = math.hypot(dx, dy)
    if abs(r - radius) > half_width:
        return False
    ang = math.degrees(math.atan2(dy, dx)) % 360.0
    s = start_deg % 360.0
    e = end_deg % 360.0
    if s <= e:
        return s <= ang <= e
    return ang >= s or ang <= e


def _in_wind_gust(
    px: float,
    py: float,
    x0: float,
    x1: float,
    y: float,
    curl_r: float,
    curl_up: bool,
    half_width: float,
) -> bool:
    if _point_seg_dist(px, py, x0, y, x1, y) <= half_width:
        return True
    cy = (y - curl_r) if curl_up else (y + curl_r)
    if curl_up:
        return _in_arc(px, py, x1, cy, curl_r, half_width, 270.0, 140.0)
    return _in_arc(px, py, x1, cy, curl_r, half_width, 220.0, 90.0)


def render_wind_icon(out_path: pathlib.Path) -> None:
    """Render 18x16 monochrome flowing wind gusts icon."""
    width, height = 18, 16

    def inside(px: float, py: float) -> bool:
        hw = 0.80
        return (
            _in_wind_gust(px, py, 2.2, 9.6, 4.6, 1.45, True, hw)
            or _in_wind_gust(px, py, 1.2, 14.8, 8.2, 1.55, True, hw)
            or _in_wind_gust(px, py, 3.6, 11.8, 11.7, 1.55, False, hw)
        )

    rgba = _rasterize_predicate(width, height, inside)
    _write_png_rgba(out_path, width, height, rgba)
    print(f"Wrote {out_path} ({width}x{height}, {out_path.stat().st_size} bytes)")


def render_precip_icon(out_path: pathlib.Path) -> None:
    """Render 20x20 monochrome umbrella precipitation icon matching valMd digit ink height."""
    width, height = 20, 20

    def inside(px: float, py: float) -> bool:
        # Scale canonical 16x16 umbrella geometry cleanly onto 20x20.
        ux = px * (16.0 / width)
        uy = py * (16.0 / height)
        if uy <= 7.8 and _in_ellipse(ux, uy, 8.0, 7.8, 6.5, 5.6):
            return True
        if _point_seg_dist(ux, uy, 8.0, 1.1, 8.0, 2.6) <= 0.72:
            return True
        if _point_seg_dist(ux, uy, 8.0, 7.6, 8.0, 13.0) <= 0.80:
            return True
        if _in_arc(ux, uy, 6.3, 13.0, 1.7, 0.80, 180.0, 360.0):
            return True
        return False

    rgba = _rasterize_predicate(width, height, inside)
    _write_png_rgba(out_path, width, height, rgba)
    print(f"Wrote {out_path} ({width}x{height}, {out_path.stat().st_size} bytes)")


def _in_cloud(px: float, py: float, cx: float, cy: float, scale: float) -> tuple[bool, float]:
    """Return (hit, normalized_y) for a 3-lobe flat-bottomed cloud centered around (cx, cy)."""
    lx = (px - cx) / scale
    ly = (py - cy) / scale
    hit = (
        math.hypot(lx + 4.8, ly - 0.6) <= 3.6
        or math.hypot(lx - 0.3, ly + 2.1) <= 4.7
        or math.hypot(lx + 0.0, ly - 0.7) <= 3.6
        or math.hypot(lx - 5.1, ly - 0.8) <= 3.3
        or (-4.8 <= lx <= 5.1 and 0.4 <= ly <= 4.1)
    )
    return hit, (ly + 6.8) / 10.9


def _sample_sun(
    px: float,
    py: float,
    cx: float,
    cy: float,
    r_core: float,
    r_ray_in: float,
    r_ray_out: float,
    ray_hw: float,
) -> tuple[int, int, int, int] | None:
    d = math.hypot(px - cx, py - cy)
    if d <= r_core:
        return _lerp_rgb((255, 232, 118), (245, 158, 11), d / r_core)
    for i in range(8):
        ang = math.radians(i * 45.0)
        ca, sa = math.cos(ang), math.sin(ang)
        if _point_seg_dist(px, py, cx + r_ray_in * ca, cy + r_ray_in * sa, cx + r_ray_out * ca, cy + r_ray_out * sa) <= ray_hw:
            return (251, 191, 36, 255)
    return None


def _sample_moon(px: float, py: float, cx: float, cy: float, r: float) -> tuple[int, int, int, int] | None:
    d_main = math.hypot(px - cx, py - cy)
    if d_main > r:
        return None
    if math.hypot(px - (cx + 0.44 * r), py - (cy - 0.30 * r)) <= 0.84 * r:
        return None
    t = ((py - (cy - r)) / (2.0 * r))
    return _lerp_rgb((254, 240, 138), (245, 166, 35), t)


def _in_star(px: float, py: float, cx: float, cy: float, r: float) -> bool:
    dx = abs(px - cx)
    dy = abs(py - cy)
    return (dx + dy <= r) and (dx <= r * 0.42 or dy <= r * 0.42 or dx + dy <= r * 0.62)


def _in_raindrop(px: float, py: float, cx: float, cy: float) -> bool:
    # Tilted teardrop pointing upper-right to lower-left.
    dx = px - cx
    dy = py - cy
    c, s = math.cos(0.35), math.sin(0.35)
    rx = dx * c - dy * s
    ry = dx * s + dy * c
    if ry >= 0.0:
        return math.hypot(rx, ry) <= 1.25
    return -2.4 <= ry <= 0.0 and abs(rx) <= 1.25 * (1.0 + ry / 2.4)


def _in_snowflake(px: float, py: float, cx: float, cy: float, r: float) -> bool:
    for deg in (0.0, 60.0, 120.0):
        ang = math.radians(deg)
        dx, dy = r * math.cos(ang), r * math.sin(ang)
        if _point_seg_dist(px, py, cx - dx, cy - dy, cx + dx, cy + dy) <= 0.62:
            return True
    return False


def render_weather_icons(weather_dir: pathlib.Path) -> None:
    """Render all 10 multicolor WatchCluster weather sprites in compact (30x24) and WideCard hero (56x44) sizes."""
    cloud_light = (244, 249, 255)
    cloud_shade = (152, 176, 198)
    storm_light = (220, 232, 244)
    storm_shade = (122, 148, 174)
    back_cloud_top = (158, 178, 198)
    back_cloud_bot = (102, 124, 148)
    rain_col = (56, 189, 248, 255)
    snow_col = (232, 246, 255, 255)
    star_col = (224, 242, 254, 255)

    def write_wx(filename: str, sample_fn) -> None:
        # Compact 30x24 sprite for Banner, CompactMetric, and CircularDial.
        out_sm = weather_dir / filename
        rgba_sm = _rasterize_rgba(30, 24, sample_fn)
        _write_png_rgba(out_sm, 30, 24, rgba_sm)
        print(f"Wrote {out_sm} (30x24, {out_sm.stat().st_size} bytes)")

        # Hero 56x44 sprite for WideCard, supersampled natively from the same analytic shapes.
        lg_name = filename.replace("ic_wx_", "ic_wx_lg_", 1)
        out_lg = weather_dir / lg_name
        sx, sy = 30.0 / 56.0, 24.0 / 44.0
        rgba_lg = _rasterize_rgba(56, 44, lambda px, py: sample_fn(px * sx, py * sy))
        _write_png_rgba(out_lg, 56, 44, rgba_lg)
        print(f"Wrote {out_lg} (56x44, {out_lg.stat().st_size} bytes)")

    # 1. clear-day
    write_wx(
        "ic_wx_clear_day.png",
        lambda px, py: _sample_sun(px, py, 15.0, 12.0, 5.7, 7.5, 10.6, 0.95),
    )

    # 2. clear-night
    def sample_clear_night(px: float, py: float):
        moon = _sample_moon(px, py, 13.8, 12.2, 7.8)
        if moon is not None:
            return moon
        if _in_star(px, py, 22.8, 6.2, 2.2) or _in_star(px, py, 25.4, 11.4, 1.5):
            return star_col
        return None

    write_wx("ic_wx_clear_night.png", sample_clear_night)

    # 3. cloudy (layered back cloud + bright front cloud)
    def sample_cloudy(px: float, py: float):
        hit_fg, t_fg = _in_cloud(px, py, 13.2, 14.5, 1.02)
        if hit_fg:
            return _lerp_rgb(cloud_light, cloud_shade, t_fg)
        hit_bg, t_bg = _in_cloud(px, py, 18.2, 10.4, 0.85)
        if hit_bg:
            return _lerp_rgb(back_cloud_top, back_cloud_bot, t_bg)
        return None

    write_wx("ic_wx_cloudy.png", sample_cloudy)

    # 4. fog (upper cloud + 3 staggered mist bars)
    def sample_fog(px: float, py: float):
        hit, t = _in_cloud(px, py, 15.0, 9.2, 0.92)
        if hit:
            return _lerp_rgb(cloud_light, cloud_shade, t)
        if _point_seg_dist(px, py, 5.2, 15.6, 24.8, 15.6) <= 1.05:
            return (196, 214, 230, 255)
        if _point_seg_dist(px, py, 7.6, 18.8, 22.4, 18.8) <= 1.05:
            return (156, 178, 198, 255)
        if _point_seg_dist(px, py, 9.8, 21.8, 20.2, 21.8) <= 1.00:
            return (124, 148, 172, 255)
        return None

    write_wx("ic_wx_fog.png", sample_fog)

    # 5. partly-cloudy-day (sun upper-right behind cloud)
    def sample_pc_day(px: float, py: float):
        hit, t = _in_cloud(px, py, 12.6, 15.0, 0.98)
        if hit:
            return _lerp_rgb(cloud_light, cloud_shade, t)
        return _sample_sun(px, py, 20.2, 8.6, 4.2, 5.6, 7.9, 0.78)

    write_wx("ic_wx_partly_cloudy_day.png", sample_pc_day)

    # 6. partly-cloudy-night (crescent moon upper-right behind cloud)
    def sample_pc_night(px: float, py: float):
        hit, t = _in_cloud(px, py, 12.4, 15.2, 0.98)
        if hit:
            return _lerp_rgb(cloud_light, cloud_shade, t)
        moon = _sample_moon(px, py, 20.8, 7.8, 5.4)
        if moon is not None:
            return moon
        if _in_star(px, py, 26.8, 4.8, 1.5):
            return star_col
        return None

    write_wx("ic_wx_partly_cloudy_night.png", sample_pc_night)

    # 7. rain (storm cloud + 3 cyan raindrops)
    def sample_rain(px: float, py: float):
        hit, t = _in_cloud(px, py, 15.0, 9.4, 0.98)
        if hit:
            return _lerp_rgb(storm_light, storm_shade, t)
        if (
            _in_raindrop(px, py, 9.6, 18.8)
            or _in_raindrop(px, py, 15.0, 20.0)
            or _in_raindrop(px, py, 20.4, 18.8)
        ):
            return rain_col
        return None

    write_wx("ic_wx_rain.png", sample_rain)

    # 8. snow (cloud + 3 snowflakes)
    def sample_snow(px: float, py: float):
        hit, t = _in_cloud(px, py, 15.0, 9.2, 0.96)
        if hit:
            return _lerp_rgb(cloud_light, cloud_shade, t)
        if (
            _in_snowflake(px, py, 9.4, 18.4, 2.2)
            or _in_snowflake(px, py, 15.2, 19.6, 2.2)
            or _in_snowflake(px, py, 21.0, 18.4, 2.2)
        ):
            return snow_col
        return None

    write_wx("ic_wx_snow.png", sample_snow)

    # 9. sleet (storm cloud + raindrops + central ice/snow crystal)
    def sample_sleet(px: float, py: float):
        hit, t = _in_cloud(px, py, 15.0, 9.2, 0.96)
        if hit:
            return _lerp_rgb(storm_light, storm_shade, t)
        if _in_raindrop(px, py, 9.4, 18.8) or _in_raindrop(px, py, 21.0, 18.8):
            return rain_col
        if _in_snowflake(px, py, 15.2, 19.5, 2.3):
            return snow_col
        return None

    write_wx("ic_wx_sleet.png", sample_sleet)

    # 10. wind (3 sweeping cyan-silver wind gusts)
    def sample_wind(px: float, py: float):
        hw = 1.10
        if _in_wind_gust(px, py, 4.0, 16.4, 6.6, 2.4, True, hw):
            return (226, 242, 254, 255)
        if _in_wind_gust(px, py, 2.2, 24.4, 12.2, 2.6, True, hw):
            return (125, 211, 252, 255)
        if _in_wind_gust(px, py, 6.2, 19.6, 17.6, 2.5, False, hw):
            return (186, 230, 253, 255)
        return None

    write_wx("ic_wx_wind.png", sample_wind)


def main() -> int:
    repo_root = pathlib.Path(__file__).resolve().parent.parent
    mono_dir = (
        pathlib.Path(sys.argv[1])
        if len(sys.argv) > 1
        else repo_root / "resources" / "drawables" / "icons" / "mono"
    )
    weather_dir = (
        pathlib.Path(sys.argv[2])
        if len(sys.argv) > 2
        else (
            mono_dir.parent / "weather"
            if len(sys.argv) > 1
            else repo_root / "resources" / "drawables" / "icons" / "weather"
        )
    )
    render_bluetooth_icon(mono_dir / "ic_bluetooth.png")
    render_body_battery_icon(mono_dir / "ic_body_battery.png")
    render_stress_icon(mono_dir / "ic_stress.png")
    render_heart_rate_icon(mono_dir / "ic_heart_rate.png")
    render_steps_icon(mono_dir / "ic_steps.png")
    render_sunrise_icon(mono_dir / "ic_sunrise.png")
    render_sunset_icon(mono_dir / "ic_sunset.png")
    render_wind_icon(mono_dir / "ic_wind.png")
    render_precip_icon(mono_dir / "ic_precip.png")
    render_weather_icons(weather_dir)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
