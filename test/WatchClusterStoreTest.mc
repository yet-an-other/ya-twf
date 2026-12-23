import Toybox.Application.Storage;
import Toybox.Lang;
import Toybox.Math;
import Toybox.Test;

(:test)
module WcTestHelper {
    // Non-HTTPS, so ConfigLoader turns WatchCluster off. Use it for any config given to a live view,
    // which would otherwise schedule a real request to the production server.
    const OFFLINE_URL = "http://offline.invalid";

    function clearStorage() as Void {
        // Per-key deletes leave old fixtures in the simulator's data and index files.
        Storage.clearValues();
    }
}

(:test)
function testWatchClusterStoreKeysMasksConfigAndGpsMirror(logger as Test.Logger) as Boolean {
    WcTestHelper.clearStorage();

    // Five single-writer keys and background-safe Data Feed bit masks match DataFeeds.
    Test.assertEqualMessage("wc_cfg", WatchClusterStore.KEY_CFG, "wc_cfg key");
    Test.assertEqualMessage("wc_gps", WatchClusterStore.KEY_GPS, "wc_gps key");
    Test.assertEqualMessage("wc_data", WatchClusterStore.KEY_DATA, "wc_data key");
    Test.assertEqualMessage("wc_fx_hist", WatchClusterStore.KEY_FX_HIST, "wc_fx_hist key");
    Test.assertEqualMessage("wc_sched", WatchClusterStore.KEY_SCHED, "wc_sched key");
    Test.assertEqualMessage(DataFeeds.FEED_WC_LOCATION, WatchClusterStore.MASK_LOCATION, "MASK_LOCATION bit");
    Test.assertEqualMessage(DataFeeds.FEED_WC_WEATHER, WatchClusterStore.MASK_WEATHER, "MASK_WEATHER bit");
    Test.assertEqualMessage(DataFeeds.FEED_WC_FX, WatchClusterStore.MASK_FX, "MASK_FX bit");
    Test.assertEqualMessage(DataFeeds.FEED_WC_ANY, WatchClusterStore.MASK_ANY, "MASK_ANY bits");

    // Config mirror writes and diffs cleanly via real Application.Storage.
    Test.assertMessage(WatchClusterStore.readConfig() == null, "wc_cfg starts empty");
    WatchClusterStore.writeConfig(
        "https://ivan-b.com/watch-api/v2/YAFace",
        WatchClusterStore.MASK_LOCATION | WatchClusterStore.MASK_FX,
        "AppleDarkSky",
        "EUR",
        "USD",
        "0.6.1",
        "fenix847mm"
    );
    var cfg = WatchClusterStore.readConfig();
    Test.assertMessage(cfg != null, "wc_cfg persisted in Storage");
    var cfgDict = cfg as Dictionary<String, Object?>;
    Test.assertEqualMessage("https://ivan-b.com/watch-api/v2/YAFace", cfgDict["u"], "wc_cfg.u");
    Test.assertMessage(!cfgDict.hasKey("t"), "wc_cfg holds no API key");
    Test.assertEqualMessage(WatchClusterStore.MASK_LOCATION | WatchClusterStore.MASK_FX, cfgDict["m"], "wc_cfg.m");
    Test.assertEqualMessage("AppleDarkSky", cfgDict["wp"], "wc_cfg.wp");
    Test.assertEqualMessage("EUR", cfgDict["bc"], "wc_cfg.bc");
    Test.assertEqualMessage("USD", cfgDict["tc"], "wc_cfg.tc");
    Test.assertEqualMessage("0.6.1", cfgDict["av"], "wc_cfg.av");
    Test.assertEqualMessage("fenix847mm", cfgDict["dn"], "wc_cfg.dn");
    Test.assertMessage(
        WatchClusterStore.configMatches(
            cfgDict,
            "https://ivan-b.com/watch-api/v2/YAFace",
                WatchClusterStore.MASK_LOCATION | WatchClusterStore.MASK_FX,
            "AppleDarkSky",
            "EUR",
            "USD",
            "0.6.1",
            "fenix847mm"
        ),
        "Identical config matches"
    );
    Test.assertMessage(
        !WatchClusterStore.configMatches(
            cfgDict,
            "https://watch.bdgn.me/watch-api/v2/YAFace",
            WatchClusterStore.MASK_LOCATION | WatchClusterStore.MASK_FX,
            "AppleDarkSky",
            "EUR",
            "USD",
            "0.6.1",
            "fenix847mm"
        ),
        "Changed wcUrl mismatches"
    );

    // GPS mirror rounds to 3 decimals and writes only when rounded coordinates change.
    Test.assertMessage(WatchClusterStore.writeGps(48.20821d, 16.37381d, 1000), "First GPS write succeeds");
    var gps1 = WatchClusterStore.readGps() as Dictionary<String, Object?>;
    Test.assertEqualMessage(48.208d, gps1["lat"], "Store latitude rounded to three decimals");
    Test.assertEqualMessage(16.374d, gps1["lon"], "Store longitude rounded to three decimals");
    Test.assertEqualMessage(1000, gps1["ts"], "initial GPS timestamp stored");

    // Sub-0.0005 deg jitter rounds identically -> must NOT rewrite wc_gps or bump ts.
    Test.assertMessage(!WatchClusterStore.writeGps(48.20849d, 16.37355d, 2000), "Unchanged rounded GPS skips write");
    var gps2 = WatchClusterStore.readGps() as Dictionary<String, Object?>;
    Test.assertEqualMessage(1000, gps2["ts"], "Skipped GPS write preserves original timestamp");

    // Moving past rounding boundary writes new rounded coordinates and timestamp.
    Test.assertMessage(WatchClusterStore.writeGps(48.2091d, 16.3738d, 3000), "Changed rounded GPS writes");
    var gps3 = WatchClusterStore.readGps() as Dictionary<String, Object?>;
    Test.assertEqualMessage(48.209d, gps3["lat"], "Updated latitude stays rounded");
    Test.assertEqualMessage(3000, gps3["ts"], "Updated GPS timestamp persisted");

    // > 0.05 deg location staleness boundary (exact 0.050 deg stays fresh; 0.051 deg is drifted).
    Test.assertMessage(
        !WatchClusterStore.isLocationDrifted(48.208d, 16.374d, 48.258d, 16.374d),
        "Exact 0.050 deg lat delta is NOT drifted"
    );
    Test.assertMessage(
        WatchClusterStore.isLocationDrifted(48.208d, 16.374d, 48.259d, 16.374d),
        "0.051 deg lat delta IS drifted"
    );
    Test.assertMessage(
        !WatchClusterStore.isLocationDrifted(48.208d, 16.374d, 48.208d, 16.424d),
        "Exact 0.050 deg lon delta is NOT drifted"
    );
    Test.assertMessage(
        WatchClusterStore.isLocationDrifted(48.208d, 16.374d, 48.208d, 16.425d),
        "0.051 deg lon delta IS drifted"
    );
    Test.assertMessage(
        !WatchClusterStore.isLocationDrifted(0.0d, 179.980d, 0.0d, -179.980d),
        "0.040 deg across antimeridian is NOT drifted"
    );
    Test.assertMessage(
        !WatchClusterStore.isLocationDrifted(null, null, 48.208d, 16.374d),
        "Missing locLat/locLon does not flag drift"
    );

    WcTestHelper.clearStorage();
    return true;
}

(:test)
function testWatchClusterStoreHttp200NormalizationPerDomainStatusAndMetadataDrop(logger as Test.Logger) as Boolean {
    WcTestHelper.clearStorage();

    // Prime a prior transient error streak to confirm HTTP 200 resets errStreak to 0.
    Test.assertEqualMessage(503, WatchClusterStore.handleResponse(503, null, 900, 48.208d, 16.374d, "EUR/USD"), "503 exit");
    var schedErr = WatchClusterStore.readSchedule() as Dictionary<String, Object?>;
    Test.assertEqualMessage(1, schedErr["errStreak"], "503 increments errStreak");

    var payload1 = {
        "requestId" => "0HNF6P1A2B3C4:00000001",
        "serverVersion" => "1.0.25235.142-stable",
        "ref-interval" => 20,
        "location" => {
            "requestId" => "0HNF6P1A2B3C4:00000001",
            "cityName" => "München, Deutschland",
            "localityName" => "  München  ",
            "countryCode" => "deu",
            "status" => {"statusCode" => 1, "errorDescription" => null, "errorCode" => 0},
        },
        "weather" => {
            "requestId" => "0HNF6P1A2B3C4:00000001",
            "weatherProvider" => "AppleDarkSky",
            "icon" => "partly-cloudy-day",
            "precipProbability" => 0.15f,
            "temperature" => 18.42f,
            "temperatureLow" => -2,
            "temperatureHigh" => 22.5d,
            "windSpeed" => 3.89f,
            "humidity" => 0.62f,
            "pressure" => 1013.25f,
            "status" => {"statusCode" => 1, "errorDescription" => null, "errorCode" => 0},
        },
        "exchange" => {
            "requestId" => "0HNF6P1A2B3C4:00000001",
            "exchangeRate" => 1.08425f,
            "remoteSource" => "TwelveData",
            "status" => {"statusCode" => 1, "errorDescription" => null, "errorCode" => 0},
        },
    } as Dictionary<String, Object?>;

    var code1 = WatchClusterStore.handleResponse(200, payload1, 1000, 48.208d, 16.374d, "EUR/USD");
    Test.assertEqualMessage(200, code1, "HTTP 200 returns 200");

    var sched1 = WatchClusterStore.readSchedule() as Dictionary<String, Object?>;
    Test.assertEqualMessage(20, sched1["refInt"], "ref-interval=20 persisted");
    Test.assertEqualMessage(0, sched1["errStreak"], "HTTP 200 resets errStreak");
    Test.assertEqualMessage(200, sched1["lastHttp"], "lastHttp=200");
    Test.assertEqualMessage(1000, sched1["lastAttemptTs"], "lastAttemptTs stamped");

    var data1 = WatchClusterStore.readData() as Dictionary<String, Object?>;
    Test.assertMessage(!data1.hasKey("requestId"), "requestId must be dropped");
    Test.assertMessage(!data1.hasKey("serverVersion"), "serverVersion must be dropped");
    Test.assertMessage(!data1.hasKey("remoteSource"), "remoteSource must be dropped");
    Test.assertEqualMessage("München", data1["locCity"], "Trim the locality and preserve Unicode");
    Test.assertEqualMessage("DEU", data1["locCountry"], "Normalize the ISO alpha-3 code");
    Test.assertEqualMessage(1000, data1["locTs"], "locTs stamped");
    Test.assertEqualMessage(48.208d, data1["locLat"], "locLat stored");
    Test.assertEqualMessage(16.374d, data1["locLon"], "locLon stored");
    Test.assertMessage(data1["locErr"] == null, "locErr cleared on statusCode 1");
    Test.assertEqualMessage("AppleDarkSky", data1["wxProv"], "wxProv stored");
    Test.assertEqualMessage("partly-cloudy-day", data1["wxIcon"], "wxIcon stored");
    Test.assertMessage(Math.abs((data1["wxTemp"] as Float) - 18.42f) < 0.01f, "wxTemp stored in C");
    Test.assertMessage(Math.abs((data1["wxWind"] as Float) - 3.89f) < 0.01f, "wxWind stored in m/s");
    Test.assertMessage(Math.abs((data1["wxPres"] as Float) - 1013.25f) < 0.01f, "wxPres stored in hPa");
    Test.assertEqualMessage(-2.0f, data1["wxLow"], "Integer daily low stored in Celsius");
    Test.assertEqualMessage(22.5f, data1["wxHigh"], "Decimal daily high stored in Celsius");
    Test.assertEqualMessage(1000, data1["wxTs"], "wxTs stamped");
    Test.assertEqualMessage("EUR/USD", data1["fxPair"], "fxPair stored");
    Test.assertMessage(Math.abs((data1["fxRate"] as Float) - 1.08425f) < 0.0001f, "fxRate stored");
    Test.assertEqualMessage(1000, data1["fxTs"], "fxTs stamped");

    // Partial HTTP 200: location=-1 preserves last-known-good value/ts and sets locErr;
    // weather=0 leaves weather untouched; exchange=1 updates fx; ref-interval=2 clamps to 5.
    var payload2 = {
        "ref-interval" => 2,
        "location" => {
            "cityName" => null,
            "status" => {"statusCode" => -1, "errorDescription" => "TooManyRequests", "errorCode" => 429},
        },
        "weather" => {
            "weatherProvider" => "OpenWeather",
            "icon" => "rain",
            "temperature" => -99.0f,
            "status" => {"statusCode" => 0, "errorDescription" => null, "errorCode" => 0},
        },
        "exchange" => {
            "exchangeRate" => 1.0910f,
            "status" => {"statusCode" => 1, "errorDescription" => null, "errorCode" => 0},
        },
    } as Dictionary<String, Object?>;

    Test.assertEqualMessage(200, WatchClusterStore.handleResponse(200, payload2, 2000, 48.209d, 16.375d, "EUR/USD"), "Partial 200 exit");
    var sched2 = WatchClusterStore.readSchedule() as Dictionary<String, Object?>;
    Test.assertEqualMessage(5, sched2["refInt"], "ref-interval < 5 clamps to 5 min");

    var data2 = WatchClusterStore.readData() as Dictionary<String, Object?>;
    Test.assertEqualMessage("München", data2["locCity"], "statusCode -1 preserves cached locality");
    Test.assertEqualMessage("DEU", data2["locCountry"], "statusCode -1 preserves cached country");
    Test.assertEqualMessage(1000, data2["locTs"], "statusCode -1 preserves cached locTs");
    Test.assertEqualMessage(48.208d, data2["locLat"], "statusCode -1 preserves locLat");
    Test.assertEqualMessage(16.374d, data2["locLon"], "statusCode -1 preserves locLon");
    Test.assertEqualMessage(429, data2["locErr"], "statusCode -1 records domain errorCode");
    Test.assertEqualMessage("AppleDarkSky", data2["wxProv"], "statusCode 0 leaves weather untouched");
    Test.assertEqualMessage(-2.0f, data2["wxLow"], "Unrequested weather keeps the daily low");
    Test.assertEqualMessage(22.5f, data2["wxHigh"], "Unrequested weather keeps the daily high");
    Test.assertEqualMessage(1000, data2["wxTs"], "statusCode 0 leaves wxTs untouched");
    Test.assertMessage(Math.abs((data2["fxRate"] as Float) - 1.0910f) < 0.0001f, "statusCode 1 updates fxRate");
    Test.assertEqualMessage(2000, data2["fxTs"], "statusCode 1 updates fxTs");

    // cityName > 64 chars (including non-ASCII Cyrillic) truncates cleanly to 64 characters; missing ref-interval defaults to 15;
    // unrecognized weather icon normalizes to null.
    var longUnicodeCity = "Київ, Україна — Надзвичайно довга назва населеного пункту для тестування обрізання рядка";
    var payload3 = {
        "location" => {
            "cityName" => longUnicodeCity,
            "status" => {"statusCode" => 1, "errorCode" => 0},
        },
        "weather" => {
            "weatherProvider" => "AppleDarkSky",
            "icon" => "unknown-haze-night",
            "temperature" => 12.0f,
            "status" => {"statusCode" => 1, "errorCode" => 0},
        },
        "exchange" => {
            "status" => {"statusCode" => 0, "errorCode" => 0},
        },
    } as Dictionary<String, Object?>;

    Test.assertEqualMessage(200, WatchClusterStore.handleResponse(200, payload3, 3000, 50.450d, 30.523d, "EUR/USD"), "Long Unicode 200");
    var sched3 = WatchClusterStore.readSchedule() as Dictionary<String, Object?>;
    Test.assertEqualMessage(15, sched3["refInt"], "Missing ref-interval defaults to 15 min");
    var data3 = WatchClusterStore.readData() as Dictionary<String, Object?>;
    var storedCity = data3["locCity"] as String;
    Test.assertEqualMessage(64, storedCity.length(), "cityName truncated to exact 64 chars");
    Test.assertMessage(data3["locErr"] == null, "Successful location clears prior locErr");
    Test.assertMessage(data3["locCountry"] == null, "Legacy location clears the previous flag");
    Test.assertMessage(data3["wxLow"] == null && data3["wxHigh"] == null, "No range clears both old readings");
    Test.assertMessage(data3["wxIcon"] == null, "Unrecognized icon normalizes to null");

    // statusCode == 1 with cityName == null (Geoapify features: []) clears cityName and error while stamping ts.
    var payload4 = {
        "ref-interval" => 15,
        "location" => {
            "cityName" => null,
            "status" => {"statusCode" => 1, "errorCode" => 0},
        },
    } as Dictionary<String, Object?>;
    Test.assertEqualMessage(200, WatchClusterStore.handleResponse(200, payload4, 4000, 0.0d, 0.0d, "EUR/USD"), "Null cityName 200");
    var data4 = WatchClusterStore.readData() as Dictionary<String, Object?>;
    Test.assertMessage(data4["locCity"] == null, "Null cityName on statusCode 1 stores null");
    Test.assertEqualMessage(4000, data4["locTs"], "Null cityName on statusCode 1 stamps locTs");
    Test.assertMessage(data4["locErr"] == null, "Null cityName on statusCode 1 clears locErr");

    WcTestHelper.clearStorage();
    return true;
}

(:test)
function testWatchClusterStoreHttp403AndTransientErrorsClassifyBeforeBody(logger as Test.Logger) as Boolean {
    WcTestHelper.clearStorage();

    // Seed valid cached data first.
    var okPayload = {
        "ref-interval" => 20,
        "location" => {"cityName" => "Vienna, Austria", "status" => {"statusCode" => 1, "errorCode" => 0}},
    } as Dictionary<String, Object?>;
    Test.assertEqualMessage(200, WatchClusterStore.handleResponse(200, okPayload, 1000, 48.208d, 16.374d, null), "Seed 200");

    // HTTP 403 with null body (missing Content-Type) records lastHttp=403 and preserves refInt & wc_data.
    Test.assertEqualMessage(403, WatchClusterStore.handleResponse(403, null, 1100, 48.208d, 16.374d, null), "403 null body");
    var sched403 = WatchClusterStore.readSchedule() as Dictionary<String, Object?>;
    Test.assertEqualMessage(403, sched403["lastHttp"], "403 records lastHttp=403");
    Test.assertEqualMessage(20, sched403["refInt"], "403 preserves prior refInt");
    Test.assertEqualMessage(1100, sched403["lastAttemptTs"], "403 stamps lastAttemptTs");
    var dataAfter403 = WatchClusterStore.readData() as Dictionary<String, Object?>;
    Test.assertEqualMessage("Vienna, Austria", dataAfter403["locCity"], "403 does not wipe wc_data");

    // Transient errors (5xx, 404 HTML, timeout -2, BLE -104) classify before body and increment errStreak.
    Test.assertEqualMessage(500, WatchClusterStore.handleResponse(500, "Server Error", 1200, null, null, null), "500 exit");
    Test.assertEqualMessage(1, (WatchClusterStore.readSchedule() as Dictionary<String, Object?>)["errStreak"], "errStreak=1");

    Test.assertEqualMessage(404, WatchClusterStore.handleResponse(404, "<html>404</html>", 1300, null, null, null), "404 HTML exit");
    Test.assertEqualMessage(2, (WatchClusterStore.readSchedule() as Dictionary<String, Object?>)["errStreak"], "errStreak=2");

    Test.assertEqualMessage(-2, WatchClusterStore.handleResponse(-2, null, 1400, null, null, null), "Timeout -2 exit");
    Test.assertEqualMessage(3, (WatchClusterStore.readSchedule() as Dictionary<String, Object?>)["errStreak"], "errStreak=3");

    // HTTP 200 with non-Dictionary body is treated as transient -400 error (does not reset errStreak).
    Test.assertEqualMessage(-400, WatchClusterStore.handleResponse(200, "not-json", 1500, null, null, null), "Bad 200 body -> -400");
    var schedBad = WatchClusterStore.readSchedule() as Dictionary<String, Object?>;
    Test.assertEqualMessage(4, schedBad["errStreak"], "Malformed 200 increments errStreak");
    Test.assertEqualMessage(-400, schedBad["lastHttp"], "Malformed 200 sets lastHttp=-400");

    // clearSchedule removes wc_sched cleanly (wcUrl recovery path).
    WatchClusterStore.clearSchedule();
    Test.assertMessage(WatchClusterStore.readSchedule() == null, "clearSchedule deletes wc_sched");

    WcTestHelper.clearStorage();
    return true;
}

(:test)
function testWatchClusterStoreFxHistoryBucketsFifoAndPairReset(logger as Test.Logger) as Boolean {
    WcTestHelper.clearStorage();

    // First sample creates bucket at t=10000.
    var fx1 = {
        "ref-interval" => 15,
        "exchange" => {"exchangeRate" => 1.080f, "status" => {"statusCode" => 1, "errorCode" => 0}},
    } as Dictionary<String, Object?>;
    WatchClusterStore.handleResponse(200, fx1, 10000, null, null, "EUR/USD");
    var h1 = WatchClusterStore.readFxHistory() as Dictionary<String, Object?>;
    Test.assertEqualMessage("EUR/USD", h1["pair"], "FX hist pair stored");
    var pts1 = h1["pts"] as Array<Array<Numeric>>;
    Test.assertEqualMessage(1, pts1.size(), "Initial FX sample count is 1");
    Test.assertEqualMessage(10000, pts1[0][0], "Initial bucket ts is 10000");

    // Multiple polls within < 3600s overwrite tail rate in place while keeping bucket ts=10000.
    var fx2 = {
        "exchange" => {"exchangeRate" => 1.085f, "status" => {"statusCode" => 1, "errorCode" => 0}},
    } as Dictionary<String, Object?>;
    WatchClusterStore.handleResponse(200, fx2, 10900, null, null, "EUR/USD");
    WatchClusterStore.handleResponse(200, {"exchange" => {"exchangeRate" => 1.088f, "status" => {"statusCode" => 1, "errorCode" => 0}}} as Dictionary<String, Object?>, 13599, null, null, "EUR/USD");
    var pts2 = (WatchClusterStore.readFxHistory() as Dictionary<String, Object?>)["pts"] as Array<Array<Numeric>>;
    Test.assertEqualMessage(1, pts2.size(), "Sub-hour polls stay in same bucket");
    Test.assertEqualMessage(10000, pts2[0][0], "In-bucket overwrite preserves opening bucket timestamp");
    Test.assertMessage(Math.abs(pts2[0][1].toFloat() - 1.088f) < 0.0001f, "In-bucket overwrite updates tail rate");

    // Exact >= 3600s elapsed appends a new bucket.
    WatchClusterStore.handleResponse(200, {"exchange" => {"exchangeRate" => 1.092f, "status" => {"statusCode" => 1, "errorCode" => 0}}} as Dictionary<String, Object?>, 13600, null, null, "EUR/USD");
    var pts3 = (WatchClusterStore.readFxHistory() as Dictionary<String, Object?>)["pts"] as Array<Array<Numeric>>;
    Test.assertEqualMessage(2, pts3.size(), "3600s boundary appends second bucket");
    Test.assertEqualMessage(13600, pts3[1][0], "Second bucket timestamp is 13600");

    // Push 25 more hourly buckets -> FIFO cap keeps 24 most recent entries.
    for (var i = 0; i < 25; i++) {
        var ts = 13600 + ((i + 1) * 3600);
        var rate = 1.100f + (i.toFloat() * 0.001f);
        WatchClusterStore.handleResponse(
            200,
            {"exchange" => {"exchangeRate" => rate, "status" => {"statusCode" => 1, "errorCode" => 0}}} as Dictionary<String, Object?>,
            ts,
            null,
            null,
            "EUR/USD"
        );
    }
    var ptsFifo = (WatchClusterStore.readFxHistory() as Dictionary<String, Object?>)["pts"] as Array<Array<Numeric>>;
    Test.assertEqualMessage(24, ptsFifo.size(), "FX history caps at 24 hourly buckets");
    // Total pushed = 27 (indices 0..26). Oldest kept is index 3 (ts = 13600 + 2*3600 = 20800).
    Test.assertEqualMessage(20800, ptsFifo[0][0], "FIFO drops oldest buckets past 24");
    Test.assertEqualMessage(13600 + (25 * 3600), ptsFifo[23][0], "Newest bucket at tail");

    // statusCode=1 with exchangeRate=0 does not append zero or wipe last-known-good spot rate.
    WatchClusterStore.handleResponse(
        200,
        {"exchange" => {"exchangeRate" => 0, "status" => {"statusCode" => 1, "errorCode" => 0}}} as Dictionary<String, Object?>,
        200000,
        null,
        null,
        "EUR/USD"
    );
    var spot = WatchClusterStore.readData() as Dictionary<String, Object?>;
    Test.assertEqualMessage(ptsFifo[23][1], spot["fxRate"], "Zero exchangeRate preserves the last spot rate");
    Test.assertEqualMessage(ptsFifo[23][0], spot["fxTs"], "Zero exchangeRate does not refresh the spot timestamp");
    var ptsAfterZero = (WatchClusterStore.readFxHistory() as Dictionary<String, Object?>)["pts"] as Array<Array<Numeric>>;
    Test.assertEqualMessage(24, ptsAfterZero.size(), "Zero exchangeRate does not append to history");
    Test.assertEqualMessage(13600 + (25 * 3600), ptsAfterZero[23][0], "Zero exchangeRate leaves tail unchanged");

    // Pair change resets history cleanly to the new pair.
    WatchClusterStore.handleResponse(
        200,
        {"exchange" => {"exchangeRate" => 1.275f, "status" => {"statusCode" => 1, "errorCode" => 0}}} as Dictionary<String, Object?>,
        205000,
        null,
        null,
        "GBP/USD"
    );
    var hPair = WatchClusterStore.readFxHistory() as Dictionary<String, Object?>;
    Test.assertEqualMessage("GBP/USD", hPair["pair"], "Pair change updates pair tag");
    var ptsPair = hPair["pts"] as Array<Array<Numeric>>;
    Test.assertEqualMessage(1, ptsPair.size(), "Pair change resets history to 1 sample");
    Test.assertEqualMessage(205000, ptsPair[0][0], "New pair starts at current timestamp");

    WatchClusterStore.clearFxHistory();
    Test.assertMessage(WatchClusterStore.readFxHistory() == null, "clearFxHistory deletes wc_fx_hist");

    WcTestHelper.clearStorage();
    return true;
}

(:test)
function testWatchClusterStoreFxHistoryRatesAndPercentDelta(logger as Test.Logger) as Boolean {
    WcTestHelper.clearStorage();

    // < 2 samples returns null percent delta; mismatched pair returns empty rate array.
    Test.assertMessage(WatchClusterStore.computeFxPercentDelta(null) == null, "null rates -> null delta");
    Test.assertMessage(WatchClusterStore.computeFxPercentDelta([] as Array<Float>) == null, "0 samples -> null delta");
    Test.assertMessage(WatchClusterStore.computeFxPercentDelta([1.08f] as Array<Float>) == null, "1 sample -> null delta");

    // 2 samples: positive, negative, and zero-span flatline percent delta (newest vs oldest).
    var upDelta = WatchClusterStore.computeFxPercentDelta([1.00f, 1.05f] as Array<Float>);
    Test.assertMessage(upDelta != null && Math.abs((upDelta as Float) - 5.0f) < 0.001f, "1.00 -> 1.05 is +5.0%");

    var downDelta = WatchClusterStore.computeFxPercentDelta([1.084f, 1.090f, 1.079664f] as Array<Float>);
    Test.assertMessage(downDelta != null && Math.abs((downDelta as Float) - (-0.4f)) < 0.01f, "Newest vs oldest ignores middle spike (-0.4%)");

    var flatDelta = WatchClusterStore.computeFxPercentDelta([1.08f, 1.08f, 1.08f] as Array<Float>);
    Test.assertMessage(flatDelta != null && Math.abs(flatDelta as Float) < 0.0001f, "Flatline samples compute 0.0% delta");

    Test.assertMessage(WatchClusterStore.computeFxPercentDelta([0.0f, 1.08f] as Array<Float>) == null, "Non-positive oldest sample rejected");

    // Extract rates from real persisted wc_fx_hist filtered by expected pair.
    WatchClusterStore.handleResponse(
        200,
        {"exchange" => {"exchangeRate" => 1.000f, "status" => {"statusCode" => 1, "errorCode" => 0}}} as Dictionary<String, Object?>,
        10000,
        null,
        null,
        "EUR/USD"
    );
    WatchClusterStore.handleResponse(
        200,
        {"exchange" => {"exchangeRate" => 1.020f, "status" => {"statusCode" => 1, "errorCode" => 0}}} as Dictionary<String, Object?>,
        13600,
        null,
        null,
        "EUR/USD"
    );
    var hist = WatchClusterStore.readFxHistory();
    var eurRates = WatchClusterStore.extractFxHistoryRates(hist, "EUR/USD");
    Test.assertEqualMessage(2, eurRates.size(), "Matching pair extracts both stored rates");
    var eurDelta = WatchClusterStore.computeFxPercentDelta(eurRates);
    Test.assertMessage(eurDelta != null && Math.abs((eurDelta as Float) - 2.0f) < 0.001f, "Extracted rates compute +2.0% delta");

    var gbpRates = WatchClusterStore.extractFxHistoryRates(hist, "GBP/USD");
    Test.assertEqualMessage(0, gbpRates.size(), "Mismatched pair returns empty history rates");

    WcTestHelper.clearStorage();
    return true;
}
