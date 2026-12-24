import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Test;
import Toybox.Time;
import Toybox.Weather;

(:test)
function testGarminWeatherConditionMappingAndSiNormalization(logger as Test.Logger) as Boolean {
    // Representative day/night and all 10 closed WatchCluster icon mappings.
    Test.assertEqualMessage("clear-day", OnDeviceReaders.mapGarminConditionToIcon(Weather.CONDITION_CLEAR, false), "Clear day");
    Test.assertEqualMessage("clear-night", OnDeviceReaders.mapGarminConditionToIcon(Weather.CONDITION_CLEAR, true), "Clear night");
    Test.assertEqualMessage("clear-day", OnDeviceReaders.mapGarminConditionToIcon(Weather.CONDITION_FAIR, false), "Fair day");
    Test.assertEqualMessage(
        "partly-cloudy-day",
        OnDeviceReaders.mapGarminConditionToIcon(Weather.CONDITION_PARTLY_CLOUDY, false),
        "Partly cloudy day"
    );
    Test.assertEqualMessage(
        "partly-cloudy-night",
        OnDeviceReaders.mapGarminConditionToIcon(Weather.CONDITION_PARTLY_CLOUDY, true),
        "Partly cloudy night"
    );
    Test.assertEqualMessage("cloudy", OnDeviceReaders.mapGarminConditionToIcon(Weather.CONDITION_CLOUDY, false), "Cloudy");
    Test.assertEqualMessage("cloudy", OnDeviceReaders.mapGarminConditionToIcon(Weather.CONDITION_MOSTLY_CLOUDY, true), "Mostly cloudy");
    Test.assertEqualMessage("fog", OnDeviceReaders.mapGarminConditionToIcon(Weather.CONDITION_FOG, false), "Fog");
    Test.assertEqualMessage("fog", OnDeviceReaders.mapGarminConditionToIcon(Weather.CONDITION_HAZE, true), "Haze -> fog");
    Test.assertEqualMessage("rain", OnDeviceReaders.mapGarminConditionToIcon(Weather.CONDITION_RAIN, false), "Rain");
    Test.assertEqualMessage("rain", OnDeviceReaders.mapGarminConditionToIcon(Weather.CONDITION_THUNDERSTORMS, true), "Storm -> rain");
    Test.assertEqualMessage("snow", OnDeviceReaders.mapGarminConditionToIcon(Weather.CONDITION_SNOW, false), "Snow");
    Test.assertEqualMessage("snow", OnDeviceReaders.mapGarminConditionToIcon(Weather.CONDITION_FLURRIES, true), "Flurries -> snow");
    Test.assertEqualMessage("sleet", OnDeviceReaders.mapGarminConditionToIcon(Weather.CONDITION_SLEET, false), "Sleet");
    Test.assertEqualMessage("sleet", OnDeviceReaders.mapGarminConditionToIcon(Weather.CONDITION_WINTRY_MIX, false), "Wintry mix -> sleet");
    Test.assertEqualMessage("wind", OnDeviceReaders.mapGarminConditionToIcon(Weather.CONDITION_WINDY, false), "Windy -> wind");
    Test.assertEqualMessage("wind", OnDeviceReaders.mapGarminConditionToIcon(Weather.CONDITION_SQUALL, true), "Squall -> wind");

    // CONDITION_UNKNOWN and null return null so WeatherTile reuses loaded cloudy sprite.
    Test.assertMessage(
        OnDeviceReaders.mapGarminConditionToIcon(Weather.CONDITION_UNKNOWN, false) == null,
        "CONDITION_UNKNOWN maps to null"
    );
    Test.assertMessage(OnDeviceReaders.mapGarminConditionToIcon(null, false) == null, "null condition maps to null");

    // Canonical SI conversions from Toybox.Weather units (0..100% -> 0..1, Pa -> hPa).
    Test.assertMessage(OnDeviceReaders.convertGarminPercent(null) == null, "null percent stays null");
    Test.assertMessage(Math.abs((OnDeviceReaders.convertGarminPercent(0) as Float) - 0.0f) < 0.0001f, "0% -> 0.0");
    Test.assertMessage(Math.abs((OnDeviceReaders.convertGarminPercent(20) as Float) - 0.20f) < 0.0001f, "20% -> 0.20");
    Test.assertMessage(Math.abs((OnDeviceReaders.convertGarminPercent(100) as Float) - 1.0f) < 0.0001f, "100% -> 1.0");
    Test.assertMessage(Math.abs((OnDeviceReaders.convertGarminPercent(-5) as Float) - 0.0f) < 0.0001f, "Negative percent clamps to 0.0");
    Test.assertMessage(Math.abs((OnDeviceReaders.convertGarminPercent(120) as Float) - 1.0f) < 0.0001f, "Over-100 percent clamps to 1.0");

    Test.assertMessage(OnDeviceReaders.convertPascalsToHpa(null) == null, "null pressure stays null");
    Test.assertMessage(
        Math.abs((OnDeviceReaders.convertPascalsToHpa(101325.0f) as Float) - 1013.25f) < 0.01f,
        "101325 Pa -> 1013.25 hPa"
    );
    Test.assertMessage(OnDeviceReaders.convertPascalsToHpa(-10.0f) == null, "Negative pressure rejected as null");

    return true;
}

(:test)
function testWeatherWatchClusterToGarminFallbackAndTtl(logger as Test.Logger) as Boolean {
    WcTestHelper.clearStorage();

    var slots = SlotLayout.createSlots();
    var data = new DataLayer();

    // 1. A malformed wcUrl falls back automatically to Garmin Weather with canonical SI values.
    var offlineCfg = ConfigLoader.parse({
        "wcUrl" => WcTestHelper.OFFLINE_URL,
        "s4" => TILE_WEATHER,
    } as Dictionary<String, Object?>, slots);
    data.setFeedMask(offlineCfg.computeEffectiveFeedMask(slots));
    data.syncWatchClusterConfig(offlineCfg, "0.8.0", "fenix847mm", 10000, false, true, true, null);
    data.updateDeviceWeather("partly-cloudy-day", 17.5f, 3.333f, 0.55f, 0.20f, 1013.25f, 9900, 10000);

    Test.assertEqualMessage(DATA_FRESH, data.weather.state, "Malformed wcUrl uses FRESH Garmin Weather");
    Test.assertEqualMessage(WEATHER_SOURCE_GARMIN, data.weather.source, "Malformed wcUrl selects GARMIN source");
    Test.assertMessage(data.weather.weatherProvider == null, "Garmin source has null weatherProvider");
    Test.assertMessage(Math.abs((data.weather.temperatureC as Float) - 17.5f) < 0.001f, "Garmin tempC stored in SI");
    Test.assertMessage(Math.abs((data.weather.windSpeedMps as Float) - 3.333f) < 0.001f, "Garmin windMps stored in SI");
    Test.assertMessage(Math.abs((data.weather.pressureHpa as Float) - 1013.25f) < 0.01f, "Garmin pressure stored in hPa");

    // 2. Configured WatchCluster that has never succeeded still falls back to Garmin Weather.
    var configuredCfg = ConfigLoader.parse({
        "wcUrl" => "https://ivan-b.com/watch-api/v2/YAFace",
        "s4" => TILE_WEATHER,
    } as Dictionary<String, Object?>, slots);
    data.setFeedMask(configuredCfg.computeEffectiveFeedMask(slots));
    data.syncWatchClusterConfig(configuredCfg, "0.8.0", "fenix847mm", 10000, false, true, false, null);

    Test.assertEqualMessage(DATA_FRESH, data.weather.state, "Before first WC fetch, Garmin Weather serves FRESH");
    Test.assertEqualMessage(WEATHER_SOURCE_GARMIN, data.weather.source, "Before first WC fetch, GARMIN source is active");

    // 3. WatchCluster HTTP 200 promotes WatchCluster as primary while <= 60 min old.
    var wcPayload = {
        "ref-interval" => 15,
        "weather" => {
            "weatherProvider" => "AppleDarkSky",
            "icon" => "rain",
            "temperature" => 18.0f,
            "windSpeed" => 4.0f,
            "humidity" => 0.72f,
            "precipProbability" => 0.35f,
            "pressure" => 1009.4f,
            "status" => {"statusCode" => 1, "errorCode" => 0},
        },
    } as Dictionary<String, Object?>;
    WatchClusterStore.handleResponse(200, wcPayload, 10000, 48.208d, 16.374d, null);
    data.onBackgroundData(200, 10000, false, true, 10000);

    Test.assertEqualMessage(DATA_FRESH, data.weather.state, "Fresh WatchCluster weather is FRESH");
    Test.assertEqualMessage(WEATHER_SOURCE_WATCHCLUSTER, data.weather.source, "Fresh WatchCluster wins over Garmin Weather");
    Test.assertEqualMessage("AppleDarkSky", data.weather.weatherProvider, "WatchCluster provider preserved");
    Test.assertEqualMessage("rain", data.weather.icon, "WatchCluster icon preserved");
    Test.assertMessage(Math.abs((data.weather.temperatureC as Float) - 18.0f) < 0.001f, "WatchCluster tempC active");
    Test.assertMessage(Math.abs((data.weather.pressureHpa as Float) - 1009.4f) < 0.01f, "WatchCluster pressure stays hPa");

    // 4. Exact 60-min TTL boundary (3600s) keeps WatchCluster even when Garmin Weather has a newer observationTime.
    data.updateDeviceWeather("clear-day", 21.0f, 2.0f, 0.40f, 0.05f, 1018.0f, 13500, 13600);
    Test.assertEqualMessage(DATA_FRESH, data.weather.state, "Exact 3600s boundary keeps WatchCluster FRESH");
    Test.assertEqualMessage(WEATHER_SOURCE_WATCHCLUSTER, data.weather.source, "Exact 3600s boundary keeps WATCHCLUSTER");

    // 5. At 3601s (> 60 min), fresher Garmin Weather within 60 min takes over automatically.
    data.refreshFreshness(13601);
    Test.assertEqualMessage(DATA_FRESH, data.weather.state, "Fresher Garmin Weather becomes FRESH past 60-min WC TTL");
    Test.assertEqualMessage(WEATHER_SOURCE_GARMIN, data.weather.source, "Past 60-min WC TTL falls back to GARMIN");
    Test.assertEqualMessage("clear-day", data.weather.icon, "Garmin fallback icon active");
    Test.assertMessage(Math.abs((data.weather.temperatureC as Float) - 21.0f) < 0.001f, "Garmin fallback tempC active");

    // 6. If Garmin Weather is older than WatchCluster OR older than 60 min, stale WatchCluster stays active.
    data.updateDeviceWeather("fog", 12.0f, 1.0f, 0.90f, 0.0f, 1005.0f, 9500, 13601);
    Test.assertEqualMessage(DATA_STALE, data.weather.state, "Older Garmin reading does not override stale WatchCluster");
    Test.assertEqualMessage(WEATHER_SOURCE_WATCHCLUSTER, data.weather.source, "Stale WatchCluster stays active over older Garmin");
    Test.assertMessage(Math.abs((data.weather.temperatureC as Float) - 18.0f) < 0.001f, "Cached WatchCluster temp preserved");

    // Newer Garmin observationTime (11000 > 10000) that is itself > 60 min old at t=15000 does not replace stale WatchCluster.
    data.updateDeviceWeather("snow", 2.0f, 1.0f, 0.80f, 0.60f, 1002.0f, 11000, 15000);
    Test.assertEqualMessage(DATA_STALE, data.weather.state, "Stale Garmin (>60m) does not override stale WatchCluster");
    Test.assertEqualMessage(WEATHER_SOURCE_WATCHCLUSTER, data.weather.source, "Stale WatchCluster retained when Garmin also >60m");

    // 7. Invalid wcUrl (fail-closed -> "") falls back to Garmin Weather even when WatchCluster cache is < 60 min old.
    data.updateDeviceWeather("cloudy", 16.0f, 2.5f, 0.50f, 0.10f, 1012.0f, 10200, 10300);
    data.refreshFreshness(10300);
    Test.assertEqualMessage(WEATHER_SOURCE_WATCHCLUSTER, data.weather.source, "WatchCluster still primary at t=10300");

    var badUrlCfg = ConfigLoader.parse({
        "wcUrl" => "http://insecure.example/watch-api/v2/YAFace",
        "s4" => TILE_WEATHER,
    } as Dictionary<String, Object?>, slots);
    data.setFeedMask(badUrlCfg.computeEffectiveFeedMask(slots));
    data.syncWatchClusterConfig(badUrlCfg, "0.8.0", "fenix847mm", 10300, false, true, false, 10000);
    Test.assertEqualMessage(DATA_FRESH, data.weather.state, "Invalid wcUrl falls back to Garmin Weather");
    Test.assertEqualMessage(WEATHER_SOURCE_GARMIN, data.weather.source, "Invalid wcUrl selects GARMIN source");

    // 8. HTTP 403 falls back to Garmin Weather when Garmin Weather is present.
    data.setFeedMask(configuredCfg.computeEffectiveFeedMask(slots));
    data.syncWatchClusterConfig(configuredCfg, "0.8.0", "fenix847mm", 10400, false, true, false, 10000);
    Test.assertEqualMessage(WEATHER_SOURCE_WATCHCLUSTER, data.weather.source, "Restored valid config resumes fresh WatchCluster");

    WatchClusterStore.handleResponse(403, null, 10500, 48.208d, 16.374d, null);
    data.onBackgroundData(403, 10500, false, true, 10500);
    Test.assertEqualMessage(DATA_FRESH, data.weather.state, "HTTP 403 falls back to available Garmin Weather");
    Test.assertEqualMessage(WEATHER_SOURCE_GARMIN, data.weather.source, "HTTP 403 switches source to GARMIN");

    // 9. Changing wcUrl and receiving a fresh HTTP 200 promotes WatchCluster back over Garmin Weather.
    var recCfg = ConfigLoader.parse({
        "wcUrl" => "https://watch.bdgn.me/watch-api/v2/YAFace",
        "s4" => TILE_WEATHER,
    } as Dictionary<String, Object?>, slots);
    data.setFeedMask(recCfg.computeEffectiveFeedMask(slots));
    data.syncWatchClusterConfig(recCfg, "0.8.0", "fenix847mm", 14500, false, true, false, 10500);
    WatchClusterStore.handleResponse(200, wcPayload, 14600, 48.208d, 16.374d, null);
    data.onBackgroundData(200, 14600, false, true, 14600);
    Test.assertEqualMessage(DATA_FRESH, data.weather.state, "New HTTP 200 restores FRESH WatchCluster weather");
    Test.assertEqualMessage(WEATHER_SOURCE_WATCHCLUSTER, data.weather.source, "New HTTP 200 promotes WATCHCLUSTER back");

    // 10. FEED_DEVICE_WEATHER alone triggers the per-minute refresh tier in DataLayer.refreshIfNeeded().
    var devOnlyData = new DataLayer();
    devOnlyData.setFeedMask(DataFeeds.FEED_DEVICE_WEATHER);
    var ranDevWx = devOnlyData.refreshIfNeeded(18000, false);
    Test.assertEqualMessage(DataLayer.REFRESH_MINUTE, ranDevWx, "FEED_DEVICE_WEATHER runs per-minute refresh tier");

    WcTestHelper.clearStorage();
    return true;
}

(:test)
function testWeatherMissingTemperatureTieBreakers(logger as Test.Logger) as Boolean {
    WcTestHelper.clearStorage();

    var slots = SlotLayout.createSlots();
    var data = new DataLayer();

    // 1. Non-HTTPS wcUrl + null Garmin Weather -> UNAVAILABLE (NOT UNCONFIGURED).
    var offlineCfg = ConfigLoader.parse({"wcUrl" => WcTestHelper.OFFLINE_URL, "s4" => TILE_WEATHER} as Dictionary<String, Object?>, slots);
    data.setFeedMask(offlineCfg.computeEffectiveFeedMask(slots));
    data.syncWatchClusterConfig(offlineCfg, "0.8.0", "fenix847mm", 1000, false, true, true, null);
    data.updateDeviceWeather(null, null, null, null, null, null, null, 1000);
    Test.assertEqualMessage(DATA_UNAVAILABLE, data.weather.state, "Non-HTTPS wcUrl + null Garmin resolves to UNAVAILABLE");
    Test.assertEqualMessage(WEATHER_SOURCE_NONE, data.weather.source, "No source when both missing");

    // 2. Invalid wcUrl + null Garmin Weather -> UNAVAILABLE (NOT UNCONFIGURED).
    var badUrlCfg = ConfigLoader.parse({
        "wcUrl" => "ftp://bad.host/api",
        "s4" => TILE_WEATHER,
    } as Dictionary<String, Object?>, slots);
    data.setFeedMask(badUrlCfg.computeEffectiveFeedMask(slots));
    data.syncWatchClusterConfig(badUrlCfg, "0.8.0", "fenix847mm", 1000, false, true, false, null);
    Test.assertEqualMessage(DATA_UNAVAILABLE, data.weather.state, "Invalid wcUrl + null Garmin resolves to UNAVAILABLE");

    // 3. Configured WatchCluster cold start + null Garmin Weather -> UNAVAILABLE.
    var okCfg = ConfigLoader.parse({
        "wcUrl" => "https://ivan-b.com/watch-api/v2/YAFace",
        "s4" => TILE_WEATHER,
    } as Dictionary<String, Object?>, slots);
    data.setFeedMask(okCfg.computeEffectiveFeedMask(slots));
    data.syncWatchClusterConfig(okCfg, "0.8.0", "fenix847mm", 1000, false, true, false, null);
    Test.assertEqualMessage(DATA_UNAVAILABLE, data.weather.state, "Cold configured WC + null Garmin -> UNAVAILABLE");

    // 4. Configured WatchCluster HTTP 503 with no cache + null Garmin Weather -> ERROR.
    WatchClusterStore.handleResponse(503, null, 1100, 48.208d, 16.374d, null);
    data.onBackgroundData(503, 1100, false, true, 1100);
    Test.assertEqualMessage(DATA_ERROR, data.weather.state, "WC 503 + null Garmin -> ERROR");

    // 5. Configured WatchCluster weather statusCode=-1 + null Garmin Weather -> ERROR.
    var wxErrPayload = {
        "ref-interval" => 15,
        "weather" => {"status" => {"statusCode" => -1, "errorCode" => 502}},
    } as Dictionary<String, Object?>;
    WatchClusterStore.handleResponse(200, wxErrPayload, 1200, 48.208d, 16.374d, null);
    data.onBackgroundData(200, 1200, false, true, 1200);
    Test.assertEqualMessage(DATA_ERROR, data.weather.state, "WC weather statusCode=-1 + null Garmin -> ERROR");

    // 6. Configured WatchCluster HTTP 403 + null Garmin Weather -> UNAUTHORIZED.
    WatchClusterStore.handleResponse(403, null, 1300, 48.208d, 16.374d, null);
    data.onBackgroundData(403, 1300, false, true, 1300);
    Test.assertEqualMessage(DATA_UNAUTHORIZED, data.weather.state, "WC HTTP 403 + null Garmin -> UNAUTHORIZED");
    Test.assertEqualMessage(403, data.weather.lastError, "UNAUTHORIZED records 403 lastError");

    // 7. WatchCluster HTTP 200 with null temperature + null Garmin Weather -> UNAVAILABLE (after a wcUrl change).
    var recoveredCfg = ConfigLoader.parse({
        "wcUrl" => "https://watch.bdgn.me/watch-api/v2/YAFace",
        "s4" => TILE_WEATHER,
    } as Dictionary<String, Object?>, slots);
    data.setFeedMask(recoveredCfg.computeEffectiveFeedMask(slots));
    data.syncWatchClusterConfig(recoveredCfg, "0.8.0", "fenix847mm", 1400, false, true, false, 1300);
    var nullTempPayload = {
        "ref-interval" => 15,
        "weather" => {
            "weatherProvider" => "AppleDarkSky",
            "icon" => "cloudy",
            "temperature" => null,
            "status" => {"statusCode" => 1, "errorCode" => 0},
        },
    } as Dictionary<String, Object?>;
    WatchClusterStore.handleResponse(200, nullTempPayload, 1500, 48.208d, 16.374d, null);
    data.onBackgroundData(200, 1500, false, true, 1500);
    Test.assertEqualMessage(DATA_UNAVAILABLE, data.weather.state, "WC null temp + null Garmin -> UNAVAILABLE");

    WcTestHelper.clearStorage();
    return true;
}

(:test)
function testWeatherTileReadingsCloudyFallbackAndOfflineUnitSwitch(logger as Test.Logger) as Boolean {
    WcTestHelper.clearStorage();

    var slots = SlotLayout.createSlots();
    var data = new DataLayer();
    var fmt = new UnitFormatter();
    fmt.onDeviceSettingChanged(:temperatureUnits, System.UNIT_METRIC);
    fmt.onDeviceSettingChanged(:distanceUnits, System.UNIT_METRIC);
    var ctx = new DrawContext(data, fmt, new FontBank(), new IconBank());
    var topBanner = slots[SlotLayout.SLOT_TOP_BANNER];
    var compactLeft = slots[SlotLayout.SLOT_COMPACT_LEFT];
    var bottomDial = slots[SlotLayout.SLOT_BOTTOM_DIAL];

    // Seed identical SI reading via WatchCluster and compare against Garmin Weather fallback (zero source badge).
    var cfg = ConfigLoader.parse({
        "wcUrl" => "https://ivan-b.com/watch-api/v2/YAFace",
        "s4" => TILE_WEATHER,
    } as Dictionary<String, Object?>, slots);
    data.setFeedMask(cfg.computeEffectiveFeedMask(slots));
    data.syncWatchClusterConfig(cfg, "0.8.0", "fenix847mm", 2000, false, true, true, null);

    var wcPayload = {
        "ref-interval" => 15,
        "weather" => {
            "weatherProvider" => "AppleDarkSky",
            "icon" => "partly-cloudy-day",
            "temperature" => 18.0f,
            "windSpeed" => 3.333f,
            "precipProbability" => 0.20f,
            "status" => {"statusCode" => 1, "errorCode" => 0},
        },
    } as Dictionary<String, Object?>;
    WatchClusterStore.handleResponse(200, wcPayload, 2000, 48.208d, 16.374d, null);
    data.onBackgroundData(200, 2000, false, true, 2000);

    TileRegistry.fillTileReading(TILE_WEATHER, ctx.reading, topBanner, ctx);
    var wcVal = ctx.reading.value;
    var wcIcon = ctx.reading.iconId;
    var wcTint = ctx.reading.iconTint;
    var wcLabel = ctx.reading.label;
    Test.assertEqualMessage(DATA_FRESH, ctx.reading.state, "WatchCluster Weather FRESH");
    Test.assertEqualMessage("18°C", wcVal, "Metric temperature formatted from SI");
    Test.assertEqualMessage(Rez.Drawables.IcWxPartlyCloudyDay, wcIcon, "Multicolor condition icon");
    Test.assertMessage(wcTint == null, "Multicolor weather sprite uses null iconTint");
    Test.assertMessage(wcLabel == null, "Live weather has no source badge or WX label");

    // Switch to Garmin Weather with identical SI values -> identical TileReading with no source badge.
    var offlineCfg = ConfigLoader.parse({"wcUrl" => WcTestHelper.OFFLINE_URL, "s4" => TILE_WEATHER} as Dictionary<String, Object?>, slots);
    data.setFeedMask(offlineCfg.computeEffectiveFeedMask(slots));
    data.syncWatchClusterConfig(offlineCfg, "0.8.0", "fenix847mm", 2000, false, true, false, null);
    data.updateDeviceWeather("partly-cloudy-day", 18.0f, 3.333f, 0.50f, 0.20f, 1013.25f, 1950, 2000);

    TileRegistry.fillTileReading(TILE_WEATHER, ctx.reading, compactLeft, ctx);
    Test.assertEqualMessage(wcVal as String, ctx.reading.value, "Garmin Weather renders identical temperature");
    Test.assertEqualMessage(wcIcon as Lang.ResourceId, ctx.reading.iconId, "Garmin Weather renders identical icon");
    Test.assertMessage(ctx.reading.iconTint == null, "Garmin Weather keeps untinted multicolor sprite");
    Test.assertMessage(ctx.reading.label == null, "Garmin Weather renders zero source badge");

    // Offline unit change re-renders immediately from canonical SI without touching Storage or network.
    fmt.onDeviceSettingChanged(:temperatureUnits, System.UNIT_STATUTE);
    TileRegistry.fillTileReading(TILE_WEATHER, ctx.reading, bottomDial, ctx);
    Test.assertEqualMessage("64°F", ctx.reading.value, "Statute toggle converts 18C to 64F offline");

    // Null condition icon from Garmin Weather CONDITION_UNKNOWN falls back to cloudy sprite.
    data.updateDeviceWeather(
        OnDeviceReaders.mapGarminConditionToIcon(Weather.CONDITION_UNKNOWN, false),
        18.0f,
        null,
        null,
        null,
        null,
        1960,
        2000
    );
    TileRegistry.fillTileReading(TILE_WEATHER, ctx.reading, bottomDial, ctx);
    Test.assertEqualMessage(Rez.Drawables.IcWxCloudy, ctx.reading.iconId, "CONDITION_UNKNOWN reuses cloudy sprite");

    // Fallback identity rules: no label on UNAVAILABLE, "WX" on ERROR and UNAUTHORIZED, never multicolor icon.
    data.updateDeviceWeather(null, null, null, null, null, null, null, 2000);
    TileRegistry.fillTileReading(TILE_WEATHER, ctx.reading, topBanner, ctx);
    Test.assertEqualMessage(DATA_UNAVAILABLE, ctx.reading.state, "Unconfigured + null Garmin -> UNAVAILABLE");
    Test.assertMessage(ctx.reading.label == null, "UNAVAILABLE weather omits WX label");
    Test.assertMessage(ctx.reading.iconId == null && ctx.reading.iconTint == null, "UNAVAILABLE weather omits icon");

    data.setFeedMask(cfg.computeEffectiveFeedMask(slots));
    data.syncWatchClusterConfig(cfg, "0.8.0", "fenix847mm", 2100, false, true, false, null);
    WatchClusterStore.handleResponse(403, null, 2200, 48.208d, 16.374d, null);
    data.onBackgroundData(403, 2200, false, true, 2200);
    TileRegistry.fillTileReading(TILE_WEATHER, ctx.reading, topBanner, ctx);
    Test.assertEqualMessage(DATA_UNAUTHORIZED, ctx.reading.state, "403 + null Garmin -> UNAUTHORIZED");
    Test.assertEqualMessage("WX", ctx.reading.label, "UNAUTHORIZED weather shows WX label");
    Test.assertMessage(ctx.reading.iconId == null && ctx.reading.iconTint == null, "UNAUTHORIZED omits multicolor icon");

    var recoveredCfg = ConfigLoader.parse({
        "wcUrl" => "https://watch.bdgn.me/watch-api/v2/YAFace",
        "s4" => TILE_WEATHER,
    } as Dictionary<String, Object?>, slots);
    data.setFeedMask(recoveredCfg.computeEffectiveFeedMask(slots));
    data.syncWatchClusterConfig(recoveredCfg, "0.8.0", "fenix847mm", 2300, false, true, false, 2200);
    WcTestHelper.clearStorage();
    WatchClusterStore.handleResponse(503, null, 2400, 48.208d, 16.374d, null);
    data.onBackgroundData(503, 2400, false, true, 2400);
    TileRegistry.fillTileReading(TILE_WEATHER, ctx.reading, compactLeft, ctx);
    Test.assertEqualMessage(DATA_ERROR, ctx.reading.state, "503 with no cache + null Garmin -> ERROR");
    Test.assertEqualMessage("WX", ctx.reading.label, "ERROR weather shows WX label");
    Test.assertMessage(ctx.reading.iconId == null && ctx.reading.iconTint == null, "ERROR omits multicolor icon");

    WcTestHelper.clearStorage();
    return true;
}

(:test)
function testWatchClusterDailyTemperatureRange(logger as Test.Logger) as Boolean {
    WcTestHelper.clearStorage();
    var midnight = Time.today().value();
    var stamp = midnight - 60;
    var slots = SlotLayout.createSlots();
    var data = new DataLayer();
    var cfg = ConfigLoader.parse({"s4" => TILE_WEATHER} as Dictionary<String, Object?>, slots);
    data.setFeedMask(cfg.computeEffectiveFeedMask(slots));
    data.syncWatchClusterConfig(cfg, "0.8.0", "fenix847mm", stamp, false, true, true, null);
    var wx = {
        "status" => {"statusCode" => 1}, "temperature" => 0,
        "temperatureLow" => -4.5f, "temperatureHigh" => 6,
    } as Dictionary<String, Object?>;
    var payload = {"weather" => wx};
    WatchClusterStore.handleResponse(200, payload, stamp, null, null, null);
    data.onBackgroundData(200, stamp, false, true, stamp);
    Test.assertEqualMessage(-4.5f, data.weather.lowTempC, "WatchCluster low reaches the card");
    Test.assertEqualMessage(6.0f, data.weather.highTempC, "WatchCluster high reaches the card");

    data.refreshFreshness(midnight);
    Test.assertEqualMessage(DATA_FRESH, data.weather.state, "Current conditions remain fresh across midnight");
    Test.assertMessage(data.weather.lowTempC == null && data.weather.highTempC == null, "Hide yesterday's forecast");

    wx["temperatureLow"] = 8;
    WatchClusterStore.handleResponse(200, payload, midnight, null, null, null);
    data.onBackgroundData(200, midnight, false, true, midnight);
    Test.assertMessage(data.weather.lowTempC == null && data.weather.highTempC == null, "Reject inverted ranges");
    wx["temperatureLow"] = null;
    WatchClusterStore.handleResponse(200, payload, midnight, null, null, null);
    data.onBackgroundData(200, midnight, false, true, midnight);
    Test.assertMessage(data.weather.lowTempC == null && data.weather.highTempC == null, "Reject incomplete ranges");
    Test.assertEqualMessage(0.0f, data.weather.temperatureC, "Missing range does not hide a zero temperature");
    WcTestHelper.clearStorage();
    return true;
}

(:test)
function testWeatherOpenWeatherOmissionRangeAndPrecipIconRules(logger as Test.Logger) as Boolean {
    WcTestHelper.clearStorage();
    var slots = SlotLayout.createSlots();
    var cardBottom = slots[SlotLayout.SLOT_CARD_BOTTOM];
    var fmt = new UnitFormatter();
    fmt.onDeviceSettingChanged(:distanceUnits, System.UNIT_METRIC);

    var snap = new WeatherSnapshot();
    snap.state = DATA_FRESH;
    snap.source = WEATHER_SOURCE_WATCHCLUSTER;
    snap.weatherProvider = ConfigLoader.WP_NAME_APPLE_DARK_SKY;
    snap.temperatureC = 18.0f;
    snap.windSpeedMps = 3.333f;
    snap.precipProbability = 0.20f;

    // Auto wind units follow distance settings independently of the temperature.
    fmt.onDeviceSettingChanged(:temperatureUnits, System.UNIT_STATUTE);
    Test.assertEqualMessage("°F", fmt.formatTemperatureUnit(), "Fahrenheit suffix");
    Test.assertEqualMessage("km", fmt.formatWindSpeedUnit(true), "Metric wind uses km on the card");
    Test.assertEqualMessage("12", WeatherTile.formatWindValue(snap, fmt), "Metric wind value formatted");
    Test.assertEqualMessage("20", WeatherTile.formatPrecipValue(snap, fmt), "AppleDarkSky precip shown");

    // Offline unit toggle updates wind speed to statute mph cleanly.
    fmt.onDeviceSettingChanged(:distanceUnits, System.UNIT_STATUTE);
    Test.assertEqualMessage("7", WeatherTile.formatWindValue(snap, fmt), "Statute toggle converts 3.333 m/s to 7 mph offline");
    fmt.onDeviceSettingChanged(:temperatureUnits, System.UNIT_METRIC);
    Test.assertEqualMessage("°C", fmt.formatTemperatureUnit(), "Celsius suffix");
    Test.assertEqualMessage("mph", fmt.formatWindSpeedUnit(true), "Statute wind suffix");
    fmt.onDeviceSettingChanged(:distanceUnits, System.UNIT_METRIC);

    // AppleDarkSky with genuine 0.0 precip keeps "0".
    snap.precipProbability = 0.0f;
    Test.assertEqualMessage("0", WeatherTile.formatPrecipValue(snap, fmt), "AppleDarkSky 0% precip is shown");

    // 2. OpenWeather omits precipitation even when precipProbability is non-null.
    snap.weatherProvider = ConfigLoader.WP_NAME_OPEN_WEATHER;
    snap.precipProbability = 0.0f;
    Test.assertEqualMessage("12", WeatherTile.formatWindValue(snap, fmt), "OpenWeather keeps wind speed");
    Test.assertMessage(WeatherTile.formatPrecipValue(snap, fmt) == null, "OpenWeather omits precipitation probability");

    // Garmin Weather keeps precip (source != WATCHCLUSTER, weatherProvider == null).
    snap.source = WEATHER_SOURCE_GARMIN;
    snap.weatherProvider = null;
    snap.precipProbability = 0.25f;
    Test.assertEqualMessage("25", WeatherTile.formatPrecipValue(snap, fmt), "Garmin Weather shows precipitation probability");

    // 3. Explicit wind settings override device units.
    fmt.setWindUnit(UnitFormatter.WIND_UNIT_MPS);
    Test.assertEqualMessage("m/s", fmt.formatWindSpeedUnit(true), "Meters per second suffix");
    fmt.setWindUnit(UnitFormatter.WIND_UNIT_KN);
    Test.assertEqualMessage("kn", fmt.formatWindSpeedUnit(true), "Knots suffix");

    // 4. Daily temperature range bar fraction clamping & degenerate ranges.
    Test.assertMessage(Math.abs(WeatherTile.computeTempRangeFraction(11.0f, 11.0f, 22.0f) - 0.0f) < 0.001f, "At low -> 0.0");
    Test.assertMessage(Math.abs(WeatherTile.computeTempRangeFraction(5.0f, 11.0f, 22.0f) - 0.0f) < 0.001f, "Below low clamps to 0.0");
    Test.assertMessage(Math.abs(WeatherTile.computeTempRangeFraction(16.5f, 11.0f, 22.0f) - 0.5f) < 0.001f, "Mid -> 0.5");
    Test.assertMessage(Math.abs(WeatherTile.computeTempRangeFraction(22.0f, 11.0f, 22.0f) - 1.0f) < 0.001f, "At high -> 1.0");
    Test.assertMessage(Math.abs(WeatherTile.computeTempRangeFraction(30.0f, 11.0f, 22.0f) - 1.0f) < 0.001f, "Above high clamps to 1.0");
    Test.assertMessage(Math.abs(WeatherTile.computeTempRangeFraction(15.0f, 15.0f, 15.0f) - 0.5f) < 0.001f, "Equal low/high -> 0.5");
    Test.assertMessage(Math.abs(WeatherTile.computeTempRangeFraction(15.0f, 20.0f, 10.0f) - 0.5f) < 0.001f, "Inverted low/high -> 0.5");

    // 5. High/low is hidden when active weather service does not provide it (WatchCluster never borrows Garmin range).
    var data = new DataLayer();
    var cfg = ConfigLoader.parse({
        "wcUrl" => "https://ivan-b.com/watch-api/v2/YAFace",
        "s4" => TILE_WEATHER,
    } as Dictionary<String, Object?>, slots);
    data.setFeedMask(cfg.computeEffectiveFeedMask(slots));
    data.syncWatchClusterConfig(cfg, "0.8.0", "fenix847mm", 10000, false, true, true, null);
    data.updateDeviceWeather("partly-cloudy-day", 17.5f, 3.0f, 0.5f, 0.2f, 1013.0f, 9950, 10000);
    data.updateDeviceWeatherRange(11.0f, 22.0f, 10000);
    var wcPayload = {
        "ref-interval" => 15,
        "weather" => {
            "weatherProvider" => "AppleDarkSky",
            "icon" => "partly-cloudy-day",
            "temperature" => 18.0f,
            "windSpeed" => 3.333f,
            "precipProbability" => 0.20f,
            "status" => {"statusCode" => 1, "errorCode" => 0},
        },
    } as Dictionary<String, Object?>;
    WatchClusterStore.handleResponse(200, wcPayload, 10000, 48.208d, 16.374d, null);
    data.onBackgroundData(200, 10000, false, true, 10000);
    Test.assertEqualMessage(WEATHER_SOURCE_WATCHCLUSTER, data.weather.source, "WatchCluster active");
    Test.assertEqualMessage("20", WeatherTile.formatPrecipValue(data.weather, fmt), "Preserve precipitation through the cache");
    Test.assertMessage(
        data.weather.lowTempC == null && data.weather.highTempC == null,
        "WatchCluster omits high/low block rather than borrowing Garmin Weather range"
    );

    // Inverted range (low > high) is rejected cleanly.
    var offlineCfg = ConfigLoader.parse({"wcUrl" => WcTestHelper.OFFLINE_URL, "s4" => TILE_WEATHER} as Dictionary<String, Object?>, slots);
    data.setFeedMask(offlineCfg.computeEffectiveFeedMask(slots));
    data.syncWatchClusterConfig(offlineCfg, "0.8.0", "fenix847mm", 20000, false, true, false, null);
    data.updateDeviceWeather("clear-day", 19.0f, 2.0f, 0.4f, 0.1f, 1015.0f, null, 20000);
    data.updateDeviceWeatherRange(25.0f, 10.0f, 20000);
    Test.assertMessage(data.weather.lowTempC == null && data.weather.highTempC == null, "Inverted low > high rejected");

    // Garmin Weather active: shows valid high/low within 24h and omits when > 24h stale or missing.
    data.updateDeviceWeatherRange(12.0f, 24.0f, 20000);
    Test.assertEqualMessage(WEATHER_SOURCE_GARMIN, data.weather.source, "Garmin Weather active");
    Test.assertMessage(
        data.weather.lowTempC != null && Math.abs((data.weather.lowTempC as Float) - 12.0f) < 0.01f,
        "Garmin Weather exposes lowTempC when provided"
    );
    Test.assertMessage(
        data.weather.highTempC != null && Math.abs((data.weather.highTempC as Float) - 24.0f) < 0.01f,
        "Garmin Weather exposes highTempC when provided"
    );
    data.refreshFreshness(20000 + 86400);
    Test.assertMessage(data.weather.lowTempC == 12.0f && data.weather.highTempC == 24.0f,
        "Garmin daily range remains visible at exactly 24 hours");
    data.refreshFreshness(20000 + 86401);
    Test.assertMessage(data.weather.lowTempC == null && data.weather.highTempC == null,
        "Garmin daily range expires one second past 24 hours");

    // 6. Range color and missing readings.
    Test.assertEqualMessage(Colors.weatherWarm, WeatherTile.resolveTempHighColor(22.0f), "22C range high uses orange");
    Test.assertEqualMessage(Colors.weatherWarm, WeatherTile.resolveTempHighColor(30.0f), "30C threshold still uses orange");
    Test.assertEqualMessage(
        Colors.weatherHot,
        WeatherTile.resolveTempHighColor(30.1f),
        "Over 30C range high switches to red"
    );
    Test.assertEqualMessage(
        Colors.weatherHot,
        WeatherTile.resolveTempHighColor(35.0f),
        "35C extreme high uses red"
    );

    snap.windSpeedMps = null;
    Test.assertMessage(WeatherTile.formatWindValue(snap, fmt) == null, "Missing wind omitted");
    Test.assertEqualMessage("25", WeatherTile.formatPrecipValue(snap, fmt), "Remaining precip formatted");
    snap.source = WEATHER_SOURCE_WATCHCLUSTER;
    snap.weatherProvider = ConfigLoader.WP_NAME_OPEN_WEATHER;
    Test.assertMessage(
        WeatherTile.formatWindValue(snap, fmt) == null && WeatherTile.formatPrecipValue(snap, fmt) == null,
        "Both missing omits secondary row"
    );

    // 7. card_bottom clears bottom_dial r=48 mask on BOTH top icon (y < 323) and bottom row (x >= 272).
    var botLeftX = cardBottom.x + WeatherTile.COMPACT_CARD_LEFT_OFFSET;
    Test.assertMessage(botLeftX >= 272, "card_bottom secondary row clears bottom_dial r=48 disc");
    Test.assertMessage(
        cardBottom.y + WeatherTile.ICON_TOP_OFFSET + 24 <= slots[SlotLayout.SLOT_BOTTOM_DIAL].y,
        "card_bottom 30x24 condition icon sits completely above bottom_dial mask (y <= 323)"
    );

    WcTestHelper.clearStorage();
    return true;
}

(:test)
function testWeatherTileEagerIconLoadingAndFourArchetypeRendering(logger as Test.Logger) as Boolean {
    WcTestHelper.clearStorage();

    var slots = SlotLayout.createSlots();
    var top = SlotLayout.createTopCard(TILE_WEATHER);
    slots[SlotLayout.SLOT_CARD_TOP] = top;
    var icons = new IconBank();

    // Eager load on bind, deduplicate across identical archetypes, and release completely on unbind.
    var wideOnly = [
        TILE_EMPTY, TILE_EMPTY, TILE_EMPTY, TILE_EMPTY, TILE_WEATHER,
        TILE_EMPTY, TILE_EMPTY, TILE_EMPTY, TILE_EMPTY,
    ] as Array<TileId>;
    icons.sync(TileRegistry.collectActiveIconIds(wideOnly, slots));
    Test.assertEqualMessage(14, icons.count(), "Binding Weather to card_top loads all conditions and metric icons eagerly");
    Test.assertMessage(icons.get(Rez.Drawables.IcWxLgCloudy) != null, "Hero cloudy sprite loaded");
    Test.assertMessage(icons.get(Rez.Drawables.IcWxCloudy) == null, "Compact cloudy sprite not loaded when WideCard-only");
    Test.assertMessage(icons.get(Rez.Drawables.IcTemp) != null, "Thermometer loaded");
    Test.assertMessage(icons.get(Rez.Drawables.IcTempOutline) != null, "Thermometer outline loaded");
    Test.assertMessage(icons.get(Rez.Drawables.IcWind) != null, "Wind icon loaded");
    Test.assertMessage(icons.get(Rez.Drawables.IcPrecip) != null, "Precip sprite loaded");

    var cardBottomOnly = [
        TILE_EMPTY, TILE_EMPTY, TILE_EMPTY, TILE_EMPTY, TILE_EMPTY,
        TILE_EMPTY, TILE_EMPTY, TILE_WEATHER, TILE_EMPTY,
    ] as Array<TileId>;
    icons.sync(TileRegistry.collectActiveIconIds(cardBottomOnly, slots));
    Test.assertEqualMessage(14, icons.count(), "card_bottom Weather loads compact conditions and metric icons");
    Test.assertMessage(icons.get(Rez.Drawables.IcWxCloudy) != null, "card_bottom loads compact 30x24 cloudy sprite");
    Test.assertMessage(icons.get(Rez.Drawables.IcWxLgCloudy) == null, "card_bottom omits hero sprite");

    var wideAndBanner = [
        TILE_WEATHER, TILE_EMPTY, TILE_EMPTY, TILE_EMPTY, TILE_WEATHER,
        TILE_EMPTY, TILE_EMPTY, TILE_EMPTY, TILE_EMPTY,
    ] as Array<TileId>;
    icons.sync(TileRegistry.collectActiveIconIds(wideAndBanner, slots));
    Test.assertEqualMessage(24, icons.count(), "Banner and card_top load both condition sizes and one set of metric icons");

    var bannerOnly = [
        TILE_WEATHER, TILE_EMPTY, TILE_EMPTY, TILE_EMPTY, TILE_EMPTY,
        TILE_EMPTY, TILE_EMPTY, TILE_EMPTY, TILE_EMPTY,
    ] as Array<TileId>;
    icons.sync(TileRegistry.collectActiveIconIds(bannerOnly, slots));
    Test.assertEqualMessage(10, icons.count(), "Banner-only Weather drops WideCard sprites and keeps 10 compact icons");
    Test.assertMessage(icons.get(Rez.Drawables.IcWxLgCloudy) == null, "Hero sprite released when WideCard unbound");
    Test.assertMessage(icons.get(Rez.Drawables.IcWind) == null, "Wind icon released when WideCard unbound");
    Test.assertMessage(icons.get(Rez.Drawables.IcTempOutline) == null, "Thermometer outline released when WideCard unbound");
    Test.assertMessage(icons.get(Rez.Drawables.IcWxCloudy) != null, "Compact cloudy sprite loaded for Banner");

    var noneBound = [
        TILE_EMPTY, TILE_EMPTY, TILE_EMPTY, TILE_EMPTY, TILE_EMPTY,
        TILE_EMPTY, TILE_EMPTY, TILE_EMPTY, TILE_EMPTY,
    ] as Array<TileId>;
    icons.sync(TileRegistry.collectActiveIconIds(noneBound, slots));
    Test.assertEqualMessage(0, icons.count(), "Unbinding Weather releases all weather sprites");

    // Reload both WideCard + compact sets to verify dimensions and smoke-render across all 4 archetypes.
    icons.sync(TileRegistry.collectActiveIconIds(wideAndBanner, slots));
    var fonts = new FontBank();
    fonts.load();
    var data = new DataLayer();
    var fmt = new UnitFormatter();
    var ctx = new DrawContext(data, fmt, fonts, icons);

    var bufRef = Graphics.createBufferedBitmap({:width => Geometry.SCREEN_SIZE, :height => Geometry.SCREEN_SIZE});
    var buf = bufRef.get() as Graphics.BufferedBitmap;
    var dc = buf.getDc();

    var heroCloudyRef = icons.get(Rez.Drawables.IcWxLgCloudy) as Graphics.BitmapReference;
    var compactCloudyRef = icons.get(Rez.Drawables.IcWxCloudy) as Graphics.BitmapReference;
    var tempRef = icons.get(Rez.Drawables.IcTemp) as Graphics.BitmapReference;
    var windRef = icons.get(Rez.Drawables.IcWind) as Graphics.BitmapReference;
    var precipRef = icons.get(Rez.Drawables.IcPrecip) as Graphics.BitmapReference;
    Test.assertEqualMessage(WeatherTile.HERO_ICON_WIDTH, heroCloudyRef.getWidth(), "Hero fits reserved width");
    Test.assertEqualMessage(61, heroCloudyRef.getHeight(), "Hero weather condition sprite height");
    Test.assertEqualMessage(30, compactCloudyRef.getWidth(), "Compact weather condition sprite width is 30px");
    Test.assertEqualMessage(24, compactCloudyRef.getHeight(), "Compact weather condition sprite height is 24px");
    Test.assertEqualMessage(WeatherTile.METRIC_ICON_WIDTH, windRef.getWidth(), "Narrow wind icon");
    Test.assertEqualMessage(windRef.getWidth(), tempRef.getWidth(), "Temperature and wind digits align");
    Test.assertEqualMessage(10, precipRef.getWidth(), "Narrow precipitation icon");

    var tight = fonts.valTight as Graphics.FontReference;
    var md = fonts.valMd as Graphics.FontReference;
    var sm = fonts.uiSm as Graphics.FontReference;
    var gaps = 2 * WeatherTile.VALUE_GAP;
    var precipW = precipRef.getWidth() + gaps + dc.getTextWidthInPixels("%", sm);
    Test.assertMessage(precipW + dc.getTextWidthInPixels("20", md) <= WeatherTile.PRECIP_WIDTH, "Two digits and % fit");
    Test.assertMessage(precipW + dc.getTextWidthInPixels("100", tight) <= WeatherTile.PRECIP_100_WIDTH, "100% fits");
    // card_top: full-size readings centred between the condition and the right column.
    var anchor = WeatherTile.topCardAnchor(top);
    Test.assertEqualMessage(Geometry.WEATHER_CARD_X, anchor, "card_top measures from its nominal edge");
    var right = top.x + top.w;
    var heroRight = anchor + WeatherTile.HERO_INSET + WeatherTile.HERO_ICON_WIDTH;
    var rangeEdge = right - WeatherTile.rangeBarWidth(dc, sm, "5°", "7°");
    Test.assertEqualMessage(right - WeatherTile.RANGE_BAR_TARGET_RIGHT_SPAN, rangeEdge, "A short range keeps its usual span");
    var calmPrecipW = WeatherTile.metricWidth(dc, fonts, "0", "%");
    var calmCol = WeatherTile.precipColumnWidth("0", calmPrecipW);
    var room = rangeEdge - WeatherTile.metricWidth(dc, fonts, "7", "°C");
    var windRoom = right - calmCol + (calmCol - calmPrecipW) / 2 - WeatherTile.metricWidth(dc, fonts, "8", "km");
    room = (windRoom < room) ? windRoom : room;
    Test.assertEqualMessage(0, WeatherTile.topCardGrow(anchor, room), "Single digits leave the card in place");
    var left = WeatherTile.topCardMetricX(anchor, room);
    var gapLeft = left - heroRight;
    var gapRight = room - left;
    Test.assertMessage(gapLeft >= WeatherTile.TOP_MIN_GAP, "Single digits keep the minimum gap after the condition");
    Test.assertMessage(gapRight - gapLeft >= 0 && gapRight - gapLeft <= 1, "Single digits sit centred");

    // Below zero the minus moves into the icon slot, so temperature and wind digits stay aligned.
    Test.assertEqualMessage(-1, WeatherTile.temperatureSign("-25"), "Negative reading uses the minus sign");
    Test.assertEqualMessage("25", WeatherTile.unsignedTemperature("-25"), "Digits drop the minus");
    Test.assertEqualMessage(1, WeatherTile.temperatureSign("7"), "Positive reading uses the plus sign");
    Test.assertEqualMessage("7", WeatherTile.unsignedTemperature("7"), "Positive digits unchanged");
    Test.assertEqualMessage(0, WeatherTile.temperatureSign("0"), "Zero keeps the thermometer");

    // Two-digit frost: the range keeps its degree signs, and the card grows to keep both gaps.
    var frostRange = WeatherTile.rangeBarWidth(dc, sm, "-31°", "-19°");
    Test.assertMessage(frostRange > WeatherTile.RANGE_BAR_TARGET_RIGHT_SPAN, "A wide range widens instead of dropping degree signs");
    Test.assertMessage(dc.getTextWidthInPixels("-31°", sm) + WeatherTile.RANGE_LABEL_GAP + dc.getTextWidthInPixels("-19°", sm)
        < frostRange, "Range labels keep their gap");
    room = right - frostRange - WeatherTile.metricWidth(dc, fonts, "25", "°C");
    var grow = WeatherTile.topCardGrow(anchor, room);
    Test.assertMessage(grow > 0 && grow < SlotLayout.WEATHER_CARD_GROW, "Two-digit frost grows the card a little");
    left = WeatherTile.topCardMetricX(anchor, room);
    Test.assertEqualMessage(heroRight - grow + WeatherTile.TOP_MIN_GAP, left, "Grown card keeps the gap after the condition");
    Test.assertEqualMessage(WeatherTile.TOP_MIN_GAP, room - left, "Grown card keeps the gap before the range");

    // 125 mph beside 100%: growth stops at the clip, the gaps shrink, the digits stay full size.
    var stormPrecipW = WeatherTile.metricWidth(dc, fonts, "100", "%");
    var stormCol = WeatherTile.precipColumnWidth("100", stormPrecipW);
    Test.assertMessage(stormCol >= stormPrecipW, "100% in valMd fits its column");
    room = right - stormCol + (stormCol - stormPrecipW) / 2 - WeatherTile.metricWidth(dc, fonts, "125", "mph");
    Test.assertEqualMessage(SlotLayout.WEATHER_CARD_GROW, WeatherTile.topCardGrow(anchor, room), "Growth stops at the clip");
    left = WeatherTile.topCardMetricX(anchor, room);
    Test.assertMessage(left > heroRight - SlotLayout.WEATHER_CARD_GROW && left < room, "125 mph still clears the condition");
    Test.assertEqualMessage(top.x, anchor - SlotLayout.WEATHER_CARD_GROW, "Full growth reaches the clip edge");
    // A three-digit compact_left value ends about 28px left of the screen center and is drawn after card_top.
    Test.assertMessage(anchor + WeatherTile.HERO_INSET - SlotLayout.WEATHER_CARD_GROW >= Geometry.SCREEN_CX - 23,
        "Full growth keeps the condition clear of a three-digit compact_left value");

    // card_bottom keeps its fixed offset and narrows fonts when needed.
    var bottomCard = slots[SlotLayout.SLOT_CARD_BOTTOM];
    var rowW = bottomCard.w - WeatherTile.COMPACT_CARD_LEFT_OFFSET;
    var tempW = tempRef.getWidth() + gaps + dc.getTextWidthInPixels("104", tight) + dc.getTextWidthInPixels("°F", sm);
    Test.assertMessage(tempW + WeatherTile.COLUMN_GAP + WeatherTile.RANGE_BAR_TARGET_RIGHT_SPAN <= rowW,
        "Three-digit temperature fits beside the daily range");
    var windW = windRef.getWidth() + gaps + dc.getTextWidthInPixels("mph", sm) + WeatherTile.COLUMN_GAP;
    Test.assertMessage(windW + dc.getTextWidthInPixels("12", md) + WeatherTile.PRECIP_WIDTH <= rowW, "12 mph and 20% fit");
    Test.assertMessage(windW + dc.getTextWidthInPixels("24", tight) + WeatherTile.PRECIP_100_WIDTH <= rowW, "24 mph and 100% fit");
    Test.assertMessage(windW + dc.getTextWidthInPixels("125", sm) + WeatherTile.PRECIP_100_WIDTH <= rowW, "125 mph and 100% fit");
    var cards = [top, bottomCard] as Array<SlotDef>;

    var targetSlots = [
        slots[SlotLayout.SLOT_TOP_BANNER],
        slots[SlotLayout.SLOT_SUB_CLOCK],
        slots[SlotLayout.SLOT_CARD_TOP],
        slots[SlotLayout.SLOT_COMPACT_LEFT],
        slots[SlotLayout.SLOT_COMPACT_RIGHT],
        slots[SlotLayout.SLOT_CARD_BOTTOM],
        slots[SlotLayout.SLOT_BOTTOM_DIAL],
    ] as Array<SlotDef>;

    var conditions = [
        ["clear-day", Rez.Drawables.IcWxLgClearDay, Rez.Drawables.IcWxClearDay],
        ["clear-night", Rez.Drawables.IcWxLgClearNight, Rez.Drawables.IcWxClearNight],
        ["cloudy", Rez.Drawables.IcWxLgCloudy, Rez.Drawables.IcWxCloudy],
        ["fog", Rez.Drawables.IcWxLgFog, Rez.Drawables.IcWxFog],
        ["partly-cloudy-day", Rez.Drawables.IcWxLgPartlyCloudyDay, Rez.Drawables.IcWxPartlyCloudyDay],
        ["partly-cloudy-night", Rez.Drawables.IcWxLgPartlyCloudyNight, Rez.Drawables.IcWxPartlyCloudyNight],
        ["rain", Rez.Drawables.IcWxLgRain, Rez.Drawables.IcWxRain],
        ["snow", Rez.Drawables.IcWxLgSnow, Rez.Drawables.IcWxSnow],
        ["sleet", Rez.Drawables.IcWxLgSleet, Rez.Drawables.IcWxSleet],
        ["wind", Rez.Drawables.IcWxLgWind, Rez.Drawables.IcWxWind],
        [null, Rez.Drawables.IcWxLgCloudy, Rez.Drawables.IcWxCloudy],
        ["tornado", Rez.Drawables.IcWxLgCloudy, Rez.Drawables.IcWxCloudy],
    ] as Array<[String?, Lang.ResourceId, Lang.ResourceId]>;
    fmt.onDeviceSettingChanged(:temperatureUnits, System.UNIT_METRIC);
    fmt.onDeviceSettingChanged(:distanceUnits, System.UNIT_METRIC);
    for (var i = 0; i < conditions.size(); i++) {
        var condition = conditions[i];
        data.updateDeviceWeather(condition[0], 18.0f, 3.333f, 0.55f, 0.20f, 1013.0f, 5000, 5000);
        for (var c = 0; c < cards.size(); c++) {
            var output = new TileDrawRecorder(dc);
            TileRegistry.drawSlot(TILE_WEATHER, output, cards[c], ctx);
            var expectedIcon = icons.get(c == 0 ? condition[1] : condition[2]);
            Test.assertMessage(expectedIcon != null && output.bitmaps.indexOf(expectedIcon) != -1,
                "Draw the matching condition at the correct size for each card");
            Test.assertMessage(output.texts.indexOf("18") != -1 && output.texts.indexOf("°C") != -1, "Show 18°C");
            Test.assertMessage(output.texts.indexOf("12") != -1 && output.texts.indexOf("km") != -1, "Show 12 km/h");
            Test.assertMessage(output.texts.indexOf("20") != -1 && output.texts.indexOf("%") != -1, "Show 20% precipitation");
        }

        // Smoke-render with the optional range on all four archetypes.
        data.updateDeviceWeatherRange(11.0f, 22.0f, 5000);
        for (var s = 0; s < targetSlots.size(); s++) {
            TileRegistry.drawSlot(TILE_WEATHER, dc, targetSlots[s], ctx);
        }
    }

    // card_top draws the sign in place of the thermometer, and keeps the thermometer at zero.
    var cardTop = cards[0];
    data.updateDeviceWeather("snow", -12.0f, 5.0f, 0.55f, 0.60f, 1013.0f, 5000, 5000);
    var frost = new TileDrawRecorder(dc);
    TileRegistry.drawSlot(TILE_WEATHER, frost, cardTop, ctx);
    Test.assertMessage(frost.texts.indexOf("12") != -1 && frost.texts.indexOf("-12") == -1, "Frost digits drop the minus");
    Test.assertMessage(frost.hasFill(WeatherTile.METRIC_ICON_WIDTH, 2, Colors.weatherCold), "Frost draws a blue minus");
    Test.assertMessage(frost.tintOf(tempRef) == null, "Frost replaces the thermometer");
    data.updateDeviceWeather("cloudy", 7.0f, 2.2f, 0.55f, 0.0f, 1013.0f, 5000, 5000);
    var mild = new TileDrawRecorder(dc);
    TileRegistry.drawSlot(TILE_WEATHER, mild, cardTop, ctx);
    Test.assertMessage(mild.hasFill(WeatherTile.METRIC_ICON_WIDTH, 2, Colors.weatherThermometer)
        && mild.hasFill(2, WeatherTile.METRIC_ICON_WIDTH, Colors.weatherThermometer), "Above zero draws an orange plus");
    data.updateDeviceWeather("cloudy", 0.2f, 2.2f, 0.55f, 0.0f, 1013.0f, 5000, 5000);
    var zero = new TileDrawRecorder(dc);
    TileRegistry.drawSlot(TILE_WEATHER, zero, cardTop, ctx);
    Test.assertMessage(zero.tintOf(tempRef) == Colors.weatherThermometer
        && !zero.hasFill(WeatherTile.METRIC_ICON_WIDTH, 2, Colors.weatherThermometer), "Zero keeps the thermometer without a sign");
    var bottomFrost = new TileDrawRecorder(dc);
    data.updateDeviceWeather("snow", -12.0f, 5.0f, 0.55f, 0.60f, 1013.0f, 5000, 5000);
    TileRegistry.drawSlot(TILE_WEATHER, bottomFrost, cards[1], ctx);
    Test.assertMessage(bottomFrost.texts.indexOf("-12") != -1 && bottomFrost.tintOf(tempRef) == Colors.weatherThermometer,
        "card_bottom keeps the thermometer and minus");

    try {
        Colors.weatherCold = 0x110000;
        Colors.weatherWarm = 0x220000;
        Colors.weatherThermometer = 0x0099FF;
        Colors.weatherWind = 0x00FF00;
        Colors.weatherRain = 0x0000FF;
        Colors.weatherMarker = 0xFFFF00;
        Colors.weatherMarkerHalo = 0xFF00FF;
        data.updateDeviceWeather("cloudy", 0.0f, 2.2f, 0.55f, 0.2f, 1013.0f, 5000, 5000);
        data.updateDeviceWeatherRange(-5.0f, 8.0f, 5000);
        var weather = new TileDrawRecorder(dc);
        TileRegistry.drawSlot(TILE_WEATHER, weather, cardTop, ctx);
        Test.assertMessage(weather.bitmaps.indexOf(heroCloudyRef) != -1, "Keep the condition picture untinted");
        Test.assertEqualMessage(0x0099FF, weather.tintOf(tempRef), "Tint the thermometer");
        Test.assertEqualMessage(0x4CB7FF, weather.tintOf(icons.get(Rez.Drawables.IcTempOutline)), "Mix 30% white into the outline");
        Test.assertEqualMessage(0x00FF00, weather.tintOf(windRef), "Tint the wind");
        Test.assertEqualMessage(0x0000FF, weather.tintOf(precipRef), "Tint the rain");
        Test.assertEqualMessage(0x110000, weather.textColor("-5°"), "Color the low");
        Test.assertEqualMessage(0x220000, weather.textColor("8°"), "Color the high");
        Test.assertEqualMessage(0xFF00FF, weather.circleColors[0], "Draw the halo behind the marker");
        Test.assertEqualMessage(0xFFFF00, weather.circleColors[1], "Color the marker");
    } finally {
        ColorSchemes.apply(0);
    }

    // Start with 125 mph beside 100% to exercise the narrower fonts.
    fmt.setWindUnit(UnitFormatter.WIND_UNIT_MPH);
    data.updateDeviceWeather("rain", 18.0f, 55.88f, 0.85f, 1.0f, 1008.0f, 5000, 5000);
    data.updateDeviceWeatherRange(11.0f, 22.0f, 5000);
    TileRegistry.drawSlot(TILE_WEATHER, dc, slots[SlotLayout.SLOT_CARD_TOP], ctx);
    TileRegistry.drawSlot(TILE_WEATHER, dc, slots[SlotLayout.SLOT_CARD_BOTTOM], ctx);

    fmt.setWindUnit(UnitFormatter.WIND_UNIT_MPS);
    TileRegistry.drawSlot(TILE_WEATHER, dc, slots[SlotLayout.SLOT_CARD_TOP], ctx);
    TileRegistry.drawSlot(TILE_WEATHER, dc, slots[SlotLayout.SLOT_CARD_BOTTOM], ctx);

    fmt.setWindUnit(UnitFormatter.WIND_UNIT_KN);
    TileRegistry.drawSlot(TILE_WEATHER, dc, slots[SlotLayout.SLOT_CARD_TOP], ctx);
    TileRegistry.drawSlot(TILE_WEATHER, dc, slots[SlotLayout.SLOT_CARD_BOTTOM], ctx);

    fmt.setWindUnit(UnitFormatter.WIND_UNIT_AUTO);
    fmt.onDeviceSettingChanged(:temperatureUnits, System.UNIT_STATUTE);
    fmt.onDeviceSettingChanged(:distanceUnits, System.UNIT_STATUTE);
    data.updateDeviceWeather("rain", 40.0f, 6.705f, 0.85f, 1.0f, 1008.0f, 5000, 5000);
    data.updateDeviceWeatherRange(30.0f, 42.2f, 5000);
    TileRegistry.drawSlot(TILE_WEATHER, dc, slots[SlotLayout.SLOT_CARD_TOP], ctx);
    TileRegistry.drawSlot(TILE_WEATHER, dc, slots[SlotLayout.SLOT_CARD_BOTTOM], ctx);
    fmt.onDeviceSettingChanged(:temperatureUnits, System.UNIT_METRIC);
    fmt.onDeviceSettingChanged(:distanceUnits, System.UNIT_METRIC);

    // Missing range: wind stays aligned under temperature, while lone precipitation centers.
    data.updateDeviceWeather("rain", 8.0f, 5.5f, null, null, null, 5000, 5000);
    TileRegistry.drawSlot(TILE_WEATHER, dc, slots[SlotLayout.SLOT_CARD_TOP], ctx);
    data.updateDeviceWeather("rain", 12.0f, null, null, 0.65f, null, 5000, 5000);
    TileRegistry.drawSlot(TILE_WEATHER, dc, slots[SlotLayout.SLOT_CARD_TOP], ctx);
    data.updateDeviceWeather("clear-day", -12.0f, null, null, null, null, 5000, 5000);
    TileRegistry.drawSlot(TILE_WEATHER, dc, slots[SlotLayout.SLOT_CARD_TOP], ctx);

    // Smoke-render UNAVAILABLE and UNAUTHORIZED across all four archetypes.
    data.updateDeviceWeather(null, null, null, null, null, null, null, 5000);
    for (var s = 0; s < targetSlots.size(); s++) {
        TileRegistry.drawSlot(TILE_WEATHER, dc, targetSlots[s], ctx);
    }
    Test.assertMessage(top.x == Geometry.WEATHER_CARD_X - SlotLayout.WEATHER_CARD_GROW && top.x + top.w == right,
        "The card_top fallback restores the slot it narrows");
    var cfg = ConfigLoader.parse({
        "wcUrl" => "https://ivan-b.com/watch-api/v2/YAFace",
        "s4" => TILE_WEATHER,
    } as Dictionary<String, Object?>, slots);
    data.setFeedMask(cfg.computeEffectiveFeedMask(slots));
    data.syncWatchClusterConfig(cfg, "0.8.0", "fenix847mm", 5100, false, true, true, null);
    WatchClusterStore.handleResponse(403, null, 5200, 48.208d, 16.374d, null);
    data.onBackgroundData(403, 5200, false, true, 5200);
    for (var s = 0; s < targetSlots.size(); s++) {
        TileRegistry.drawSlot(TILE_WEATHER, dc, targetSlots[s], ctx);
    }

    WcTestHelper.clearStorage();
    return true;
}

(:test)
function testWeatherBannerAndCompactRowAddRangeAndPrecipitation(logger as Test.Logger) as Boolean {
    var bound = new SlotBindings();
    var data = new DataLayer();
    var fonts = new FontBank();
    fonts.load();
    var icons = new IconBank();
    var fmt = new UnitFormatter();
    var ctx = new DrawContext(data, fmt, fonts, icons);
    var w = data.weather;
    w.state = DATA_FRESH;
    w.source = WEATHER_SOURCE_WATCHCLUSTER;
    w.weatherProvider = ConfigLoader.WP_NAME_APPLE_DARK_SKY;
    w.icon = "rain";
    w.temperatureC = 7.0f;
    w.lowTempC = 5.0f;
    w.highTempC = 11.0f;
    w.precipProbability = 0.2f;
    var lowText = fmt.formatShortTemperature(5.0f);
    var highText = fmt.formatShortTemperature(11.0f);

    bound.bind([
        TILE_WEATHER, TILE_WEATHER, TILE_EMPTY, TILE_EMPTY, TILE_EMPTY,
        TILE_WEATHER, TILE_WEATHER, TILE_EMPTY, TILE_EMPTY,
    ] as Array<TileId>, ctx);
    bound.syncIcons(ctx);
    var banner = bound.slots[SlotLayout.SLOT_TOP_BANNER];
    var subClock = bound.slots[SlotLayout.SLOT_SUB_CLOCK];
    var row = bound.slots[SlotLayout.SLOT_COMPACT_RIGHT];
    Test.assertMessage(icons.get(Rez.Drawables.IcPrecip) != null, "compact_right loads the umbrella");
    Test.assertMessage(icons.get(Rez.Drawables.IcTemp) == null && icons.get(Rez.Drawables.IcWind) == null,
        "Only Weather cards need the thermometer and wind icons");

    var bufRef = Graphics.createBufferedBitmap({:width => Geometry.SCREEN_SIZE, :height => Geometry.SCREEN_SIZE});
    var dc = (bufRef.get() as Graphics.BufferedBitmap).getDc();

    var output = new TileDrawRecorder(dc);
    TileRegistry.drawSlot(TILE_WEATHER, output, banner, ctx);
    Test.assertMessage(output.texts.indexOf(fmt.formatTemperatureValue(7.0f)) != -1, "top_banner shows the temperature");
    Test.assertMessage(output.texts.indexOf(lowText) != -1 && output.texts.indexOf(highText) != -1,
        "top_banner has room for the day's range");

    // A long reading leaves no room for the range in the narrower sub_clock.
    w.temperatureC = -17.0f;
    output = new TileDrawRecorder(dc);
    TileRegistry.drawSlot(TILE_WEATHER, output, subClock, ctx);
    Test.assertMessage(output.texts.indexOf(fmt.formatTemperatureValue(-17.0f)) != -1, "sub_clock shows the temperature");
    Test.assertEqualMessage(-1, output.texts.indexOf(lowText), "sub_clock drops the range it cannot fit");
    w.temperatureC = 7.0f;

    output = new TileDrawRecorder(dc);
    TileRegistry.drawSlot(TILE_WEATHER, output, row, ctx);
    Test.assertMessage(output.texts.indexOf(fmt.formatShortTemperature(7.0f)) != -1, "compact_right shows the temperature");
    Test.assertMessage(output.texts.indexOf(fmt.formatPrecipPercentValue(0.2f)) != -1, "Precipitation goes at the right");
    Test.assertMessage(output.texts.indexOf(lowText) != -1 && output.texts.indexOf(highText) != -1,
        "The range goes under the temperature");
    var precipX = output.textXs[output.texts.indexOf(fmt.formatPrecipPercentValue(0.2f))];
    var tempX = output.textXs[output.texts.indexOf(fmt.formatShortTemperature(7.0f))];
    var lowIdx = output.texts.indexOf(lowText);
    Test.assertMessage(output.textYs[lowIdx] - output.textYs[output.texts.indexOf(fmt.formatShortTemperature(7.0f))] >= 24,
        "The range sits well below the temperature");
    Test.assertEqualMessage(tempX, output.textXs[lowIdx], "The range starts under the temperature digits");
    Test.assertMessage(output.textYs[lowIdx] + 7 <= row.y + row.h, "The range stays inside the slot");
    Test.assertMessage(precipX > tempX && precipX < row.x + row.w, "Precipitation is right of the temperature");
    Test.assertEqualMessage(Colors.weatherRain, output.tintOf(icons.get(Rez.Drawables.IcPrecip)), "Tint the umbrella");

    bound.bind([
        TILE_WEATHER, TILE_WEATHER, TILE_EMPTY, TILE_EMPTY, TILE_EMPTY,
        TILE_WEATHER, TILE_STEPS, TILE_EMPTY, TILE_EMPTY,
    ] as Array<TileId>, ctx);
    bound.syncIcons(ctx);
    Test.assertMessage(icons.get(Rez.Drawables.IcPrecip) == null, "Banners and compact_left need no umbrella");
    Test.assertMessage(icons.get(Rez.Drawables.IcWxRain) != null, "Other Weather Slots keep their conditions");
    return true;
}
