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

    // Same standard offset (UTC-7) with different DST rules: Denver (DST -> UTC-6) vs Phoenix (no DST -> UTC-7) in summer.
    var denPreset = ConfigLoader.resolveWorldClockCity(4);
    var phxPreset = ConfigLoader.resolveWorldClockCity(34);
    var denSummer = OnDeviceReaders.resolveWorldClockTime(denPreset[0], denPreset[1], summerUtc) as [Number, Number];
    var phxSummer = OnDeviceReaders.resolveWorldClockTime(phxPreset[0], phxPreset[1], summerUtc) as [Number, Number];
    Test.assertEqualMessage(6, denSummer[0], "DEN summer MDT hour (UTC-6)");
    Test.assertEqualMessage(5, phxSummer[0], "PHX summer MST hour (UTC-7, no DST)");

    // Fractional offset: Kathmandu UTC+5:45 (12:34 UTC -> 18:19).
    var ktmPreset = ConfigLoader.resolveWorldClockCity(53);
    var ktmTime = OnDeviceReaders.resolveWorldClockTime(ktmPreset[0], ktmPreset[1], winterUtc) as [Number, Number];
    Test.assertEqualMessage(18, ktmTime[0], "KTM hour (UTC+5:45)");
    Test.assertEqualMessage(19, ktmTime[1], "KTM minute (UTC+5:45)");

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
    Test.assertMessage(ctx.reading.useUnicodeFont, "World Clock uses banner font matching Location");
    Test.assertMessage(ctx.reading.iconId == null, "World Clock uses no icon");
    Test.assertMessage(ctx.reading.progress == null, "World Clock has no progress");

    // Verify 32px banner font fits "NYC" + 10px gap + "20:08" inside sub_clock (142x32).
    fonts.load();
    var bannerFontRef = fonts.bannerFont();
    Test.assertMessage(bannerFontRef != null, "Banner font must load");
    var bannerFont = bannerFontRef as Graphics.FontType;
    var s1 = slots[SlotLayout.SLOT_SUB_CLOCK];
    Test.assertMessage(Graphics.getFontHeight(bannerFont) <= s1.h, "Banner font height fits sub_clock");
    var bufRef = Graphics.createBufferedBitmap({:width => 454, :height => 454});
    var dc = (bufRef.get() as Graphics.BufferedBitmap).getDc();
    var pairW = dc.getTextWidthInPixels("NYC", bannerFont) + 10 + dc.getTextWidthInPixels("20:08", bannerFont);
    Test.assertMessage(pairW <= s1.w, "Banner font NYC + 10px + 20:08 fits sub_clock width");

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
    Test.assertEqualMessage(Rez.Drawables.IcSunrise, ctx.reading.iconId, "Unavailable SunEventTile exposes IcSunrise icon");
    Test.assertMessage(ctx.reading.iconTint != null, "SunEventTile exposes non-null iconTint for muted fallback");
    Test.assertEqualMessage("--", fmt.formatFallbackToken(ctx.reading.state), "Cold install renders -- token");

    // Populated SunEventTile selects distinct IcSunset / IcSunrise icons and 24h daylight dial range.
    fmt.onDeviceSettingChanged(:is24Hour, true);
    data.updateSunEvent(1736962440, 17, 34, false, 0.72f, 0.25f, 0.75f, 1736944440);
    fonts.load();
    icons.loadCore();
    var sunIconIds = TileRegistry.getIconIds(TILE_SUN_EVENT, SlotLayout.ARCH_CIRCULAR_DIAL);
    Test.assertEqualMessage(2, sunIconIds.size(), "TILE_SUN_EVENT declares 2 icons (sunrise + sunset)");
    Test.assertEqualMessage(Rez.Drawables.IcSunrise, sunIconIds[0], "First sun icon is IcSunrise");
    Test.assertEqualMessage(Rez.Drawables.IcSunset, sunIconIds[1], "Second sun icon is IcSunset");
    icons.sync(sunIconIds);
    Test.assertMessage(icons.get(Rez.Drawables.IcSunrise) != null, "IconBank loads IcSunrise on demand");
    Test.assertMessage(icons.get(Rez.Drawables.IcSunset) != null, "IconBank loads IcSunset on demand");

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
        Test.assertEqualMessage(Rez.Drawables.IcSunset, ctx.reading.iconId, "Sunset uses IcSunset icon");
        Test.assertMessage(ctx.reading.useUnicodeFont, "SunEvent uses banner font matching World Clock");
        Test.assertMessage(ctx.reading.progress != null, "Populated SunEvent provides progress");
        Test.assertMessage(ctx.reading.dialArcStart != null && ctx.reading.dialArcEnd != null, "SunEvent populates 24h daylight arc bounds");
        TileRegistry.drawSlot(TILE_SUN_EVENT, dc, slot, ctx);
    }

    var bannerFontRef = fonts.bannerFont();
    Test.assertMessage(bannerFontRef != null, "Banner font must load for SunEvent");
    var bottomDial = slots[SlotLayout.SLOT_BOTTOM_DIAL];
    var sunTimeW = dc.getTextWidthInPixels("20:08", bannerFontRef as Graphics.FontType);
    Test.assertMessage(
        sunTimeW <= (bottomDial.rInner * 2) - 4,
        "32px banner font 20:08 fits inside bottom_dial inner width"
    );

    // Sunrise state switches to IcSunrise icon and RISE label.
    data.updateSunEvent(1736920000, 6, 42, true, 0.40f, 0.28f, 0.72f, 1736910000);
    TileRegistry.fillTileReading(TILE_SUN_EVENT, ctx.reading, slots[SlotLayout.SLOT_BOTTOM_DIAL], ctx);
    Test.assertEqualMessage("06:42", ctx.reading.value, "Sunrise formatted time");
    Test.assertEqualMessage("RISE", ctx.reading.label, "Sunrise label is RISE");
    Test.assertEqualMessage(Rez.Drawables.IcSunrise, ctx.reading.iconId, "Sunrise uses IcSunrise icon");
    TileRegistry.drawSlot(TILE_SUN_EVENT, dc, slots[SlotLayout.SLOT_BOTTOM_DIAL], ctx);

    // 24h solar dial: midday (12:00) on top (tick 0), midnight (00:00) on bottom (tick 30).
    // Equinox 06:00..18:00 (0.25..0.75): top lit, left(45) & right(15) lit, bottom(30) unlit.
    Test.assertMessage(SlotRenderers.isDialTickInRange(0, 0.25f, 0.75f), "12:00 top tick lit during equinox");
    Test.assertMessage(SlotRenderers.isDialTickInRange(45, 0.25f, 0.75f), "06:00 left tick lit during equinox");
    Test.assertMessage(SlotRenderers.isDialTickInRange(15, 0.25f, 0.75f), "18:00 right tick lit during equinox");
    Test.assertMessage(!SlotRenderers.isDialTickInRange(30, 0.25f, 0.75f), "00:00 bottom tick unlit during equinox");
    Test.assertMessage(!SlotRenderers.isDialTickInRange(44, 0.25f, 0.75f), "05:36 unlit before 06:00 sunrise");
    Test.assertMessage(!SlotRenderers.isDialTickInRange(16, 0.25f, 0.75f), "18:24 unlit after 18:00 sunset");

    // Winter 08:00..16:00 (1/3..2/3) has fewer lit ticks than summer 04:00..20:00 (1/6..5/6), both centered on midday.
    var winterLit = 0;
    var summerLit = 0;
    for (var t = 0; t < SlotRenderers.DIAL_TICK_COUNT; t++) {
        if (SlotRenderers.isDialTickInRange(t, 1.0f / 3.0f, 2.0f / 3.0f)) {
            winterLit++;
        }
        if (SlotRenderers.isDialTickInRange(t, 1.0f / 6.0f, 5.0f / 6.0f)) {
            summerLit++;
        }
    }
    Test.assertEqualMessage(21, winterLit, "Winter 8h day lights 21 centered top ticks");
    Test.assertEqualMessage(41, summerLit, "Summer 16h day lights 41 centered top ticks");

    // Wrap-around past midnight (e.g., 03:00..01:00 = 0.125..0.0417): midday and midnight lit, 02:00 unlit.
    Test.assertMessage(SlotRenderers.isDialTickInRange(0, 0.125f, 0.0417f), "Wrap-around lights 12:00 top");
    Test.assertMessage(SlotRenderers.isDialTickInRange(30, 0.125f, 0.0417f), "Wrap-around lights 00:00 bottom");
    Test.assertMessage(!SlotRenderers.isDialTickInRange(35, 0.125f, 0.0417f), "Wrap-around keeps 02:00 dark");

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
