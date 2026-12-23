# Asset generation tools

Committed assets under `resources/` are self-contained build inputs. Regeneration requires Python 3 with Pillow (tested with 13.0.0). The font generator also needs the Connect IQ SDK fonts. Normal watchface builds need neither Python nor Pillow.

## Backdrop (`gen_backdrop.py`)

```sh
make backdrop
```

Generates `bg_backdrop.png` and `bg_backdrop_single.png` in `resources-round-454x454/drawables/` and `resources-round-466x466/drawables/`, and `aod_dim.png` in `resources/drawables/`. The second backdrop merges the lower panels when either side has no Tiles. `aod_dim.png` is a 4x4 50%-opaque black overlay scaled over the watchface in Always-On Display.

## Bitmap fonts (`gen_fonts.py`)

```sh
make fonts
```

The generator uses `libfreetype.so.6` for the SDK clock and label glyphs and Pillow for JetBrains Mono numerals. It writes AngelCode text `.fnt` descriptors and 8-bit grayscale `_0.png` atlases for Connect IQ `antialias="true"`.

`fonts/JetBrainsMono-numerals.ttf` is a variable-weight subset of [JetBrains Mono from Google Fonts](https://github.com/google/fonts/tree/5b2a790a0441798066e4271b1052c4aa2237eeee/ofl/jetbrainsmono) ([SIL OFL 1.1](fonts/OFL.txt)). The generator uses weight 350 for large digits and 385 for small digits. Bitmap labels use the SDK's `Roboto-Medium.ttf` (Apache 2.0).

### Pinned BMFont parameters

| Resource ID | File stem | Source face | Size | Resulting metrics | Glyph filter | Target bounds |
| --- | --- | --- | --- | --- | --- | --- |
| `ClockHp` | `clock_hp` | `Bionic Bold` (`~/.Garmin/ConnectIQ/Fonts/Bionic_Bold.ttf`, SIL OFL 1.1, installed by Connect IQ SDK Manager with `fenix847mm`) | `128` px (`scaleX=1.02`) | `lineHeight=85`, `base=84`, digit ink `58x83` px, tabular 4-digit + colon width `294` px | `"0123456789:"` | `core_clock` `(67, 98, 298, 90)` |
| `ValMd` | `val_md` | JetBrains Mono + Roboto Medium | 28px labels | 23px digits, 16px advance, 28px line | `A-Z`, digits, punctuation, units | Core date, battery, seconds, primary Slot values, fallback tokens |
| `ValTight` | `val_tight` | JetBrains Mono + Roboto Medium K | 23px ink | 13px advance, 24px line | `0123456789.- K` | Steps, long FX rates, three-digit health and weather readings |
| `TimeDial` | `time_dial` | JetBrains Mono | 21px ink | 13px advance, 22px line | `0123456789:` | World Clock and Next Sun Event inside the bottom dial |
| `UiSm` | `ui_sm` | JetBrains Mono + Roboto Medium | 16px labels | 14px digits, 9px advance, 18px line | Printable ASCII plus `°·` | Weather units and temperature range, percentages, labels and compact fallback |

Pass `--ttf /path/to/Bionic_Bold.ttf` or `--val-md-ttf /path/to/Roboto-Medium.ttf` to `python3 tools/gen_fonts.py` if your Connect IQ fonts directory is in a non-default location.

## Icons (`gen_icons.py`)

```sh
make icons
```

Monochrome icons use white with anti-aliased alpha for runtime tinting via `Dc.drawBitmap2(:tintColor => ...)`. Body Battery and Stress are static masks from the [Garmin Venu 3 manual](https://www8.garmin.com/manuals/webhelp/GUID-9CC4A873-E034-4A06-B2E0-636DCFE760EE/EN-US/GUID-301657FB-0D65-4177-9AED-4FD258783E35.html). The generator leaves those two PNGs untouched.

Monochrome assets:

- `IcBluetooth`: `resources/drawables/icons/mono/ic_bluetooth.png` (`25x35`, 33px ink height, drawn left of `core_clock`)
- `IcBluetoothOff` / `IcBluetoothSlash`: `resources/drawables/icons/mono/ic_bluetooth_off.png`, `ic_bluetooth_slash.png` (`25x35`, the same rune with a gap and the slash that fills it, drawn together while the phone is disconnected)
- `IcBodyBattery`: `resources/drawables/icons/mono/ic_body_battery.png` (`22x22`)
- `IcStress`: `resources/drawables/icons/mono/ic_stress.png` (`20x22`)
- `IcHeartRate`: `resources/drawables/icons/mono/ic_heart_rate.png` (`20x18`, filled heart silhouette)
- `IcSteps`: `resources/drawables/icons/mono/ic_steps.png` (`18x20`, offset paired footprints)
- `IcSunrise` / `IcSunset`: `resources/drawables/icons/mono/ic_sunrise.png`, `ic_sunset.png` (`20x18`, horizon sun dome with up/down arrow)

The weather sprites in `resources/drawables/icons/weather/` use full color without tint:

- Ten conditions, each at `30x24` (`IcWx*`, compact Slots and lower card) and `67x61` (`IcWxLg*`, upper card).
- Three metric icons: `IcTemp` (`10x20`), `IcWind` (`10x18`) and `IcPrecip` (`10x16`). The card draws the units after the numbers in `UiSm`.

## Country flags (`gen_flags.py`)

The 4:3 SVGs come from [flag-icons v7.9.0](https://github.com/lipis/flag-icons/tree/v7.9.0) under the [MIT license](../resources/drawables/icons/flags/LICENSE.txt). To regenerate, check out that tag and run:

```sh
python3 tools/gen_flags.py /path/to/flag-icons
```

Besides Pillow, this needs `rsvg-convert` and the `iso-codes` file `/usr/share/iso-codes/json/iso_3166-1.json`. The generator maps ISO alpha-3 codes to the SVGs' alpha-2 filenames, shares identical flags, and writes 32x24 PNGs with up to 16 colors. It generates `flags.xml` and `source/render/CountryFlags.mc` together. Each flag is a separate resource so the watch loads only the one it displays.
