import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Test;

(:test)
function testLocationTileReadingsAndFallbackIdentityRules(logger as Test.Logger) as Boolean {
    WcTestHelper.clearStorage();

    var slots = SlotLayout.createSlots();
    var data = new DataLayer();
    var ctx = new DrawContext(data, new UnitFormatter(), new FontBank(), new IconBank());
    var topBanner = slots[SlotLayout.SLOT_TOP_BANNER];
    var cardTop = slots[SlotLayout.SLOT_CARD_TOP];

    // 1. Unconfigured WatchCluster -> DATA_UNCONFIGURED with "LOC" identity label.
    var uncfg = ConfigLoader.parse({"wcUrl" => WcTestHelper.OFFLINE_URL, "s0" => TILE_LOCATION} as Dictionary<String, Object?>, slots);
    data.setFeedMask(uncfg.computeEffectiveFeedMask(slots));
    data.syncWatchClusterConfig(uncfg, "0.6.1", "fenix847mm", 1000, false, true, true, null);

    TileRegistry.fillTileReading(TILE_LOCATION, ctx.reading, topBanner, ctx);
    Test.assertEqualMessage(DATA_UNCONFIGURED, ctx.reading.state, "Unconfigured Location state");
    Test.assertMessage(ctx.reading.value == null, "Unconfigured Location has null value");
    Test.assertEqualMessage("LOC", ctx.reading.label, "UNCONFIGURED shows LOC fallback label");
    Test.assertMessage(ctx.reading.iconId == null && ctx.reading.iconTint == null, "Unconfigured Location has no flag");
    Test.assertMessage(!ctx.reading.useUnicodeFont, "Fallback state does not require Unicode font");

    // 2. Configured cold start with no cached city -> DATA_UNAVAILABLE with NO label (bare "--").
    var cfg = ConfigLoader.parse({
        "wcUrl" => "https://ivan-b.com/watch-api/v2/YAFace",
        "s0" => TILE_LOCATION,
    } as Dictionary<String, Object?>, slots);
    data.setFeedMask(cfg.computeEffectiveFeedMask(slots));
    data.syncWatchClusterConfig(cfg, "0.6.1", "fenix847mm", 1000, false, true, false, null);

    TileRegistry.fillTileReading(TILE_LOCATION, ctx.reading, topBanner, ctx);
    Test.assertEqualMessage(DATA_UNAVAILABLE, ctx.reading.state, "Cold start Location state is UNAVAILABLE");
    Test.assertMessage(ctx.reading.value == null, "UNAVAILABLE Location has null value");
    Test.assertMessage(ctx.reading.label == null, "UNAVAILABLE Location omits LOC label (bare --)");

    // 3. Transient error with no cached city -> DATA_ERROR with "LOC" label.
    WatchClusterStore.handleResponse(503, null, 1100, 48.208d, 16.374d, null);
    data.onBackgroundData(503, 1100, false, true, 1100);
    TileRegistry.fillTileReading(TILE_LOCATION, ctx.reading, cardTop, ctx);
    Test.assertEqualMessage(DATA_ERROR, ctx.reading.state, "503 with no cache surfaces ERROR");
    Test.assertEqualMessage("LOC", ctx.reading.label, "ERROR shows LOC fallback label");

    // 4. Fresh accented/non-ASCII city name sets useUnicodeFont=true and clears label.
    var payload = {
        "ref-interval" => 15,
        "location" => {
            "cityName" => "Munich, Germany", "localityName" => "München", "countryCode" => "DEU",
            "status" => {"statusCode" => 1, "errorCode" => 0},
        },
    } as Dictionary<String, Object?>;
    data.updateGps(48.135d, 11.582d, 2000);
    WatchClusterStore.handleResponse(200, payload, 2000, 48.135d, 11.582d, null);
    data.onBackgroundData(200, 2000, false, true, 2000);
    TileRegistry.syncIcons(cfg.bindings, slots, ctx, true);

    TileRegistry.fillTileReading(TILE_LOCATION, ctx.reading, topBanner, ctx);
    Test.assertEqualMessage(DATA_FRESH, ctx.reading.state, "Fresh Location state");
    Test.assertEqualMessage("München", ctx.reading.value, "Use only the Unicode locality");
    Test.assertEqualMessage(Rez.Drawables.FlagDEU, ctx.reading.iconId, "Use the ISO alpha-3 flag");
    Test.assertMessage(ctx.reading.iconTint == null, "Preserve the flag colors");
    Test.assertMessage(ctx.reading.label == null, "Live Location omits LOC prefix");
    Test.assertMessage(ctx.reading.useUnicodeFont, "Live Location requests bannerUnicode VectorFont");

    // Verify TileReading.reset() clears useUnicodeFont so subsequent Tiles stay on BMFont.
    ctx.reading.reset();
    Test.assertMessage(!ctx.reading.useUnicodeFont, "TileReading.reset clears useUnicodeFont");

    // 5. Stale via >0.05 deg GPS drift still renders value identically with useUnicodeFont=true.
    data.updateGps(48.200d, 11.582d, 2500);
    TileRegistry.syncIcons(cfg.bindings, slots, ctx, false);
    TileRegistry.fillTileReading(TILE_LOCATION, ctx.reading, cardTop, ctx);
    Test.assertEqualMessage(DATA_STALE, ctx.reading.state, "Drifted Location state is STALE");
    Test.assertEqualMessage("München", ctx.reading.value, "Stale Location preserves the city");
    Test.assertEqualMessage(Rez.Drawables.FlagDEU, ctx.reading.iconId, "Stale Location keeps the flag");
    Test.assertMessage(ctx.reading.label == null, "Stale Location omits LOC prefix");
    Test.assertMessage(ctx.reading.useUnicodeFont, "Stale Location still requests bannerUnicode");

    // 6. HTTP 403 -> DATA_UNAUTHORIZED with "LOC" fallback label even when cache existed.
    WatchClusterStore.handleResponse(403, null, 3000, 48.200d, 11.582d, null);
    data.onBackgroundData(403, 3000, false, true, 3000);
    TileRegistry.syncIcons(cfg.bindings, slots, ctx, false);
    Test.assertMessage(ctx.icons.get(Rez.Drawables.FlagDEU) == null, "403 releases the previous flag");
    TileRegistry.fillTileReading(TILE_LOCATION, ctx.reading, topBanner, ctx);
    Test.assertEqualMessage(DATA_UNAUTHORIZED, ctx.reading.state, "403 Location state is UNAUTHORIZED");
    Test.assertMessage(ctx.reading.value == null && ctx.reading.iconId == null, "UNAUTHORIZED hides city and flag");
    Test.assertEqualMessage("LOC", ctx.reading.label, "UNAUTHORIZED shows LOC fallback label");
    Test.assertMessage(!ctx.reading.useUnicodeFont, "UNAUTHORIZED uses BMFont fallback token");

    WcTestHelper.clearStorage();
    return true;
}

(:test)
function testLocationLoadsOnlyTheActiveFlag(logger as Test.Logger) as Boolean {
    var slots = SlotLayout.createSlots();
    var data = new DataLayer();
    var icons = new IconBank();
    var ctx = new DrawContext(data, new UnitFormatter(), new FontBank(), icons);
    var bindings = [TILE_LOCATION, TILE_LOCATION] as Array<TileId>;
    data.location.cityName = "Wien";
    data.location.countryCode = "AUT";
    TileRegistry.syncIcons(bindings, slots, ctx, true);
    Test.assertEqualMessage(0, icons.count(), "Unavailable locations load no flag");

    data.location.state = DATA_FRESH;
    TileRegistry.syncIcons(bindings, slots, ctx, false);
    Test.assertEqualMessage(1, icons.count(), "Duplicate slots share one flag");
    var flag = icons.get(Rez.Drawables.FlagAUT);
    Test.assertMessage(flag != null, "Load the Austrian flag on first response");
    TileRegistry.syncIcons(bindings, slots, ctx, false);
    Test.assertMessage(icons.get(Rez.Drawables.FlagAUT) == flag, "Same country reuses the handle");

    data.location.countryCode = "DEU";
    TileRegistry.syncIcons(bindings, slots, ctx, false);
    Test.assertMessage(icons.get(Rez.Drawables.FlagAUT) == null && icons.get(Rez.Drawables.FlagDEU) != null,
        "A new country replaces the old flag");
    TileRegistry.syncIcons([TILE_EMPTY] as Array<TileId>, slots, ctx, true);
    Test.assertEqualMessage(0, icons.count(), "Unbinding Location drops the flag");

    data.location.countryCode = "ZZZ";
    TileRegistry.syncIcons(bindings, slots, ctx, true);
    TileRegistry.fillTileReading(TILE_LOCATION, ctx.reading, slots[0], ctx);
    Test.assertEqualMessage(0, icons.count(), "Unknown codes load no resource");
    Test.assertEqualMessage("Wien", ctx.reading.value, "The city remains visible without a flag");
    return true;
}

(:test)
function testLocationFlagGivesPriorityToCityWidth(logger as Test.Logger) as Boolean {
    var icons = new IconBank();
    icons.sync([Rez.Drawables.FlagAUT] as Array<Lang.ResourceId>);
    var flag = icons.get(Rez.Drawables.FlagAUT) as Graphics.BitmapReference;
    var bufRef = Graphics.createBufferedBitmap({:width => 142, :height => 32});
    var dc = (bufRef.get() as Graphics.BufferedBitmap).getDc();

    Test.assertEqualMessage(112, SlotRenderers.drawLocationFlag(dc, flag, 0, 16, 142, 112),
        "An exact fit keeps the 24px flag and 6px gap");
    Test.assertEqualMessage(142, SlotRenderers.drawLocationFlag(dc, flag, 0, 16, 142, 113),
        "One more pixel gives the city the entire line");
    return true;
}

(:test)
function testLocationShortensCityAtTheLastFittingCharacter(logger as Test.Logger) as Boolean {
    WcTestHelper.clearStorage();

    var slots = SlotLayout.createSlots();
    var data = new DataLayer();
    var fonts = new FontBank();
    fonts.load();
    var ctx = new DrawContext(data, new UnitFormatter(), fonts, new IconBank());
    var cfg = ConfigLoader.parse({
        "wcUrl" => "https://ivan-b.com/watch-api/v2/YAFace",
        "s0" => TILE_LOCATION,
    } as Dictionary<String, Object?>, slots);
    data.setFeedMask(cfg.computeEffectiveFeedMask(slots));
    data.syncWatchClusterConfig(cfg, "0.6.1", "fenix847mm", 1000, false, true, true, null);

    var city = "Split-Dalmatia County";
    WatchClusterStore.handleResponse(
        200,
        {"location" => {
            "localityName" => city, "countryCode" => "HRV", "status" => {"statusCode" => 1},
        }} as Dictionary<String, Object?>,
        2000,
        43.508d,
        16.440d,
        null
    );
    data.onBackgroundData(200, 2000, false, true, 2000);
    TileRegistry.syncIcons(cfg.bindings, slots, ctx, true);

    var bufRef = Graphics.createBufferedBitmap({:width => Geometry.SCREEN_SIZE, :height => Geometry.SCREEN_SIZE});
    var dc = (bufRef.get() as Graphics.BufferedBitmap).getDc();
    var banner = slots[SlotLayout.SLOT_TOP_BANNER];
    var font = fonts.bannerFont() as Graphics.FontType;
    var output = new TileDrawRecorder(dc);
    TileRegistry.drawSlot(TILE_LOCATION, output, banner, ctx);

    // fitTextToArea broke at the space and drew "Split-Dalmatia…" with room left on the line.
    Test.assertEqualMessage(1, output.texts.size(), "Draw only the city name");
    var drawn = output.texts[0];
    var cut = drawn.length() - 1;
    Test.assertEqualMessage("…", drawn.substring(cut, drawn.length()), "Mark the shortened city: " + drawn);
    Test.assertMessage(drawn.find("Split-Dalmatia C") == 0, "Keep the letters that fit, not only whole words: " + drawn);
    Test.assertMessage(dc.getTextWidthInPixels(drawn, font) <= banner.w, "The shortened city fits the line");
    var longer = city.substring(0, cut + 1) + "…";
    Test.assertMessage(dc.getTextWidthInPixels(longer, font) > banner.w,
        "One more letter would overflow, so the line is full: " + longer);
    Test.assertEqualMessage(0, output.bitmaps.size(), "A shortened city still takes the flag's room");

    WcTestHelper.clearStorage();
    return true;
}

(:test)
function testLocationTileRendersBannerAndWideCardAcrossUnicodeAndFallbackStates(logger as Test.Logger) as Boolean {
    WcTestHelper.clearStorage();

    var slots = SlotLayout.createSlots();
    var data = new DataLayer();
    var fonts = new FontBank();
    var icons = new IconBank();
    fonts.load();
    var ctx = new DrawContext(data, new UnitFormatter(), fonts, icons);

    var bufRef = Graphics.createBufferedBitmap({:width => Geometry.SCREEN_SIZE, :height => Geometry.SCREEN_SIZE});
    var buf = bufRef.get() as Graphics.BufferedBitmap;
    var dc = buf.getDc();

    var targetSlots = [
        slots[SlotLayout.SLOT_TOP_BANNER],
        slots[SlotLayout.SLOT_SUB_CLOCK],
        slots[SlotLayout.SLOT_CARD_TOP],
        slots[SlotLayout.SLOT_CARD_BOTTOM],
    ] as Array<SlotDef>;

    var cfg = ConfigLoader.parse({
        "wcUrl" => "https://ivan-b.com/watch-api/v2/YAFace",
        "s0" => TILE_LOCATION,
    } as Dictionary<String, Object?>, slots);
    data.setFeedMask(cfg.computeEffectiveFeedMask(slots));
    data.syncWatchClusterConfig(cfg, "0.6.1", "fenix847mm", 1000, false, true, true, null);

    var cold = new TileDrawRecorder(dc);
    TileRegistry.drawSlot(TILE_LOCATION, cold, targetSlots[0], ctx);
    Test.assertMessage(cold.texts.indexOf("--") != -1, "Cold start draws the unavailable token");

    // Exercise accented, Cyrillic, and overflowing names in both layouts.
    var cities = [
        "Vienna", "München", "Київ",
        "Llanfairpwllgwyngyllgogerychwyrndrobwllllantysiliogogogoch",
    ] as Array<String>;
    var countries = ["AUT", "DEU", "UKR", "GBR"] as Array<String>;

    for (var c = 0; c < cities.size(); c++) {
        WatchClusterStore.handleResponse(
            200,
            {"location" => {
                "localityName" => cities[c], "countryCode" => countries[c], "status" => {"statusCode" => 1},
            }} as Dictionary<String, Object?>,
            2000 + c,
            48.208d,
            16.374d,
            null
        );
        data.onBackgroundData(200, 2000 + c, false, true, 2000 + c);
        TileRegistry.syncIcons(cfg.bindings, slots, ctx, c == 0);
        for (var s = 0; s < targetSlots.size(); s++) {
            var output = new TileDrawRecorder(dc);
            TileRegistry.drawSlot(TILE_LOCATION, output, targetSlots[s], ctx);
            Test.assertEqualMessage(1, output.texts.size(), "Draw only the city name");
            if (countries[c].equals("GBR")) {
                Test.assertMessage(output.texts[0].length() > 0 && output.texts[0].length() < cities[c].length(),
                    "An overflowing city is shortened");
                var isCard = targetSlots[s].archetype == SlotLayout.ARCH_WIDE_CARD;
                Test.assertEqualMessage(isCard ? 1 : 0, output.bitmaps.size(),
                    isCard ? "Cards keep the flag off the city's line" : "Banners omit the flag before shortening the city");
            } else {
                Test.assertEqualMessage(cities[c], output.texts[0], "Preserve the localized city name");
                if (countries[c].equals("AUT")) {
                    Test.assertMessage(output.bitmaps.indexOf(icons.get(Rez.Drawables.FlagAUT)) != -1,
                        "Vienna leaves room for the Austrian flag");
                }
            }
        }
    }

    // Smoke-render with bannerUnicode=null to exercise uiSm fallback path cleanly.
    fonts.bannerUnicode = null;
    for (var s = 0; s < targetSlots.size(); s++) {
        TileRegistry.drawSlot(TILE_LOCATION, dc, targetSlots[s], ctx);
    }

    // A rejected key must hide the old city and flag.
    WatchClusterStore.handleResponse(403, null, 3000, null, null, null);
    data.onBackgroundData(403, 3000, false, true, 3000);
    TileRegistry.syncIcons(cfg.bindings, slots, ctx, false);
    for (var s = 0; s < targetSlots.size(); s++) {
        var denied = new TileDrawRecorder(dc);
        TileRegistry.drawSlot(TILE_LOCATION, denied, targetSlots[s], ctx);
        Test.assertMessage(denied.texts.indexOf("AUTH") != -1 && denied.bitmaps.size() == 0,
            "Unauthorized Location draws AUTH without a flag");
    }

    WcTestHelper.clearStorage();
    return true;
}

(:test)
function testLocationCardsGiveTheCityTheWholeWidth(logger as Test.Logger) as Boolean {
    var slots = SlotLayout.createSlots();
    var data = new DataLayer();
    var fonts = new FontBank();
    fonts.load();
    var icons = new IconBank();
    var ctx = new DrawContext(data, new UnitFormatter(), fonts, icons);
    var city = "Split-Dalmatia County";
    data.location.state = DATA_FRESH;
    data.location.cityName = city;
    data.location.countryCode = "HRV";
    TileRegistry.syncIcons([TILE_LOCATION] as Array<TileId>, slots, ctx, true);

    var bufRef = Graphics.createBufferedBitmap({:width => Geometry.SCREEN_SIZE, :height => Geometry.SCREEN_SIZE});
    var dc = (bufRef.get() as Graphics.BufferedBitmap).getDc();

    // card_top: the flag sits centered above the name, which steps down to the compact font instead of shortening.
    var top = slots[SlotLayout.SLOT_CARD_TOP];
    var output = new TileDrawRecorder(dc);
    TileRegistry.drawSlot(TILE_LOCATION, output, top, ctx);
    Test.assertEqualMessage(city, output.texts[0], "card_top shows the whole name");
    Test.assertEqualMessage(1, output.bitmaps.size(), "card_top keeps the flag");
    var flag = output.bitmapRects[0];
    Test.assertEqualMessage(top.x + (top.w / 2), flag[0] + (flag[2] / 2), "The flag is centered over the name");
    Test.assertMessage(flag[1] + flag[3] < output.textYs[0], "The flag is above the name");

    // card_bottom: the flag sits below the name and ends at the backdrop corner above the date.
    var bottom = slots[SlotLayout.SLOT_CARD_BOTTOM];
    output = new TileDrawRecorder(dc);
    TileRegistry.drawSlot(TILE_LOCATION, output, bottom, ctx);
    Test.assertMessage(output.texts[0].find("Split-Dalmatia C") == 0, "card_bottom keeps the letters that fit: " + output.texts[0]);
    Test.assertEqualMessage(1, output.bitmaps.size(), "card_bottom keeps the flag");
    flag = output.bitmapRects[0];
    Test.assertEqualMessage(Geometry.SCREEN_CX + 102, flag[0] + flag[2], "The flag ends at the bottom panel's corner");
    Test.assertEqualMessage(bottom.y + bottom.h - 3, flag[1] + flag[3], "The flag sits on the card's bottom edge");
    Test.assertMessage(output.textYs[0] < flag[1], "The name is above the flag");
    return true;
}
