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
    var uncfg = ConfigLoader.parse({"wcKey" => "", "s0" => TILE_LOCATION} as Dictionary<String, Object?>, slots);
    data.setFeedMask(uncfg.computeEffectiveFeedMask(slots));
    data.syncWatchClusterConfig(uncfg, "0.6.1", 1000, false, true, true, null);

    TileRegistry.fillTileReading(TILE_LOCATION, ctx.reading, topBanner, ctx);
    Test.assertEqualMessage(DATA_UNCONFIGURED, ctx.reading.state, "Unconfigured Location state");
    Test.assertMessage(ctx.reading.value == null, "Unconfigured Location has null value");
    Test.assertEqualMessage("LOC", ctx.reading.label, "UNCONFIGURED shows LOC fallback label");
    Test.assertMessage(ctx.reading.iconId == null && ctx.reading.iconTint == null, "Location is icon-less");
    Test.assertMessage(!ctx.reading.useUnicodeFont, "Fallback state does not require Unicode font");

    // 2. Configured cold start with no cached city -> DATA_UNAVAILABLE with NO label (bare "--").
    var cfg = ConfigLoader.parse({
        "wcKey" => "tok-loc",
        "wcUrl" => "https://ivan-b.com/watch-api/v2/YAFace",
        "s0" => TILE_LOCATION,
    } as Dictionary<String, Object?>, slots);
    data.setFeedMask(cfg.computeEffectiveFeedMask(slots));
    data.syncWatchClusterConfig(cfg, "0.6.1", 1000, false, true, false, null);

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
        "location" => {"cityName" => "München, Deutschland", "status" => {"statusCode" => 1, "errorCode" => 0}},
    } as Dictionary<String, Object?>;
    data.updateGps(48.135d, 11.582d, 2000);
    WatchClusterStore.handleResponse(200, payload, 2000, 48.135d, 11.582d, null);
    data.onBackgroundData(200, 2000, false, true, 2000);

    TileRegistry.fillTileReading(TILE_LOCATION, ctx.reading, topBanner, ctx);
    Test.assertEqualMessage(DATA_FRESH, ctx.reading.state, "Fresh Location state");
    Test.assertEqualMessage("München, Deutschland", ctx.reading.value, "Fresh Location preserves Unicode cityName");
    Test.assertMessage(ctx.reading.label == null, "Live Location omits LOC prefix");
    Test.assertMessage(ctx.reading.useUnicodeFont, "Live Location requests bannerUnicode VectorFont");

    // Verify TileReading.reset() clears useUnicodeFont so subsequent Tiles stay on BMFont.
    ctx.reading.reset();
    Test.assertMessage(!ctx.reading.useUnicodeFont, "TileReading.reset clears useUnicodeFont");

    // 5. Stale via >0.05 deg GPS drift still renders value identically with useUnicodeFont=true.
    data.updateGps(48.200d, 11.582d, 2500);
    TileRegistry.fillTileReading(TILE_LOCATION, ctx.reading, cardTop, ctx);
    Test.assertEqualMessage(DATA_STALE, ctx.reading.state, "Drifted Location state is STALE");
    Test.assertEqualMessage("München, Deutschland", ctx.reading.value, "Stale Location preserves cityName");
    Test.assertMessage(ctx.reading.label == null, "Stale Location omits LOC prefix");
    Test.assertMessage(ctx.reading.useUnicodeFont, "Stale Location still requests bannerUnicode");

    // 6. HTTP 403 -> DATA_UNAUTHORIZED with "LOC" fallback label even when cache existed.
    WatchClusterStore.handleResponse(403, null, 3000, 48.200d, 11.582d, null);
    data.onBackgroundData(403, 3000, false, true, 3000);
    TileRegistry.fillTileReading(TILE_LOCATION, ctx.reading, topBanner, ctx);
    Test.assertEqualMessage(DATA_UNAUTHORIZED, ctx.reading.state, "403 Location state is UNAUTHORIZED");
    Test.assertMessage(ctx.reading.value == null, "UNAUTHORIZED clears display value");
    Test.assertEqualMessage("LOC", ctx.reading.label, "UNAUTHORIZED shows LOC fallback label");
    Test.assertMessage(!ctx.reading.useUnicodeFont, "UNAUTHORIZED uses BMFont fallback token");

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

    var bufRef = Graphics.createBufferedBitmap({:width => 454, :height => 454});
    var buf = bufRef.get() as Graphics.BufferedBitmap;
    var dc = buf.getDc();

    var targetSlots = [
        slots[SlotLayout.SLOT_TOP_BANNER],
        slots[SlotLayout.SLOT_SUB_CLOCK],
        slots[SlotLayout.SLOT_CARD_TOP],
        slots[SlotLayout.SLOT_CARD_BOTTOM],
    ] as Array<SlotDef>;

    var cfg = ConfigLoader.parse({
        "wcKey" => "tok-render",
        "wcUrl" => "https://ivan-b.com/watch-api/v2/YAFace",
        "s0" => TILE_LOCATION,
    } as Dictionary<String, Object?>, slots);
    data.setFeedMask(cfg.computeEffectiveFeedMask(slots));
    data.syncWatchClusterConfig(cfg, "0.6.1", 1000, false, true, true, null);

    // Smoke-render across accented, Cyrillic, and 64-char overflowing city names in Banner and WideCard.
    var cities = [
        "Vienna, Austria",
        "München, Deutschland",
        "Київ, Україна",
        "San Francisco Metropolitan Area, California, United States of Am",
    ] as Array<String>;

    for (var c = 0; c < cities.size(); c++) {
        WatchClusterStore.handleResponse(
            200,
            {"ref-interval" => 15, "location" => {"cityName" => cities[c], "status" => {"statusCode" => 1, "errorCode" => 0}}} as Dictionary<String, Object?>,
            2000 + c,
            48.208d,
            16.374d,
            null
        );
        data.onBackgroundData(200, 2000 + c, false, true, 2000 + c);
        for (var s = 0; s < targetSlots.size(); s++) {
            TileRegistry.drawSlot(TILE_LOCATION, dc, targetSlots[s], ctx);
        }
    }

    // Smoke-render with bannerUnicode=null to exercise uiSm fallback path cleanly.
    fonts.bannerUnicode = null;
    for (var s = 0; s < targetSlots.size(); s++) {
        TileRegistry.drawSlot(TILE_LOCATION, dc, targetSlots[s], ctx);
    }

    // Smoke-render UNAUTHORIZED and UNAVAILABLE fallback states in Banner and WideCard.
    WatchClusterStore.handleResponse(403, null, 3000, null, null, null);
    data.onBackgroundData(403, 3000, false, true, 3000);
    for (var s = 0; s < targetSlots.size(); s++) {
        TileRegistry.drawSlot(TILE_LOCATION, dc, targetSlots[s], ctx);
    }

    WcTestHelper.clearStorage();
    return true;
}
