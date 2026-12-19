# Asset generation tools

Committed assets under `resources/` are self-contained build inputs. Run the scripts in this directory when regenerating assets from their locked parameters.

## Backdrop (`gen_backdrop.py`)

```sh
make backdrop
```

Generates `resources/drawables/bg_backdrop.png` (454x454) from the locked ADR-0001 outer chrome polylines and radial glow lobes.

## Bitmap fonts (`gen_fonts.py`)

```sh
make fonts
```

Uses Python 3 stdlib plus `libfreetype.so.6` via `ctypes` to emit AngelCode text `.fnt` descriptors and 8-bit grayscale `_0.png` atlases matching Garmin Connect IQ `antialias="true"` export rules (black background, white anti-aliased coverage, `padding=0,0,0,0`, `spacing=1,1`).

### Pinned BMFont parameters

| Resource ID | Output files | Source face and license | FreeType pixel size | Resulting metrics | Glyph filter | Target bounds |
| --- | --- | --- | --- | --- | --- | --- |
| `ClockHp` | `resources/fonts/clock_hp.fnt`, `resources/fonts/clock_hp_0.png` | `Bionic Bold` (`~/.Garmin/ConnectIQ/Fonts/Bionic_Bold.ttf`, SIL OFL 1.1, installed by Connect IQ SDK Manager with `fenix847mm`) | `128` px (`scaleX=1.02`) | `lineHeight=85`, `base=84`, digit ink `58x83` px, tabular 4-digit + colon width `294` px | `"0123456789:"` | `core_clock` `(67, 98, 298, 90)` |
| `ValMd` | `resources/fonts/val_md.fnt`, `resources/fonts/val_md_0.png` | `Roboto Medium` (`~/.Garmin/ConnectIQ/Fonts/Roboto-Medium.ttf`, Apache 2.0, installed by Connect IQ SDK Manager with `fenix847mm`) | `28` px (`scaleX=0.88`) | `lineHeight=28`, `base=22`, digit ink height `20` px (`pad_y=0`) | `"A-Z0-9:.,-+/°%· '()"` | Core date/battery/seconds, primary Slot values, fallback tokens |
| `UiSm` | `resources/fonts/ui_sm.fnt`, `resources/fonts/ui_sm_0.png` | `Roboto Medium` (`~/.Garmin/ConnectIQ/Fonts/Roboto-Medium.ttf`, Apache 2.0) | `16` px (`scaleX=0.96`) | `lineHeight=18`, `pad_y=0` | Printable ASCII (`0x20..0x7E`) plus `"°·"` | Banners, WideCard labels/subvalues, compact fallback |

Pass `--ttf /path/to/Bionic_Bold.ttf` or `--val-md-ttf /path/to/Roboto-Medium.ttf` to `python3 tools/gen_fonts.py` if your Connect IQ fonts directory is in a non-default location.

## Icons (`gen_icons.py`)

```sh
make icons
```

Renders `#FFFFFF` RGBA monochrome sprites with 4x4 supersampled anti-aliased alpha for runtime tinting via `Dc.drawBitmap2(:tintColor => ...)`:

- `IcBluetooth`: `resources/drawables/icons/mono/ic_bluetooth.png` (`25x35`, 33px ink height, drawn left of `core_clock`)
- `IcBodyBattery`: `resources/drawables/icons/mono/ic_body_battery.png` (`20x20`, raised-arms figure plus mini battery)
- `IcStress`: `resources/drawables/icons/mono/ic_stress.png` (`20x20`, head, shoulders, and curved stress dome)
- `IcHeartRate`: `resources/drawables/icons/mono/ic_heart_rate.png` (`20x18`, filled heart silhouette)
- `IcSteps`: `resources/drawables/icons/mono/ic_steps.png` (`18x20`, offset paired footprints)
- `IcSunrise` / `IcSunset`: `resources/drawables/icons/mono/ic_sunrise.png`, `ic_sunset.png` (`20x18`, horizon sun dome with up/down arrow)
- `IcWind`: `resources/drawables/icons/mono/ic_wind.png` (`18x16`, flowing wind gusts)
- `IcPrecip`: `resources/drawables/icons/mono/ic_precip.png` (`16x16`, umbrella silhouette)

Also renders 10 `30x24` multicolor RGBA weather condition sprites under `resources/drawables/icons/weather/` (`IcWxClearDay`, `IcWxClearNight`, `IcWxCloudy`, `IcWxFog`, `IcWxPartlyCloudyDay`, `IcWxPartlyCloudyNight`, `IcWxRain`, `IcWxSnow`, `IcWxSleet`, `IcWxWind`) for untinted `Dc.drawBitmap()` rendering.
