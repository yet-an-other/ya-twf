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
| `ClockHp` | `resources/fonts/clock_hp.fnt`, `resources/fonts/clock_hp_0.png` | `Bionic Bold` (`~/.Garmin/ConnectIQ/Fonts/Bionic_Bold.ttf`, SIL OFL 1.1, installed by Connect IQ SDK Manager with `fenix847mm`) | `112` px (`scaleX=1.10`) | `lineHeight=75`, `base=74`, digit ink `55x73` px, tabular 4-digit + colon width `277` px | `"0123456789:"` | `core_clock` `(87, 104, 280, 80)` |
| `ValMd` | `resources/fonts/val_md.fnt`, `resources/fonts/val_md_0.png` | `Roboto Condensed Bold` (`~/.Garmin/ConnectIQ/Fonts/RobotoCondensed-Bold.ttf`, Apache 2.0, installed by Connect IQ SDK Manager with `fenix847mm`) | `22` px | `lineHeight=23`, `base=18`, digit ink height `16` px (`pad_y=0`) | `"A-Z0-9:.,-+/°%· '()"` | Core date/battery/seconds, primary Slot values, fallback tokens |

Pass `--ttf /path/to/Bionic_Bold.ttf` or `--val-md-ttf /path/to/RobotoCondensed-Bold.ttf` to `python3 tools/gen_fonts.py` if your Connect IQ fonts directory is in a non-default location.

## Monochrome icons (`gen_icons.py`)

```sh
make icons
```

Renders `#FFFFFF` RGBA PNG sprites with 4x4 supersampled anti-aliased alpha for runtime tinting via `Dc.drawBitmap2(:tintColor => ...)`:

- `IcBluetooth`: `resources/drawables/icons/mono/ic_bluetooth.png` (`14x18`, used in `core_battery_status`)
