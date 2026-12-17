# Stateless Tile modules and two-tier shape adaptation

Tiles are implemented as stateless foreground-only Monkey C modules routed by a central `TileRegistry` `switch (tileId)` rather than subclasses of a base `Tile` class, with shared icons loaded eagerly on bind into a single `IconBank`. Shape adaptation uses a two-tier model: scalar Tiles fill a single preallocated `TileReading` scratch object rendered by 5 shared `SlotRenderers` (one per `Slot Archetype`), while multi-element Tiles such as Weather and FX Sparkline implement a custom `draw(dc, slot, ctx)` path for `WideCard` and can still delegate smaller archetypes to `SlotRenderers`.

In Connect IQ, bytecode, class definitions, method tables, and live heap objects all compete for the same 128 KiB watchface heap, and `Lang.Method` callbacks allocate heap handles. Seven of the nine Slots in `reference/watchface-reference.jpeg` are scalar presentations (`value`, optional `label`, `icon`, optional `0..1` `progress`), and high-power mode runs `onUpdate(dc)` at 1 Hz where per-frame object allocations create reference-count churn. Keeping Tiles stateless and reusing one `TileReading` scratch object eliminates per-Tile class tables, avoids unused Tile instances in RAM, deduplicates icons across Slots automatically, and lets new scalar Tiles ship with ~20 lines of data-mapping code and zero `Dc` geometry math.

## Considered Options

- **Base `Tile` class with lazy subclass instances per active Slot**: Keeps metadata in a registry table and instantiates only bound Tiles, but every Tile type adds a class definition and method table to the 128 KiB heap and still needs a shared `IconBank` to avoid duplicate icon handles when two Slots show the same Tile.
- **Per-archetype virtual methods (`drawBanner`, `drawArcGauge`, `drawCompactMetric`, `drawWideCard`, `drawCircularDial`)**: Gives typed dispatch per `Slot Archetype`, but adds 5 method entries to every Tile even when it supports only 1 or 2 archetypes and pushes duplicated arc/dial drawing into each Tile.
- **Imperative `draw(dc, slot, ctx)` for every Tile with shared drawing helpers**: Avoids a scratch `TileReading` object, but forces every scalar Tile to repeat the same `switch (slot.archetype)` dispatch and non-`FRESH` fallback branches.
- **Condition-lazy icon loading inside `onUpdate()`**: Loads only the currently active Weather condition sprite instead of all ~10 Weather icons (~15 to 25 KiB out of the 3 MiB graphics pool), at the cost of allowing `WatchUi.loadResource()` calls on the frame draw path.

## Consequences

- No Tile module carries `(:background)`; all Tile code and icon references stay strictly out of the 64 KiB background process.
- Tiles cannot hold mutable per-Slot instance state; any state that persists across frames lives in `DataLayer`, and v1 Tile options (such as World Clock timezone or FX pair) are global per Tile type rather than per-Slot.
- `TileRegistry.drawSlot()` must reset the shared `TileReading` scratch object before invoking each scalar Tile, and `IconBank.sync()` must release dropped `BitmapReference` handles before loading new ones on startup and `onSettingsChanged()`.
- Adding a new Tile touches three fixed places in Monkey C: the new `source/tiles/<Name>Tile.mc` module, its `TileId` enum entry, and its metadata/dispatch entry in `TileRegistry.mc` (plus `settings.xml` per configuration design).
