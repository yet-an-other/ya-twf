# Per-screen-size geometry selected at build time

The AMOLED `fenix9pro51mm` has a 466x466 screen, so the single 454x454 layout in [ADR-0001](0001-slot-geometry-and-dial-overlap.md) no longer covers every supported watch. Each screen size gets its own geometry constants in `source-round-<size>/` and its own backdrops in `resources-round-<size>/`, and the jungle files pick the right pair at build time. The 454x454 layout stays pixel-identical. The 466x466 layout keeps the inner edges of Slots and Core Elements at the same distance from the screen center and moves the outer edges out with the bezel. Fonts and icons keep their pixel size.

The new screen adds only 6px on each side, and its pixels are about 4% larger (1.5" at 466px against 1.4" at 454px), so unchanged fonts and icons already look bigger. Many offsets were tuned by hand against `bottom_dial` and the panel edges. Fixing the inner edges to the center keeps those offsets valid.

## Considered Options

- **Compute positions at runtime from `dc.getWidth()`**: One geometry source, but it adds code and arithmetic to the 128 KiB watchface heap, and rounding could shift pixels on the 454x454 watches.
- **Scale everything by 466/454**: Keeps the proportions, but a 23px digit becomes 23.6px, so every font, icon and tuned offset would be redone for almost no visible gain.
- **Center the 454x454 layout and extend the backdrop**: The cheapest option, but it leaves a wider empty rim and gives the Tiles no extra room.

## Consequences

- A geometry change must be considered for both sizes. Exact-position tests are per size. Bezel clearance, Always-On shift and overlap tests run on both.
- The folders are keyed by screen size, not product, so another 466x466 round watch reuses the layout. Each product still needs its own `DeviceName` string.
- Shared Tile and renderer code must not contain absolute screen coordinates. Limits that depend on a Slot's size, such as the text width inside the health rings, come from the Slot or the geometry constants.
- MIP and Solar models stay unsupported. Their 260x260 and 280x280 screens need a separate design, not another geometry table.
