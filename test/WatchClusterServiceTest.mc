import Toybox.Application.Storage;
import Toybox.Lang;
import Toybox.Test;

(:test)
function testWatchClusterServiceWakeGuardsAndTelemetry(logger as Test.Logger) as Boolean {
    // Must exit early (skip wake) when !phoneConnected or doNotDisturb.
    Test.assertMessage(WatchClusterService.shouldSkipWake(false, false), "Skip when phone disconnected");
    Test.assertMessage(WatchClusterService.shouldSkipWake(true, true), "Skip during DND");
    Test.assertMessage(WatchClusterService.shouldSkipWake(false, true), "Skip when both disconnected and DND");
    Test.assertMessage(!WatchClusterService.shouldSkipWake(true, false), "Proceed when connected and not DND");

    var tel = WatchClusterService.buildTelemetry(
        "deadbeef1234",
        [23, 39] as Array<Number>,
        [6, 0, 3] as Array<Number>
    );
    Test.assertEqualMessage("deadbeef1234", tel["did"], "did from uniqueIdentifier");
    Test.assertEqualMessage("23.39", tel["fw"], "fw formatted from firmwareVersion");
    Test.assertEqualMessage("6.0.3", tel["ciqv"], "ciqv formatted from monkeyVersion");

    var fallbackTel = WatchClusterService.buildTelemetry(null, [28, 2] as Array<Number>, null);
    Test.assertEqualMessage("unknown", fallbackTel["did"], "null uniqueIdentifier falls back to unknown");
    Test.assertEqualMessage("28.2", fallbackTel["fw"], "fw preserves unpadded minor version");
    Test.assertEqualMessage("0.0.0", fallbackTel["ciqv"], "null monkeyVersion falls back to 0.0.0");

    return true;
}

(:test)
function testWatchClusterServiceQueryParameterGatingAndFailClosedUrl(logger as Test.Logger) as Boolean {
    var tel = WatchClusterService.buildTelemetry(
        "dev-id-1",
        [23, 39] as Array<Number>,
        [6, 0, 3] as Array<Number>
    );
    var gps = {"lat" => 48.208d, "lon" => 16.374d, "ts" => 1000} as Dictionary<String, Object?>;

    // Missing config, zero demand, or non-HTTPS URL fail closed -> null request.
    Test.assertMessage(WatchClusterService.planRequest(null, gps, tel) == null, "null cfg skips request");
    Test.assertMessage(
        WatchClusterService.planRequest(
            {"u" => "http://ivan-b.com/watch-api/v2/YAFace", "m" => WatchClusterStore.MASK_LOCATION, "wp" => "AppleDarkSky", "bc" => "EUR", "tc" => "USD", "av" => "0.6.1"} as Dictionary<String, Object?>,
            gps,
            tel
        ) == null,
        "Plain http:// URL fails closed in background"
    );
    Test.assertMessage(
        WatchClusterService.planRequest(
            {"u" => "https://ivan-b.com/watch-api/v2/YAFace", "m" => 0, "wp" => "AppleDarkSky", "bc" => "EUR", "tc" => "USD", "av" => "0.6.1"} as Dictionary<String, Object?>,
            gps,
            tel
        ) == null,
        "Zero WatchCluster demand skips request"
    );

    // Full demand + GPS + FX includes every gated param plus telemetry.
    var fullCfg = {
        "u" => "https://ivan-b.com/watch-api/v2/YAFace",
        "m" => WatchClusterStore.MASK_ANY,
        "wp" => "AppleDarkSky",
        "bc" => "EUR",
        "tc" => "USD",
        "av" => "0.6.1",
        "dn" => "fenix847mm",
    } as Dictionary<String, Object?>;
    var fullReq = WatchClusterService.planRequest(fullCfg, gps, tel);
    Test.assertMessage(fullReq != null, "Full demand builds request");
    var fullTyped = fullReq as WatchClusterRequest;
    Test.assertEqualMessage("https://ivan-b.com/watch-api/v2/YAFace", fullTyped.url, "Request URL");
    Test.assertMessage(!fullTyped.params.hasKey("apiToken"), "The server needs no API key");
    Test.assertEqualMessage("twf", fullTyped.params["an"], "an names this application");
    Test.assertEqualMessage("48.208", fullTyped.params["lat"], "lat formatted to 3 decimals");
    Test.assertEqualMessage("16.374", fullTyped.params["lon"], "lon formatted to 3 decimals");
    Test.assertEqualMessage("AppleDarkSky", fullTyped.params["wp"], "wp included when weather + GPS");
    Test.assertEqualMessage("EUR", fullTyped.params["bc"], "bc included when FX demanded");
    Test.assertEqualMessage("USD", fullTyped.params["tc"], "tc included when FX demanded");
    Test.assertEqualMessage("dev-id-1", fullTyped.params["did"], "did telemetry");
    Test.assertEqualMessage("fenix847mm", fullTyped.params["dn"], "dn telemetry");
    Test.assertEqualMessage("0.6.1", fullTyped.params["av"], "av telemetry");
    Test.assertEqualMessage("23.39", fullTyped.params["fw"], "fw telemetry");
    Test.assertEqualMessage("6.0.3", fullTyped.params["ciqv"], "ciqv telemetry");
    Test.assertEqualMessage("EUR/USD", fullTyped.reqPair, "reqPair recorded");
    Test.assertMessage(fullTyped.reqLat != null && fullTyped.reqLon != null, "reqLat/reqLon recorded");

    // Cold start with no GPS fix omits lat, lon, and wp while keeping bc/tc and telemetry.
    var noGpsReq = WatchClusterService.planRequest(fullCfg, null, tel) as WatchClusterRequest;
    Test.assertMessage(!noGpsReq.params.hasKey("lat"), "No GPS omits lat");
    Test.assertMessage(!noGpsReq.params.hasKey("lon"), "No GPS omits lon");
    Test.assertMessage(!noGpsReq.params.hasKey("wp"), "No GPS omits wp even when weather demanded");
    Test.assertEqualMessage("EUR", noGpsReq.params["bc"], "No GPS still sends bc when FX demanded");
    Test.assertEqualMessage("USD", noGpsReq.params["tc"], "No GPS still sends tc when FX demanded");
    Test.assertMessage(noGpsReq.reqLat == null && noGpsReq.reqLon == null, "No GPS clears reqLat/reqLon");

    // Location-only + GPS sends lat/lon and omits wp, bc, tc.
    var locOnlyCfg = {
        "u" => "https://ivan-b.com/watch-api/v2/YAFace",
        "m" => WatchClusterStore.MASK_LOCATION,
        "wp" => "AppleDarkSky",
        "bc" => "EUR",
        "tc" => "USD",
        "av" => "0.6.1",
    } as Dictionary<String, Object?>;
    var locOnlyReq = WatchClusterService.planRequest(locOnlyCfg, gps, tel) as WatchClusterRequest;
    Test.assertMessage(locOnlyReq.params.hasKey("lat") && locOnlyReq.params.hasKey("lon"), "Location sends lat/lon");
    Test.assertMessage(!locOnlyReq.params.hasKey("wp"), "Location-only omits wp");
    Test.assertEqualMessage("unknown", locOnlyReq.params["dn"], "A mirror without dn falls back to unknown");
    Test.assertMessage(!locOnlyReq.params.hasKey("bc") && !locOnlyReq.params.hasKey("tc"), "Location-only omits bc/tc");
    Test.assertMessage(locOnlyReq.reqPair == null, "Location-only leaves reqPair null");

    // FX-only + GPS omits lat/lon/wp and sends bc/tc + telemetry.
    var fxOnlyCfg = {
        "u" => "https://ivan-b.com/watch-api/v2/YAFace",
        "m" => WatchClusterStore.MASK_FX,
        "wp" => "OpenWeather",
        "bc" => "CHF",
        "tc" => "EUR",
        "av" => "0.6.1",
    } as Dictionary<String, Object?>;
    var fxOnlyReq = WatchClusterService.planRequest(fxOnlyCfg, gps, tel) as WatchClusterRequest;
    Test.assertMessage(!fxOnlyReq.params.hasKey("lat") && !fxOnlyReq.params.hasKey("lon"), "FX-only omits lat/lon");
    Test.assertMessage(!fxOnlyReq.params.hasKey("wp"), "FX-only omits wp");
    Test.assertEqualMessage("CHF", fxOnlyReq.params["bc"], "FX-only sends bc");
    Test.assertEqualMessage("EUR", fxOnlyReq.params["tc"], "FX-only sends tc");
    Test.assertEqualMessage("CHF/EUR", fxOnlyReq.reqPair, "FX-only records reqPair");

    // Weather-only + GPS sends lat/lon/wp and omits bc/tc.
    var wxOnlyCfg = {
        "u" => "https://ivan-b.com/watch-api/v2/YAFace",
        "m" => WatchClusterStore.MASK_WEATHER,
        "wp" => "OpenWeather",
        "bc" => "EUR",
        "tc" => "USD",
        "av" => "0.6.1",
    } as Dictionary<String, Object?>;
    var wxOnlyReq = WatchClusterService.planRequest(wxOnlyCfg, gps, tel) as WatchClusterRequest;
    Test.assertMessage(wxOnlyReq.params.hasKey("lat") && wxOnlyReq.params.hasKey("lon"), "Weather sends lat/lon");
    Test.assertEqualMessage("OpenWeather", wxOnlyReq.params["wp"], "Weather sends wp");
    Test.assertMessage(!wxOnlyReq.params.hasKey("bc") && !wxOnlyReq.params.hasKey("tc"), "Weather-only omits bc/tc");

    // FX demanded with empty bc/tc omits both bc and tc cleanly.
    var emptyFxCfg = {
        "u" => "https://ivan-b.com/watch-api/v2/YAFace",
        "m" => WatchClusterStore.MASK_LOCATION | WatchClusterStore.MASK_FX,
        "wp" => "AppleDarkSky",
        "bc" => "",
        "tc" => "",
        "av" => "0.6.1",
    } as Dictionary<String, Object?>;
    var emptyFxReq = WatchClusterService.planRequest(emptyFxCfg, gps, tel) as WatchClusterRequest;
    Test.assertMessage(!emptyFxReq.params.hasKey("bc") && !emptyFxReq.params.hasKey("tc"), "Empty bc/tc omitted");
    Test.assertMessage(emptyFxReq.reqPair == null, "Empty bc/tc leaves reqPair null");

    return true;
}

(:test)
function testWatchClusterEndToEndMirrorResponsesScheduleBackoffAndRecovery(logger as Test.Logger) as Boolean {
    WcTestHelper.clearStorage();

    var slots = SlotLayout.createSlots();
    var data = new DataLayer();
    data.loadWatchClusterFromStorage(1000);

    // 1. Fail-closed invalid wcUrl -> UNCONFIGURED and SCHED_DELETE.
    var badUrlCfg = ConfigLoader.parse({
        "wcUrl" => "http://insecure.example/watch-api/v2/YAFace",
        "s0" => TILE_LOCATION,
        "s4" => 0,
        "s7" => 0,
    } as Dictionary<String, Object?>, slots);
    data.setFeedMask(badUrlCfg.computeEffectiveFeedMask(slots));
    var aBadUrl = data.syncWatchClusterConfig(badUrlCfg, "0.6.1", "fenix847mm", 1000, false, true, false, null);
    Test.assertEqualMessage(SCHED_DELETE, aBadUrl.kind, "Malformed non-HTTPS wcUrl deletes temporal event");
    Test.assertEqualMessage(DATA_UNCONFIGURED, data.location.state, "Malformed wcUrl marks Location UNCONFIGURED");

    // 2. Valid wcUrl + Location bound -> writes wc_cfg, schedules 5-min-clamped one-shot catch-up, state UNAVAILABLE until first reply.
    var validCfg = ConfigLoader.parse({
        "wcUrl" => "https://ivan-b.com/watch-api/v2/YAFace",
        "s0" => TILE_LOCATION,
        "s4" => TILE_WEATHER,
        "s7" => TILE_FX,
        "fxBc" => "EUR",
        "fxTc" => "USD",
    } as Dictionary<String, Object?>, slots);
    data.setFeedMask(validCfg.computeEffectiveFeedMask(slots));
    var aInit = data.syncWatchClusterConfig(validCfg, "0.6.1", "fenix847mm", 1000, false, true, false, 940);
    Test.assertEqualMessage(SCHED_ONE_SHOT_MOMENT, aInit.kind, "Settings change schedules one-shot catch-up");
    Test.assertEqualMessage(1240, aInit.valueSec, "One-shot moment clamped to lastEvent + 300s");
    Test.assertEqualMessage(DATA_UNAVAILABLE, data.location.state, "Configured cold start before fetch is UNAVAILABLE");

    // Verify wc_cfg mirrored cleanly to Storage and background plans a valid request with GPS.
    data.updateGps(48.2082d, 16.3738d, 1000);
    var tel = WatchClusterService.buildTelemetry("did-1", [23, 39] as Array<Number>, [6, 0, 3] as Array<Number>);
    var planned = WatchClusterService.planRequest(WatchClusterStore.readConfig(), WatchClusterStore.readGps(), tel) as WatchClusterRequest;
    Test.assertEqualMessage("fenix847mm", planned.params["dn"], "Mirrored wc_cfg feeds background dn");
    Test.assertEqualMessage("48.208", planned.params["lat"], "Mirrored wc_gps feeds background lat");
    Test.assertEqualMessage("EUR", planned.params["bc"], "Mirrored wc_cfg feeds background bc");

    // 3. Transient error before any cached value -> DATA_ERROR + 15 -> 30 -> 60 min backoff.
    var errCode1 = planned.recordResponse(500, null, 1300);
    var aErr1 = data.onBackgroundData(errCode1, 1300, false, true, 1300);
    Test.assertEqualMessage(DATA_ERROR, data.location.state, "500 with no cache surfaces ERROR");
    Test.assertEqualMessage(SCHED_PERIODIC_DURATION, aErr1.kind, "1st error schedules backoff duration");
    Test.assertEqualMessage(900, aErr1.valueSec, "errStreak=1 backs off to 15 min");

    var errCode2 = planned.recordResponse(-2, null, 2200);
    var aErr2 = data.onBackgroundData(errCode2, 2200, false, true, 2200);
    Test.assertEqualMessage(1800, aErr2.valueSec, "errStreak=2 backs off to 30 min");
    Test.assertEqualMessage(false, data.lastWatchClusterSyncSucceeded(), "A timeout is a failed sync");

    var errCode3 = planned.recordResponse(503, null, 4000);
    var aErr3 = data.onBackgroundData(errCode3, 4000, false, true, 4000);
    Test.assertEqualMessage(3600, aErr3.valueSec, "errStreak=3 backs off to 60 min");

    var errCode4 = planned.recordResponse(-104, null, 7600);
    var aErr4 = data.onBackgroundData(errCode4, 7600, false, true, 7600);
    Test.assertEqualMessage(3600, aErr4.valueSec, "errStreak=4 caps backoff at 60 min");

    // 4. HTTP 200 resets backoff to ref-interval (20 min) and populates Location + FX history.
    var okPayload = {
        "ref-interval" => 20,
        "location" => {"cityName" => "Vienna, Austria", "status" => {"statusCode" => 1, "errorCode" => 0}},
        "weather" => {"weatherProvider" => "AppleDarkSky", "icon" => "clear-day", "temperature" => 21.0f, "status" => {"statusCode" => 1, "errorCode" => 0}},
        "exchange" => {"exchangeRate" => 1.08f, "status" => {"statusCode" => 1, "errorCode" => 0}},
    } as Dictionary<String, Object?>;
    var okCode = planned.recordResponse(200, okPayload, 10000);
    var aOk = data.onBackgroundData(okCode, 10000, false, true, 10000);
    Test.assertEqualMessage(true, data.lastWatchClusterSyncSucceeded(), "Valid response recovers from timeout");
    Test.assertEqualMessage(SCHED_PERIODIC_DURATION, aOk.kind, "HTTP 200 schedules periodic ref-interval");
    Test.assertEqualMessage(1200, aOk.valueSec, "HTTP 200 uses ref-interval=20 min (1200s)");
    Test.assertEqualMessage(DATA_FRESH, data.location.state, "Location is FRESH after HTTP 200");
    Test.assertEqualMessage("Vienna", data.location.cityName, "Legacy cityName loses the country suffix");

    // Subsequent transient error preserves cached cityName (stays FRESH, NOT ERROR).
    var errAfterOk = planned.recordResponse(503, null, 11200);
    var aErrAfterOk = data.onBackgroundData(errAfterOk, 11200, false, true, 11200);
    Test.assertEqualMessage(900, aErrAfterOk.valueSec, "Backoff resets to 15 min after prior 200");
    Test.assertEqualMessage(DATA_FRESH, data.location.state, "Cached Location stays FRESH on transient error");
    Test.assertEqualMessage(false, data.lastWatchClusterSyncSucceeded(), "Fresh cache does not hide a failed sync");
    Test.assertEqualMessage("Vienna", data.location.cityName, "Cached city preserved");

    // 5. Location staleness: 24h TTL and >0.05 deg GPS drift.
    data.refreshFreshness(10000 + 86400);
    Test.assertEqualMessage(DATA_FRESH, data.location.state, "Location at exact 24h boundary stays FRESH");
    data.refreshFreshness(10000 + 86401);
    Test.assertEqualMessage(DATA_STALE, data.location.state, "Location past 24h transitions to STALE");

    data.refreshFreshness(10500);
    Test.assertEqualMessage(DATA_FRESH, data.location.state, "Location within 24h is FRESH before drift");
    data.updateGps(48.258d, 16.374d, 10500);
    Test.assertEqualMessage(DATA_FRESH, data.location.state, "Exact 0.050 deg GPS move stays FRESH");
    data.updateGps(48.259d, 16.374d, 10600);
    Test.assertEqualMessage(DATA_STALE, data.location.state, "GPS drift > 0.05 deg flips Location to STALE");
    data.updateGps(48.208d, 16.374d, 10650);

    // 6. HTTP 403 slows requests to one an hour until one succeeds or the server changes.
    var code403 = planned.recordResponse(403, null, 12000);
    var a403 = data.onBackgroundData(code403, 12000, false, true, 12000);
    Test.assertEqualMessage(SCHED_PERIODIC_DURATION, a403.kind, "HTTP 403 keeps polling");
    Test.assertEqualMessage(3600, a403.valueSec, "HTTP 403 retries every hour");
    var aReconnect403 = data.onWakeEligibilityRestored(12050, false, true, 12000);
    Test.assertEqualMessage(SCHED_NONE, aReconnect403.kind, "A reconnect after 403 waits for the hourly retry");
    Test.assertEqualMessage(DATA_UNAUTHORIZED, data.location.state, "HTTP 403 marks Location UNAUTHORIZED immediately");
    Test.assertMessage(data.isWatchClusterUnauthorized(), "DataLayer exposes WatchCluster unauthorized flag");

    // Changing the weather provider keeps the hourly retry.
    var wpChangedCfg = ConfigLoader.parse({
        "wcUrl" => "https://ivan-b.com/watch-api/v2/YAFace",
        "wcWp" => 1,
        "s0" => TILE_LOCATION,
        "s4" => TILE_WEATHER,
        "s7" => TILE_FX,
        "fxBc" => "EUR",
        "fxTc" => "USD",
    } as Dictionary<String, Object?>, slots);
    data.setFeedMask(wpChangedCfg.computeEffectiveFeedMask(slots));
    var aStillHourly = data.syncWatchClusterConfig(wpChangedCfg, "0.6.1", "fenix847mm", 12100, false, true, false, 12000);
    Test.assertEqualMessage(SCHED_PERIODIC_DURATION, aStillHourly.kind, "Weather provider change schedules no catch-up after 403");
    Test.assertEqualMessage(3600, aStillHourly.valueSec, "Weather provider change keeps the hourly retry");
    Test.assertEqualMessage(false, data.lastWatchClusterSyncSucceeded(), "403 remains a failed sync");
    Test.assertEqualMessage(DATA_UNAUTHORIZED, data.location.state, "Location remains UNAUTHORIZED");

    // Changing wcUrl clears wc_sched, recovers from UNAUTHORIZED, and schedules 5-min-clamped catch-up;
    // changing fxBc/fxTc clears wc_fx_hist.
    Test.assertMessage(WatchClusterStore.readFxHistory() != null, "wc_fx_hist exists before pair change");
    var recoveredCfg = ConfigLoader.parse({
        "wcUrl" => "https://watch.bdgn.me/watch-api/v2/YAFace",
        "wcWp" => 1,
        "s0" => TILE_LOCATION,
        "s4" => TILE_WEATHER,
        "s7" => TILE_FX,
        "fxBc" => "GBP",
        "fxTc" => "USD",
    } as Dictionary<String, Object?>, slots);
    data.setFeedMask(recoveredCfg.computeEffectiveFeedMask(slots));
    var aRecovered = data.syncWatchClusterConfig(recoveredCfg, "0.6.1", "fenix847mm", 12100, false, true, false, 12000);
    Test.assertMessage(data.lastWatchClusterSyncSucceeded() == null, "New server starts with unknown sync result");
    Test.assertMessage(planned.recordResponse(200, okPayload, 12200) == null, "Ignore late success for previous server");
    Test.assertMessage(WatchClusterStore.readSchedule() == null, "wcUrl change resets wc_sched");
    Test.assertMessage(WatchClusterStore.readFxHistory() == null, "fxBc/fxTc change clears wc_fx_hist");
    Test.assertEqualMessage(SCHED_ONE_SHOT_MOMENT, aRecovered.kind, "wcUrl change schedules catch-up");
    Test.assertEqualMessage(12300, aRecovered.valueSec, "Recovery catch-up clamped to lastEvent + 300s");
    Test.assertEqualMessage(DATA_FRESH, data.location.state, "Cached Location recovers from UNAUTHORIZED after wcUrl change");
    Test.assertMessage(!data.isWatchClusterUnauthorized(), "wcUrl recovery clears unauthorized flag");

    // 7. Unbinding all WatchCluster Slots deletes temporal event.
    var noWcCfg = ConfigLoader.parse({
        "wcUrl" => "https://ivan-b.com/watch-api/v2/YAFace",
        "s0" => 0, "s1" => 0, "s2" => 0, "s3" => 0, "s4" => 0,
        "s5" => TILE_HEART_RATE, "s6" => 0, "s7" => 0, "s8" => 0,
    } as Dictionary<String, Object?>, slots);
    data.setFeedMask(noWcCfg.computeEffectiveFeedMask(slots));
    var aNoWc = data.syncWatchClusterConfig(noWcCfg, "0.6.1", "fenix847mm", 13000, false, true, false, 12000);
    Test.assertEqualMessage(SCHED_DELETE, aNoWc.kind, "Zero WatchCluster demand deletes temporal event");

    WcTestHelper.clearStorage();
    return true;
}

(:test)
function testWatchClusterSyncResultAcrossRestartsAndServerChanges(logger as Test.Logger) as Boolean {
    WcTestHelper.clearStorage();
    var slots = SlotLayout.createSlots();
    var cfg = ConfigLoader.parse({"s0" => TILE_LOCATION} as Dictionary<String, Object?>, slots);
    var data = new DataLayer();
    data.setFeedMask(DataFeeds.FEED_WC_LOCATION);
    data.syncWatchClusterConfig(cfg, "1", "fenix847mm", 1000, false, true, true, null);
    Test.assertMessage(data.lastWatchClusterSyncSucceeded() == null, "No request has finished yet");

    var req = WatchClusterService.planRequest(WatchClusterStore.readConfig(), null, {} as Dictionary<String, String>) as WatchClusterRequest;
    var payload = {"location" => {"status" => {"statusCode" => -1, "errorCode" => 1}}} as Dictionary<String, Object?>;
    data.onBackgroundData(req.recordResponse(200, payload, 1100), 1100, false, true, 1100);
    Test.assertEqualMessage(true, data.lastWatchClusterSyncSucceeded(), "A Data Feed error is not a request failure");

    data = new DataLayer();
    data.loadWatchClusterFromStorage(90000);
    data.setFeedMask(DataFeeds.FEED_WC_LOCATION);
    data.syncWatchClusterConfig(cfg, "1", "fenix847mm", 90000, true, false, true, 1100);
    data.onBackgroundData(null, 90000, true, false, 1100);
    data.onWakeEligibilityRestored(90100, false, true, 1100);
    Test.assertEqualMessage(true, data.lastWatchClusterSyncSucceeded(), "Restart, age, skipped wake and reconnect preserve success");

    data.onBackgroundData(req.recordResponse(200, "bad body", 90200), 90200, false, true, 90200);
    Test.assertEqualMessage(false, data.lastWatchClusterSyncSucceeded(), "Invalid 200 body is a failed sync");
    cfg.wcUrl = "https://new.example/watch-api/v2/YAFace";
    data.syncWatchClusterConfig(cfg, "1", "fenix847mm", 90300, false, true, false, 90200);
    Test.assertMessage(data.lastWatchClusterSyncSucceeded() == null, "New server starts with unknown sync result");
    Test.assertMessage(req.recordResponse(403, null, 90400) == null, "Ignore late 403 from previous server");
    Test.assertMessage(WatchClusterStore.readSchedule() == null, "Old server cannot restore the cleared result");

    WcTestHelper.clearStorage();
    return true;
}

(:test)
function testWatchClusterRecoversFrom403AfterUpgradeAndHourlyRetry(logger as Test.Logger) as Boolean {
    WcTestHelper.clearStorage();
    // What a build with a wrong API key left behind: a mirror with the key and a 403 that halted polling.
    Storage.setValue(WatchClusterStore.KEY_CFG, {
        "u" => ConfigLoader.DEFAULT_WC_URL, "t" => "wrong-key", "m" => WatchClusterStore.MASK_LOCATION,
        "wp" => "AppleDarkSky", "bc" => "", "tc" => "", "av" => "0.26.1",
    } as Dictionary<Storage.KeyType, Storage.ValueType>);
    WatchClusterStore.handleResponse(403, null, 1000, null, null, null);

    var slots = SlotLayout.createSlots();
    var cfg = ConfigLoader.parse({"s0" => TILE_LOCATION} as Dictionary<String, Object?>, slots);
    var data = new DataLayer();
    data.loadWatchClusterFromStorage(2000);
    data.setFeedMask(DataFeeds.FEED_WC_LOCATION);
    var action = data.syncWatchClusterConfig(cfg, "0.27.1", "fenix847mm", 2000, false, true, true, 1000);
    Test.assertEqualMessage(SCHED_ONE_SHOT_MOMENT, action.kind, "The first start without a key resumes polling");
    Test.assertMessage(!data.isWatchClusterUnauthorized(), "The old 403 is gone");
    var mirror = WatchClusterStore.readConfig() as Dictionary<String, Object?>;
    Test.assertMessage(!mirror.hasKey("t"), "The saved API key is removed from Storage");

    // A 403 that arrives after the upgrade retries hourly across restarts, until a request succeeds.
    WatchClusterStore.handleResponse(403, null, 2100, null, null, null);
    data = new DataLayer();
    data.loadWatchClusterFromStorage(3000);
    data.setFeedMask(DataFeeds.FEED_WC_LOCATION);
    action = data.syncWatchClusterConfig(cfg, "0.27.1", "fenix847mm", 3000, false, true, true, 2100);
    Test.assertMessage(data.isWatchClusterUnauthorized(), "Only the leftover result is dropped");
    Test.assertEqualMessage(SCHED_PERIODIC_DURATION, action.kind, "A restart after 403 schedules no catch-up");
    Test.assertEqualMessage(3600, action.valueSec, "A restart after 403 keeps the hourly retry");
    var ok = {
        "ref-interval" => 15,
        "location" => {"localityName" => "Vienna", "countryCode" => "AUT", "status" => {"statusCode" => 1}},
    } as Dictionary<String, Object?>;
    WatchClusterStore.handleResponse(200, ok, 5700, 48.208d, 16.374d, null);
    action = data.onBackgroundData(200, 5700, false, true, 5700);
    Test.assertEqualMessage(900, action.valueSec, "A successful retry restores ref-interval");
    Test.assertEqualMessage(DATA_FRESH, data.location.state, "A successful retry clears UNAUTHORIZED");

    WcTestHelper.clearStorage();
    return true;
}

(:test)
function testWatchClusterDndCatchUpAndAppDelegateForwarding(logger as Test.Logger) as Boolean {
    WcTestHelper.clearStorage();

    var slots = SlotLayout.createSlots();
    var data = new DataLayer();
    var cfg = ConfigLoader.parse({
        "wcUrl" => "https://ivan-b.com/watch-api/v2/YAFace",
        "s0" => TILE_LOCATION,
        "s4" => TILE_WEATHER,
        "s7" => 0,
    } as Dictionary<String, Object?>, slots);
    data.setFeedMask(cfg.computeEffectiveFeedMask(slots));

    // When phone is disconnected at startup, keep periodic Duration instead of burning a one-shot Moment.
    var aDisconnected = data.syncWatchClusterConfig(cfg, "0.6.1", "fenix847mm", 1000, false, false, true, null);
    Test.assertEqualMessage(SCHED_PERIODIC_DURATION, aDisconnected.kind, "Disconnected startup keeps periodic schedule");
    Test.assertEqualMessage(900, aDisconnected.valueSec, "Disconnected startup uses 15-min default duration");

    // Once phone reconnects with missing data, schedule a 5-min-clamped one-shot catch-up.
    var aReconnect = data.onWakeEligibilityRestored(1050, false, true, 900);
    Test.assertEqualMessage(SCHED_ONE_SHOT_MOMENT, aReconnect.kind, "Reconnect with missing data schedules catch-up");
    Test.assertEqualMessage(1200, aReconnect.valueSec, "Reconnect catch-up clamped to lastEvent + 300s");

    // Seed fresh Location + Weather at t=1000.
    var payload = {
        "ref-interval" => 15,
        "location" => {"cityName" => "Zürich, Schweiz", "status" => {"statusCode" => 1, "errorCode" => 0}},
        "weather" => {"weatherProvider" => "AppleDarkSky", "icon" => "cloudy", "temperature" => 14.0f, "status" => {"statusCode" => 1, "errorCode" => 0}},
    } as Dictionary<String, Object?>;
    WatchClusterStore.handleResponse(200, payload, 1000, 47.377d, 8.542d, null);
    data.onBackgroundData(200, 1000, false, true, 1000);

    // DND ends while all demanded domains are still fresh (t=2000, 1000s < 3600s weather TTL) -> SCHED_NONE.
    var aFreshDnd = data.onDoNotDisturbEnded(2000, 1000);
    Test.assertEqualMessage(SCHED_NONE, aFreshDnd.kind, "Post-DND with fresh demanded data needs no catch-up");

    // DND ends after Weather goes stale (t=5000, 4000s > 3600s) -> 5-min-clamped one-shot catch-up.
    var aStaleDnd = data.onDoNotDisturbEnded(5000, 4900);
    Test.assertEqualMessage(SCHED_ONE_SHOT_MOMENT, aStaleDnd.kind, "Post-DND with stale demanded data schedules catch-up");
    Test.assertEqualMessage(5200, aStaleDnd.valueSec, "Post-DND catch-up clamped to lastEvent + 300s");

    // If a scheduled one-shot fired during disconnect (exit(null)) and data is later fresh on reconnect,
    // restore periodic Duration so polling never halts permanently.
    var aRestorePeriodic = data.onWakeEligibilityRestored(2000, false, true, 1800);
    Test.assertEqualMessage(SCHED_PERIODIC_DURATION, aRestorePeriodic.kind, "Pending one-shot restores periodic Duration");
    Test.assertEqualMessage(900, aRestorePeriodic.valueSec, "Restored periodic uses ref-interval (15 min)");

    // Verify YaTwfApp service delegate, onStorageChanged ignore, DND/connectivity forwarding, and onBackgroundData.
    var app = new YaTwfApp();
    var delegates = app.getServiceDelegate();
    Test.assertEqualMessage(1, delegates.size(), "getServiceDelegate returns one delegate");
    Test.assertMessage(delegates[0] instanceof WatchClusterService, "Service delegate is WatchClusterService");

    // Before getInitialView(), onBackgroundData and onStorageChanged must be safe no-ops.
    app.onBackgroundData(200);
    app.onStorageChanged();

    var initial = app.getInitialView();
    var view = initial[0] as WatchfaceView;
    // Keep WatchCluster off on the live view so automated tests never fire a real HTTPS wake.
    var offlineCfg = ConfigLoader.parse({
        "wcUrl" => WcTestHelper.OFFLINE_URL,
        "s0" => TILE_LOCATION,
        "s4" => 0,
        "s7" => 0,
    } as Dictionary<String, Object?>, slots);
    view.applyConfig(offlineCfg);
    Test.assertEqualMessage("Zürich", view.getDataLayer().location.cityName, "Startup loads the city from legacy wc_data");

    // Exercise WatchfaceView DND and connectivity transition hooks safely.
    app.onDeviceSettingChanged(:doNotDisturb, true);
    app.onDeviceSettingChanged(:doNotDisturb, false);
    app.onDeviceSettingChanged(:phoneConnected, false);
    app.onDeviceSettingChanged(:phoneConnected, true);
    Test.assertMessage(view.isPhoneConnected(), "Forwarded phoneConnected=true reflected on view");

    // Mutate Storage behind foreground's back; onStorageChanged() must NOT reload wc_data.
    var updatedPayload = {
        "ref-interval" => 15,
        "location" => {"localityName" => "Berlin", "countryCode" => "DEU", "status" => {"statusCode" => 1, "errorCode" => 0}},
    } as Dictionary<String, Object?>;
    WatchClusterStore.handleResponse(200, updatedPayload, 6000, 52.520d, 13.405d, null);
    app.onStorageChanged();
    Test.assertEqualMessage("Zürich", view.getDataLayer().location.cityName, "onStorageChanged ignores WatchCluster reloads");

    // Only onBackgroundData(exitCode) reloads wc_data into foreground RAM.
    app.onBackgroundData(200);
    Test.assertEqualMessage("Berlin", view.getDataLayer().location.cityName, "onBackgroundData reloads wc_data");
    Test.assertEqualMessage("DEU", view.getDataLayer().location.countryCode, "Country matches the updated city");

    WcTestHelper.clearStorage();
    return true;
}
