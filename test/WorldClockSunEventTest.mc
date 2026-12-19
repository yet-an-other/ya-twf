import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Test;

(:test)
function testWorldClockCityAndUtcResolutionAndFormatting(logger as Test.Logger) as Boolean {
    // 2025-01-15 12:34:00 UTC (winter: NYC is EST = UTC-5 -> 07:34; TYO is JST = UTC+9 -> 21:34).
    var winterUtc = 1736944440;
    // 2025-07-15 12:34:00 UTC (summer: NYC is EDT = UTC-4 -> 08:34; automatic DST via localMoment).
    var summerUtc = 1752582840;

    var utcInfo = OnDeviceReaders.resolveWorldClockTime(null, null, winterUtc);
    Test.assertMessage(utcInfo != null, "UTC resolution must succeed");
    var utcHm = utcInfo as [Number, Number];
    Test.assertEqualMessage(12, utcHm[0], "UTC hour");
    Test.assertEqualMessage(34, utcHm[1], "UTC minute");

    var nycPreset = ConfigLoader.resolveWorldClockCity(0);
    var nycWinter = OnDeviceReaders.resolveWorldClockTime(nycPreset[0], nycPreset[1], winterUtc);
    Test.assertMessage(nycWinter != null, "NYC winter resolution must succeed");
    var nycWinterHm = nycWinter as [Number, Number];
    Test.assertEqualMessage(7, nycWinterHm[0], "NYC winter EST hour (UTC-5)");
    Test.assertEqualMessage(34, nycWinterHm[1], "NYC winter minute");

    var nycSummer = OnDeviceReaders.resolveWorldClockTime(nycPreset[0], nycPreset[1], summerUtc);
    Test.assertMessage(nycSummer != null, "NYC summer resolution must succeed");
    var nycSummerHm = nycSummer as [Number, Number];
    Test.assertEqualMessage(8, nycSummerHm[0], "NYC summer EDT hour (UTC-4 automatic DST)");
    Test.assertEqualMessage(34, nycSummerHm[1], "NYC summer minute");

    var tyoPreset = ConfigLoader.resolveWorldClockCity(28);
    var tyoWinter = OnDeviceReaders.resolveWorldClockTime(tyoPreset[0], tyoPreset[1], winterUtc);
    Test.assertMessage(tyoWinter != null, "TYO resolution must succeed");
    var tyoHm = tyoWinter as [Number, Number];
    Test.assertEqualMessage(21, tyoHm[0], "TYO JST hour (UTC+9)");
    Test.assertEqualMessage(34, tyoHm[1], "TYO minute");

    // Verify 24h vs 12h formatting and TileReading across supported archetypes (Banner, WideCard, CircularDial).
    var data = new DataLayer();
    var fmt = new UnitFormatter();
    var fonts = new FontBank();
    var icons = new IconBank();
    var ctx = new DrawContext(data, fmt, fonts, icons);
    var slots = SlotLayout.createSlots();

    data.setWorldClock(tyoPreset[0], tyoPreset[1], tyoPreset[2]);
    OnDeviceReaders.readWorldClock(data, winterUtc);

    fmt.onDeviceSettingChanged(:is24Hour, true);
    TileRegistry.fillTileReading(TILE_WORLD_CLOCK, ctx.reading, slots[SlotLayout.SLOT_SUB_CLOCK], ctx);
    Test.assertEqualMessage(DATA_FRESH, ctx.reading.state, "World Clock state fresh");
    Test.assertEqualMessage("TYO", ctx.reading.label, "World Clock label is city code");
    Test.assertEqualMessage("21:34", ctx.reading.value, "World Clock 24h value");
    Test.assertMessage(ctx.reading.iconId == null, "World Clock uses no icon");
    Test.assertMessage(ctx.reading.progress == null, "World Clock has no progress");

    fmt.onDeviceSettingChanged(:is24Hour, false);
    TileRegistry.fillTileReading(TILE_WORLD_CLOCK, ctx.reading, slots[SlotLayout.SLOT_CARD_TOP], ctx);
    Test.assertEqualMessage("9:34", ctx.reading.value, "World Clock 12h value");

    TileRegistry.fillTileReading(TILE_WORLD_CLOCK, ctx.reading, slots[SlotLayout.SLOT_BOTTOM_DIAL], ctx);
    Test.assertEqualMessage("TYO", ctx.reading.label, "CircularDial preserves city code label");
    Test.assertEqualMessage("9:34", ctx.reading.value, "CircularDial formats 12h value");

    // Live wClk change in WatchfaceView immediately refreshes DataLayer.worldClock.
    var view = new WatchfaceView();
    var utcCfg = ConfigLoader.parse({"wClk" => 1} as Dictionary<String, Object?>, slots);
    view.applyConfig(utcCfg);
    Test.assertEqualMessage("UTC", view.getDataLayer().worldClock.code, "Live wClk=1 updates snapshot code to UTC");
    Test.assertEqualMessage(DATA_FRESH, view.getDataLayer().worldClock.state, "Live wClk=1 refreshes worldClock immediately");

    var vieCfg = ConfigLoader.parse({"wClk" => 17} as Dictionary<String, Object?>, slots);
    view.applyConfig(vieCfg);
    Test.assertEqualMessage("VIE", view.getDataLayer().worldClock.code, "Live wClk=17 updates snapshot code to VIE");
    Test.assertEqualMessage(DATA_FRESH, view.getDataLayer().worldClock.state, "Live wClk=17 refreshes worldClock immediately");

    return true;
}

(:test)
function testNextSunEventComputationProgressAndMissingGpsFallback(logger as Test.Logger) as Boolean {
    var ySet = 1000;
    var tRise = 5000;   // Night span = 4000s
    var tSet = 15000;   // Day span = 10000s
    var nRise = 19000;  // Next night span = 4000s

    // Pre-dawn: next is todaySunrise, night progress = (3000 - 1000) / (5000 - 1000) = 0.50.
    var preDawn = OnDeviceReaders.computeSunEvent(3000, tRise, tSet, ySet, nRise);
    Test.assertMessage(preDawn != null, "Pre-dawn sun event resolved");
    var rPre = preDawn as [Number, Boolean, Float];
    Test.assertEqualMessage(tRise, rPre[0], "Pre-dawn selects todaySunrise");
    Test.assertMessage(rPre[1], "Pre-dawn isNextSunrise == true");
    Test.assertMessage(rPre[2] >= 0.49f && rPre[2] <= 0.51f, "Pre-dawn night progress ~0.50");

    // Exact sunrise boundary: switches to todaySunset with 0.0 progress.
    var atRise = OnDeviceReaders.computeSunEvent(tRise, tRise, tSet, ySet, nRise);
    Test.assertMessage(atRise != null, "Sunrise boundary resolved");
    var rAtRise = atRise as [Number, Boolean, Float];
    Test.assertEqualMessage(tSet, rAtRise[0], "At sunrise selects todaySunset");
    Test.assertMessage(!rAtRise[1], "At sunrise isNextSunrise == false");
    Test.assertMessage(rAtRise[2] <= 0.001f, "At sunrise daylight progress == 0.0");

    // Daytime: next is todaySunset, daylight progress = (12500 - 5000) / (15000 - 5000) = 0.75.
    var daytime = OnDeviceReaders.computeSunEvent(12500, tRise, tSet, ySet, nRise);
    Test.assertMessage(daytime != null, "Daytime sun event resolved");
    var rDay = daytime as [Number, Boolean, Float];
    Test.assertEqualMessage(tSet, rDay[0], "Daytime selects todaySunset");
    Test.assertMessage(!rDay[1], "Daytime isNextSunrise == false");
    Test.assertMessage(rDay[2] >= 0.74f && rDay[2] <= 0.76f, "Daytime progress ~0.75");

    // Post-sunset: next is tomorrowSunrise, night progress = (16000 - 15000) / (19000 - 15000) = 0.25.
    var evening = OnDeviceReaders.computeSunEvent(16000, tRise, tSet, ySet, nRise);
    Test.assertMessage(evening != null, "Post-sunset sun event resolved");
    var rEve = evening as [Number, Boolean, Float];
    Test.assertEqualMessage(nRise, rEve[0], "Post-sunset selects tomorrowSunrise");
    Test.assertMessage(rEve[1], "Post-sunset isNextSunrise == true");
    Test.assertMessage(rEve[2] >= 0.24f && rEve[2] <= 0.26f, "Post-sunset night progress ~0.25");

    // Polar / missing events return null; missing previous boundary clamps progress to 0.0.
    Test.assertMessage(
        OnDeviceReaders.computeSunEvent(12000, null, null, null, null) == null,
        "Missing all sun events returns null"
    );
    var noPrev = OnDeviceReaders.computeSunEvent(3000, tRise, tSet, null, nRise);
    Test.assertMessage(noPrev != null, "Missing previous sunset still resolves next sunrise");
    Test.assertMessage((noPrev as [Number, Boolean, Float])[2] == 0.0f, "Missing previous boundary clamps progress to 0.0");

    // Cold install with no GPS fix: readSunEvent sets DATA_UNAVAILABLE and SunEventTile renders "--" fallback.
    var data = new DataLayer();
    var fmt = new UnitFormatter();
    var fonts = new FontBank();
    var icons = new IconBank();
    var ctx = new DrawContext(data, fmt, fonts, icons);
    var slots = SlotLayout.createSlots();

    data.gpsLat = null;
    data.gpsLon = null;
    OnDeviceReaders.readSunEvent(data, 1736944440);
    Test.assertEqualMessage(DATA_UNAVAILABLE, data.sunEvent.state, "Missing GPS leaves SunEvent DATA_UNAVAILABLE");

    TileRegistry.fillTileReading(TILE_SUN_EVENT, ctx.reading, slots[SlotLayout.SLOT_BOTTOM_DIAL], ctx);
    Test.assertEqualMessage(DATA_UNAVAILABLE, ctx.reading.state, "Cold install SunEventTile state is DATA_UNAVAILABLE");
    Test.assertMessage(ctx.reading.value == null, "Cold install SunEventTile value is null (triggers -- fallback)");
    Test.assertEqualMessage(Rez.Drawables.IcSunEvent, ctx.reading.iconId, "SunEventTile exposes IcSunEvent icon");
    Test.assertMessage(ctx.reading.iconTint != null, "SunEventTile exposes non-null iconTint for muted fallback");
    Test.assertEqualMessage("--", fmt.formatFallbackToken(ctx.reading.state), "Cold install renders -- token");

    // Populated SunEventTile adapts cleanly across all 5 Slot Archetypes and renders with eager-loaded IcSunEvent.
    fmt.onDeviceSettingChanged(:is24Hour, true);
    data.updateSunEvent(1736962440, 17, 34, false, 0.72f, 1736944440);
    fonts.load();
    icons.loadCore();
    var sunIconIds = TileRegistry.getIconIds(TILE_SUN_EVENT, SlotLayout.ARCH_CIRCULAR_DIAL);
    Test.assertEqualMessage(1, sunIconIds.size(), "TILE_SUN_EVENT declares 1 icon");
    Test.assertEqualMessage(Rez.Drawables.IcSunEvent, sunIconIds[0], "TILE_SUN_EVENT icon is IcSunEvent");
    icons.sync(sunIconIds);
    Test.assertMessage(icons.get(Rez.Drawables.IcSunEvent) != null, "IconBank loads IcSunEvent on demand");

    var bufRef = Graphics.createBufferedBitmap({:width => 454, :height => 454});
    var buf = bufRef.get() as Graphics.BufferedBitmap;
    var dc = buf.getDc();

    var archetypeSlots = [
        SlotLayout.SLOT_SUB_CLOCK,
        SlotLayout.SLOT_GAUGE_LEFT,
        SlotLayout.SLOT_COMPACT_RIGHT,
        SlotLayout.SLOT_CARD_BOTTOM,
        SlotLayout.SLOT_BOTTOM_DIAL,
    ] as Array<Number>;
    for (var i = 0; i < archetypeSlots.size(); i++) {
        var slot = slots[archetypeSlots[i]];
        TileRegistry.fillTileReading(TILE_SUN_EVENT, ctx.reading, slot, ctx);
        Test.assertEqualMessage(DATA_FRESH, ctx.reading.state, "Populated SunEvent state fresh");
        Test.assertEqualMessage("17:34", ctx.reading.value, "Populated SunEvent formatted time");
        Test.assertEqualMessage("SET", ctx.reading.label, "Sunset label is SET");
        Test.assertMessage(ctx.reading.progress != null, "Populated SunEvent provides progress");
        TileRegistry.drawSlot(TILE_SUN_EVENT, dc, slot, ctx);
    }

    return true;
}

(:test)
function testBottomDialMaskingAndEmptyVsPopulatedDrawPipeline(logger as Test.Logger) as Boolean {
    var slots = SlotLayout.createSlots();
    var view = new WatchfaceView();
    var bufRef = Graphics.createBufferedBitmap({:width => 454, :height => 454});
    var buf = bufRef.get() as Graphics.BufferedBitmap;
    var dc = buf.getDc();
    view.onLayout(dc);

    // Populated bottom_dial: mask ON, bottom bridge OFF, center vertical ends at y=323.
    var populatedCfg = ConfigLoader.parse({
        "s7" => TILE_WORLD_CLOCK,
        "s8" => TILE_SUN_EVENT,
    } as Dictionary<String, Object?>, slots);
    view.applyConfig(populatedCfg);
    Test.assertMessage(view.getDividerFlags().showBottomDialMask, "Populated s8 enables bottom_dial mask");
    Test.assertMessage(!view.getDividerFlags().showBottomBridge, "Populated s8 hides bottom bridge");
    Test.assertEqualMessage(
        SlotLayout.CENTER_DIVIDER_Y_POPULATED_DIAL,
        view.getDividerFlags().centerVerticalYEnd,
        "Populated s8 stops center divider at y=323"
    );
    view.onExitSleep();
    view.onUpdate(dc);

    // Empty bottom_dial: mask OFF, bottom bridge ON, center vertical extends to y=358, renders unmasked.
    var emptyDialCfg = ConfigLoader.parse({
        "s7" => TILE_WORLD_CLOCK,
        "s8" => TILE_EMPTY,
    } as Dictionary<String, Object?>, slots);
    view.applyConfig(emptyDialCfg);
    Test.assertMessage(!view.getDividerFlags().showBottomDialMask, "Empty s8 skips bottom_dial mask");
    Test.assertMessage(view.getDividerFlags().showBottomBridge, "Empty s8 shows bottom bridge");
    Test.assertEqualMessage(
        SlotLayout.CENTER_DIVIDER_Y_EMPTY_DIAL,
        view.getDividerFlags().centerVerticalYEnd,
        "Empty s8 extends center divider to y=358"
    );
    view.onUpdate(dc);

    return true;
}
