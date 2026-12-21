# Dimmed normal-mode AOD over pure black with 12-point pixel shift

In AMOLED Always-On Display (AOD), the watchface renders the normal-mode Core Elements and all 9 bound `Slot`s over pure `#000000`, omitting only `bg_backdrop`, `core_seconds_dial`, and `core_clock` drop shadows, then dims the entire frame to about 50% brightness with one `4x4` translucent black overlay (`AodDim`, alpha 128/255) drawn via `Dc.drawScaledBitmap()`. Every AOD-visible Core Element and `Slot` shifts uniformly through a deterministic 12-point antipodal offset table keyed by `clockTime.min % 12` inside `dx in [-3, +3]`, `dy in [-4, +3]` (`dx^2 + dy^2 <= 16`).

Connect IQ API 6.0+ enforces a 10% total screen luminance cap rather than the original Venu 3-minute per-pixel cutoff. `bg_backdrop` alone lights 100% of the screen at ~12.2% sRGB luminance and cannot stay in AOD, and AMOLED has no `WatchFace.onPartialUpdate` for 1 Hz seconds. Without `bg_backdrop` and `core_seconds_dial`, the entire normal-mode watchface (battery arc, weekday arc, Connection Status, solid `clockHp`, all 9 `Slot`s with arcs, bars, dials, flags, Weather icons, and FX sparkline) uses ~13.1% sRGB luminance at 100% brightness. With gradient minutes at 50% brightness, the `20:08` frame with all 9 `Slot`s had an estimated sRGB luminance of ~6.5%. Solid orange minutes raise that estimate. Check the peak against the 6.5% target with the 24-hour Simulator Screen Heat Map. The overlay avoids separate grayscale AOD renderers and a sixth BMFont. Scaling a 4x4 PNG (~64 bytes in the 3 MiB graphics pool) avoids `Dc.setFill()` stickiness across frames because `Dc.setFill()` overrides `Dc.setColor()` with no unset API. The 12 shifts leave at least `3px` of bezel clearance for the outer arcs (`rOuter=220`).

The closest paintable Slot pixel sits about `2.39px` inside the bezel. The clip rectangle ends one pixel beyond its last column and row. At that outer boundary, `card_top` retains at least `1.14px` of clearance at its current height of `68px`, and the other 8 Slots retain at least `1.21px`.

## Considered Options

- **Hollow clock BMFont with stripped grayscale Slots and `#555555` monochrome icons (earlier revision)**: Cuts AOD luminance to ~3.1% sRGB and clears every clock stroke pixel per minute, but looks visually jarring next to high power, duplicates rendering code across `CoreRenderer`, `SlotRenderers`, `WeatherTile`, and `FxTile`, and exceeds ADR-0006's 5-BMFont cap.
- **Dimmed `bg_backdrop` in AOD**: Adds ~3.1% sRGB luminance even at 25% brightness, quantizes dark steel-blue gradients into visible 16-bit RGB565 bands, and keeps 100% of OLED pixels powered on.
- **`Dc.setFill(0x99000000)` + `Dc.fillRectangle(0, 0, 454, 454)`**: Avoids the 4x4 PNG asset, but `Dc.setFill()` overrides `Dc.setColor()` with no reset API and can leak into subsequent frames if a firmware reuses `Dc`.
- **Core-only or 2 to 3 glance-Slot AOD**: Lowers AOD battery draw, but forces a wrist gesture to glance at bound `Slot`s.

## Consequences

- `FontBank` stays at 5 filtered BMFonts (`ClockHp`, `ValMd`, `ValTight`, `TimeDial`, `UiSm`), preserving ADR-0006 with no extra clock font asset.
- `SlotRenderers`, `WeatherTile`, and `FxTile` need zero AOD-specific drawing branches; `WatchfaceView` applies the `(dx, dy)` shift via one preallocated scratch `SlotDef`, masks `bottom_dial` with opaque `#000000`, and applies `AodDim` last.
- `CoreRenderer` shifts `core_battery_arc`, `core_battery_status`, `core_bluetooth`, `core_clock` (solid `#FFA618` minutes before dimming, no drop shadow), `core_date_month`, `core_date_day`, and `core_weekday_arc` by `(dx, dy)` and skips `core_seconds_dial` in AOD.
- `AppBase.onDisplayModeChanged()` forwards to the foreground view through the `if (_view != null)` and `(:typecheck(disableBackgroundCheck))` guard from ADR-0004, and `onUpdate(dc)` returns immediately when `System.getDisplayMode() == System.DISPLAY_MODE_OFF`.
- Solid `clockHp` digits at 50% brightness draw more OLED power than hollow strokes and leave solid digit centers lit at low brightness across `±4px` shifts; if Simulator 24-hour Screen Heat Map or hardware `.PRF` timings show excess luminance or draw cost, adjust `AOD_DIM_ALPHA` in `tools/gen_backdrop.py` or re-evaluate a hollow clock font.
