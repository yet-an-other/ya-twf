# Asset generation tools

Normal watchface builds use committed files and need no Python. Color Scheme generation uses only the Python 3.11+ standard library. The other generators need Pillow (tested with 13.0.0), and the font generator also needs the Connect IQ SDK fonts.

## Color Schemes (`gen_schemes.py`)

- To edit a scheme, change its colors in `tools/schemes/`.
- To add one, copy [`schemes/classic.toml`](schemes/classic.toml) to a new file, set the next unused ID and a new name, then edit its colors.
- To retire one, add `retired = true` before the first table. Keep the file to reserve its ID and name. The generator ignores its colors and removes its backdrops and list entry. Watches with that saved ID show Classic.

Run `make schemes` from the repository root after each change. Commit the TOML and changed outputs together, including deletions. CI runs `python3 -B -m unittest tools/test_schemes.py` on temporary copies and `make check-schemes` to report missing, stale or obsolete outputs without writing. PNG comparisons allow one level of difference per channel.

Each `tools/schemes/*.toml` defines one Color Scheme. The filename supplies code and resource identifiers: start with a lowercase ASCII letter and use only lowercase letters, digits and underscores. Set a unique numeric `id` and display `name` before the tables. The phone saves the ID, so never renumber or reuse it. Classic must stay active at ID 0.

Use quoted `"#RRGGBB"` values. The 53 entries outside `[backdrop]` supply 56 Color Roles. `clock.hours` and `clock.minutes` take two colors, top then bottom. `clock.shadow` takes outer then inner. Each other entry takes one color.

In `[backdrop]`, `caps` colors the top and bottom panels. `caps`, `clock` and `right` each take a base color followed by two lights. `left` takes a base and one light. `shadow` takes one color. Edge highlights blend the second `caps` light with 25% `text.label`. Panel geometry and light positions stay in `gen_backdrop.py`.

Before writing, the generator checks text and icons against the brightest applicable panel or dial on both screen sizes. For each panel it uses the 95th percentile of pixel luminance, excluding the outer 2 px. The minimum WCAG contrast is 2.6:1, or 1.7:1 for `fallback.noData`, `fallback.icon`, `connection.unknown` and `fx.flat`. If a check fails, adjust the reported role or its background and rerun `make schemes`.

`make schemes` writes `source/render/ColorSchemes.mc`, the test-only ID list in `test/ActiveSchemeIds.mc`, `resources-schemes/schemes.xml`, and the `bg_*.png` files and `backdrop.xml` in each `resources-round-<size>/drawables/` folder. It also writes `resources/drawables/aod_dim.png`, the 4x4 black overlay that dims Always-On by 50%.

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

- Ten conditions, each at `30x24` (`IcWx*`, compact Slots and lower card) and `56x60` (`IcWxLg*`, upper card).
- Three metric icons: `IcTemp` (`10x20`), `IcWind` (`10x18`) and `IcPrecip` (`10x16`). The card draws the units after the numbers in `UiSm`.

## Country flags (`gen_flags.py`)

The 4:3 SVGs come from [flag-icons v7.9.0](https://github.com/lipis/flag-icons/tree/v7.9.0) under the [MIT license](../resources/drawables/icons/flags/LICENSE.txt). To regenerate, check out that tag and run:

```sh
python3 tools/gen_flags.py /path/to/flag-icons
```

Besides Pillow, this needs `rsvg-convert` and the `iso-codes` file `/usr/share/iso-codes/json/iso_3166-1.json`. The generator maps ISO alpha-3 codes to the SVGs' alpha-2 filenames, shares identical flags, and writes 32x24 PNGs with up to 16 colors. It generates `flags.xml` and `source/render/CountryFlags.mc` together. Each flag is a separate resource so the watch loads only the one it displays.
