# Single-writer Storage mirror, local FX history, and foreground-owned scheduling

The Data Layer mirrors minimal WatchCluster settings and rounded GPS coordinates from foreground into single-writer `Application.Storage` keys (`wc_cfg`, `wc_gps`), accumulates local hourly FX history in `wc_fx_hist`, and keeps all `Background.registerForTemporalEvent()` calls and cache reloads strictly in foreground via `Background.exit(code)`.

Watch faces cannot call `Toybox.Communications` in foreground, and the background process runs inside a 64 KiB heap where calling `Application.Properties.getValue()` loads the full settings dictionary and risks uncatchable `Unexpected Type Error` crashes. WatchCluster `GET /watch-api/v2/YAFace` also returns only a single scalar `exchangeRate` cached for 90 minutes on the server, with backend changes out of scope, so a local rolling buffer is the only way to drive the FX sparkline and percent delta shown in `reference/watchface-reference.jpeg`.

## Considered Options

- **Read `Application.Properties` directly in `ServiceDelegate`**: Avoids mirroring config into `Storage`, but loads the entire properties dictionary into the 64 KiB background heap on every wake.
- **Keep one combined `Application.Storage` cache blob**: Reduces key count from five to one, but foreground GPS or settings writes race against background fetch writes.
- **Store FX as spot-only in v1**: Avoids maintaining `wc_fx_hist` in flash, but drops the sparkline and percent delta from the `card_bottom` reference design.
- **Reload cache in `AppBase.onStorageChanged()` and reschedule inside `ServiceDelegate`**: Duplicates flash reads when both `onStorageChanged()` and `onBackgroundData()` fire on an active face, and splits DND catch-up, backoff, and HTTP 403 retry logic across two processes.

## Consequences

- Foreground must rewrite `wc_cfg` on startup and `onSettingsChanged()`, and rewrite `wc_gps` only when rounded 3-decimal `lat` or `lon` changes; background never reads `Properties`.
- `(:background)` scope stays restricted to `AppBase`, `WatchClusterStore`, and `WatchClusterService`, keeping background RAM well below 64 KiB.
- FX sparklines and percent delta stay hidden after install or a `bc`/`tc` currency pair change until at least two hourly samples accumulate in `wc_fx_hist`.
- `AppBase.onStorageChanged()` is ignored for WatchCluster reloads; foreground reloads `wc_data`, `wc_fx_hist`, and `wc_sched` strictly at startup and inside `onBackgroundData(exitCode)`.
