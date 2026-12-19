# Flat settings schema, append-only numeric IDs, and read-only Properties

All watchface configuration lives in flat `<setting>` entries inside Connect IQ `properties.xml` and `settings.xml` (no `<group>` or `array` settings, no `liveValidation="true"`), using 16 short property keys (`s0`..`s8`, `wClk`, `fxBc`, `fxTc`, `wcKey`, `wcWp`, `wUnit`, `wcUrl`, ~480 B serialized), `scope="settings"` labels, append-only numeric `TileId` and World Clock city preset IDs, and per-`Slot` static `<listEntry>` subsets filtered to compatible `Slot Archetype`s. At runtime, `Properties` stays read-only from code: `ConfigLoader` runs strictly in foreground via a nullable view reference and `(:typecheck(disableBackgroundCheck))` indirection from `(:background)` `AppBase.onSettingsChanged()`, applying a split fallback for invalid `Slot` values (missing, `null`, or unparseable recovers to the `Slot` default; unknown or archetype-incompatible integer resolves to `TILE_EMPTY = 0`) and failing closed (`UNCONFIGURED`) on non-blank malformed `wcUrl` values.

Garmin Connect Mobile and the Connect IQ Store app still break `<group>` and `array` saves, serialized `Properties` hit an ~8 KB ceiling with a ~2x free-RAM spike on phone sync, `Properties.getValue()` can deliver numeric fields as `String` or `null`, `liveValidation` adds validation code to the 64 KiB `(:background)` `AppBase` over flaky BLE round-trips, and WatchCluster exposes zero configuration endpoints.

## Considered Options

- **`<group>` sections and `array` settings in `settings.xml`**: Organizes `Slot`, `Tile`, and WatchCluster fields visually, but Garmin Connect Mobile loses edits on back navigation, breaks boolean/date inputs inside `<group>`, and corrupts all settings saves when `array` is present.
- **String `TileId` / city codes and `liveValidation="true"` (`AppBase.onValidateProperty`)**: Makes saved properties human-readable and validates URLs or `bc == tc` inside the phone UI, at the cost of larger serialized `Properties` payloads (doubled during sync) and extra validation logic inside the 64 KiB `(:background)` `AppBase`.
- **Manual UTC offset plus custom label for World Clock**: Avoids a foreground city coordinate table, but forces users to edit offsets twice a year for DST and adds an extra flat field to `settings.xml`.
- **Single fallback for all bad `Slot` bindings and defaulting malformed `wcUrl` to prod**: Uses one fallback branch, but either draws an unwanted `Tile` on downgrades/forced edits (or leaves blank holes after iOS `null` sync bugs), and falling back a mistyped `http://` dev URL to production silently leaks a dev `apiToken` to `ivan-b.com`.

## Consequences

- The 16 property keys (`s0`..`s8`, `wClk`, `fxBc`, `fxTc`, `wcKey`, `wcWp`, `wUnit`, `wcUrl`) and shipped numeric `TileId` (`0..9`), `wUnit` (`0..4`), and `wClk` city IDs are append-only once released; renaming keys or renumbering IDs breaks saved user configs on upgrade.
- Every `<string>` used solely by `settings.xml` must carry `scope="settings"` so mobile labels stay out of both the 128 KiB watchface heap and 64 KiB background heap.
- World Clock presets must resolve `[lat, lon, code]` via a foreground `switch (cityId)` rather than a persistent heap array, and `AppBase.onSettingsChanged()` must never reference foreground classes without the `(:typecheck(disableBackgroundCheck))` guard.
- Code never calls `Properties.setValue()` to repair invalid inputs; bad values remain isolated to in-memory validation until corrected in the mobile app.
