import Toybox.Application.Properties;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Test;

(:test)
function testColorSchemeSetting(logger as Test.Logger) as Boolean {
    var slots = SlotLayout.createSlots();
    var raw = {} as Dictionary<String, Object?>;
    Test.assertEqual(0, ConfigLoader.parse(raw, slots).scheme);
    var cases = [[1, 1], [" 1 ", 1], [99, 99], [null, 0], ["1x", 0], [1.5, 0], [true, 0]] as Array<[Object?, Number]>;
    for (var i = 0; i < cases.size(); i++) {
        raw["scheme"] = cases[i][0];
        Test.assertEqual(cases[i][1], ConfigLoader.parse(raw, slots).scheme);
    }
    return true;
}

(:test)
function testConfigLoaderReadsSavedSettingsWithoutRewriting(logger as Test.Logger) as Boolean {
    // All non-default values, so dropping a property read cannot look like success.
    var settings = [
        ["scheme", 99], ["wcUrl", "https://example.invalid/watch"], ["wcWp", 1],
        ["wClk", 17], ["wUnit", 3], ["fxBc", " chf "], ["fxTc", "gbp"],
        ["s0", 8], ["s1", 0], ["s2", 7], ["s3", 9], ["s4", 6],
        ["s5", 5], ["s6", 3], ["s7", 1], ["s8", 2],
    ] as Array<[String, Properties.ValueType]>;
    var previous = [] as Array<Properties.ValueType>;
    try {
        for (var i = 0; i < settings.size(); i++) {
            previous.add(Properties.getValue(settings[i][0]));
            Properties.setValue(settings[i][0], settings[i][1]);
        }
        var loaded = ConfigLoader.load(SlotLayout.createSlots());
        Test.assertEqualMessage(99, loaded.scheme, "Leave unknown scheme IDs for the lookup");
        Test.assertEqualMessage("https://example.invalid/watch", loaded.wcUrl, "Use the custom server");
        Test.assertEqualMessage("OpenWeather", loaded.wcWpName, "Use the saved provider");
        Test.assertEqualMessage("VIE", loaded.wClkCode, "Use the saved city");
        Test.assertEqualMessage(UnitFormatter.WIND_UNIT_MPS, loaded.windUnit, "Use the saved wind override");
        Test.assertEqualMessage("CHF", loaded.fxBc, "Normalize the base currency");
        Test.assertEqualMessage("GBP", loaded.fxTc, "Normalize the quote currency");
        var expected = [
            TILE_FX, TILE_EMPTY, TILE_STEPS, TILE_SUN_EVENT, TILE_HEART_RATE,
            TILE_WEATHER, TILE_BODY_BATTERY, TILE_LOCATION, TILE_WORLD_CLOCK,
        ] as Array<TileId>;
        Test.assertEqualMessage(expected.size(), loaded.bindings.size(), "Load all saved bindings");
        for (var i = 0; i < expected.size(); i++) {
            Test.assertEqualMessage(expected[i], loaded.bindings[i], "Saved binding for s" + i);
        }
        for (var i = 0; i < settings.size(); i++) {
            var key = settings[i][0];
            Test.assertMessage(settings[i][1].equals(Properties.getValue(key)), "Do not rewrite " + key);
        }
    } finally {
        for (var i = 0; i < previous.size(); i++) {
            Properties.setValue(settings[i][0], previous[i]);
        }
    }
    return true;
}

(:test)
function testConfigLoaderDefaultsForMissingProperties(logger as Test.Logger) as Boolean {
    var slots = SlotLayout.createSlots();
    var expectedDefaults = [
        TILE_LOCATION,
        TILE_WORLD_CLOCK,
        TILE_BODY_BATTERY,
        TILE_STRESS,
        TILE_WEATHER,
        TILE_HEART_RATE,
        TILE_STEPS,
        TILE_FX,
        TILE_SUN_EVENT,
    ] as Array<TileId>;

    // Empty raw map recovers every Slot default, default wcUrl, default wClk/wcWp, and unconfigured FX.
    var fromEmpty = ConfigLoader.parse({} as Dictionary<String, Object?>, slots);
    Test.assertEqualMessage("https://watch.ivan-b.com/watch-api/v2/YAFace", fromEmpty.wcUrl, "Missing wcUrl resolves to default URL");
    Test.assertMessage(fromEmpty.isWatchClusterConfigured(), "WatchCluster works without any setup");
    Test.assertEqualMessage(0, fromEmpty.wcWp, "Missing wcWp falls back to 0");
    Test.assertEqualMessage("AppleDarkSky", fromEmpty.wcWpName, "Default wcWpName must be AppleDarkSky");
    Test.assertEqualMessage(UnitFormatter.WIND_UNIT_AUTO, fromEmpty.windUnit, "Missing wUnit falls back to 0 (Auto)");
    Test.assertEqualMessage(0, fromEmpty.wClkId, "Missing wClk falls back to 0");
    Test.assertEqualMessage("NYC", fromEmpty.wClkCode, "Missing wClk resolves to NYC");
    Test.assertMessage(fromEmpty.wClkLat != null && fromEmpty.wClkLon != null, "Default NYC must have coordinates");
    Test.assertMessage(!fromEmpty.fxValid, "Missing fxBc/fxTc marks FX unconfigured");
    Test.assertEqualMessage("", fromEmpty.fxBc, "Missing fxBc clears fxBc");
    Test.assertEqualMessage("", fromEmpty.fxTc, "Missing fxTc clears fxTc");
    for (var i = 0; i < SlotLayout.SLOT_COUNT; i++) {
        Test.assertEqualMessage(expectedDefaults[i], fromEmpty.bindings[i], "Missing Slot key recovers default");
    }

    return true;
}

(:test)
function testAppReloadsSavedWindUnits(logger as Test.Logger) as Boolean {
    var previous = Properties.getValue("wUnit");
    try {
        // Only the isolated test app's settings are changed.
        Properties.setValue("wUnit", 1);
        var app = new YaTwfApp();
        var view = app.getInitialView()[0] as WatchfaceView;
        Test.assertEqualMessage("36", view.getUnitFormatter().formatWindSpeedValue(10), "Start with km/h");

        Properties.setValue("wUnit", 4);
        app.onSettingsChanged();
        Test.assertEqualMessage("19", view.getUnitFormatter().formatWindSpeedValue(10), "Reload the same wind in knots");
        Test.assertEqualMessage("kn", view.getUnitFormatter().formatWindSpeedUnit(true), "Update the suffix too");
    } finally {
        Properties.setValue("wUnit", previous);
    }
    return true;
}

(:test)
function testConfigLoaderSlotSplitFallbackAndCoercion(logger as Test.Logger) as Boolean {
    var slots = SlotLayout.createSlots();

    // Valid integers, string-encoded integers, whitespace-padded integers, explicit Empty, and duplicate Tiles.
    var coerced = ConfigLoader.parse({
        "s0" => " 8 ",
        "s1" => 0,
        "s2" => "7",
        "s3" => 9,
        "s4" => "5",
        "s5" => "0",
        "s6" => 3,
        "s7" => 1,
        "s8" => "2",
    } as Dictionary<String, Object?>, slots);
    Test.assertEqualMessage(TILE_FX, coerced.bindings[0], "s0 string-coerced FX in Banner");
    Test.assertEqualMessage(TILE_EMPTY, coerced.bindings[1], "s1 explicit 0 stays Empty");
    Test.assertEqualMessage(TILE_STEPS, coerced.bindings[2], "s2 string-coerced Steps in ArcGauge");
    Test.assertEqualMessage(TILE_SUN_EVENT, coerced.bindings[3], "s3 Sun Event in ArcGauge");
    Test.assertEqualMessage(TILE_WEATHER, coerced.bindings[4], "s4 string-coerced Weather in WideCard");
    Test.assertEqualMessage(TILE_EMPTY, coerced.bindings[5], "s5 string '0' stays Empty");
    Test.assertEqualMessage(TILE_BODY_BATTERY, coerced.bindings[6], "s6 Body Battery in CompactMetric");
    Test.assertEqualMessage(TILE_LOCATION, coerced.bindings[7], "s7 Location in WideCard");
    Test.assertEqualMessage(TILE_WORLD_CLOCK, coerced.bindings[8], "s8 string-coerced World Clock in CircularDial");

    // Split fallback part A: missing, null, Boolean, Float, empty/unparseable Strings -> Slot compiled default.
    var unparseable = ConfigLoader.parse({
        "s0" => null,
        "s1" => true,
        "s2" => false,
        "s3" => "",
        "s4" => "   ",
        "s5" => "abc",
        // Each numeric prefix would select a valid, non-default Tile.
        "s6" => "6abc",
        "s7" => "5.5",
        "s8" => 2.0f,
    } as Dictionary<String, Object?>, slots);
    Test.assertEqualMessage(TILE_LOCATION, unparseable.bindings[0], "s0 null recovers default Location");
    Test.assertEqualMessage(TILE_WORLD_CLOCK, unparseable.bindings[1], "s1 Boolean true recovers default World Clock");
    Test.assertEqualMessage(TILE_BODY_BATTERY, unparseable.bindings[2], "s2 Boolean false recovers default Body Battery");
    Test.assertEqualMessage(TILE_STRESS, unparseable.bindings[3], "s3 empty string recovers default Stress");
    Test.assertEqualMessage(TILE_WEATHER, unparseable.bindings[4], "s4 blank string recovers default Weather");
    Test.assertEqualMessage(TILE_HEART_RATE, unparseable.bindings[5], "s5 non-numeric string recovers default HR");
    Test.assertEqualMessage(TILE_STEPS, unparseable.bindings[6], "s6 trailing-junk string recovers default Steps");
    Test.assertEqualMessage(TILE_FX, unparseable.bindings[7], "s7 decimal string recovers default FX");
    Test.assertEqualMessage(TILE_SUN_EVENT, unparseable.bindings[8], "s8 Float recovers default Sun Event");

    // Split fallback part B: valid unknown integers or archetype-incompatible integers -> TILE_EMPTY = 0.
    var badValidInts = ConfigLoader.parse({
        "s0" => -1,              // unknown negative int -> Empty
        "s1" => "99",            // unknown positive int string -> Empty
        "s2" => TILE_LOCATION,   // Location incompatible with ArcGauge -> Empty
        "s3" => TILE_WEATHER,    // Weather incompatible with ArcGauge -> Empty
        "s4" => 10,              // unknown TileId 10 -> Empty
        "s5" => TILE_FX,         // FX incompatible with CompactMetric -> Empty
        "s6" => "2",             // World Clock incompatible with CompactMetric -> Empty
        "s7" => "-5",            // unknown negative int string -> Empty
        "s8" => TILE_LOCATION,   // Location incompatible with CircularDial -> Empty
    } as Dictionary<String, Object?>, slots);
    for (var i = 0; i < SlotLayout.SLOT_COUNT; i++) {
        Test.assertEqualMessage(
            TILE_EMPTY,
            badValidInts.bindings[i],
            "Unknown or archetype-incompatible integer must resolve to TILE_EMPTY"
        );
    }

    // Overflowing valid integers (Long or all-digit String) are unknown integers -> TILE_EMPTY, not Slot default.
    var overflowInts = ConfigLoader.parse({
        "s0" => 9999999999l,
        "s1" => "99999999999999999999",
    } as Dictionary<String, Object?>, slots);
    Test.assertEqualMessage(TILE_EMPTY, overflowInts.bindings[0], "Out-of-range Long resolves to TILE_EMPTY");
    Test.assertEqualMessage(TILE_EMPTY, overflowInts.bindings[1], "Overflowing digit string resolves to TILE_EMPTY");

    // Explicit TILE_EMPTY = 0 stays Empty across all 9 Slots.
    var allEmpty = ConfigLoader.parse({
        "s0" => 0, "s1" => 0, "s2" => 0, "s3" => 0, "s4" => 0,
        "s5" => 0, "s6" => 0, "s7" => 0, "s8" => 0,
    } as Dictionary<String, Object?>, slots);
    for (var i = 0; i < SlotLayout.SLOT_COUNT; i++) {
        Test.assertEqualMessage(TILE_EMPTY, allEmpty.bindings[i], "Explicit 0 stays TILE_EMPTY on every Slot");
    }

    return true;
}

(:test)
function testConfigLoaderWcUrlFailClosed(logger as Test.Logger) as Boolean {
    var slots = SlotLayout.createSlots();

    // Trimmed blank wcUrl resolves to production default, which enables WatchCluster.
    var blanks = [null, "", "   ", "\t\r\n "] as Array<Object?>;
    for (var i = 0; i < blanks.size(); i++) {
        var cfg = ConfigLoader.parse({
            "wcUrl" => blanks[i],
        } as Dictionary<String, Object?>, slots);
        Test.assertEqualMessage("https://watch.ivan-b.com/watch-api/v2/YAFace", cfg.wcUrl, "Blank wcUrl recovers prod default");
        Test.assertMessage(cfg.isWatchClusterConfigured(), "Default URL configures WatchCluster");
    }

    // Valid custom HTTPS dev URL with whitespace padding is trimmed and preserved.
    var custom = ConfigLoader.parse({
        "wcUrl" => "  https://watch.bdgn.me:8443/watch-api/v2/YAFace  ",
    } as Dictionary<String, Object?>, slots);
    Test.assertEqualMessage("https://watch.bdgn.me:8443/watch-api/v2/YAFace", custom.wcUrl, "Custom HTTPS URL preserved");
    Test.assertMessage(custom.isWatchClusterConfigured(), "Custom HTTPS URL configures WatchCluster");

    // Non-blank malformed wcUrl values fail closed to "" (UNCONFIGURED), never falling back to prod.
    var malformedUrls = [
        "http://watch.bdgn.me/watch-api/v2/YAFace",
        "HTTPS://watch.bdgn.me/watch-api/v2/YAFace",
        "watch.bdgn.me/watch-api/v2/YAFace",
        "https://",
        "https:///watch-api/v2/YAFace",
        "https://?did=abc",
        "https://#frag",
        "https://:8443/watch-api",
        "https://user@/watch-api",
        "https://watch.bdgn.me/watch api",
        "https://watch.bdgn.me/\twatch",
        "https://watch.bdgn.me/\nwatch",
        true,
        12345,
    ] as Array<Object?>;
    for (var i = 0; i < malformedUrls.size(); i++) {
        var bad = ConfigLoader.parse({
            "wcUrl" => malformedUrls[i],
        } as Dictionary<String, Object?>, slots);
        Test.assertEqualMessage("", bad.wcUrl, "Malformed wcUrl must fail closed to empty string");
        Test.assertMessage(!bad.isWatchClusterConfigured(), "Malformed wcUrl must report WatchCluster UNCONFIGURED");
    }

    return true;
}

(:test)
function testConfigLoaderFxValidationAndFeedMask(logger as Test.Logger) as Boolean {
    var slots = SlotLayout.createSlots();

    // Valid pair trimmed and uppercased keeps FEED_WC_FX active when FX Tile is bound.
    var valid = ConfigLoader.parse({
        "fxBc" => " eur ",
        "fxTc" => "\tgbp\n",
        "s0" => 0, "s1" => 0, "s2" => 0, "s3" => 0, "s4" => 0,
        "s5" => 0, "s6" => 0, "s7" => TILE_FX, "s8" => 0,
    } as Dictionary<String, Object?>, slots);
    Test.assertMessage(valid.fxValid, "Trimmed lowercase EUR/GBP must be valid");
    Test.assertEqualMessage("EUR", valid.fxBc, "fxBc must be trimmed and uppercased");
    Test.assertEqualMessage("GBP", valid.fxTc, "fxTc must be trimmed and uppercased");
    Test.assertEqualMessage(
        DataFeeds.FEED_WC_FX,
        valid.computeEffectiveFeedMask(slots),
        "Valid FX pair preserves FEED_WC_FX"
    );

    // Invalid pairs (identical after case-fold, wrong length, digits, symbols, blank, null, non-String)
    // must mark FX UNCONFIGURED, clear fxBc/fxTc, and mask out FEED_WC_FX even when TILE_FX is bound.
    var badPairs = [
        ["EUR", "EUR"],
        ["eur", " EUR "],
        ["EU", "USD"],
        ["EURO", "USD"],
        ["EUR", "US"],
        ["123", "USD"],
        ["E$R", "USD"],
        ["EUR", "U2D"],
        ["", "USD"],
        ["EUR", "   "],
        [null, "USD"],
        ["EUR", null],
        [true, "USD"],
        ["EUR", 123],
    ] as Array<Array<Object?>>;
    for (var i = 0; i < badPairs.size(); i++) {
        var pair = badPairs[i];
        var cfg = ConfigLoader.parse({
            "fxBc" => pair[0],
            "fxTc" => pair[1],
            "s0" => 0, "s1" => 0, "s2" => 0, "s3" => 0, "s4" => 0,
            "s5" => 0, "s6" => 0, "s7" => TILE_FX, "s8" => 0,
        } as Dictionary<String, Object?>, slots);
        Test.assertMessage(!cfg.fxValid, "Invalid FX pair must set fxValid=false");
        Test.assertEqualMessage("", cfg.fxBc, "Invalid FX pair must clear fxBc");
        Test.assertEqualMessage("", cfg.fxTc, "Invalid FX pair must clear fxTc");
        Test.assertEqualMessage(
            DataFeeds.FEED_NONE,
            cfg.computeEffectiveFeedMask(slots),
            "Invalid FX pair must mask FEED_WC_FX out of active feed mask"
        );
        Test.assertEqualMessage(TILE_FX, cfg.bindings[7], "Invalid FX pair keeps TILE_FX bound so it renders CFG");
    }

    return true;
}

(:test)
function testConfigLoaderWorldClockPresetsAndWeatherProvider(logger as Test.Logger) as Boolean {
    var slots = SlotLayout.createSlots();

    // wcWp accepts 0, 1, and string-encoded "0"/"1"; anything else falls back to 0 (AppleDarkSky).
    var wp0 = ConfigLoader.parse({"wcWp" => 0} as Dictionary<String, Object?>, slots);
    Test.assertEqualMessage(0, wp0.wcWp, "wcWp 0 stays 0");
    Test.assertEqualMessage("AppleDarkSky", wp0.wcWpName, "wcWp 0 maps to AppleDarkSky");

    var wp1 = ConfigLoader.parse({"wcWp" => "1"} as Dictionary<String, Object?>, slots);
    Test.assertEqualMessage(1, wp1.wcWp, "wcWp string '1' coerces to 1");
    Test.assertEqualMessage("OpenWeather", wp1.wcWpName, "wcWp 1 maps to OpenWeather");

    var badWps = [null, -1, 2, "2", "abc", true, false, 1.0f] as Array<Object?>;
    for (var i = 0; i < badWps.size(); i++) {
        var cfg = ConfigLoader.parse({"wcWp" => badWps[i]} as Dictionary<String, Object?>, slots);
        Test.assertEqualMessage(0, cfg.wcWp, "Invalid wcWp falls back to 0");
        Test.assertEqualMessage("AppleDarkSky", cfg.wcWpName, "Invalid wcWpName falls back to AppleDarkSky");
    }

    // wUnit accepts 0..4 and string-encoded integers; anything else falls back to 0 (Watch Default).
    for (var u = UnitFormatter.WIND_UNIT_AUTO; u <= UnitFormatter.WIND_UNIT_KN; u++) {
        var wuNum = ConfigLoader.parse({"wUnit" => u} as Dictionary<String, Object?>, slots);
        Test.assertEqualMessage(u, wuNum.windUnit, "wUnit numeric value preserved");
        var wuStr = ConfigLoader.parse({"wUnit" => u.format("%d")} as Dictionary<String, Object?>, slots);
        Test.assertEqualMessage(u, wuStr.windUnit, "wUnit string-encoded integer coerced");
    }
    var badUnits = [null, -1, 5, "5", "mps", true, false, 2.0f] as Array<Object?>;
    for (var i = 0; i < badUnits.size(); i++) {
        var cfg = ConfigLoader.parse({"wUnit" => badUnits[i]} as Dictionary<String, Object?>, slots);
        Test.assertEqualMessage(UnitFormatter.WIND_UNIT_AUTO, cfg.windUnit, "Invalid wUnit falls back to Auto (0)");
    }

    // UTC has no coordinates; every other preset must resolve to a distinct city.
    var nyc = ConfigLoader.resolveWorldClockCity(0);
    Test.assertEqualMessage("NYC", nyc[2], "City 0 must be NYC");
    Test.assertMessage(nyc[0] != null && nyc[1] != null, "NYC must have lat/lon");

    var utc = ConfigLoader.resolveWorldClockCity(1);
    Test.assertMessage(utc[0] == null && utc[1] == null, "UTC must return null lat/lon");
    Test.assertEqualMessage("UTC", utc[2], "City 1 must be UTC");

    var seenCodes = {} as Dictionary<String, Boolean>;
    for (var id = 0; id <= ConfigLoader.WCLK_MAX_ID; id++) {
        var preset = ConfigLoader.resolveWorldClockCity(id);
        var code = preset[2];
        Test.assertEqualMessage(3, code.length(), "Every city preset code must be 3 chars");
        Test.assertMessage(!seenCodes.hasKey(code), "Every city preset code must be unique");
        seenCodes[code] = true;
        if (id == ConfigLoader.WCLK_UTC_ID) {
            Test.assertMessage(preset[0] == null && preset[1] == null, "UTC has null coords");
        } else {
            var lat = preset[0] as Float;
            var lon = preset[1] as Float;
            Test.assertMessage(lat >= -90.0f && lat <= 90.0f, "Preset latitude in valid range");
            Test.assertMessage(lon >= -180.0f && lon <= 180.0f, "Preset longitude in valid range");
        }
    }

    // String coercion on wClk ("1" -> UTC, "17" -> VIE) and fallback to 0 (NYC) on invalid/unknown values.
    var parsedUtc = ConfigLoader.parse({"wClk" => " 1 "} as Dictionary<String, Object?>, slots);
    Test.assertEqualMessage(1, parsedUtc.wClkId, "String ' 1 ' resolves to UTC id 1");
    Test.assertEqualMessage("UTC", parsedUtc.wClkCode, "String ' 1 ' resolves to UTC code");
    Test.assertMessage(parsedUtc.wClkLat == null && parsedUtc.wClkLon == null, "UTC clears lat/lon");

    var parsedVie = ConfigLoader.parse({"wClk" => "17"} as Dictionary<String, Object?>, slots);
    Test.assertEqualMessage(17, parsedVie.wClkId, "String '17' resolves to Vienna id 17");
    Test.assertEqualMessage("VIE", parsedVie.wClkCode, "String '17' resolves to VIE");
    Test.assertMessage(parsedVie.wClkLat != null && (parsedVie.wClkLat as Float) > 48.0f, "VIE lat > 48");

    var badCities = [null, -1, ConfigLoader.WCLK_MAX_ID + 1, 999, "99", "abc", true, false, 17.5f] as Array<Object?>;
    for (var i = 0; i < badCities.size(); i++) {
        var cfg = ConfigLoader.parse({"wClk" => badCities[i]} as Dictionary<String, Object?>, slots);
        Test.assertEqualMessage(0, cfg.wClkId, "Invalid wClk falls back to 0");
        Test.assertEqualMessage("NYC", cfg.wClkCode, "Invalid wClk falls back to NYC");
        Test.assertMessage(cfg.wClkLat != null && cfg.wClkLon != null, "Fallback NYC has lat/lon");
    }

    return true;
}

(:test)
function testCompactRightRebindChangesClipAndIconsTogether(logger as Test.Logger) as Boolean {
    var view = new WatchfaceView();
    var slots = SlotLayout.createSlots();
    var buf = Graphics.createBufferedBitmap({:width => Geometry.SCREEN_SIZE, :height => Geometry.SCREEN_SIZE});
    var dc = (buf.get() as Graphics.BufferedBitmap).getDc();
    view.onLayout(dc);

    // With only compact_right occupied, the last clip in the frame is its actual drawing area.
    var settings = {
        "wcUrl" => WcTestHelper.OFFLINE_URL,
        "s0" => 0, "s1" => 0, "s2" => 0, "s3" => 0, "s4" => 0,
        "s5" => 0, "s6" => TILE_STEPS, "s7" => 0, "s8" => 0,
    } as Dictionary<String, Object?>;
    var steps = ConfigLoader.parse(settings, slots);
    settings["s6"] = TILE_WEATHER;
    var weather = ConfigLoader.parse(settings, slots);

    view.applyConfig(steps);
    var frame = new TileDrawRecorder(dc);
    view.renderForDisplayMode(frame, System.DISPLAY_MODE_HIGH_POWER);
    Test.assertEqualMessage(42, frame.lastClipHeight, "Steps uses the standard row");
    Test.assertEqualMessage(1, view.getIconCount(), "Steps needs one icon");

    view.applyConfig(weather);
    frame = new TileDrawRecorder(dc);
    view.renderForDisplayMode(frame, System.DISPLAY_MODE_HIGH_POWER);
    Test.assertEqualMessage(45, frame.lastClipHeight, "Weather has room for the range");
    Test.assertEqualMessage(11, view.getIconCount(), "Ten compact conditions and the umbrella only");

    view.applyConfig(steps);
    frame = new TileDrawRecorder(dc);
    view.renderForDisplayMode(frame, System.DISPLAY_MODE_HIGH_POWER);
    Test.assertEqualMessage(42, frame.lastClipHeight, "Returning to Steps restores its clip");
    Test.assertEqualMessage(1, view.getIconCount(), "Returning to Steps releases Weather icons");
    return true;
}

(:test)
function testWatchfaceViewUnifiedReloadAndRepeatedRebinds(logger as Test.Logger) as Boolean {
    var slots = SlotLayout.createSlots();
    var view = new WatchfaceView();

    // Startup runs unified reload pipeline from whatever live Properties exist.
    var initialCfg = view.getConfig();
    Test.assertMessage(initialCfg != null, "Startup must load WatchfaceConfig");
    Test.assertEqualMessage(
        (initialCfg as WatchfaceConfig).wClkCode,
        view.getDataLayer().worldClockCode,
        "Startup propagates loaded World Clock code to DataLayer"
    );

    // Apply explicit full 9-Slot default fixture so mask, feed, icon, and rebind assertions are immune to .SET overrides.
    var fullDefaultCfg = ConfigLoader.parse({
        "wcUrl" => WcTestHelper.OFFLINE_URL,
        "fxBc" => "EUR",
        "fxTc" => "USD",
    } as Dictionary<String, Object?>, slots);
    view.applyConfig(fullDefaultCfg);

    Test.assertMessage(view.getSlotBindings().showBottomDialMask, "Populated s8 masks the backdrop");

    var expectedFullMask =
        DataFeeds.FEED_WC_LOCATION |
        DataFeeds.FEED_WORLD_CLOCK |
        DataFeeds.FEED_BODY_BATTERY |
        DataFeeds.FEED_STRESS_HISTORY |
        DataFeeds.FEED_WC_WEATHER |
        DataFeeds.FEED_DEVICE_WEATHER |
        DataFeeds.FEED_HEART_RATE |
        DataFeeds.FEED_ACTIVITY_METRICS |
        DataFeeds.FEED_WC_FX |
        DataFeeds.FEED_SUN_EVENTS;
    Test.assertEqualMessage(expectedFullMask, view.getActiveFeedMask(), "Full 9-Slot fixture computes full active Data Feed mask");

    // Load layout with an offscreen Dc so IconBank.sync() executes on live Slot rebinds.
    var bufRef = Graphics.createBufferedBitmap({:width => Geometry.SCREEN_SIZE, :height => Geometry.SCREEN_SIZE});
    var buf = bufRef.get() as Graphics.BufferedBitmap;
    var dc = buf.getDc();
    view.onLayout(dc);
    Test.assertEqualMessage(20, view.getIconCount(), "Full 9-Slot layout loads 20 active Tile icon handles (6 mono + 14 Weather)");

    // Changing only wClk, wUnit, and invalidating FX without changing s0..s8 updates World Clock, UnitFormatter, and masks FEED_WC_FX.
    var fxInvalidCfg = ConfigLoader.parse({
        "wcUrl" => WcTestHelper.OFFLINE_URL,
        "wClk" => 17,
        "wUnit" => UnitFormatter.WIND_UNIT_KN,
        "fxBc" => "EUR",
        "fxTc" => "EUR",
    } as Dictionary<String, Object?>, slots);
    view.applyConfig(fxInvalidCfg);
    Test.assertEqualMessage("VIE", view.getDataLayer().worldClockCode, "wClk live change updates DataLayer");
    Test.assertEqualMessage(UnitFormatter.WIND_UNIT_KN, view.getUnitFormatter().windUnit(), "wUnit live change updates UnitFormatter");
    Test.assertEqualMessage(
        expectedFullMask & ~DataFeeds.FEED_WC_FX,
        view.getActiveFeedMask(),
        "Invalid FX pair masks FEED_WC_FX even when Slot bindings did not change"
    );
    Test.assertEqualMessage(20, view.getIconCount(), "Unchanged bindings preserve icon handle count");

    // 10 consecutive Slot rebinds (including all-empty, partial, duplicate, and full) drop stale handles with zero leaks.
    var allEmptyCfg = ConfigLoader.parse({
        "s0" => 0, "s1" => 0, "s2" => 0, "s3" => 0, "s4" => 0,
        "s5" => 0, "s6" => 0, "s7" => 0, "s8" => 0,
    } as Dictionary<String, Object?>, slots);
    var singleHrCfg = ConfigLoader.parse({
        "s0" => 0, "s1" => 0, "s2" => 0, "s3" => 0, "s4" => 0,
        "s5" => TILE_HEART_RATE, "s6" => TILE_HEART_RATE, "s7" => 0, "s8" => 0,
    } as Dictionary<String, Object?>, slots);
    var twoHealthCfg = ConfigLoader.parse({
        "s0" => 0, "s1" => 0, "s2" => TILE_BODY_BATTERY, "s3" => TILE_STRESS, "s4" => 0,
        "s5" => 0, "s6" => 0, "s7" => 0, "s8" => 0,
    } as Dictionary<String, Object?>, slots);

    for (var cycle = 0; cycle < 3; cycle++) {
        view.applyConfig(allEmptyCfg);
        Test.assertEqualMessage(0, view.getIconCount(), "All-empty rebind releases all Slot icons");
        Test.assertEqualMessage(DataFeeds.FEED_NONE, view.getActiveFeedMask(), "All-empty demands zero feeds");
        Test.assertMessage(!view.getSlotBindings().showBottomDialMask, "Empty s8 leaves the backdrop visible");

        view.applyConfig(singleHrCfg);
        Test.assertEqualMessage(1, view.getIconCount(), "Duplicate HR across two Slots keeps 1 deduplicated icon");
        Test.assertEqualMessage(DataFeeds.FEED_HEART_RATE, view.getActiveFeedMask(), "Single HR feed active");

        view.applyConfig(twoHealthCfg);
        Test.assertEqualMessage(2, view.getIconCount(), "Rebind drops HR and loads BB+Stress (2 handles)");
        Test.assertEqualMessage(
            DataFeeds.FEED_BODY_BATTERY | DataFeeds.FEED_STRESS_HISTORY,
            view.getActiveFeedMask(),
            "BB+Stress feeds active"
        );

        view.applyConfig(fullDefaultCfg);
        Test.assertEqualMessage(20, view.getIconCount(), "Restoring full defaults loads 20 icon handles");
        Test.assertEqualMessage(expectedFullMask, view.getActiveFeedMask(), "Restoring defaults restores full mask");
    }

    // Rebinding a newly demanded on-device feed (Steps) triggers an immediate refresh without waiting for onUpdate().
    view.applyConfig(allEmptyCfg);
    view.getDataLayer().steps.updatedAt = null;
    view.getDataLayer().steps.state = DATA_UNAVAILABLE;
    var stepsOnlyCfg = ConfigLoader.parse({
        "s0" => 0, "s1" => 0, "s2" => 0, "s3" => 0, "s4" => 0,
        "s5" => 0, "s6" => TILE_STEPS, "s7" => 0, "s8" => 0,
    } as Dictionary<String, Object?>, slots);
    view.applyConfig(stepsOnlyCfg);
    Test.assertMessage(
        view.getDataLayer().steps.updatedAt != null,
        "Adding a newly demanded on-device feed refreshes DataLayer immediately"
    );

    // Smoke-render a frame after rebinding to verify zero runtime exceptions across all 9 default Slots.
    view.applyConfig(fullDefaultCfg);
    view.onExitSleep();
    view.onUpdate(dc);

    return true;
}
