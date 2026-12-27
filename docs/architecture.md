# Watchface architecture specification

Build-ready architecture for `ya-twf`, a configurable Garmin Connect IQ watchface for 454x454 and 466x466 round AMOLED screens, written in Monkey C. It combines fixed Core Elements, nine configurable Slots across five Slot Archetypes, stateless shape-adapting Tiles, and a unified Data Layer that reads on-device sensors and the existing `Laverlin/WatchCluster` backend.

Visual reference: [`reference/watchface-reference.jpeg`](../reference/watchface-reference.jpeg).
Domain vocabulary: [`GLOSSARY.md`](../GLOSSARY.md).

## Target platform and scope

- **Target products**: `fenix847mm`, `fenix8pro47mm`, `fenix947mm`, `fenix9pro47mm`, `fenix9pro51mm`. The first four cover Fenix 8 47/51mm, Fenix 8 Pro 47/51mm, Fenix 9 47/51mm, and Fenix 9 Pro 47mm at 454x454 round AMOLED. `fenix9pro51mm` is Fenix 9 Pro 51mm at 466x466.
- **API floor**: Connect IQ `minApiLevel="6.0.0"` with zero 5.x compatibility guards, verified against SDK `9.3.1`.
- **Hardware limits**: 128 KiB foreground watchface heap, 64 KiB `(:background)` heap, 3 MiB shared graphics pool, `240,000` bytecode watchdog cap, 30 s background wake timeout, 5 min minimum temporal event interval, `< 1 KB/s` BLE proxy throughput, no `WatchFace.onPartialUpdate` on AMOLED, and a 10% total screen luminance cap in Always-On Display.
- **Configuration**: Flat Connect IQ mobile app settings in `schemes.xml`, `properties.xml` and `settings.xml`. System units and 12h/24h time formats follow watch `DeviceSettings`.

### Architecture decision records

| ADR | Decision summary |
| --- | --- |
| [ADR-0001](adr/0001-slot-geometry-and-dial-overlap.md) | Fixed 454x454 layout of Core Elements and 9 Slots; `core_seconds_dial` stays a Core Element; `bottom_dial` draws last over an opaque disc to mask overlap. |
| [ADR-0002](adr/0002-data-layer-storage-mirror-and-fx-history.md) | Five single-writer `Application.Storage` keys, local 24-sample hourly FX history buffer, and foreground-owned temporal scheduling via `Background.exit(code)`. |
| [ADR-0003](adr/0003-stateless-tile-modules-and-two-tier-adaptation.md) | Stateless foreground-only Tile modules dispatched by `TileRegistry`, eager-on-bind `IconBank`, and two-tier shape adaptation via a preallocated `TileReading` scratch object. |
| [ADR-0004](adr/0004-flat-settings-schema-and-tile-binding.md) | 16 flat configuration keys and a read-only version row the watch fills in, `scope="settings"` labels, static archetype-filtered lists, `Properties` read-only apart from that row, split fallback, fail-closed `wcUrl`, and `(:typecheck(disableBackgroundCheck))` forwarding. |
| [ADR-0005](adr/0005-aod-hollow-clock-all-slots-and-antipodal-shift.md) | Dimmed normal-mode AOD over `#000000` via a 4x4 translucent black veil (hiding backdrop and seconds dial), 12-point bezel-safe antipodal pixel shift, and `DISPLAY_MODE_OFF` guard. |
| [ADR-0006](adr/0006-prebaked-backdrop-unlocked-refs-and-memory-budgets.md) | One active 8-bit backdrop, unlocked resources and demand-loaded setup code. |
| [ADR-0007](adr/0007-per-screen-size-geometry-selected-at-build-time.md) | Positions and backdrops per screen size, chosen at build time. The 466x466 layout keeps inner edges fixed to the center and moves outer edges out with the bezel. |
| [ADR-0008](adr/0008-color-schemes-and-color-roles.md) | Generate Color Schemes at build time. Core Elements and Tiles draw by Color Role. |

### Out of scope for v1

- Changes to `Laverlin/WatchCluster` or new backend endpoints.
- Screens other than 454x454 and 466x466, MIP displays, and pre-6.0 Connect IQ devices such as Epix Gen 2 and Epix Pro.
- Touch or long-press complication launching via `Complications.exitTo`.
- Custom colors, including per-Slot and per-Tile overrides.
- On-watch settings UI via `WatchFaceDelegate.getSettingsView()` or `Menu2`.
- Distinct visual styling for `STALE` data, deferred to post-v1 while `DataLayer` keeps TTL tracking.
- `ComplicationSubscriber` permission and the `Toybox.Complications` adapter in `OnDeviceReaders`, deferred until a Complications-only Tile ships.

## System architecture and process boundaries

Connect IQ runs watchface foreground rendering and background HTTP fetches in separate processes with separate heaps. Strict annotation boundaries keep background RAM under 48 KiB peak and foreground RAM under 104 KiB peak.

```text
+-------------------------------------------------------------------------+
| Foreground process (128 KiB heap, 3 MiB shared graphics pool)           |
|                                                                         |
|  YaTwfApp (:background) --[if _view != null, disableBackgroundCheck]--> |
|    WatchfaceView                                                        |
|      |-- ConfigLoader (read-only Properties -> WatchfaceConfig)         |
|      |-- DataLayer + OnDeviceReaders + UnitFormatter                    |
|      |     |-- reads Toybox sensors directly                            |
|      |     |-- writes wc_cfg, wc_gps; owns temporal event schedule      |
|      |     +-- reads wc_data, wc_fx_hist, wc_sched on startup & exit    |
|      |-- ColorSchemes -> Colors + active backdrop                       |
|      |-- FontBank + IconBank (unlocked ResourceReferences)              |
|      |-- CoreRenderer + SlotRenderers + SlotLayout + DrawContext        |
|      +-- TileRegistry -> 9 stateless Tile modules                       |
+-------------------------------------------------------------------------+
            | writes wc_cfg, wc_gps              ^ reads wc_data,
            | registers temporal event           | wc_fx_hist, wc_sched
            v                                    | + Background.exit(code)
+-------------------------------------------------------------------------+
| Background process (64 KiB heap, ONLY 3 (:background) source files)     |
|                                                                         |
|  YaTwfApp -> WatchClusterService (ServiceDelegate)                      |
|      |-- reads wc_cfg, wc_gps via WatchClusterStore (never Properties)  |
|      |-- executes <= 1 HTTPS GET /watch-api/v2/YAFace                   |
|      +-- writes wc_data, wc_fx_hist, wc_sched -> Background.exit(code)  |
+-------------------------------------------------------------------------+
```

Only three files carry `(:background)`: `YaTwfApp.mc`, `WatchClusterStore.mc`, and `WatchClusterService.mc`. `YaTwfApp` holds a nullable `_view` reference populated only in `getInitialView()`. Both `onSettingsChanged()` and `onDisplayModeChanged()` check `if (_view != null)` and forward through a single `(:typecheck(disableBackgroundCheck))` helper so `ConfigLoader`, `DataLayer`, `TileRegistry`, `FontBank`, and `IconBank` never compile into the background heap.

## Layout, Core Elements, and Slot geometry

The layout fixes 8 Core Elements and 9 configurable Slots. The bounds below are for the 454x454 canvas, centered at `(227, 227)` with bezel radius `r = 227`. The [466x466 layout](#466x466-layout) has its own table. Every Slot keeps at least `+4.2px` clearance inside the bezel at rest. Positions come from `Geometry.mc` in `source-round-<size>/`. See [ADR-0001](adr/0001-slot-geometry-and-dial-overlap.md) and the prototype archive on branch `prototype/slot-geometry`.

### Core Elements

| ID | Bounds `(x, y, w, h)` | Extra geometry | Role and AOD status |
| --- | --- | --- | --- |
| `core_battery_arc` | `77, 7, 300, 68` | `c=(227,227), r=202..220, 133 deg -> 47 deg ARC_CLOCKWISE` | Top segmented battery arc. Stays visible and dimmed in AOD. |
| `core_battery_status` | `187, 25, 80, 30` | rect | Centered `89%` readout tucked below the battery arc. Stays visible and dimmed in AOD. |
| `core_bluetooth` | `41, 101, 25, 35` | rect | Connection Status sits left of `core_clock`, aligned with the top of the digits. The Bluetooth icon uses `connection.synced` after a successful WatchCluster sync, `connection.failed` after a failure and `connection.unknown` before the first result. While the phone is disconnected, a thick `connection.disconnected` slash crosses the icon, with a gap on both sides so it stands out. The rune keeps its sync color. Stays visible and dimmed in AOD. |
| `core_clock` | `67, 98, 298, 90` | rect | Primary digital clock (right edge intentionally tucked behind `core_seconds_dial` in high power). Uses `clockHp` in both modes, omitting the drop shadow and dimming in AOD. |
| `core_seconds_dial` | `348, 124, 94, 94` | `c=(395,171), r=34..47` | 1 Hz seconds dial in high power only. Hidden in AOD. |
| `core_date_month` | `119, 367, 58, 30` | rect | Three-letter month such as `SEP`. Stays visible and dimmed in AOD. |
| `core_date_day` | `277, 367, 58, 30` | rect | Day of month such as `11`. Stays visible and dimmed in AOD. |
| `core_weekday_arc` | `86, 380, 282, 68` | `c=(227,227), r=196..220, 230 deg -> 310 deg ARC_COUNTER_CLOCKWISE` | Curved `S M T W T F S` drawn via 7 `Dc.drawRadialText()` calls. Stays visible and dimmed in AOD. |

### Recessed panels and dial masking

The high-power backdrop separates Slots with abrupt changes in light and soft shadows. No divider strokes are drawn. On the 454x454 screen:

- The battery panel follows `(74,58) -> (108,92) -> (346,92) -> (380,58)`.
- The clock meets the lower panels at `(2,193) -> (132,193) -> (156,225) -> (298,225) -> (322,193) -> (452,193)`. The seconds dial draws over this boundary.
- The date panel follows `(80,398) -> (125,358) -> (329,358) -> (374,398)`. A populated `bottom_dial` masks the center of this edge and the straight tail of the panel split.

`WatchfaceView` loads the selected `bg_<scheme>.png` for the screen size at layout and keeps an unlocked reference. The split and its shadow bow 9px left between the clock subtitle and the top of the bottom dial on both screen sizes. On 454x454 the split runs from `(227,225)` through `(218,274)` to `(227,323)`, then straight down to `(227,358)`. Empty Slots do not change the backdrop. AOD draws no backdrop.

### Slot Archetypes

Every Slot exposes raw pixel bounds with inter-Slot gaps baked in. No `padding` or `blockedCorner` fields exist.

| Slot Archetype | Exposed `SlotDef` fields | Clipping rule |
| --- | --- | --- |
| `Banner` | `{x, y, w, h, align}` (`left` or `center`) | `Dc.setClip(x, y, w, h)` |
| `ArcGauge` | `{x, y, w, h, cx, cy, rOuter, rInner, startDeg, endDeg, direction}` | `Dc.setClip(x, y, w, h)` plus analytic arc guard (`startDeg != endDeg`) |
| `CompactMetric` | `{x, y, w, h}` | `Dc.setClip(x, y, w, h)` |
| `WideCard` | `{x, y, w, h}` | `Dc.setClip(x, y, w, h)` |
| `CircularDial` | `{x, y, w, h, cx, cy, rOuter, rInner}` | `Dc.setClip(x, y, w, h)` plus analytic radius |

### Configurable Slots

| Key | Slot ID | Slot Archetype | Bounds `(x, y, w, h)` | Extra geometry | Bezel margin |
| --- | --- | --- | --- | --- | --- |
| `s0` | `top_banner` | `Banner` | `122, 58, 210, 32` | `align=left` for Location, otherwise `center` | `+28.0px` |
| `s1` | `sub_clock` | `Banner` | `156, 191, 142, 32` | `align=center` | `+147.4px` |
| `s2` | `gauge_left` | `ArcGauge` | `15, 199, 114, 93` | `c=(72,256), r=50..56, 210 deg -> 330 deg ARC_CLOCKWISE` (outer ring) | `+5.3px` |
| `s3` | `gauge_right` | `ArcGauge` | `26, 210, 92, 82` | `c=(72,256), r=40..45, 210 deg -> 330 deg ARC_CLOCKWISE` (inner ring) | `+15.7px` |
| `s4` | `card_top` | `WideCard` | `232, 224, 208, 68`, or `222, 224, 218, 68` for Weather | rect | `+4.3px` |
| `s5` | `compact_left` | `CompactMetric` | `136, 226, 82, 68` | rect (`align=center`, stack) | `+114.0px` |
| `s6` | `compact_right` | `CompactMetric` | `42, 306, 134, 42` | rect (`align=left`, row + bar, clear of `bottom_dial`) | `+6.0px` |
| `s7` | `card_bottom` | `WideCard` | `236, 292, 174, 62` or `236, 292, 168, 70` for FX | rect, masked by `bottom_dial` | `+4.2px` |
| `s8` | `bottom_dial` | `CircularDial` | `179, 323, 96, 96` | `c=(227,371), r=37..48`, opaque disc on top | `+35.0px` |

### Left-quadrant dual ring and bottom-dial masking

- **Concentric dual ring (`s2`/`s3`)**: `gauge_left` (`r=50..56`) and `gauge_right` (`r=40..45`) share `c=(72,256)` over a 240-degree sweep (`210 deg -> 330 deg ARC_CLOCKWISE`) to use the taller left-top pocket (`y=193..292`). Both remain independent `ArcGauge` Slots with upper (`cy - 11`, or `cy` when `s3 == TILE_EMPTY`) and lower (`cy + 22`) value rows. The lower row, the `compact_left` value, and the wind row in `card_top` share a center at `y=278` before the AOD shift.
- **Right-of-ring and bottom-left compact Slots (`s5`/`s6`)**: `compact_left` (`136,226 82x68`) sits cleanly under `sub_clock`; `compact_right` (`42,306 134x42`) sits below the dual ring with `+7.9px` clearance from `bottom_dial`. Weather binds a `43,306 133x45` variant (`SlotLayout.createCompactRight`) so its range line sits 7px under the temperature. The variant keeps `+6.8px` from `bottom_dial` and `+5.1px` from the bezel.
- **Intentional overlap on `card_bottom`**: `card_bottom` intersects `bottom_dial`'s `r=48` disc at its inner-bottom corner. The engine draws `bottom_dial` last over an opaque backing disc (`dial.disc` in high power, `#000000` in AOD) whenever `bottom_dial != TILE_EMPTY`. Tiles targeting `WideCard` must keep primary legibility in the upper and outer area.

### 466x466 layout

`fenix9pro51mm` has a larger screen, centered at `(233, 233)`. [ADR-0007](adr/0007-per-screen-size-geometry-selected-at-build-time.md) keeps the inner edges at the same distance from the center and moves the outer edges out with the bezel. Fonts, icons, angles and line thickness are the same as on 454x454. The bounds in the other sections describe the 454x454 layout.

| Core Element | 466x466 position |
| --- | --- |
| `core_battery_arc` | `c=(233,233), r=208..226` |
| `core_battery_status` | `193, 25, 80, 30` |
| `core_bluetooth` | `43, 107, 25, 35` |
| `core_clock` | `73, 104, 298, 90` |
| `core_seconds_dial` | `c=(407,177), r=34..47` |
| `core_date_month`, `core_date_day` | `125, 379, 58, 30` and `283, 379, 58, 30` |
| `core_weekday_arc` | `c=(233,233), r=202..226` |

| Key | Slot ID | Bounds `(x, y, w, h)` | Extra geometry | Bezel margin |
| --- | --- | --- | --- | --- |
| `s0` | `top_banner` | `128, 61, 210, 32` | rect | `+31.5px` |
| `s1` | `sub_clock` | `162, 197, 142, 32` | rect | `+153.4px` |
| `s2` | `gauge_left` | `15, 202, 120, 96` | `c=(75,262), r=53..59` | `+5.5px` |
| `s3` | `gauge_right` | `26, 213, 98, 85` | `c=(75,262), r=43..48` | `+16.0px` |
| `s4` | `card_top` | `238, 230, 214, 68` | Weather: `228, 230, 224, 68` | `+4.6px` |
| `s5` | `compact_left` | `142, 232, 82, 68` | rect | `+120.0px` |
| `s6` | `compact_right` | `43, 315, 139, 42` | Weather: `44, 315, 138, 45` | `+6.1px` |
| `s7` | `card_bottom` | `242, 301, 179, 62` | FX: `242, 301, 173, 70` | `+4.4px` |
| `s8` | `bottom_dial` | `185, 335, 96, 96` | `c=(233,383), r=37..48` | `+35.0px` |

The panels meet 3px higher under the battery arc and 6px lower above the date than on 454x454, relative to the center. `EDGES` in `tools/gen_backdrop.py` holds these heights for each size.

## Data Layer and WatchCluster integration

Five files under `source/data/` split foreground RAM caching, sensor reads, and unit formatting from background HTTP transport and flash storage. See [ADR-0002](adr/0002-data-layer-storage-mirror-and-fx-history.md).

- **`DataLayer` (foreground)**: Holds cached canonical SI snapshots in RAM, executes the tiered pre-frame refresh pass, computes per-domain freshness states, and owns all `Background.registerForTemporalEvent()` and `deleteTemporalEvent()` calls. Never touches `Application.Storage` or `Application.Properties` inside `onUpdate()`.
- **`OnDeviceReaders` (foreground)**: Reads `ActivityMonitor`, `Activity.getActivityInfo()`, `SensorHistory`, `Weather`, `System.Stats`, `System.DeviceSettings`, and `Time.Gregorian.localMoment()`. Holds the deferred post-v1 extension point for `Toybox.Complications`.
- **`UnitFormatter` (foreground)**: Caches display-unit preferences and 12h/24h flags from `System.getDeviceSettings()`, refreshed strictly on startup and `onDeviceSettingChanged()`. Converts canonical SI readings to display strings.
- **`WatchClusterStore` (`(:background)`)**: Owns the five single-writer `Application.Storage` keys, payload trimming and normalization, and the 24-sample hourly FX ring buffer.
- **`WatchClusterService` (`(:background)` `System.ServiceDelegate`)**: Reads `wc_cfg` and `wc_gps` from `Storage`, exits immediately with `Background.exit(null)` when `!phoneConnected` or `doNotDisturb`, runs at most one HTTPS `GET` per wake, inspects `responseCode` before reading `data`, writes `wc_data`/`wc_fx_hist`/`wc_sched`, and exits with a single `Number` status code via `Background.exit(code)`.

### Active Data Feed demand tracking

Startup and `onSettingsChanged()` compute demand across all 9 bound Slots as a 32-bit bitmask `feedMask` (`Lang.Number`) with zero heap allocation:

| Bit | Constant | Scope | Consumer / API |
| --- | --- | --- | --- |
| `0` | `FEED_WC_LOCATION` | WatchCluster | Reverse-geocoded `location.localityName` and `location.countryCode` |
| `1` | `FEED_WC_WEATHER` | WatchCluster | Primary current weather |
| `2` | `FEED_WC_FX` | WatchCluster | FX spot rate plus local 24-sample `wc_fx_hist` |
| `3` | `FEED_HEART_RATE` | On-device | `Activity.getActivityInfo().currentHeartRate`, fallback `ActivityMonitor.getHeartRateHistory(1, true)` |
| `4` | `FEED_ACTIVITY_METRICS` | On-device | `ActivityMonitor.getInfo()` for steps and step goal |
| `5` | `FEED_BODY_BATTERY` | On-device | `SensorHistory.getBodyBatteryHistory()` |
| `6` | `FEED_STRESS_HISTORY` | On-device | `SensorHistory.getStressHistory()` |
| `7` | `FEED_HR_HISTORY` | On-device | `SensorHistory.getHeartRateHistory()` for future graph Tiles |
| `8` | `FEED_DEVICE_WEATHER` | On-device | `Toybox.Weather.getCurrentConditions()` fallback |
| `9` | `FEED_SUN_EVENTS` | On-device | `Toybox.Weather.getSunrise()` and `getSunset()` via `Positioning` (renders `--` on cold install until first GPS or Weather location fix) |
| `10` | `FEED_ALTITUDE_PRESSURE` | On-device | `Activity.Info` altitude and ambient pressure |
| `11` | `FEED_DEVICE_STATUS` | On-device | `System.getSystemStats()` and `DeviceSettings` |
| `12` | `FEED_WORLD_CLOCK` | On-device | `Time.Gregorian.localMoment()` |

Let `WC_ANY = FEED_WC_LOCATION | FEED_WC_WEATHER | FEED_WC_FX`. When `(feedMask & WC_ANY) == 0` or `wcUrl` is empty, foreground deletes the temporal event and performs zero network requests.

`TileRegistry.getComplicationTypes(tileId, archetype)` reserves a deduplicated `Array<Complications.Type>` union capped at `<= 10` subscriptions for post-v1 Complications-only Tiles. All v1 Tiles return an empty array.

### WatchCluster wire contract

WatchCluster exposes one read-only watchface endpoint, `GET https://ivan-b.com/watch-api/v2/YAFace` (dev host `https://watch.bdgn.me/watch-api/v2/YAFace`), returning ~673 B typical JSON (~1.2 KB worst-case with `\uXXXX`-escaped non-ASCII city names). There are no HTTP cache headers (`Cache-Control`, `ETag`, `Last-Modified`), a 15 s server-side Kafka fan-out timeout, and a per-`did` rate limit of 1 request per 5 s.

#### Query parameters and gating

| Parameter | Source | Omission rule |
| --- | --- | --- |
| `lat`, `lon` | `wc_gps.lat`, `wc_gps.lon` rounded to 3 decimals | Omit both when `(wc_cfg.m & (FEED_WC_LOCATION | FEED_WC_WEATHER)) == 0` or no GPS fix exists. Exact decimal matching keys the 24 h server location cache. |
| `wp` | `wc_cfg.wp` (`"AppleDarkSky"` or `"OpenWeather"`) | Omit whenever `lat`/`lon` are omitted or `FEED_WC_WEATHER` is unset. |
| `bc`, `tc` | `wc_cfg.bc`, `wc_cfg.tc` | Omit both when `(wc_cfg.m & FEED_WC_FX) == 0` or either is empty. |
| `did`, `fw`, `ciqv` | `DeviceSettings` (`uniqueIdentifier`, `firmwareVersion`, `monkeyVersion`) | Always sent. `did` is required: it keys rate limiting (one request per 5 s, 300 per 24 h) and the location cache. |
| `dn` | `wc_cfg.dn`, the `DeviceName` string in `resources-<product>/strings/device.xml` | Always sent. The product ID, such as `fenix847mm`. `DeviceSettings` only has a part number, and one product can have several. |
| `av` | `wc_cfg.av` | Always sent. The build version. |
| `an` | `WatchClusterService.APP_NAME` | Always sent. `twf`, to tell this app apart from other clients. The server ignores it for now. |

The endpoint needs no API key.

#### HTTP response handling

Always classify `responseCode` before inspecting `data` because HTTP 403 omits `Content-Type` and HTTP 404 returns nginx HTML.

- **HTTP 200**: Read `ref-interval` (minutes, clamped `>= 5`, default `15`) and drop `requestId`, `serverVersion`, and `remoteSource` immediately inside `onReceive()`. Inspect each sub-object's `status.statusCode` independently (`1` Ok, `-1` Error, `0` HasNotBeenRequested):
  - `location`: `localityName` (up to 64 Unicode characters) and `countryCode` (ISO 3166-1 alpha-3). A successful response replaces both, records the time and coordinates, and clears the error. An empty locality means no reading. For legacy responses and caches, use the part of `cityName` before the comma and omit the flag.
  - `weather`: `weatherProvider` (`"AppleDarkSky"` or `"OpenWeather"`), `icon` (closed 10-value set `"clear-day"`, `"clear-night"`, `"cloudy"`, `"fog"`, `"partly-cloudy-day"`, `"partly-cloudy-night"`, `"rain"`, `"snow"`, `"sleet"`, `"wind"`, or `null`), `temperature` and optional daily `temperatureLow` and `temperatureHigh` (Celsius), `windSpeed` (m/s), `humidity` (`0..1`), `precipProbability` (`0..1`, always `0` on `OpenWeather`), `pressure` (**hPa / mbar**, ignore the server's `"in mm"` comment).
  - `exchange`: `exchangeRate` (`Number` or `Float`, `1 bc = exchangeRate tc`, `0` when skipped or failed). When `statusCode == 1 && exchangeRate > 0`, update spot rate and append or update `wc_fx_hist`.
  - When a sub-object has `statusCode == -1`, preserve the last-known-good value and its `updatedAt` timestamp while storing `lastError`. When `statusCode == 0`, leave its cache untouched.
- **HTTP 403**: Record `lastHttp = 403` in `wc_sched` and signal foreground via `Background.exit(403)`. Foreground marks WatchCluster domains `UNAUTHORIZED` immediately and retries every 60 min until a request succeeds or `wcUrl` changes. Restarts, reconnects, the end of DND, and other settings changes schedule no catch-up while the last result is a 403.
- **Transient failures** (HTTP 429, 500, 503, 404, 400, timeout, BLE error, `-402`/`-403`): Never retry inside the same 30 s wake. Increment `errStreak` in `wc_sched` and return the code via `Background.exit(code)`. Foreground steps backoff `15 -> 30 -> 60` min and resets to `ref-interval` on the next HTTP 200.

Connection Status reads the last completed request's result from `wc_sched.lastHttp` in memory. HTTP 200 with a JSON object counts as success even if every Data Feed reports an error. An invalid body, network error, or non-200 response counts as failure. Skipped wakes, stale data, and restarts preserve the result. Changing the server URL clears it, and so does the first start after a build that still stored an API key (`wc_cfg.t`), because its result may be a 403 for a bad key. The background service discards late replies for the old server.

### Single-writer `Application.Storage` layout

Five keys (~1.2 KB total out of 10 MB capacity) eliminate foreground/background write races. `AppBase.onStorageChanged()` is ignored for WatchCluster reloads so active updates never double-read flash; foreground loads `wc_data`, `wc_fx_hist`, and `wc_sched` strictly at startup and inside `onBackgroundData(exitCode)`.

| Key | Writer | Reader | Contents and approximate size |
| --- | --- | --- | --- |
| `wc_cfg` | Foreground on startup and `onSettingsChanged()` | Background | `{u, m, wp, bc, tc, av, dn}` (~200 B) |
| `wc_gps` | Foreground only when 3-decimal `lat` or `lon` changes | Background | `{lat, lon, ts}` (~60 B) |
| `wc_data` | Background | Foreground on startup and `onBackgroundData()` | Normalized `location`, `weather`, `fx`, per-domain `ts`, `locLat`/`locLon`, and `err` (~450 B) |
| `wc_fx_hist` | Background appends; foreground clears on `bc`/`tc` change | Foreground, Background | `{pair, pts}` up to 24 `[epochSec, rate]` 1-hour buckets (~350 B) |
| `wc_sched` | Background writes; foreground clears on `wcUrl` change | Foreground, Background | `{refInt, errStreak, lastHttp, lastAttemptTs}` (~100 B) |

### Weather source ownership, local FX history, and freshness states

- **Weather fallback**: WatchCluster (`source = WATCHCLUSTER`) is primary while configured and fresh (`<= 60 min`). `DataLayer` automatically falls back to `Toybox.Weather` (`source = GARMIN_WEATHER`) whenever `wcUrl` is invalid, WatchCluster has never succeeded, WatchCluster returned HTTP 403, or cached WatchCluster weather exceeds 60 min while Garmin Weather has a fresher `observationTime` within 60 min.
- **Canonical SI storage**: `Storage` and `DataLayer` hold Celsius, m/s, hPa, meters, and `0..1` fractions so unit toggles in watch settings re-render offline with zero refetches.
- **Local FX rolling history (`wc_fx_hist`)**: WatchCluster v2 returns only a scalar spot rate cached 90 min server-side. `WatchClusterStore` keeps up to 24 `[epochSec, rate]` entries in 1-hour buckets for the active `bc`-`tc` pair. If `< 3600 s` elapsed since the tail bucket's timestamp, overwrite the tail rate in place; if `>= 3600 s` elapsed, append a new entry and drop the oldest past 24. Changing `bc` or `tc` clears `wc_fx_hist`. Percent delta compares the newest sample to the oldest sample in the window.
- **Uniform freshness states**: Every domain exposes `{state, updatedAt, lastError}` with states `FRESH`, `STALE`, `UNAVAILABLE`, `ERROR`, `UNAUTHORIZED`, and `UNCONFIGURED`.
  - WatchCluster `weather`: `STALE` after 60 min.
  - WatchCluster `location`: `STALE` after 24 h or when rounded GPS moves `> 0.05` deg (~5 km) from `locLat`/`locLon`.
  - WatchCluster `exchange`: `STALE` after 3 h.
  - `SensorHistory`: `STALE` after 15 min from `newestSampleTime`.
  - Direct live reads: `FRESH` when non-null, else `UNAVAILABLE`.
  - Report `ERROR` only when no cached value exists for that domain.

### Foreground refresh tiers and temporal scheduling

`DataLayer.refreshIfNeeded(now, isAod)` runs once per `onUpdate()` before any Core Element or Slot draws:

1. **Event-driven (zero polling in `onUpdate()`)**: WatchCluster cache reload at startup and `onBackgroundData()`, plus `UnitFormatter` reload at startup and `onDeviceSettingChanged()`.
2. **Per-minute plus immediate on `onExitSleep()` and `onSettingsChanged()`**: `SensorHistory` iterators (`BodyBattery`, `Stress`, `HR`), `Toybox.Weather`, sunrise/sunset, altitude/pressure, freshness recalculation, and the GPS selection (newest timestamped source first: `Position.getInfo()` by `when` vs `Weather.observationLocationPosition` by `observationTime`, a tie keeping the GPS fix; then untimed `Activity.Info.currentLocation` -> Weather -> Position; then `wc_gps`; exactly `0,0` is rejected as a missing fix), rounded to 3 decimal places (~110 m) and written to `wc_gps` only when changed. Cold start with no fix omits `lat`/`lon` with no manual coordinate fallback.
3. **1 Hz in high power only (when demanded)**: `Activity.getActivityInfo().currentHeartRate` (falling back to `ActivityMonitor.getHeartRateHistory(1, true)`) and `ActivityMonitor.getInfo()`. In AOD, these drop to once per minute.

Foreground schedules temporal events in `getInitialView()`, `onSettingsChanged()`, `onBackgroundData()`, and on post-DND wakeups. Normal cadence registers a periodic `Time.Duration` from `ref-interval` (clamped `>= 5` min). When `doNotDisturb` ends and any demanded WatchCluster domain is stale or missing, or when WatchCluster settings change, foreground schedules a one-shot catch-up `Time.Moment` clamped to `>= lastTime + 5 min` wrapped in `try/catch`.

## Tile contract and shape adaptation

Tiles are stateless foreground-only Monkey C modules routed by `TileRegistry`. No Tile class hierarchy, per-Slot heap instances, or `Lang.Method` closures exist. See [ADR-0003](adr/0003-stateless-tile-modules-and-two-tier-adaptation.md).

### `TileRegistry` interface

All lookups dispatch via `switch (tileId)` on append-only numeric `enum TileId` (`TILE_EMPTY = 0` through `TILE_SUN_EVENT = 9`):

- `getSupportedArchetypes(tileId) as Number`: 5-bit mask of `ARCH_BANNER`, `ARCH_ARC_GAUGE`, `ARCH_COMPACT_METRIC`, `ARCH_WIDE_CARD`, `ARCH_CIRCULAR_DIAL`.
- `getFeedMask(tileId, archetype) as Number`: archetype-aware 32-bit `Data Feed` bitmask so a `WideCard` can request history feeds that smaller archetypes omit.
- `getComplicationTypes(tileId, archetype) as Array<Complications.Type>`: empty for all v1 Tiles; deduplicated union guarded at `<= 10`.
- `getSlotIconIds(tileId, slot) as Array<ResourceId>`: icon demand for the bound Slot. Two Slots of the same Slot Archetype can need different icons.
- `drawSlot(tileId, dc, slot, ctx) as Void`: routes Tier 1 scalar Tiles through `TileReading` + `SlotRenderers` and Tier 2 custom Tiles to `Tile.draw()`.

### Two-tier shape adaptation

- **Tier 1, Scalar Tiles** (`Location`, `WorldClock`, `BodyBattery`, `Stress`, `HeartRate`, `Steps`, `SunEvent`): Implement `fillReading(reading as TileReading, slot as SlotDef, ctx as DrawContext) as Void`. `TileRegistry.drawSlot()` calls `ctx.reading.reset()`, invokes `fillReading()`, and calls `SlotRenderers.render(dc, slot, ctx.reading, ctx)` (`renderBanner`, `renderArcGauge`, `renderCompactMetric`, `renderWideCard`, `renderCircularDial`). Scalar Tiles never import `Toybox.Graphics` or compute coordinates.
- **Tier 2, Custom Tiles** (`Weather`, `Fx`): Implement `draw(dc, slot, ctx)` for multi-element `WideCard` layouts. When bound to smaller supported archetypes (`Banner`, `CompactMetric`, `CircularDial`), they populate `ctx.reading` and delegate to `SlotRenderers.render()`.
- **Preallocated `TileReading` fields**: `{state, value, label, subValue, iconId, iconTint, progress, dialArcStart, dialArcEnd, markerFrac, accentColor, arcPalette, useUnicodeFont, isTime}`.
  - Icon-bearing Tiles leave `label` null and use `subValue` only for data, such as the Steps percentage. Their icon identifies them in every Slot.
  - `iconTint == null` draws a multicolor sprite untinted via `Dc.drawBitmap()`; non-null tints a monochrome `#FFFFFF` PNG via `Dc.drawBitmap2(..., {:tintColor => iconTint})`.
  - `arcPalette` selects single-color, multi-stop segmented (Body Battery from `gauge.low` through `gauge.mid` to `gauge.high`), or solid continuous gradient (Stress in reverse) arc rendering.
  - On `ArcGauge` and `CircularDial`, a gradient palette tints the live icon with the color of the last lit segment, slice or tick (`SlotRenderers.gradientTipColor`) and uses `text.value` for the reading. Other archetypes use the Tile's `iconTint`, which matches its solid progress bar. Only single-color Tiles tint the `gauge_right` value with `accentColor`.
- **Sub-width and eligibility rules**:
  - `CompactMetric`: `slot.w < 100` (`compact_left`, `82x68`) draws a vertical stack of icon over value with no progress bar; `slot.w >= 100` (`compact_right`, `134x42`) draws a horizontal icon + value + optional right-aligned `subValue` row and a full-width bottom progress bar whenever `progress != null`. Weather in `compact_right` draws the condition and the temperature without its unit letter, and precipitation at the right. The day's range runs on one line below, from under the digits to the slot's right edge.
  - `ArcGauge`: `getSupportedArchetypes()` sets `ARCH_ARC_GAUGE` only for metrics with a natural bounded `0..1` `progress` ratio (`Body Battery`, `Stress`, `Steps`, `Next Sun Event`). Unbounded metrics (`Heart Rate`, `Weather`, `Location`, `World Clock`, `FX`) omit `ARCH_ARC_GAUGE`. When `dialArcStart` and `dialArcEnd` are set, as for Next Sun Event, the sweep is one day from midnight with noon at the top. The quarter notches mark 06:00, 12:00 and 18:00. Daylight lights from sunrise to sunset, and `markerFrac` draws a white tick at the current time.
  - `Banner` and `WideCard` compute coordinates parametrically from `slot.x, slot.y, slot.w, slot.h, slot.align`. `top_banner` is left-aligned for Location, which draws a 24x18 flag at the right edge only if the full city name fits with a 6px gap. Every other Tile centers in `top_banner` (`SlotLayout.createTopBanner`). Weather adds the day's range after the temperature when the Banner has room. FX in `sub_clock` replaces the currency pair with an exchange icon so the rate keeps `valMd`.
  - `WideCard` centers scalar Tiles both ways. The row holds the icon, or a leading label for icon-less Tiles, then the value. A progress bar or `subValue` goes under the row. In `card_bottom`, the readings center right of x=266, clear of `bottom_dial`. Location gives the city the card's width and steps down from `bannerUnicode` to `cityCompact` before shortening it. In `card_top`, the flag is centered above the name. In `card_bottom`, it sits below the name and ends at x=329, where the bottom panel turns down above the date.

### Engine-owned `Dc` sandbox, `DrawContext`, and `IconBank`

- **Preallocated `DrawContext`**: One long-lived instance holding `{data, fmt, fonts, icons, flagCountry, locationFlagId, reading, isAod, innerRingOccupied}` with zero per-frame allocations.
- **Engine clip and state reset**: For every non-empty bound Slot, the engine sets `dc.setClip(slot.x, slot.y, slot.w, slot.h)`, resets `dc.setAntiAlias(true)` and `dc.setPenWidth(1)`, invokes `TileRegistry.drawSlot()`, and calls `dc.clearClip()`. Tiles never call `Dc.setClip()`, `Dc.clearClip()`, `WatchUi.loadResource()`, `System.getDeviceSettings()`, `Application.Storage`, or `Application.Properties`.
- **`IconBank.sync(activeIconIds)`**: Runs on layout, changes to Slot bindings, and changes to the displayed country after a settings or background update. Drops unused `BitmapReference` handles before loading new ones. All live Location Slots share one full-color flag. Unknown codes show the city alone. Weather loads ten conditions per active size. Weather in `compact_right` also needs the umbrella. A Weather card needs four white masks: umbrella (`weather.rain`), wind (`weather.wind`), thermometer fill (`weather.thermometer`) and its outline (30% toward white). Condition pictures and flags stay untinted. Slots share each icon until the last binding that needs it changes. FX in `sub_clock` loads the exchange icon.

### Adding a new Tile

1. Add `source/tiles/<Name>Tile.mc` implementing `fillReading` or `draw`.
2. Append a new constant to `enum TileId` in `source/tiles/TileId.mc`.
3. Add metadata and dispatch cases to `source/tiles/TileRegistry.mc`.
4. Append `<listEntry>` items to compatible Slot lists in `resources/settings/settings.xml` and `scope="settings"` labels in `resources/strings/strings.xml`.

## Configuration and Slot-to-Tile binding

The jungle files put `resources-schemes/` first so the generated Color Scheme list in `resources-schemes/schemes.xml` precedes all other settings. The remaining fields live in `resources/settings/properties.xml` and `resources/settings/settings.xml`, plus the dev-only `wcUrl` row in `resources-dev/settings/settings.xml`. Zero `<group>` sections, zero `array` settings, and no `liveValidation="true"` are allowed. Every `<string>` used only by phone settings carries `scope="settings"` so mobile labels consume zero watch RAM. See [ADR-0004](adr/0004-flat-settings-schema-and-tile-binding.md).

### Property schema

The table lists 16 editable settings and the read-only version row, which only the watch writes. The `wcUrl` row comes from `resources-dev/` and exists only in dev builds, where it follows the version row. Production keeps the property and always uses its default. Keys and numeric IDs are append-only once released. `wcKey` held an API key until 0.26; do not reuse the name.

| Order | Key | `<property type>` | `<settingConfig>` | Default | Notes |
| --- | --- | --- | --- | --- | --- |
| 1 | `scheme` | `number` | `list` | `0` (Classic) | Classic, Evergreen, Bordeaux, Aurora, Tokionight, Carbon, Patina, Glacier (IDs `0..7`). |
| 2 | `wClk` | `number` | `list` (~30 cities + `UTC`) | `0` (`NYC`) | Foreground `switch (cityId)` returns `[lat, lon, code]` for automatic DST via `localMoment()`. |
| 3 | `fxBc` | `string` | `alphaNumeric`, `maxLength="3"` | `"EUR"` | FX base currency (`bc`). |
| 4 | `fxTc` | `string` | `alphaNumeric`, `maxLength="3"` | `"USD"` | FX quote currency (`tc`). |
| 5 | `s0` | `number` | `list` (`Banner` subset) | `1` (Location) | `top_banner` (`Vienna` with the Austrian flag on the right). |
| 6 | `s1` | `number` | `list` (`Banner` subset) | `2` (World Clock) | `sub_clock` (`NYC 07:08`). |
| 7 | `s2` | `number` | `list` (`ArcGauge` subset) | `3` (Body Battery) | `gauge_left` (`85`). |
| 8 | `s3` | `number` | `list` (`ArcGauge` subset) | `4` (Stress) | `gauge_right` (`24`). |
| 9 | `s4` | `number` | `list` (`WideCard` subset) | `5` (Weather) | `card_top` (`18°C / 12 km / 20%`). |
| 10 | `s5` | `number` | `list` (`CompactMetric` subset) | `6` (Heart Rate) | `compact_left` (`72`). |
| 11 | `s6` | `number` | `list` (`CompactMetric` subset) | `7` (Steps) | `compact_right` (`10 342`). |
| 12 | `s7` | `number` | `list` (`WideCard` subset) | `8` (FX Rate) | `card_bottom` (`EUR/USD 1.08`). |
| 13 | `s8` | `number` | `list` (`CircularDial` subset) | `9` (Next Sun Event) | `bottom_dial` (`17:34`). |
| 14 | `wcWp` | `number` | `list` (`0`=Apple Weather, `1`=OpenWeather) | `0` (`AppleDarkSky`) | `AppleDarkSky` is default because `OpenWeather` always returns `precipProbability = 0`. |
| 15 | `wUnit` | `number` | `list` (`0`=Watch Default, `1`=km/h, `2`=mph, `3`=m/s, `4`=kn) | `0` (Watch Default) | Overrides wind speed unit offline from canonical SI `m/s`. |
| 16 | `appVersion` | `string` | `alphaNumeric`, `readonly="true"` | `""` | `AppVersionReport` writes the build's `AppVersion` string at startup and after each phone save, so the row names the build on the watch, not the one in the store. Blank means the watch has not reported. |
| 17 | `wcUrl` | `string` | `url` | `"https://ivan-b.com/watch-api/v2/YAFace"` | Enforces `https://` at runtime (Connect IQ rejects `maxLength` on `type="url"`). |

### v1 `TileId` catalog and Slot Archetype compatibility matrix

Duplicate `TileId` bindings across Slots are permitted at zero extra heap cost. This table drives both `TileRegistry.getSupportedArchetypes()` and each Slot's static `<listEntry>` options in `settings.xml`.

| `TileId` | Tile | `Banner` | `ArcGauge` | `CompactMetric` | `WideCard` | `CircularDial` | Default Slot |
| --- | --- | :---: | :---: | :---: | :---: | :---: | --- |
| `0` | Empty | Yes | Yes | Yes | Yes | Yes | none |
| `1` | Location | Yes | No | No | Yes | No | `top_banner` |
| `2` | World Clock | Yes | No | No | Yes | Yes | `sub_clock` |
| `3` | Body Battery | Yes | Yes | Yes | Yes | Yes | `gauge_left` |
| `4` | Stress | Yes | Yes | Yes | Yes | Yes | `gauge_right` |
| `5` | Weather | Yes | No | Yes | Yes | Yes | `card_top` |
| `6` | Heart Rate | Yes | No | Yes | Yes | Yes | `compact_left` |
| `7` | Steps | Yes | Yes | Yes | Yes | Yes | `compact_right` |
| `8` | FX Exchange Rate | Yes | No | No | Yes | No | `card_bottom` |
| `9` | Next Sun Event | Yes | Yes | Yes | Yes | Yes | `bottom_dial` |

### Read-only runtime validation (`ConfigLoader`)

`ConfigLoader` wraps every `Properties.getValue(key)` call in `try/catch` (`Properties.InvalidKeyException`) with guards for `null`, `Boolean`, and `String`-to-`Number` coercion. Only `AppVersionReport` writes a property.

- **`scheme`**: Accept an integer or its text form. Missing, null or unreadable values select Classic. `ColorSchemes` maps unknown and retired numbers to Classic for both colors and backdrop.

- **`s0`..`s8` split fallback**: Missing, `null`, or unparseable value falls back to that Slot's compiled default `TileId` (recovering Garmin Connect Mobile save bugs). A valid integer that is unknown or fails `(getSupportedArchetypes(tileId) & slot.archetypeBit) == 0` resolves to `TILE_EMPTY = 0`. `TILE_EMPTY = 0` stays empty on every Slot.
- **`wcUrl` fail-closed**: Trim whitespace. Blank resolves in memory to `"https://ivan-b.com/watch-api/v2/YAFace"`. Any non-blank value that does not start with `"https://"`, has an empty host, or contains whitespace resolves to `""`, disabling WatchCluster wakes and reporting `UNCONFIGURED` so a mistyped dev URL never sends requests to production.
- **`wcWp`**: `0` maps to `"AppleDarkSky"`, `1` maps to `"OpenWeather"`, anything else falls back to `0`.
- **`wUnit`**: `0` follows watch `distanceUnits` (`km`/`mph`), `1`=`km/h`, `2`=`mph`, `3`=`m/s`, `4`=`kn`; anything else falls back to `0`.
- **`fxBc` / `fxTc`**: Trimmed and uppercased. Both must match 3 ASCII letters `[A-Z]{3}` with `bc != tc`; otherwise FX reports `UNCONFIGURED`, `wc_cfg` stores empty `bc`/`tc`, and `FEED_WC_FX` is masked out of `wc_cfg.m`.
- **`wClk`**: Invalid or unknown ID falls back to `0` (`NYC`).

### Startup and `onSettingsChanged()` reload sequence

Both `getInitialView()` startup and foreground-forwarded `onSettingsChanged()` first write the build version into `appVersion` if it differs, because a phone save sends back the version it loaded. Then both execute the same four-step pipeline:

1. Parse and validate the 16 editable properties into cached `WatchfaceConfig`.
2. `SlotBindings.bind` updates changed Slot geometry, determines the dial mask and inner ring occupancy, and marks icon demand for refresh. The view computes Data Feed demand and updates the World Clock coordinates and wind unit. On startup or a changed scheme number, `ColorSchemes.apply` sets all Color Roles. Startup defers backdrop loading to `onLayout`. On a live switch the view drops the old reference before loading `ColorSchemes.backdrop` for the new number. An unchanged number keeps the colors and backdrop.
3. Diff WatchCluster config `{u, m, wp, bc, tc, av, dn}`: clear `wc_fx_hist` if `bc`/`tc` changed, reset `wc_sched` if `wcUrl` changed (clearing the HTTP 403 result and `errStreak`), write `wc_cfg` only if changed, and reconcile the temporal event (call `Background.deleteTemporalEvent()` if `(m & WC_ANY) == 0` or `u == ""`, else schedule a 5-min-clamped one-shot catch-up `Time.Moment` whenever WatchCluster config or remote demand changed).
4. Once the Location state is current, `SlotBindings.syncIcons` reconciles icons for the bound Slots and country flag. Startup defers this until `onLayout`. Refresh on-device readings immediately if demand grew or the World Clock changed, and request a redraw after a settings change.

## AMOLED Always-On Display policy

AOD renders all 9 bound Slots over pure `#000000` with no extra `settings.xml` toggles. The 24-hour Simulator Screen Heat Map target is `<= 6.5%`, 3.5 percentage points below Garmin's 10.0% shutoff cap. See [ADR-0005](adr/0005-aod-hollow-clock-all-slots-and-antipodal-shift.md).

### Visible roster and uniform dimming

- **Visible Core Elements**: `core_battery_arc`, `core_battery_status`, `core_bluetooth`, `core_clock` (`clockHp` with the `clock.hours` gradient on hours and colon, solid `clock.minutesAlwaysOn` minutes, and no drop shadow), `core_date_month`, `core_date_day`, and `core_weekday_arc`.
- **Visible Slots**: All 9 bound Slots using their normal-mode layout, arcs, bars, dials, icons, flags, and sparkline (`TILE_EMPTY = 0` remains blank `#000000`).
- **Hidden**: `core_seconds_dial` (no 1 Hz `onPartialUpdate` on AMOLED) and the recessed backdrop.
- **`bottom_dial` masking**: Drawn last over an opaque `#000000` disc (0% luminance) to preserve overlap masking.
- **Uniform dimming**: After drawing Core Elements and Slots over `#000000`, `WatchfaceView` draws `AodDim` (a 4x4 PNG at `RGBA(0, 0, 0, 128)`) scaled across the screen via `Dc.drawScaledBitmap()`, reducing all lit pixels uniformly to about 50% brightness while keeping `#000000` pixels off and avoiding sticky `Dc.setFill()` state.

### 12-point antipodal pixel shift

Every AOD-visible Core Element and Slot shifts by the same `(dx, dy)` indexed by `clockTime.min % 12`. Each minute moves the frame `4.12px` to `7.00px`, including a `5px` jump from `:59` to `:00`. All offsets stay within `dx in [-3, +3]`, `dy in [-4, +3]` and `dx^2 + dy^2 <= 16`:

```text
0: ( 0, -4)   1: ( 0,  3)   2: (-3, -2)   3: ( 3,  1)
4: (-2, -3)   5: ( 2,  2)   6: ( 3, -2)   7: (-3,  1)
8: ( 2, -3)   9: (-2,  2)  10: ( 3,  0)  11: (-3,  0)
```

On 454x454, the closest paintable Slot pixels are on `gauge_left` and `card_top`, `227 - sqrt(215^2 + 65^2)` or about `2.39px` inside the bezel. The right and bottom clip edges at `x + w` and `y + h` can come closer. The clip corners clear the bezel by at least `1.14px` on `card_top` and `1.21px` on every other Slot. The 466x466 layout stays within the same limits.

The engine applies `(dx, dy)` to AOD-visible Core Elements and copies each Slot's immutable `SlotDef` into one preallocated scratch `SlotDef` before setting clip and calling `TileRegistry.drawSlot()`. Tiles contain zero shift logic.

### Display-mode state machine and AOD refresh

- `WatchFace.onEnterSleep()` sets `isAwake = false`. `WatchFace.onExitSleep()` sets `isAwake = true` and triggers the immediate foreground sensor refresh pass.
- `AppBase.onDisplayModeChanged()` forwards via the `if (_view != null)` and `(:typecheck(disableBackgroundCheck))` guard to update cached `displayMode = System.getDisplayMode()` and call `WatchUi.requestUpdate()` when entering `DISPLAY_MODE_HIGH_POWER` or `DISPLAY_MODE_LOW_POWER`.
- Inside `onUpdate(dc)`: if `System.getDisplayMode() == System.DISPLAY_MODE_OFF`, return immediately without drawing. Otherwise compute `ctx.isAod = (!isAwake || displayMode == System.DISPLAY_MODE_LOW_POWER)`.
- Manual Do Not Disturb follows `System.getDisplayMode()` strictly; never force-blank `#000000` on `DeviceSettings.doNotDisturb`.
- In AOD, `DataLayer` runs its per-minute refresh pass once per `onUpdate()` with no timers.

## Degraded, error, unauthorized, and empty-Slot states

The engine always invokes bound Tiles regardless of `Data Feed` state so Tiles can run source fallbacks and populate identity metadata before delegating failures.

### `STALE` policy

In v1, `STALE` renders identically to `FRESH` in both high power and AOD. `DataLayer` still computes and exposes `STALE` for TTL-driven `Toybox.Weather` fallback and post-DND catch-up, and Tiles still pass `reading.state = STALE` into `SlotRenderers`.

### Uniform fallback placeholders (`SlotRenderers.drawFallbackState`)

Scalar Tiles trigger fallback automatically through `reading.state`; custom Tiles set optional `ctx.reading.iconId`, `ctx.reading.iconTint`, and `ctx.reading.label` and call `SlotRenderers.drawFallbackState(dc, slot, state, ctx)`.

| `DataLayer` state | Token | Color Role (dimmed to 50% in AOD) |
| --- | --- | --- |
| `UNAVAILABLE` | `--` | `fallback.noData` |
| `ERROR` | `ERR` | `fallback.error` |
| `UNAUTHORIZED` | `AUTH` | `fallback.unauthorized` |
| `UNCONFIGURED` | `CFG` | `fallback.error` |

- **Tile identity in fallback**:
  - Icon-bearing scalar Tiles (`Body Battery`, `Stress`, `Heart Rate`, `Steps`, `Next Sun Event`) populate `reading.iconId` and non-null `reading.iconTint`; `drawFallbackState` tints the monochrome sprite to `fallback.icon` (never drawing multicolor sprites).
  - Icon-less Tiles supply an optional muted `fallback.noData` `reading.label`: FX uses `"<BC>/<TC>"` when valid or `"FX"` when invalid; Location uses `"LOC"` on `ERROR`/`UNAUTHORIZED`/`UNCONFIGURED` and `null` on `UNAVAILABLE`; Weather uses `"WX"` on `ERROR`/`UNAUTHORIZED` and `null` on `UNAVAILABLE`.
- **Per-archetype fallback layout** (AOD renders the same layout over `#000000` and dims via `AodDim`):
  - `Banner`: Draws `[label ]<token>` or muted icon + `<token>` using `slot.align`.
  - `ArcGauge`: Draws the empty dark arc track (zero active sweep), `fallback.icon` icon, and colored `<token>`.
  - `CompactMetric`: Stacks muted icon or label over `<token>` when `w < 100`, or places them in one row when `w >= 100`, omitting the progress bar.
  - `WideCard`: Pins muted `label` (or muted icon) and `<token>` in the upper area clear of `bottom_dial`'s mask.
  - `CircularDial`: Draws the opaque backing disc (`dial.disc` in high power, `#000000` in AOD), empty muted tick ring (`r=37..48`), `fallback.icon` icon, and centered `<token>`.

### Empty Slots (`TILE_EMPTY = 0`)

When a Slot is bound to `TILE_EMPTY = 0`, the engine skips `feedMask`, `IconBank`, `setClip`, `bottom_dial`'s backing disc, and `drawSlot()`. See [Recessed panels and dial masking](#recessed-panels-and-dial-masking).

### Partial-data rules on custom `WideCard` Tiles

- **FX (`card_bottom`, `168x70`)**:
  - Use `valMd` for the rate and `valTight` for rates longer than five characters. Shift the pair and rate left above the dial when needed. If they still cannot fit, stack the currency codes beside the rate.
  - Show neutral `0.0%` below the first quote, including after a pair change. Wait for two samples before drawing the sparkline.
  - The trend selects the `valMd` change color (`fx.up`, `fx.down`, `fx.flat`) and matching fill independently, even if two colors match. The top-aligned `uiSm` percent sign uses `text.label`, matching Weather. Its center sits 32px below and 4px right of the rate center, clamped to the right edge. The sparkline fills the space to their left.
  - `>= 2` samples with `min == max`: Guard zero span and draw a flat horizontal midline sparkline and the `0.0` digits in `fx.flat` with no fill.
- **Weather (`card_top`, `218x68`; `card_bottom`, `174x62`)**:
  - The upper card places a `56x60` condition icon 13px from the left and 8px from the top. The lower card uses a `30x24` icon above the dial. Temperature and the optional daily range share the first row. Wind and precipitation share the second. Each reading starts with a 10px-wide icon aligned with the bottom of the digits. The unit follows the number in `uiSm`, aligned with the top of the digits. The card abbreviates `km/h` to `km`.
  - On the upper card, a 10px sign replaces the thermometer, and the digits drop their minus: a `weather.cold` minus below zero, a `weather.thermometer` plus above it. Zero keeps the thermometer. The temperature digits stay aligned with the wind digits. The lower card keeps the thermometer and the minus.
  - The card uses only the active source's daily range. It hides incomplete or inverted ranges and drops the WatchCluster forecast at local midnight. `GARMIN_WEATHER` fallback renders identically to `WATCHCLUSTER` with no source badge.
  - Missing temperature tie-breakers: Invalid `wcUrl` with `null` Garmin Weather reports `UNAVAILABLE` (not `UNCONFIGURED`, because Weather works offline via Garmin Weather). WatchCluster HTTP 403 with `null` Garmin Weather reports `UNAUTHORIZED` so a refused request stays visible.
  - `icon == null` or `CONDITION_UNKNOWN`: Reuse `IconBank`'s already-loaded `"cloudy"` sprite.
  - The upper card keeps its fixed bounds. Temperature and wind share a left edge and always use `valMd`. The readings sit halfway between the first 64px reserved for the condition and the closest right-hand reading. The icon extends 5px into that gap to clear the backdrop split. Precipitation centers in a column at least 56px wide. If wind and precipitation leave less than 20px total for both gaps before the icon offset, omit the wind unit. Without wind, precipitation sits under the temperature.
  - The upper card counts digits after rounding in the selected unit, ignoring the sign. One, two and three digits use range widths of 65, 58 and 54px respectively. At three digits the current temperature keeps `°` but drops the unit letter. If both range limits have three digits, hide the range. Otherwise drop both degree signs if needed, then widen only enough to leave 6px between the numbers.
  - The lower card keeps its readings 38px from its left edge. It drops the range's degree signs, then the range, and narrows fonts when space runs short.
  - Omit precipitation for WatchCluster OpenWeather. On the lower card, center precipitation when wind is missing. If both are missing, vertically center the temperature row.

## Drawing pipeline, assets, and memory budgets

`make schemes` compiles `tools/schemes/*.toml` into settings, backdrops for both sizes, the AOD veil and `ColorSchemes.mc`. Normal builds use the committed outputs without Python. `Colors` holds just the 56 active Color Roles, initialized to Classic. Renderers read those variables directly. No per-scheme tables stay resident.

`(:extendedCode)` loads `ConfigLoader`, `ColorSchemes`, `CountryFlags.resolve` and the `TileRegistry` lookups for Slot Binding, feed masks and icon sync on demand. `onUpdate` never calls them. See [ADR-0006](adr/0006-prebaked-backdrop-unlocked-refs-and-memory-budgets.md).

### Exact `onUpdate(dc)` execution order

**Shared preamble**:
1. Return immediately if `System.getDisplayMode() == System.DISPLAY_MODE_OFF`.
2. Compute `ctx.isAod = (!isAwake || displayMode == System.DISPLAY_MODE_LOW_POWER)`.
3. Run `DataLayer.refreshIfNeeded(now, ctx.isAod)`.

**High-power path (`ctx.isAod == false`)**:
1. `dc.drawBitmap(0, 0, bgRef)` to paint the recessed panels.
2. `dc.setAntiAlias(true)` and `dc.setPenWidth(1)`.
3. Draw the Core Elements: `core_battery_arc`, `core_battery_status`, `core_bluetooth`, `core_clock`, `core_seconds_dial`, `core_date_month`, `core_date_day`, `core_weekday_arc`.
4. For `s0..s7`: skip `TILE_EMPTY`; else `dc.setClip(slot.x, slot.y, slot.w, slot.h)`, reset `setAntiAlias(true)`, `setPenWidth(1)`, and `ctx.reading`, invoke `TileRegistry.drawSlot(tileId, dc, slot, ctx)`, then `dc.clearClip()`.
5. For `bottom_dial` (`s8`): skip `TILE_EMPTY`; else draw opaque `dial.disc` disc (`fillCircle(227, 371, 48)`), set clip `(179, 323, 96, 96)`, reset AA/penWidth/`ctx.reading`, invoke `TileRegistry.drawSlot()`, then `dc.clearClip()`.

**AOD path (`ctx.isAod == true`)**:
1. `dc.setColor(0x000000, 0x000000); dc.clear();` without touching `bgRef`.
2. Look up `(dx, dy)` from `clockTime.min % 12`.
3. Draw shifted normal-mode Core Elements without `core_seconds_dial` or `core_clock` drop shadows.
4. For `s0..s7`: skip `TILE_EMPTY`; else copy `SlotDef` into the shifted scratch `SlotDef`, clip to shifted rect, reset `ctx.reading`, invoke `TileRegistry.drawSlot()`, then `dc.clearClip()`.
5. For `bottom_dial` (`s8`): skip `TILE_EMPTY`; else copy into shifted scratch `SlotDef`, draw opaque `#000000` disc at `(227 + dx, 371 + dy, r=48)`, clip to shifted rect, reset `ctx.reading`, invoke `TileRegistry.drawSlot()`, then `dc.clearClip()`.
6. Draw `AodDim` scaled over the screen via `dc.drawScaledBitmap()` to dim the frame uniformly to 50% brightness.

### Graphics pool budget (3,072 KiB shared pool)

`WatchfaceView`, `FontBank`, and `IconBank` store only unlocked `Graphics.ResourceReference` handles (never long-lived `.get()` objects) so the OS can evict and reload assets across AOD and activities. `FontBank` uses five filtered anti-aliased BMFonts and three cached `VectorFont`s. See the [asset parameters](../tools/README.md#bitmap-fonts-gen_fontspy).

| Asset | Encoding and glyph filter | Purpose | Worst-case pool |
| --- | --- | --- | --- |
| `bg_<scheme>.png` | Screen size, `packingFormat="default"`, `automaticPalette="true"`, `dithering="floyd_steinberg"`, `compress="true"` | One active split backdrop (one-attribute fallback to `automaticPalette="false"` at ~403 KiB if hardware shows banding) | ~201 KiB, or ~212 KiB at 466x466 |
| `aod_dim` | `4x4` RGBA `(0,0,0,128)`, `packingFormat="png"`, `dithering="none"` | Uniform 50% AOD dimming veil | < 1 KiB |
| `clockHp` | ~85px bold condensed BMFont, `"0123456789:"` | `core_clock` in high power and dimmed AOD | ~65 KiB |
| `valMd` | 23px JetBrains Mono digits, Roboto Medium labels | Core date/battery/seconds, primary Slot values, FX change, fallback tokens | ~35 KiB |
| `valTight` | 23px digits in 13px cells | Long FX rates, Steps, three-digit health and weather readings | ~7 KiB |
| `timeDial` | 21px digits and colon | Time inside the bottom dial | ~6 KiB |
| `uiSm` | 14px digits, printable ASCII + `°·` | Weather units and temperature range, FX pair and percent sign, short labels | ~25 KiB |
| `weekdayArc` | Cached `VectorFont`, `size=21`, `["RobotoCondensedBold", "RobotoRegular"]` | `core_weekday_arc` `drawRadialText()` | ~20 KiB |
| `bannerUnicode` | Cached `VectorFont`, `size=32`, `["RobotoCondensedRegular", "RobotoRegular"]`, fallback `uiSm` | Localized non-ASCII Geoapify `Location` strings (immune to Fenix 8 Large Fonts scaling) | ~25 to 40 KiB |
| `cityCompact` | Cached `VectorFont`, `size=26`, same faces, fallback `bannerUnicode` | Long `Location` names on the WideCards | ~20 to 30 KiB |
| `IconBank` | Monochrome icons, one flag, up to 20 condition sprites and four tinted weather masks | Core and bound Tile icons | ~206 KiB at 4 bytes per pixel |
| **Estimated total** | | **~21% of 3,072 KiB pool** | **~636 KiB** |

### Heap budgets and hot-path bans

- **Foreground heap (128 KiB)**: Target `<= 104 KiB` peak (`>= 24 KiB` headroom) covering bytecode + `Rez` (~45 to 65 KiB), long-lived state (~15 to 22 KiB), and `onSettingsChanged()` / `onBackgroundData()` spikes (~10 to 15 KiB). The generated `CountryFlags.resolve()` lookup pages in only when the country changes, never during drawing.
- **Background heap (64 KiB)**: Target `<= 48 KiB` peak (`>= 16 KiB` headroom) across `YaTwfApp`, `WatchClusterStore`, and `WatchClusterService` (~10 to 16 KiB code + ~5 to 8 KiB Storage mirror + ~12 to 18 KiB JSON parse peak).
- **Zero forbidden calls inside `onUpdate(dc)`**: Never call `WatchUi.loadResource()`, `Graphics.getVectorFont()`, `Application.Storage`, `Application.Properties`, or `System.getDeviceSettings()`.

## Project layout, manifest, build profiles, and verification

### Repository layout and `monkey.jungle`

The jungle files add `source-round-<size>/` for each screen size, and the SDK finds `resources-round-<size>/` by itself. The root `monkey.jungle` limits watchface builds to `source/` so storage tests cannot run under the live app ID:

```text
project.manifest = manifest.xml
base.sourcePath = source
base.resourcePath = resources-schemes;$(base.resourcePath);resources-dev
round-454x454.sourcePath = $(base.sourcePath);source-round-454x454
round-466x466.sourcePath = $(base.sourcePath);source-round-466x466
```

`production.jungle` builds the production variant from the same sources, without `resources-dev/`.

Run `make test` to build and run the suite on one product per screen size, `fenix847mm` and `fenix9pro51mm`. `make test-build` generates `bin/test-manifest.xml` with a separate app ID and builds `test/monkey.jungle`. The tests clear their own store between fixtures. Settings tests temporarily change the test app's properties and restore them in `finally`. `test/resources/properties.xml` replaces the default `wcUrl` with one the watch face refuses, so tests that start a live view send no real requests. The binaries are named `ya-twf-unit-<product>.prg` because older simulators may already store the live face under `YA-TWF-TEST`. In **Simulation > Background Events**, choose **ya-twf-dev**, not **ya-twf tests**.

If a simulator with old test data shows `--` and a Bluetooth icon in `connection.unknown` after HTTP 200, restart the face. If the readings appear but disappear on the next sync, back up the app's `DATA` and `SETTINGS` files privately. On a copy, use a one-off simulator build to read all five WatchCluster keys at startup. Stop if any key is missing or the store contains other data. Otherwise, clear the copy with `Storage.clearValues()` and write the same values back. Verify all five values and the unchanged `.SET` file before testing another sync with the normal build.

```text
.
├── manifest.xml
├── monkey.jungle                  # Dev build
├── production.jungle              # Production build, without resources-dev/
├── Makefile
├── source/
│   ├── app/
│   │   ├── YaTwfApp.mc            # (:background) AppBase + disableBackgroundCheck forwarding
│   │   └── WatchfaceView.mc       # Foreground WatchUi.WatchFace
│   ├── config/
│   │   └── ConfigLoader.mc        # Read-only Properties parser, WatchfaceConfig, wClk switch
│   ├── data/
│   │   ├── WatchClusterStore.mc   # (:background) 5 Storage keys, trimming, wc_fx_hist
│   │   ├── WatchClusterService.mc # (:background) ServiceDelegate, single HTTPS GET
│   │   ├── DataLayer.mc           # RAM snapshots, freshness, tiered refresh, scheduling
│   │   ├── OnDeviceReaders.mc     # Direct Toybox reads (Complications seam deferred post-v1)
│   │   └── UnitFormatter.mc       # SI-to-display formatter cached on startup/settings change
│   ├── render/
│   │   ├── SlotLayout.mc          # SlotDef table, SlotBindings, 12-point AOD shifts
│   │   ├── ColorSchemes.mc        # Generated Color Roles and demand-loaded scheme lookup
│   │   ├── CoreRenderer.mc        # Core Elements
│   │   ├── SlotRenderers.mc       # 5 Slot Archetype renderers + drawFallbackState
│   │   ├── DrawContext.mc         # DrawContext + preallocated TileReading scratch object
│   │   ├── FontBank.mc            # Unlocked BMFont refs + 3 cached VectorFonts
│   │   ├── CountryFlags.mc        # Generated ISO alpha-3 to bitmap resource IDs
│   │   └── IconBank.mc            # Eager-on-bind unlocked BitmapReference map
│   └── tiles/
│       ├── TileId.mc              # Append-only enum TileId (0..9)
│       ├── TileRegistry.mc        # switch (tileId) metadata + drawSlot dispatch
│       ├── LocationTile.mc
│       ├── WorldClockTile.mc
│       ├── BodyBatteryTile.mc
│       ├── StressTile.mc
│       ├── WeatherTile.mc
│       ├── HeartRateTile.mc
│       ├── StepsTile.mc
│       ├── FxTile.mc
│       └── SunEventTile.mc
├── source-round-<size>/           # Geometry.mc: positions for 454x454 or 466x466
├── test/
│   ├── ActiveSchemeIds.mc         # Generated list of active IDs for tests only
│   ├── ScaffoldSmokeTest.mc
│   ├── ConfigLoaderTest.mc
│   ├── WatchClusterStoreTest.mc
│   ├── WatchClusterServiceTest.mc
│   ├── TileRegistryLayoutTest.mc
│   └── UnitFormatterTest.mc
├── resources/                     # Self-contained committed build inputs (no layouts/)
│   ├── drawables/
│   │   ├── drawables.xml
│   │   ├── launcher_icon.png      # 65x65
│   │   └── icons/{mono,weather}/
│   ├── fonts/                     # fonts.xml + compiled antialias="true" .fnt/.png pairs
│   ├── settings/                  # properties.xml + settings.xml
│   └── strings/                   # strings.xml (AppName, AppVersion unscoped; settings labels scope="settings")
├── resources-schemes/             # Generated schemes.xml
├── resources-round-<size>/        # backdrop.xml + bg_<scheme>.png per active scheme
├── resources-dev/                 # Dev builds only: the app name, the wcUrl settings row and its label
├── resources-<product>/           # strings/device.xml: DeviceName, sent to WatchCluster as `dn`
└── tools/
    ├── schemes/                   # One TOML file per Color Scheme
    ├── gen_schemes.py             # Validates and generates Color Scheme outputs
    ├── gen_backdrop.py            # Renders the split panels and AOD veil
    ├── fixtures/classic.toml      # Fixed palette for generator tests
    ├── test_schemes.py            # Generator tests
    ├── gen_icons.sh               # Rasterizes source SVGs via rsvg-convert / magick
    └── README.md                  # Pinned BMFont faces, sizes, glyph filters, backdrop and AOD overlay docs
```

`.gitignore` excludes `bin/`, `*.prg`, `*.iq`, `*.prg.debug.xml`, `*.PRF`, and `developer_key*`. Pass the developer signing key through `DEV_KEY` (`~/.Garmin/ConnectIQ/developer_key`) and never commit it.

### `manifest.xml` configuration

- **Application**: `<iq:application type="watchface" entry="YaTwfApp" name="@Strings.AppName" launcherIcon="@Drawables.LauncherIcon" minApiLevel="6.0.0">` with a fresh UUID v4 generated at scaffold time. This is the dev app ID; `PRODUCTION_APP_ID` in the `Makefile` replaces it in production builds.
- **Products**: `fenix847mm`, `fenix8pro47mm`, `fenix947mm`, `fenix9pro47mm`, `fenix9pro51mm`. Download any missing product via SDK Manager before `.iq` packaging. Each product needs a `resources-<product>/strings/device.xml` with its ID in `DeviceName`, or the build fails.
- **Permissions (4 minimal)**: `Background`, `Communications`, `Positioning`, `SensorHistory`. `UserProfile` is dropped; `ComplicationSubscriber` is deferred until the first Complications-only Tile ships.
- **Languages**: `eng`.

### Compiler profiles

All profiles pass `-l 3 -w --no-gen-styles` (strict typechecking, warnings, omit unused `Rez.Styles`) via a thin `Makefile`:

| Profile | Flags | Output and purpose |
| --- | --- | --- |
| `dev` | `-l 3 -w -O 2 --no-gen-styles -d <device>` | `bin/ya-twf.prg` keeping debug info and `Test.assert*` under `-O 2` semantics |
| `test` | `-l 3 -w -t --no-gen-styles -d <product>` | `bin/ya-twf-unit-<product>.prg` for `fenix847mm` and `fenix9pro51mm`, executed with `monkeydo <prg> <product> -t` |
| `profile` | `-l 3 -w -O 2 -k --no-gen-styles -d <device>` | `bin/ya-twf-prof.prg` for Simulator Profiler and hardware `.PRF` traces |
| `release` | `-l 3 -w -O 2z -r -e --no-gen-styles` | `bin/ya-twf.iq` stripped and size-optimized (escalate to `-O 3z` only if foreground heap nears 104 KiB) |

### Dev and production builds

The Connect IQ store needs separate app IDs for the dev and production listings, so CI publishes two variants. Both use `build-publish.yml`.

| | Dev | Production |
| --- | --- | --- |
| Workflow | `release.yml`, on every push to `main` | `production.yml`, run manually in Actions |
| Tag and version row | `v0.28.38-dev`, `0.28.38-dev` | `v0.28.38`, `0.28.38` |
| GitHub Release | Pre-release | Latest |
| App name | `ya-twf-dev` | `ya-twf` |
| App ID | `manifest.xml` | `PRODUCTION_APP_ID` in the `Makefile` |
| `wcUrl` settings row | Yes | No |
| Local build | `make release` | `make release VARIANT=production` |

- A production release rebuilds a commit that already has a dev build and drops the suffix from its version. Run the workflow on `main` for the newest commit, or pick an older `v*-dev` tag under **Use workflow from**. It fails if the commit has no dev build.
- The manifest version has no suffix in either variant, because Garmin's schema rejects `-dev`.
- Never change `PRODUCTION_APP_ID` after the first store upload. The watch treats the two variants as separate apps, each with its own settings and storage.
- Tags up to `v0.27.37` have no suffix but are dev builds.

### Verification strategy

The shared build workflow runs `python3 -B -m unittest tools/test_schemes.py` and `make check-schemes` before compiling either variant. Tests cover invalid entries, contrast, retirement and stale outputs. The check regenerates in memory and compares image pixels with a one-level tolerance.

#### Automated Run No Evil suites (`test/*.mc`)

- **`AppVersionReportTest.mc`**: The version write happens only on change, at view startup, and again after a phone save brings back another version.
- **`ConfigLoaderTest.mc`**: Reading all 16 saved settings, including the Color Scheme, without rewriting them, reloading wind units through `onSettingsChanged()`, `String`/`null` coercion, split Slot fallbacks, blank vs malformed non-blank `wcUrl` fail-closed behavior, `fxBc`/`fxTc` validation (`[A-Z]{3}`, `bc != tc`), and `wClk`/`wcWp` fallbacks. A live Steps → Weather → Steps rebind in `compact_right` checks the clip height and icon count on each frame.
- **`WatchClusterStoreTest.mc`**: HTTP 200 trimming and normalization, independent per-domain `statusCode` (`1`, `-1`, `0`), 24-sample 1-hour-bucket `wc_fx_hist` (in-bucket overwrite, `>= 3600 s` append, FIFO cap, reset on pair change, `min == max` flatline, `< 2` samples), and `> 0.05` deg location staleness.
- **`WatchClusterServiceTest.mc`**: Synthetic response-handler tests covering HTTP 200 (`ref-interval`, streak reset), HTTP 403 (`UNAUTHORIZED` with an hourly retry, cleared by a success, a `wcUrl` change, or the upgrade from a build with an API key), timeout/5xx/network backoff (`15 -> 30 -> 60` min), DND pause plus catch-up flag, and query-parameter gating. Never add a `(:debug)` bypass around the `https://`-only `wcUrl` guard.
- **`TileRegistryLayoutTest.mc`**: Shipped `TileId` (`0..9`) archetype and `Data Feed` masks, inner ring occupancy and bottom dial masking across `TILE_EMPTY` combinations, and all [12 AOD shifts](#12-point-antipodal-pixel-shift). Checks at least `2.389px` of paintable pixel clearance, separate clip boundary margins, and `4.12px` to `7.00px` jumps including rollover.
- **`UnitFormatterTest.mc`**: Temperature, wind speed, precipitation, FX rates and changes, 12h/24h time, compact step counts, and fallback tokens (`--`, `ERR`, `CFG`, `AUTH`).
- **`ScaffoldSmokeTest.mc`**: Switch through all active Color Schemes on a live view and return to Classic. Record full-size backdrops, Core Element colors, Steps tracks and Always-On minutes on both sizes. Check unknown IDs, unchanged bindings and wind units, and backdrop reuse on other settings changes.
- **`LocationTileTest.mc`, `WeatherTileTest.mc`, `FxTileTest.mc`, `SlotRenderersTest.mc`**: `TileDrawRecorder` records text and its colors, images, icon tints, arc colors and horizontal lines sent to an offscreen `Dc`. They also check tinted weather icons and FX fills when trend colors match. Use the Simulator to check clipping and final pixels.

#### Simulator gate (implementation closeout and pre-release)

See the [#24](verification/24.md) and [#26 (fēnix 9 Pro 51mm)](verification/26.md) verification records for measurements and outstanding checks.

1. **Builds**: Run `make release-prg DEVICE=<id>` for `fenix847mm`, `fenix8pro47mm`, `fenix947mm`, `fenix9pro47mm`, and `fenix9pro51mm`, then `make release`. Require zero warnings under `-l 3 -w --no-gen-styles`. Check the signed archive with `7z t bin/ya-twf.iq`.
2. **AOD Heat Map**: Check `20:08`, `18:58`, and `HIGH_POWER -> LOW_POWER -> OFF -> LOW_POWER -> HIGH_POWER`. In **File > View Screen Heat Map**, switch to Always-On and run the full 1,440 minutes on the max-width fixture. Use August 28, 100% battery, `SAN FRANCISCO` with the USA flag, `NYC 20:08`, both gauges at 100, -18 °C, 12 km/h, 20% precipitation, heart rate 188, 99 999 steps, EUR/USD at `1.0888` with a -9.9% delta, and a `20:08` sun event. Repeat with JPY/USD at `0.00888` to exercise the narrow font. The EUR/USD input displays as `1.09`. Verify `Burn-in State: NO`, zero shutoffs, peak `Luminance Usage <= 6.5%`, diffused heat, zero bezel clipping across all 12 shift offsets, and clean `#000000` `bottom_dial` masking.
3. **Memory (`File > View Memory`)**: Foreground peak `<= 104 KiB / 128 KiB` (all 9 Slots + live `onSettingsChanged()` + `onBackgroundData()`), background peak `<= 48 KiB / 64 KiB` (full HTTP 200 parse + 24-sample `wc_fx_hist` write via **Simulation > Background Events**), and steady graphics pool `<= 1,024 KiB / 3,072 KiB` with zero handle leaks across 10 consecutive Slot rebinds and 10 Color Scheme changes.
4. **Profiler and watchdog**: Zero watchdog trips (`240,000` bytecodes) and `0` calls inside `onUpdate(dc)` to `WatchUi.loadResource`, `Graphics.getVectorFont`, `Application.Storage`, `Application.Properties`, or `System.getDeviceSettings`.
5. **E2E smoke**: On a dev build, save and reopen all 16 editable keys in App Settings Editor, starting with `scheme`. Check that the version row is read-only and shows the running build's version. Test live WatchCluster HTTPS (200), a `wcUrl` that answers 403, and a non-HTTPS `wcUrl`. Location and FX should show `AUTH` after 403 and `CFG` with the non-HTTPS URL. Weather should fall back to `Toybox.Weather` in both cases. Verify DND skip and automatic catch-up, the fixed split with empty Slots, unmasked `bottom_dial`, and `DISPLAY_MODE_OFF` early return.

#### Real-hardware pre-release gate (Fenix 8/9 47/51mm)

- Sideload a `-O 2 -k` build and verify `.PRF` frame times `<= 50 ms` high power and `<= 25 ms` AOD.
- Inspect 8-bit Floyd-Steinberg dithering on each backdrop on AMOLED glass; flip `automaticPalette="false"` if banding appears.
- Save and reopen all 16 editable settings in Garmin Connect Mobile on a physical phone. Confirm the values survive the round-trip and the watch shows the new bindings without a restart. After a store update, confirm the version row shows the new version once the watch runs it.
