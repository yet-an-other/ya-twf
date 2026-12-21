#!/usr/bin/env python3
"""Generate committed anti-aliased AngelCode BMFont assets for ya-twf.

Keep the SDK clock and label glyphs. Rasterize the numeric cuts from the
pinned JetBrains Mono subset. Connect IQ compiles these with antialias="true".
"""

from __future__ import annotations

import argparse
import ctypes
import pathlib
import struct
import sys
import zlib
from dataclasses import dataclass

from PIL import Image, ImageFont

NUMERALS = pathlib.Path(__file__).parent / "fonts" / "JetBrainsMono-numerals.ttf"

DEFAULT_CLOCK_HP_TTF = pathlib.Path.home() / ".Garmin" / "ConnectIQ" / "Fonts" / "Bionic_Bold.ttf"
DEFAULT_VAL_MD_TTF = pathlib.Path.home() / ".Garmin" / "ConnectIQ" / "Fonts" / "Roboto-Medium.ttf"
CLOCK_HP_CHARS = "0123456789:"
CLOCK_HP_PIXEL_SIZE = 128
CLOCK_HP_SCALE_X = 1.02
CLOCK_HP_MAX_WIDTH = 298
CLOCK_HP_MAX_HEIGHT = 90
CLOCK_AOD_STROKE_PX = 3.5
VAL_MD_CHARS = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789:.,-+/°%· '()"
VAL_MD_PIXEL_SIZE = 28
VAL_MD_SCALE_X = 0.88
VAL_MD_MAX_HEIGHT = 30
UI_SM_CHARS = "".join(chr(cp) for cp in range(0x20, 0x7F)) + "°·"
UI_SM_PIXEL_SIZE = 16
UI_SM_SCALE_X = 0.96
UI_SM_MAX_HEIGHT = 21
ATLAS_SPACING = 1


class FT_Vector(ctypes.Structure):
    _fields_ = [("x", ctypes.c_long), ("y", ctypes.c_long)]


class FT_Matrix(ctypes.Structure):
    _fields_ = [
        ("xx", ctypes.c_long),
        ("xy", ctypes.c_long),
        ("yx", ctypes.c_long),
        ("yy", ctypes.c_long),
    ]


class FT_Glyph_Metrics(ctypes.Structure):
    _fields_ = [
        ("width", ctypes.c_long),
        ("height", ctypes.c_long),
        ("horiBearingX", ctypes.c_long),
        ("horiBearingY", ctypes.c_long),
        ("horiAdvance", ctypes.c_long),
        ("vertBearingX", ctypes.c_long),
        ("vertBearingY", ctypes.c_long),
        ("vertAdvance", ctypes.c_long),
    ]


class FT_Bitmap(ctypes.Structure):
    _fields_ = [
        ("rows", ctypes.c_uint),
        ("width", ctypes.c_uint),
        ("pitch", ctypes.c_int),
        ("buffer", ctypes.POINTER(ctypes.c_ubyte)),
        ("num_grays", ctypes.c_ushort),
        ("pixel_mode", ctypes.c_ubyte),
        ("palette_mode", ctypes.c_ubyte),
        ("palette", ctypes.c_void_p),
    ]


class FT_GlyphRec(ctypes.Structure):
    _fields_ = [
        ("library", ctypes.c_void_p),
        ("clazz", ctypes.c_void_p),
        ("format", ctypes.c_uint),
        ("advance", FT_Vector),
    ]


class FT_BitmapGlyphRec(ctypes.Structure):
    _fields_ = [
        ("root", FT_GlyphRec),
        ("left", ctypes.c_int),
        ("top", ctypes.c_int),
        ("bitmap", FT_Bitmap),
    ]


class FT_GlyphSlotRec(ctypes.Structure):
    _fields_ = [
        ("library", ctypes.c_void_p),
        ("face", ctypes.c_void_p),
        ("next", ctypes.c_void_p),
        ("glyph_index", ctypes.c_uint),
        ("generic_data", ctypes.c_void_p),
        ("generic_finalizer", ctypes.c_void_p),
        ("metrics", FT_Glyph_Metrics),
        ("linearHoriAdvance", ctypes.c_long),
        ("linearVertAdvance", ctypes.c_long),
        ("advance", FT_Vector),
        ("format", ctypes.c_uint),
        ("bitmap", FT_Bitmap),
        ("bitmap_left", ctypes.c_int),
        ("bitmap_top", ctypes.c_int),
    ]


class FT_FaceRec(ctypes.Structure):
    _fields_ = [
        ("num_faces", ctypes.c_long),
        ("face_index", ctypes.c_long),
        ("face_flags", ctypes.c_long),
        ("style_flags", ctypes.c_long),
        ("num_glyphs", ctypes.c_long),
        ("family_name", ctypes.c_char_p),
        ("style_name", ctypes.c_char_p),
        ("num_fixed_sizes", ctypes.c_int),
        ("available_sizes", ctypes.c_void_p),
        ("num_charmaps", ctypes.c_int),
        ("charmaps", ctypes.c_void_p),
        ("generic_data", ctypes.c_void_p),
        ("generic_finalizer", ctypes.c_void_p),
        ("bbox_xMin", ctypes.c_long),
        ("bbox_yMin", ctypes.c_long),
        ("bbox_xMax", ctypes.c_long),
        ("bbox_yMax", ctypes.c_long),
        ("units_per_EM", ctypes.c_ushort),
        ("ascender", ctypes.c_short),
        ("descender", ctypes.c_short),
        ("height", ctypes.c_short),
        ("max_advance_width", ctypes.c_short),
        ("max_advance_height", ctypes.c_short),
        ("underline_position", ctypes.c_short),
        ("underline_thickness", ctypes.c_short),
        ("glyph", ctypes.POINTER(FT_GlyphSlotRec)),
    ]


FT_LOAD_RENDER = 1 << 2


@dataclass(frozen=True)
class GlyphBitmap:
    codepoint: int
    width: int
    height: int
    left: int
    top: int
    advance: int
    pixels: bytes


def _write_png_gray(path: pathlib.Path, width: int, height: int, gray: bytearray) -> None:
    raw = bytearray((width + 1) * height)
    dst = 0
    for y in range(height):
        raw[dst] = 0  # Filter type 0 (None)
        dst += 1
        src = y * width
        raw[dst : dst + width] = gray[src : src + width]
        dst += width

    def chunk(tag: bytes, payload: bytes) -> bytes:
        crc = zlib.crc32(tag)
        crc = zlib.crc32(payload, crc) & 0xFFFFFFFF
        return struct.pack(">I", len(payload)) + tag + payload + struct.pack(">I", crc)

    ihdr = struct.pack(">IIBBBBB", width, height, 8, 0, 0, 0, 0)
    idat = zlib.compress(bytes(raw), level=9)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", idat) + chunk(b"IEND", b"")
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(png)


def _copy_ft_bitmap(bm: FT_Bitmap) -> tuple[int, int, bytearray]:
    w, h, pitch = int(bm.width), int(bm.rows), int(bm.pitch)
    buf = bytearray(w * h)
    if w > 0 and h > 0:
        abs_pitch = abs(pitch)
        for row in range(h):
            src_row = row if pitch >= 0 else (h - 1 - row)
            base = src_row * abs_pitch
            for col in range(w):
                buf[row * w + col] = bm.buffer[base + col]
    return w, h, buf


def _rasterize_glyphs(
    ttf_path: pathlib.Path,
    pixel_size: int,
    chars: str,
    scale_x: float = 1.0,
    hollow_stroke_px: float = 0.0,
) -> tuple[str, list[GlyphBitmap]]:
    ft = ctypes.CDLL("libfreetype.so.6")
    lib = ctypes.c_void_p()
    if ft.FT_Init_FreeType(ctypes.byref(lib)) != 0:
        raise RuntimeError("FT_Init_FreeType failed")

    face = ctypes.POINTER(FT_FaceRec)()
    stroker = ctypes.c_void_p()
    try:
        if ft.FT_New_Face(lib, str(ttf_path).encode("utf-8"), 0, ctypes.byref(face)) != 0:
            raise RuntimeError(f"FT_New_Face failed for {ttf_path}")
        if ft.FT_Set_Pixel_Sizes(face, 0, pixel_size) != 0:
            raise RuntimeError(f"FT_Set_Pixel_Sizes({pixel_size}) failed")
        if scale_x != 1.0:
            matrix = FT_Matrix(int(round(scale_x * 65536)), 0, 0, 65536)
            ft.FT_Set_Transform(face, ctypes.byref(matrix), None)
        if hollow_stroke_px > 0.0:
            if ft.FT_Stroker_New(lib, ctypes.byref(stroker)) != 0:
                raise RuntimeError("FT_Stroker_New failed")
            ft.FT_Stroker_Set(stroker, int(round(hollow_stroke_px * 64)), 0, 0, 0)

        family = face.contents.family_name.decode("utf-8", errors="replace") if face.contents.family_name else ttf_path.stem
        style = face.contents.style_name.decode("utf-8", errors="replace") if face.contents.style_name else ""
        face_label = f"{family} {style}".strip()

        glyphs: list[GlyphBitmap] = []
        for ch in chars:
            if ft.FT_Get_Char_Index(face, ord(ch)) == 0:
                raise RuntimeError(f"Missing glyph {ch!r} (U+{ord(ch):04X}) in {ttf_path}")
            if ft.FT_Load_Char(face, ord(ch), FT_LOAD_RENDER) != 0:
                raise RuntimeError(f"FT_Load_Char({ch!r}) failed")
            slot = face.contents.glyph.contents
            w, h, buf = _copy_ft_bitmap(slot.bitmap)
            left = int(slot.bitmap_left)
            top = int(slot.bitmap_top)
            advance = int(slot.advance.x >> 6)

            if hollow_stroke_px > 0.0 and w > 0 and h > 0:
                # Mask a contour stroke by the solid glyph alpha so outer bounds match clock_hp cleanly.
                if ft.FT_Load_Char(face, ord(ch), 0) != 0:
                    raise RuntimeError(f"FT_Load_Char outline ({ch!r}) failed")
                glyph_ptr = ctypes.c_void_p()
                if ft.FT_Get_Glyph(face.contents.glyph, ctypes.byref(glyph_ptr)) != 0:
                    raise RuntimeError(f"FT_Get_Glyph({ch!r}) failed")
                try:
                    if ft.FT_Glyph_Stroke(ctypes.byref(glyph_ptr), stroker, 1) != 0:
                        raise RuntimeError(f"FT_Glyph_Stroke({ch!r}) failed")
                    if ft.FT_Glyph_To_Bitmap(ctypes.byref(glyph_ptr), 0, None, 1) != 0:
                        raise RuntimeError(f"FT_Glyph_To_Bitmap({ch!r}) failed")
                    bg = ctypes.cast(glyph_ptr, ctypes.POINTER(FT_BitmapGlyphRec)).contents
                    stroke_w, stroke_h, stroke_buf = _copy_ft_bitmap(bg.bitmap)
                    stroke_left, stroke_top = int(bg.left), int(bg.top)
                finally:
                    ft.FT_Done_Glyph(glyph_ptr)
                masked = bytearray(w * h)
                for sr in range(h):
                    kr = (stroke_top - top) + sr
                    if 0 <= kr < stroke_h:
                        for sc in range(w):
                            kc = (left - stroke_left) + sc
                            if 0 <= kc < stroke_w:
                                masked[sr * w + sc] = (buf[sr * w + sc] * stroke_buf[kr * stroke_w + kc] + 127) // 255
                buf = masked

            glyphs.append(
                GlyphBitmap(
                    codepoint=ord(ch),
                    width=w,
                    height=h,
                    left=left,
                    top=top,
                    advance=advance,
                    pixels=bytes(buf),
                )
            )
        return face_label, glyphs
    finally:
        if stroker:
            ft.FT_Stroker_Done(stroker)
        if face:
            ft.FT_Done_Face(face)
        ft.FT_Done_FreeType(lib)


def _numerals(height: int, cell: int, chars: str, top: int) -> list[GlyphBitmap]:
    """Fit JetBrains Mono ink, not the em square, to integer digit cells."""
    font = ImageFont.truetype(NUMERALS, 400)
    small = height == 14
    font.set_variation_by_axes([385 if small else 350])
    left, _, right, _ = font.getmask("0").getbbox()
    zero_width = right - left
    digit_width = cell - (1.6 if small else 2.6)
    max_width = cell - (1.35 if small else 2)
    symbols = {  # advance, width, height, lift above the digit baseline
        ":": (7, 4, round(height * 0.73), 1),
        ".": (6, 4, 4, 0),
        "-": (6 if small else 10, 4 if small else 8, 2, round(height * 0.42)),
        "+": (14, 12, 12, 5),
        "°": (7, 6, 6, height - 6),
        "%": (10 if small else 20, 9 if small else 19, height, 0),
    }
    glyphs = []
    for char in chars:
        if char == " ":
            glyphs.append(GlyphBitmap(32, 0, 0, 0, 0, 4, b""))
            continue
        mask = font.getmask(char, mode="L")
        ink = Image.frombytes("L", mask.size, bytes(mask)).crop(mask.getbbox())
        if char.isdigit():
            width = round(min(max_width, digit_width * ink.width / zero_width))
            advance, h, lift = cell, height, 0
        else:
            advance, width, h, lift = symbols[char]
        pixels = ink.resize((width, h), Image.Resampling.LANCZOS).tobytes()
        glyphs.append(GlyphBitmap(
            ord(char), width, h, (advance - width) // 2, top - height + h + lift, advance, pixels
        ))
    return glyphs


def generate_bmfont(
    out_dir: pathlib.Path, stem: str, pixel_size: int, face_label: str, glyphs: list[GlyphBitmap],
    pad_y: int = 0, bold: int = 0,
) -> int:
    """Pack a single-page 8-bit grayscale BMFont (.fnt + _0.png)."""
    atlas_width = 256
    max_top = max(g.top for g in glyphs)
    max_bottom = max(g.height - g.top for g in glyphs)
    base = max_top + pad_y
    line_height = max_top + max_bottom + (2 * pad_y)
    if stem not in ("clock_hp", "clock_aod"):
        line_height += line_height % 2  # Keep VCENTER integral without changing the locked clock.

    # Deterministic shelf packing inside atlas_width with ATLAS_SPACING gaps.
    cursor_x = ATLAS_SPACING
    cursor_y = ATLAS_SPACING
    shelf_h = 0
    placements: list[tuple[GlyphBitmap, int, int]] = []
    for g in glyphs:
        if cursor_x + g.width + ATLAS_SPACING > atlas_width:
            cursor_x = ATLAS_SPACING
            cursor_y += shelf_h + ATLAS_SPACING
            shelf_h = 0
        placements.append((g, cursor_x, cursor_y))
        cursor_x += g.width + ATLAS_SPACING
        if g.height > shelf_h:
            shelf_h = g.height

    atlas_height = cursor_y + shelf_h + ATLAS_SPACING
    gray = bytearray(atlas_width * atlas_height)
    for g, px, py in placements:
        for row in range(g.height):
            dst = (py + row) * atlas_width + px
            src = row * g.width
            gray[dst : dst + g.width] = g.pixels[src : src + g.width]

    png_name = f"{stem}_0.png"
    png_path = out_dir / png_name
    fnt_path = out_dir / f"{stem}.fnt"
    _write_png_gray(png_path, atlas_width, atlas_height, gray)

    lines = [
        (
            f'info face="{face_label}" size=-{pixel_size} bold={bold} italic=0 charset="" '
            f'unicode=1 stretchH=100 smooth=1 aa=1 padding=0,0,0,0 spacing={ATLAS_SPACING},{ATLAS_SPACING} outline=0'
        ),
        (
            f"common lineHeight={line_height} base={base} scaleW={atlas_width} scaleH={atlas_height} "
            f"pages=1 packed=0 alphaChnl=1 redChnl=0 greenChnl=0 blueChnl=0"
        ),
        f'page id=0 file="{png_name}"',
        f"chars count={len(placements)}",
    ]
    for g, px, py in placements:
        yoffset = base - g.top
        lines.append(
            f"char id={g.codepoint:<4d} x={px:<4d} y={py:<4d} width={g.width:<4d} height={g.height:<4d} "
            f"xoffset={g.left:<4d} yoffset={yoffset:<4d} xadvance={g.advance:<4d} page=0 chnl=15"
        )

    fnt_path.write_text("\n".join(lines) + "\n", encoding="utf-8")

    print(
        f"Wrote {fnt_path} + {png_path} ({atlas_width}x{atlas_height}, "
        f"lineHeight={line_height}, {png_path.stat().st_size} bytes)"
    )
    return line_height


def main() -> int:
    parser = argparse.ArgumentParser(description="Generate ya-twf BMFont assets.")
    parser.add_argument(
        "--ttf",
        type=pathlib.Path,
        default=DEFAULT_CLOCK_HP_TTF,
        help=f"Source TTF for clockHp (default: {DEFAULT_CLOCK_HP_TTF})",
    )
    parser.add_argument(
        "--val-md-ttf",
        type=pathlib.Path,
        default=DEFAULT_VAL_MD_TTF,
        help=f"Source TTF for valMd (default: {DEFAULT_VAL_MD_TTF})",
    )
    parser.add_argument(
        "--out-dir",
        type=pathlib.Path,
        default=pathlib.Path(__file__).resolve().parent.parent / "resources" / "fonts",
        help="Output directory for .fnt and _0.png files",
    )
    args = parser.parse_args()

    for label, ttf_path in (("clockHp", args.ttf), ("valMd", args.val_md_ttf)):
        if not ttf_path.is_file():
            print(f"Error: source TTF for {label} not found: {ttf_path}", file=sys.stderr)
            return 1

    def assert_clock_bounds(stem: str, lh: int, clock_glyphs: list[GlyphBitmap]) -> None:
        by_cp = {g.codepoint: g for g in clock_glyphs}
        max_digit_adv = max(by_cp[ord(d)].advance for d in "0123456789")
        max_w = 4 * max_digit_adv + by_cp[ord(":")].advance
        assert lh <= CLOCK_HP_MAX_HEIGHT, f"{stem} lineHeight {lh} exceeds core_clock height {CLOCK_HP_MAX_HEIGHT}"
        assert max_w <= CLOCK_HP_MAX_WIDTH, f"{stem} max width {max_w} exceeds core_clock width {CLOCK_HP_MAX_WIDTH}"

    face, glyphs = _rasterize_glyphs(args.ttf, CLOCK_HP_PIXEL_SIZE, CLOCK_HP_CHARS, CLOCK_HP_SCALE_X)
    line_height = generate_bmfont(args.out_dir, "clock_hp", CLOCK_HP_PIXEL_SIZE, face, glyphs, pad_y=1, bold=1)
    assert_clock_bounds("clock_hp", line_height, glyphs)

    aod_face, aod_glyphs = _rasterize_glyphs(
        args.ttf, CLOCK_HP_PIXEL_SIZE, CLOCK_HP_CHARS, CLOCK_HP_SCALE_X, CLOCK_AOD_STROKE_PX
    )
    aod_lh = generate_bmfont(args.out_dir, "clock_aod", CLOCK_HP_PIXEL_SIZE, aod_face + " Hollow", aod_glyphs, pad_y=1, bold=0)
    assert_clock_bounds("clock_aod", aod_lh, aod_glyphs)
    hp_ink = sum(sum(g.pixels) for g in glyphs)
    aod_ink = sum(sum(g.pixels) for g in aod_glyphs)
    assert aod_ink * 100 < hp_ink * 50, "clock_aod hollow ink must cut pixel fill by more than half vs clock_hp"

    # Keep the existing Roboto baselines for letters and fallback tokens.
    face, labels = _rasterize_glyphs(args.val_md_ttf, VAL_MD_PIXEL_SIZE, VAL_MD_CHARS, VAL_MD_SCALE_X)
    digits = {g.codepoint: g for g in _numerals(23, 16, "0123456789:.-+%", 22)}
    val_glyphs = [digits.get(g.codepoint, g) for g in labels]
    val_lh = generate_bmfont(args.out_dir, "val_md", VAL_MD_PIXEL_SIZE, "JetBrains Mono + " + face, val_glyphs)
    val_by_cp = {g.codepoint: g for g in val_glyphs}
    str_w = lambda s: sum(val_by_cp[ord(c)].advance for c in s)
    assert val_lh <= VAL_MD_MAX_HEIGHT, (
        f"val_md lineHeight {val_lh} exceeds target height {VAL_MD_MAX_HEIGHT}"
    )
    assert str_w("MAY") <= 58 and str_w("AUG") <= 58, "val_md month exceeds core_date_month width"
    assert str_w("58") <= 48, "val_md seconds exceeds core_seconds_dial inner diameter"
    assert str_w("100%") <= 76, "val_md battery text exceeds core_battery_status width"
    assert str_w("99 999") <= 100, "val_md max steps exceeds compact_right width"

    tight = _numerals(23, 13, "0123456789.- ", 23)
    tight.append(val_by_cp[ord("K")])  # Steps above 99 999.
    generate_bmfont(args.out_dir, "val_tight", 23, "JetBrains Mono", tight)
    generate_bmfont(args.out_dir, "time_dial", 21, "JetBrains Mono", _numerals(21, 13, CLOCK_HP_CHARS, 21))

    face, labels = _rasterize_glyphs(args.val_md_ttf, UI_SM_PIXEL_SIZE, UI_SM_CHARS, UI_SM_SCALE_X)
    digits = {g.codepoint: g for g in _numerals(14, 9, "0123456789-°%", 13)}
    ui_glyphs = [digits.get(g.codepoint, g) for g in labels]
    ui_lh = generate_bmfont(args.out_dir, "ui_sm", UI_SM_PIXEL_SIZE, "JetBrains Mono + " + face, ui_glyphs)
    ui_by_cp = {g.codepoint: g for g in ui_glyphs}
    ui_str_w = lambda s: sum(ui_by_cp[ord(c)].advance for c in s)
    assert ui_lh <= UI_SM_MAX_HEIGHT, (
        f"ui_sm lineHeight {ui_lh} exceeds target height {UI_SM_MAX_HEIGHT}"
    )
    assert ui_str_w("12 km/h · 20%") <= 194, "ui_sm weather secondary exceeds card_top width"
    assert ui_str_w("EUR/USD 1.0888") <= 174, "ui_sm FX primary exceeds card_bottom width"
    assert ui_str_w("SAN FRANCISCO, USA") <= 238, "ui_sm max banner exceeds top_banner width"
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
