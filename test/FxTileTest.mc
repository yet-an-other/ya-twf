import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.Test;

(:test)
function testDataLayerFxUnconfiguredMaskingAndFallbackIdentity(logger as Test.Logger) as Boolean {
    WcTestHelper.clearStorage();

    var slots = SlotLayout.createSlots();
    var data = new DataLayer();

    // 1. Identical fxBc/fxTc -> UNCONFIGURED, "FX" identity, FEED_WC_FX masked out of wc_cfg.
    var samePairCfg = ConfigLoader.parse({
        "wcUrl" => "https://ivan-b.com/watch-api/v2/YAFace",
        "fxBc" => "EUR",
        "fxTc" => "EUR",
        "s0" => TILE_LOCATION,
        "s7" => TILE_FX,
    } as Dictionary<String, Object?>, slots);
    // Deliberately pass raw unmasked feed mask to prove DataLayer also enforces FEED_WC_FX masking in wc_cfg.
    data.setFeedMask(DataFeeds.FEED_WC_LOCATION | DataFeeds.FEED_WC_FX);
    data.syncWatchClusterConfig(samePairCfg, "0.9.0", "fenix847mm", 1000, false, true, true, null);

    Test.assertEqualMessage(DATA_UNCONFIGURED, data.fx.state, "Identical pair reports UNCONFIGURED");
    Test.assertMessage(!data.fx.validPair, "Identical pair marks validPair=false");
    Test.assertEqualMessage("FX", data.fx.fallbackLabel(), "Invalid pair fallback identity is FX");
    var cfg1 = WatchClusterStore.readConfig() as Dictionary<String, Object?>;
    Test.assertEqualMessage(0, (cfg1["m"] as Number) & WatchClusterStore.MASK_FX, "FEED_WC_FX masked out of wc_cfg.m");
    Test.assertEqualMessage("", cfg1["bc"], "wc_cfg.bc empty for invalid pair");
    Test.assertEqualMessage("", cfg1["tc"], "wc_cfg.tc empty for invalid pair");

    // 2. Non-3-letter fxBc with only FX bound -> UNCONFIGURED with "FX" identity and deletes temporal event.
    var badCodeCfg = ConfigLoader.parse({
        "wcUrl" => "https://ivan-b.com/watch-api/v2/YAFace",
        "fxBc" => "EU",
        "fxTc" => "USD",
        "s0" => 0,
        "s4" => 0,
        "s7" => TILE_FX,
    } as Dictionary<String, Object?>, slots);
    data.setFeedMask(badCodeCfg.computeEffectiveFeedMask(slots));
    var badAction = data.syncWatchClusterConfig(badCodeCfg, "0.9.0", "fenix847mm", 1100, false, true, false, null);
    Test.assertEqualMessage(DATA_UNCONFIGURED, data.fx.state, "Short currency code reports UNCONFIGURED");
    Test.assertEqualMessage("FX", data.fx.fallbackLabel(), "Short currency code fallback identity is FX");
    Test.assertEqualMessage(SCHED_DELETE, badAction.kind, "Only FX bound with invalid pair deletes temporal event");

    // 3. Valid pair + malformed wcUrl -> UNCONFIGURED with "<BC>/<TC>" identity.
    var badUrlCfg = ConfigLoader.parse({
        "wcUrl" => "http://insecure.example/api",
        "fxBc" => "CHF",
        "fxTc" => "EUR",
        "s7" => TILE_FX,
    } as Dictionary<String, Object?>, slots);
    data.setFeedMask(badUrlCfg.computeEffectiveFeedMask(slots));
    data.syncWatchClusterConfig(badUrlCfg, "0.9.0", "fenix847mm", 1300, false, true, false, null);
    Test.assertEqualMessage(DATA_UNCONFIGURED, data.fx.state, "Malformed wcUrl reports UNCONFIGURED");
    Test.assertMessage(data.fx.validPair, "Valid pair sets validPair=true even when WatchCluster is off");
    Test.assertEqualMessage("CHF/EUR", data.fx.fallbackLabel(), "Valid pair fallback identity is CHF/EUR");

    WcTestHelper.clearStorage();
    return true;
}

(:test)
function testDataLayerFxStalenessHistoryPairResetAndErrors(logger as Test.Logger) as Boolean {
    WcTestHelper.clearStorage();

    var slots = SlotLayout.createSlots();
    var data = new DataLayer();
    var cfg = ConfigLoader.parse({
        "wcUrl" => "https://ivan-b.com/watch-api/v2/YAFace",
        "fxBc" => "EUR",
        "fxTc" => "USD",
        "s0" => 0, "s1" => 0, "s2" => 0, "s3" => 0,
        "s4" => 0, "s5" => 0, "s6" => 0, "s7" => TILE_FX, "s8" => 0,
    } as Dictionary<String, Object?>, slots);
    data.setFeedMask(cfg.computeEffectiveFeedMask(slots));
    data.syncWatchClusterConfig(cfg, "0.9.0", "fenix847mm", 10000, false, true, true, null);

    // Cold start -> UNAVAILABLE with EUR/USD identity.
    Test.assertEqualMessage(DATA_UNAVAILABLE, data.fx.state, "Cold start FX is UNAVAILABLE");
    Test.assertEqualMessage("EUR/USD", data.fx.fallbackLabel(), "Cold start FX identity is EUR/USD");
    Test.assertMessage(data.fx.rate == null, "Cold start FX rate is null");
    Test.assertEqualMessage(0, data.fx.historyRates.size(), "Cold start FX history is empty");
    Test.assertMessage(data.fx.deltaPercent == null, "Cold start FX delta is null");

    // Transient 503 before any cached value -> ERROR.
    WatchClusterStore.handleResponse(503, null, 10100, null, null, "EUR/USD");
    data.onBackgroundData(503, 10100, false, true, 10100);
    Test.assertEqualMessage(DATA_ERROR, data.fx.state, "503 with no cache surfaces ERROR");
    Test.assertEqualMessage(503, data.fx.lastError, "503 recorded in lastError");

    // First valid sample (< 2 samples): FRESH, rate populated, delta still null.
    WatchClusterStore.handleResponse(
        200,
        {"ref-interval" => 15, "exchange" => {"exchangeRate" => 1.080f, "status" => {"statusCode" => 1, "errorCode" => 0}}} as Dictionary<String, Object?>,
        10200,
        null,
        null,
        "EUR/USD"
    );
    data.onBackgroundData(200, 10200, false, true, 10200);
    Test.assertEqualMessage(DATA_FRESH, data.fx.state, "First FX fetch is FRESH");
    Test.assertMessage(data.fx.rate != null && Math.abs((data.fx.rate as Float) - 1.080f) < 0.0001f, "Spot rate stored");
    Test.assertEqualMessage(1, data.fx.historyRates.size(), "1 sample in history");
    Test.assertMessage(data.fx.deltaPercent == null, "< 2 samples keeps deltaPercent null");

    // Subsequent 503 preserves cached rate instead of replacing with ERROR.
    WatchClusterStore.handleResponse(503, null, 10500, null, null, "EUR/USD");
    data.onBackgroundData(503, 10500, false, true, 10500);
    Test.assertEqualMessage(DATA_FRESH, data.fx.state, "Transient 503 preserves cached FX rate");

    // 3-hour (10800s) staleness boundary tested via refreshIfNeeded when ONLY FX is bound.
    data.refreshIfNeeded(10200 + 10800, false);
    Test.assertEqualMessage(DATA_FRESH, data.fx.state, "Exact 10800s (3h) stays FRESH");
    data.refreshIfNeeded(10200 + 10860, false);
    Test.assertEqualMessage(DATA_STALE, data.fx.state, "Past 10800s (3h) transitions to STALE via minute tick");
    Test.assertMessage(data.fx.rate != null, "STALE preserves cached spot rate");

    // Second hourly sample (>= 3600s) activates deltaPercent (newest vs oldest).
    WatchClusterStore.handleResponse(
        200,
        {"ref-interval" => 15, "exchange" => {"exchangeRate" => 1.07568f, "status" => {"statusCode" => 1, "errorCode" => 0}}} as Dictionary<String, Object?>,
        10200 + 3600,
        null,
        null,
        "EUR/USD"
    );
    data.onBackgroundData(200, 10200 + 3600, false, true, 10200 + 3600);
    Test.assertEqualMessage(DATA_FRESH, data.fx.state, "Second sample refreshes state to FRESH");
    Test.assertEqualMessage(2, data.fx.historyRates.size(), "2 samples loaded into FxSnapshot");
    Test.assertMessage(
        data.fx.deltaPercent != null && Math.abs((data.fx.deltaPercent as Float) - (-0.4f)) < 0.01f,
        "2-sample deltaPercent computes -0.4%"
    );

    // HTTP 403 -> UNAUTHORIZED overriding cached rate.
    WatchClusterStore.handleResponse(403, null, 15000, null, null, "EUR/USD");
    data.onBackgroundData(403, 15000, false, true, 15000);
    Test.assertEqualMessage(DATA_UNAUTHORIZED, data.fx.state, "HTTP 403 surfaces UNAUTHORIZED");
    Test.assertMessage(data.fx.rate == null, "UNAUTHORIZED clears exposed FX rate");
    Test.assertEqualMessage("EUR/USD", data.fx.fallbackLabel(), "UNAUTHORIZED preserves EUR/USD identity");

    // Changing wcUrl recovers 403; changing bc/tc clears wc_fx_hist and isolates old EUR/USD rate from GBP/USD.
    var gbpCfg = ConfigLoader.parse({
        "wcUrl" => "https://watch.bdgn.me/watch-api/v2/YAFace",
        "fxBc" => "GBP",
        "fxTc" => "USD",
        "s7" => TILE_FX,
    } as Dictionary<String, Object?>, slots);
    data.setFeedMask(gbpCfg.computeEffectiveFeedMask(slots));
    data.syncWatchClusterConfig(gbpCfg, "0.9.0", "fenix847mm", 16000, false, true, false, null);
    Test.assertMessage(WatchClusterStore.readFxHistory() == null, "Pair change clears wc_fx_hist in Storage");
    Test.assertEqualMessage(DATA_UNAVAILABLE, data.fx.state, "Pair change resets FX state to UNAVAILABLE");
    Test.assertEqualMessage("GBP/USD", data.fx.fallbackLabel(), "Pair change updates identity to GBP/USD");
    Test.assertMessage(data.fx.rate == null, "Old EUR/USD rate does not leak into GBP/USD");
    Test.assertEqualMessage(0, data.fx.historyRates.size(), "Old EUR/USD history cleared in RAM");

    // Cold startup after pair change (wc_data still has old EUR/USD) must still isolate GBP/USD.
    var restarted = new DataLayer();
    restarted.loadWatchClusterFromStorage(16100);
    restarted.setFeedMask(gbpCfg.computeEffectiveFeedMask(slots));
    restarted.syncWatchClusterConfig(gbpCfg, "0.9.0", "fenix847mm", 16100, false, true, true, null);
    Test.assertEqualMessage(DATA_UNAVAILABLE, restarted.fx.state, "Restarted DataLayer rejects mismatched wc_data pair");
    Test.assertMessage(restarted.fx.rate == null, "Restarted DataLayer keeps rate null for new pair");

    WcTestHelper.clearStorage();
    return true;
}

(:test)
function testFxTileBannerReadingAndFallbackIdentity(logger as Test.Logger) as Boolean {
    WcTestHelper.clearStorage();

    var slots = SlotLayout.createSlots();
    var data = new DataLayer();
    var ctx = new DrawContext(data, new UnitFormatter(), new FontBank(), new IconBank());
    var topBanner = slots[SlotLayout.SLOT_TOP_BANNER];
    var subClock = slots[SlotLayout.SLOT_SUB_CLOCK];

    // 1. Invalid pair -> UNCONFIGURED with "FX" fallback label.
    var badCfg = ConfigLoader.parse({
        "fxBc" => "USD",
        "fxTc" => "USD",
        "s0" => TILE_FX,
    } as Dictionary<String, Object?>, slots);
    data.setFeedMask(badCfg.computeEffectiveFeedMask(slots));
    data.syncWatchClusterConfig(badCfg, "0.9.0", "fenix847mm", 1000, false, true, true, null);

    TileRegistry.fillTileReading(TILE_FX, ctx.reading, topBanner, ctx);
    Test.assertEqualMessage(DATA_UNCONFIGURED, ctx.reading.state, "Invalid pair reading state");
    Test.assertMessage(ctx.reading.value == null, "Fallback reading clears value");
    Test.assertEqualMessage("FX", ctx.reading.label, "Invalid pair fallback label is FX");
    Test.assertMessage(ctx.reading.iconId == null && ctx.reading.iconTint == null, "FX is icon-less");
    Test.assertMessage(!ctx.reading.useUnicodeFont, "Fallback reading uses BMFont");

    // 2. Valid pair + malformed wcUrl -> UNCONFIGURED with "<BC>/<TC>" label.
    var offlineCfg = ConfigLoader.parse({
        "wcUrl" => WcTestHelper.OFFLINE_URL,
        "fxBc" => "EUR",
        "fxTc" => "USD",
        "s0" => TILE_FX,
    } as Dictionary<String, Object?>, slots);
    data.setFeedMask(offlineCfg.computeEffectiveFeedMask(slots));
    data.syncWatchClusterConfig(offlineCfg, "0.9.0", "fenix847mm", 1100, false, true, false, null);

    TileRegistry.fillTileReading(TILE_FX, ctx.reading, subClock, ctx);
    Test.assertEqualMessage(DATA_UNCONFIGURED, ctx.reading.state, "Malformed wcUrl reading state");
    Test.assertEqualMessage("EUR / USD", ctx.reading.label, "Valid pair fallback label adds spaces around slash");

    // 3. Configured cold start -> UNAVAILABLE with spaced "<BC> / <TC>" label.
    var liveCfg = ConfigLoader.parse({
        "wcUrl" => "https://ivan-b.com/watch-api/v2/YAFace",
        "fxBc" => "EUR",
        "fxTc" => "USD",
        "s0" => TILE_FX,
        "s1" => TILE_FX,
    } as Dictionary<String, Object?>, slots);
    data.setFeedMask(liveCfg.computeEffectiveFeedMask(slots));
    data.syncWatchClusterConfig(liveCfg, "0.9.0", "fenix847mm", 1200, false, true, false, null);

    TileRegistry.fillTileReading(TILE_FX, ctx.reading, topBanner, ctx);
    Test.assertEqualMessage(DATA_UNAVAILABLE, ctx.reading.state, "Cold start reading state");
    Test.assertEqualMessage("EUR / USD", ctx.reading.label, "Cold start preserves spaced EUR / USD identity");

    // 4. Live spot rate -> label = spaced pair, value = formatted spot rate.
    WatchClusterStore.handleResponse(
        200,
        {"ref-interval" => 15, "exchange" => {"exchangeRate" => 1.08426f, "status" => {"statusCode" => 1, "errorCode" => 0}}} as Dictionary<String, Object?>,
        2000,
        null,
        null,
        "EUR/USD"
    );
    data.onBackgroundData(200, 2000, false, true, 2000);

    TileRegistry.fillTileReading(TILE_FX, ctx.reading, topBanner, ctx);
    Test.assertEqualMessage(DATA_FRESH, ctx.reading.state, "Live FX Banner reading is FRESH");
    Test.assertEqualMessage("EUR / USD", ctx.reading.label, "Live FX Banner label is spaced pair");
    Test.assertEqualMessage("1.08", ctx.reading.value, "Live FX Banner value is formatted 2-decimal spot rate");
    Test.assertMessage(!ctx.reading.useUnicodeFont, "FX uses bitmap numerals");

    // 5. Stale FX (> 3h) still renders identically to FRESH.
    data.refreshFreshness(2000 + DataLayer.WC_FX_STALE_TTL_SEC + 1);
    TileRegistry.fillTileReading(TILE_FX, ctx.reading, subClock, ctx);
    Test.assertEqualMessage(DATA_STALE, ctx.reading.state, "Stale FX Banner reading is STALE");
    Test.assertEqualMessage("EUR / USD", ctx.reading.label, "Stale FX Banner preserves spaced pair");
    Test.assertEqualMessage("1.08", ctx.reading.value, "Stale FX Banner preserves 2-decimal spot rate");

    // 6. HTTP 403 -> UNAUTHORIZED with spaced EUR / USD label.
    WatchClusterStore.handleResponse(403, null, 20000, null, null, "EUR/USD");
    data.onBackgroundData(403, 20000, false, true, 20000);
    TileRegistry.fillTileReading(TILE_FX, ctx.reading, topBanner, ctx);
    Test.assertEqualMessage(DATA_UNAUTHORIZED, ctx.reading.state, "403 FX reading is UNAUTHORIZED");
    Test.assertMessage(ctx.reading.value == null, "403 clears value");
    Test.assertEqualMessage("EUR / USD", ctx.reading.label, "403 preserves spaced EUR / USD fallback label");

    WcTestHelper.clearStorage();
    return true;
}

(:test)
function testFxTileSparklineModeFlatlineGuardColorsAndMaskGeometry(logger as Test.Logger) as Boolean {
    var slots = SlotLayout.createSlots();
    var cardTop = slots[SlotLayout.SLOT_CARD_TOP];
    var cardBottom = SlotLayout.createBottomCard(TILE_FX);

    // With fewer than two samples only the sparkline is hidden. The change reads 0.0%.
    Test.assertEqualMessage(FxTile.FX_SPARK_HIDDEN, FxTile.resolveSparkMode(null), "null rates -> HIDDEN");
    Test.assertEqualMessage(FxTile.FX_SPARK_HIDDEN, FxTile.resolveSparkMode([] as Array<Float>), "0 samples -> HIDDEN");
    Test.assertEqualMessage(FxTile.FX_SPARK_HIDDEN, FxTile.resolveSparkMode([1.08f] as Array<Float>), "1 sample -> HIDDEN");

    // >= 2 samples with min == max -> FLAT neutral #64748B midline with zero-span guard.
    var flatRates = [1.08f, 1.08f, 1.08f] as Array<Float>;
    Test.assertEqualMessage(FxTile.FX_SPARK_FLAT, FxTile.resolveSparkMode(flatRates), "min == max -> FLAT");

    // >= 2 samples with min < max -> TREND with green up, red down, neutral on 0.0% net delta.
    var upRates = [1.00f, 1.10f, 1.05f] as Array<Float>;
    Test.assertEqualMessage(FxTile.FX_SPARK_TREND, FxTile.resolveSparkMode(upRates), "min < max -> TREND");

    var upPts = FxTile.mapSparklinePoints(upRates, 274, 402, 323, 336);
    Test.assertEqualMessage(274, upPts[0][0], "Oldest rate at the left edge");
    Test.assertEqualMessage(338, upPts[1][0], "Middle sample halfway across");
    Test.assertEqualMessage(402, upPts[2][0], "Newest rate at the right edge");
    Test.assertEqualMessage(336, upPts[0][1], "Minimum rate maps to bottomY");
    Test.assertEqualMessage(323, upPts[1][1], "The peak occurs before the last sample");
    Test.assertMessage(upPts[2][1] >= 329 && upPts[2][1] <= 330, "The rate falls back to the midpoint");

    // The full-size rate and change must clear the dial and fit inside each card's clip.
    var botSparkLeft = FxTile.wideCardSparkLeftX(cardBottom);
    var dialSlot = slots[SlotLayout.SLOT_BOTTOM_DIAL];
    Test.assertMessage(
        botSparkLeft > dialSlot.cx + dialSlot.rOuter,
        "card_bottom FX block clears bottom_dial r=48 outer tangent"
    );
    var stepsCy = slots[SlotLayout.SLOT_COMPACT_RIGHT].y + SlotRenderers.COMPACT_ROW_CY_OFFSET;
    Test.assertEqualMessage(stepsCy, FxTile.wideCardTopRowCy(cardBottom), "FX rate aligns with Steps");
    var cards = [cardTop, cardBottom] as Array<SlotDef>;
    for (var c = 0; c < cards.size(); c++) {
        var card = cards[c];
        var rateCy = FxTile.wideCardTopRowCy(card);
        var deltaCy = FxTile.wideCardDeltaCy(card);
        Test.assertMessage(deltaCy - rateCy >= 23 + 9, "Leave at least 9px between rate and change");
        Test.assertMessage(deltaCy + 11 < card.y + card.h, "Change fits inside clip edge");
    }
    Test.assertMessage(FxTile.wideCardSparkLeftX(cardTop) < cardTop.x + 12, "card_top sparkline uses full unmasked width");

    return true;
}

(:test)
function testFxTileWideCardAndBannerRenderingAcrossStates(logger as Test.Logger) as Boolean {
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

    var bottom = SlotLayout.createBottomCard(TILE_FX);
    var leftX = FxTile.wideCardSparkLeftX(bottom);
    var rightEdge = bottom.x + bottom.w;
    var pairW = dc.getTextWidthInPixels("EUR / RUB", fonts.uiSm as Graphics.FontReference);
    var rateW = dc.getTextWidthInPixels("88.60", fonts.valMd as Graphics.FontReference);
    var rateX = FxTile.wideCardRateX(leftX, rightEdge - FxTile.DELTA_RIGHT_SHIFT, pairW, rateW);
    var pairX = rateX - pairW - FxTile.PAIR_RATE_GAP;
    Test.assertMessage(pairX >= bottom.x && pairX < leftX, "EUR / RUB uses the space above the dial");
    Test.assertEqualMessage(rightEdge - 4, rateX + rateW, "Full-size 88.60 leaves room to offset the change");

    var targetSlots = [
        slots[SlotLayout.SLOT_TOP_BANNER],
        slots[SlotLayout.SLOT_SUB_CLOCK],
        slots[SlotLayout.SLOT_CARD_TOP],
        bottom,
    ] as Array<SlotDef>;

    // 1. Invalid pair UNCONFIGURED fallback across all 4 slots.
    var badCfg = ConfigLoader.parse({
        "fxBc" => "EUR",
        "fxTc" => "EUR",
        "s7" => TILE_FX,
    } as Dictionary<String, Object?>, slots);
    data.setFeedMask(badCfg.computeEffectiveFeedMask(slots));
    data.syncWatchClusterConfig(badCfg, "0.9.0", "fenix847mm", 1000, false, true, true, null);
    for (var s = 0; s < targetSlots.size(); s++) {
        TileRegistry.drawSlot(TILE_FX, dc, targetSlots[s], ctx);
    }

    // 2. Valid pair cold start (UNAVAILABLE) + 1 sample (neutral 0.0%, no sparkline).
    var cfg = ConfigLoader.parse({
        "wcUrl" => "https://ivan-b.com/watch-api/v2/YAFace",
        "fxBc" => "EUR",
        "fxTc" => "USD",
        "s0" => TILE_FX,
        "s1" => TILE_FX,
        "s4" => TILE_FX,
        "s7" => TILE_FX,
    } as Dictionary<String, Object?>, slots);
    data.setFeedMask(cfg.computeEffectiveFeedMask(slots));
    data.syncWatchClusterConfig(cfg, "0.9.0", "fenix847mm", 2000, false, true, false, null);
    for (var s = 0; s < targetSlots.size(); s++) {
        TileRegistry.drawSlot(TILE_FX, dc, targetSlots[s], ctx);
    }

    WatchClusterStore.handleResponse(
        200,
        {"ref-interval" => 15, "exchange" => {"exchangeRate" => 1.0842f, "status" => {"statusCode" => 1, "errorCode" => 0}}} as Dictionary<String, Object?>,
        10000,
        null,
        null,
        "EUR/USD"
    );
    data.onBackgroundData(200, 10000, false, true, 10000);
    var first = new TileDrawRecorder(dc);
    TileRegistry.drawSlot(TILE_FX, first, bottom, ctx);
    Test.assertMessage(first.texts.indexOf("1.08") != -1, "Draw the first exchange rate");
    Test.assertMessage(first.texts.indexOf("0.0") != -1 && first.texts.indexOf("%") != -1,
        "One sample shows 0.0% change");
    Test.assertMessage(!first.horizontalLine, "One sample has no flat sparkline");
    for (var s = 0; s < targetSlots.size(); s++) {
        TileRegistry.drawSlot(TILE_FX, dc, targetSlots[s], ctx);
    }

    // 3. Flatline (2 identical hourly samples: min == max -> neutral midline, no fill, 0.0%).
    WatchClusterStore.handleResponse(
        200,
        {"ref-interval" => 15, "exchange" => {"exchangeRate" => 1.0842f, "status" => {"statusCode" => 1, "errorCode" => 0}}} as Dictionary<String, Object?>,
        13600,
        null,
        null,
        "EUR/USD"
    );
    data.onBackgroundData(200, 13600, false, true, 13600);
    var flat = new TileDrawRecorder(dc);
    TileRegistry.drawSlot(TILE_FX, flat, bottom, ctx);
    Test.assertMessage(flat.horizontalLine, "Two identical samples draw a horizontal sparkline");
    Test.assertEqualMessage(Colors.fxFlat, flat.lineColors[0], "Flat trend uses fxFlat");
    for (var s = 0; s < targetSlots.size(); s++) {
        TileRegistry.drawSlot(TILE_FX, dc, targetSlots[s], ctx);
    }

    // 4. Downtrend + full 24-sample history filled sparkline.
    for (var i = 0; i < 24; i++) {
        var ts = 17200 + (i * 3600);
        var rate = 1.0950f - (i.toFloat() * 0.0005f) + (((i % 3) - 1).toFloat() * 0.0008f);
        WatchClusterStore.handleResponse(
            200,
            {"ref-interval" => 15, "exchange" => {"exchangeRate" => rate, "status" => {"statusCode" => 1, "errorCode" => 0}}} as Dictionary<String, Object?>,
            ts,
            null,
            null,
            "EUR/USD"
        );
    }
    data.onBackgroundData(200, 17200 + (23 * 3600), false, true, 17200 + (23 * 3600));
    Test.assertEqualMessage(24, data.fx.historyRates.size(), "24-sample history loaded for rendering");
    // The line may have the same shade for every trend. The fill still follows the displayed change.
    var changes = [10.0f, -0.4f, -0.02f] as Array<Float>;
    var fills = [0x123456, 0x234567, 0x345678] as Array<Number>;
    var classicLines = [Colors.fxUp, Colors.fxDown, Colors.fxFlat] as Array<Number>;
    var savedDelta = data.fx.deltaPercent;
    try {
        for (var i = 0; i < changes.size(); i++) {
            data.fx.deltaPercent = changes[i];
            var classic = new TileDrawRecorder(dc);
            TileRegistry.drawSlot(TILE_FX, classic, bottom, ctx);
            Test.assertEqualMessage(classicLines[i], classic.lineColors[0], "Classic line follows the rounded change");
        }
        Colors.fxUp = 0xABCDEF;
        Colors.fxDown = 0xABCDEF;
        Colors.fxFlat = 0xABCDEF;
        Colors.fxUpFill = fills[0];
        Colors.fxDownFill = fills[1];
        Colors.fxFlatFill = fills[2];
        for (var i = 0; i < changes.size(); i++) {
            data.fx.deltaPercent = changes[i];
            var trend = new TileDrawRecorder(dc);
            TileRegistry.drawSlot(TILE_FX, trend, bottom, ctx);
            Test.assertEqualMessage(fills[i], trend.polygonColor, "Fill follows the rounded change");
            Test.assertEqualMessage(0xABCDEF, trend.lineColors[0], "Line takes the active trend color");
        }
    } finally {
        data.fx.deltaPercent = savedDelta;
        ColorSchemes.apply(0);
    }
    for (var s = 0; s < targetSlots.size(); s++) {
        TileRegistry.drawSlot(TILE_FX, dc, targetSlots[s], ctx);
    }
    // Smoke-render the bottom dial immediately after FX.
    var dialSlot = slots[SlotLayout.SLOT_BOTTOM_DIAL];
    dc.setColor(Colors.dialDisc, Graphics.COLOR_TRANSPARENT);
    dc.fillCircle(dialSlot.cx, dialSlot.cy, dialSlot.rOuter);
    TileRegistry.drawSlot(TILE_SUN_EVENT, dc, dialSlot, ctx);

    // 5. Stack wide currency codes beside a full-size sub-0.01 rate.
    var wideCfg = ConfigLoader.parse({
        "wcUrl" => "https://ivan-b.com/watch-api/v2/YAFace",
        "fxBc" => "WMW",
        "fxTc" => "MWM",
        "s7" => TILE_FX,
    } as Dictionary<String, Object?>, slots);
    data.syncWatchClusterConfig(wideCfg, "0.9.0", "fenix847mm", 200000, false, true, false, null);
    WatchClusterStore.handleResponse(
        200,
        {"ref-interval" => 15, "exchange" => {"exchangeRate" => 0.00640f, "status" => {"statusCode" => 1, "errorCode" => 0}}} as Dictionary<String, Object?>,
        200000,
        null,
        null,
        "WMW/MWM"
    );
    WatchClusterStore.handleResponse(
        200,
        {"ref-interval" => 15, "exchange" => {"exchangeRate" => 0.00658f, "status" => {"statusCode" => 1, "errorCode" => 0}}} as Dictionary<String, Object?>,
        203600,
        null,
        null,
        "WMW/MWM"
    );
    data.onBackgroundData(200, 203600, false, true, 203600);
    for (var s = 0; s < targetSlots.size(); s++) {
        TileRegistry.drawSlot(TILE_FX, dc, targetSlots[s], ctx);
    }

    // 6. HTTP 403 UNAUTHORIZED fallback rendering.
    WatchClusterStore.handleResponse(403, null, 205000, null, null, "WMW/MWM");
    data.onBackgroundData(403, 205000, false, true, 205000);
    for (var s = 0; s < targetSlots.size(); s++) {
        TileRegistry.drawSlot(TILE_FX, dc, targetSlots[s], ctx);
    }

    WcTestHelper.clearStorage();
    return true;
}

(:test)
function testFxSubClockSwapsThePairForAnExchangeIcon(logger as Test.Logger) as Boolean {
    var slots = SlotLayout.createSlots();
    var data = new DataLayer();
    var fonts = new FontBank();
    fonts.load();
    var icons = new IconBank();
    var ctx = new DrawContext(data, new UnitFormatter(), fonts, icons);
    var fx = data.fx;
    fx.state = DATA_FRESH;
    fx.pair = "EUR/USD";
    fx.validPair = true;
    fx.rate = 1.0888f;
    var subClock = slots[SlotLayout.SLOT_SUB_CLOCK];
    var topBanner = slots[SlotLayout.SLOT_TOP_BANNER];

    TileRegistry.fillTileReading(TILE_FX, ctx.reading, subClock, ctx);
    Test.assertEqualMessage(Rez.Drawables.IcExchange, ctx.reading.iconId, "sub_clock leads with the exchange icon");
    Test.assertEqualMessage("1.09", ctx.reading.value, "sub_clock keeps the rate");
    TileRegistry.fillTileReading(TILE_FX, ctx.reading, topBanner, ctx);
    Test.assertMessage(ctx.reading.iconId == null, "top_banner has room for the pair");
    Test.assertEqualMessage("EUR / USD", ctx.reading.label, "top_banner keeps the pair");

    var subIcons = TileRegistry.getSlotIconIds(TILE_FX, subClock);
    Test.assertMessage(subIcons.size() == 1 && subIcons[0] == Rez.Drawables.IcExchange, "Bind loads the exchange icon");
    Test.assertEqualMessage(0, TileRegistry.getSlotIconIds(TILE_FX, topBanner).size(), "top_banner loads no icon");

    icons.sync(subIcons);
    var bufRef = Graphics.createBufferedBitmap({:width => Geometry.SCREEN_SIZE, :height => Geometry.SCREEN_SIZE});
    var output = new TileDrawRecorder((bufRef.get() as Graphics.BufferedBitmap).getDc());
    TileRegistry.drawSlot(TILE_FX, output, subClock, ctx);
    Test.assertEqualMessage(1, output.texts.size(), "Only the rate is text");
    Test.assertEqualMessage("1.09", output.texts[0], "The rate follows the icon");
    Test.assertEqualMessage(1, output.bitmapTints.size(), "The exchange icon is drawn");
    Test.assertEqualMessage(Colors.textLabel, output.bitmapTints[0], "The icon takes the pair's color");
    return true;
}
