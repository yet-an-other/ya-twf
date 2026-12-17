# Fixed 454x454 Slot geometry and bottom-dial draw-order masking

We keep a single fixed 454x454 layout split into 7 Core Elements and 9 Slots across 5 Slot Archetypes (`Banner`, `ArcGauge`, `CompactMetric`, `WideCard`, `CircularDial`), with `core_seconds_dial` fixed as a Core Element and `bottom_dial` (`cx=227, cy=371, rOuter=48`) drawn last on top with an opaque dark backing disc so it cleanly masks its inner-bottom overlap with `compact_right` and `card_bottom`.

Every rectangular Slot exposes plain `{x, y, w, h}` pixel bounds clipped with `Dc.setClip`, with no separate `padding` or `blockedCorner` metadata. AMOLED lacks `WatchFace.onPartialUpdate`, so 1 Hz seconds only run during the 10-second high-power window and vanish in AOD; keeping the 68x68 seconds ring as a Core Element avoids forcing Tiles to handle an ephemeral circular Slot overlapping the clock.

## Considered Options

- **Shrink and indent adjacent Slots (`bottom_dial` r=43, `card_bottom` starting at x=264)**: Avoids overlap entirely, but indents `card_bottom` 28px relative to `card_top` and breaks left-right row symmetry around `x=227`.
- **Expose an explicit `blockedCorner` rect on `compact_right` and `card_bottom`**: Lets Tiles lay out around the covered ~36x31px inner corner, at the cost of adding corner-exclusion logic to every `CompactMetric` and `WideCard` Tile.
- **Make `seconds_dial` a `CircularDial` Slot**: Adds one more configurable Slot, but ties it to high-power-only visibility and overlaps the clock's right digit.

## Consequences

- `compact_right` (`118,292 100x62`) and `card_bottom` (`236,292 174x62`) intentionally intersect `bottom_dial`'s bounding circle (`cx=227, cy=371, r=48`); this overlap is deliberate, not a coordinate bug.
- The watchface draw pipeline must render `bottom_dial` last on top of an opaque dark disc so adjacent Slots cannot bleed into the dial ring.
- Tile authors targeting `CompactMetric` and `WideCard` must keep primary legibility in the upper and outer area of the Slot rather than the inner-bottom corner.
