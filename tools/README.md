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
| `ClockHp` | `resources/fonts/clock_hp.fnt`, `resources/fonts/clock_hp_0.png` | `Bionic Bold` (`~/.Garmin/ConnectIQ/Fonts/Bionic_Bold.ttf`, SIL OFL 1.1, installed by Connect IQ SDK Manager with `fenix847mm`) | `112` px | `lineHeight=75`, `base=74`, digit ink height `73` px, tabular 4-digit + colon width `255` px | `"0123456789:"` | `core_clock` `(96, 104, 258, 80)` |

Pass `--ttf /path/to/Bionic_Bold.ttf` to `python3 tools/gen_fonts.py` if your Connect IQ fonts directory is in a non-default location.
