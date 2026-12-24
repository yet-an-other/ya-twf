import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.Test;

(:test)
function testCompactMetricSubWidthAndProgressRules(logger as Test.Logger) as Boolean {
    // Sub-width threshold: w < 100 stacks vertically with no progress bar; w >= 100 draws horizontal row + progress bar.
    Test.assertEqualMessage(
        SlotRenderers.COMPACT_STACK,
        SlotRenderers.compactMetricMode(82),
        "s5 compact_hr (82px) uses vertical stack"
    );
    Test.assertEqualMessage(
        SlotRenderers.COMPACT_STACK,
        SlotRenderers.compactMetricMode(99),
        "99px still uses vertical stack"
    );
    Test.assertEqualMessage(
        SlotRenderers.COMPACT_ROW,
        SlotRenderers.compactMetricMode(100),
        "100px switches to horizontal row"
    );
    Test.assertEqualMessage(
        SlotRenderers.COMPACT_ROW,
        SlotRenderers.compactMetricMode(Geometry.COMPACT_RIGHT_W),
        "s6 wide_steps uses horizontal row"
    );

    // Narrow CompactMetric never draws a progress bar even with live progress.
    Test.assertMessage(
        !SlotRenderers.shouldDrawCompactProgress(82, DATA_FRESH, 0.75f),
        "w < 100 omits progress bar even when progress != null"
    );
    Test.assertMessage(
        !SlotRenderers.shouldDrawCompactProgress(99, DATA_FRESH, 0.50f),
        "99px omits progress bar"
    );

    // Wide CompactMetric draws progress bar for FRESH and STALE when progress != null.
    Test.assertMessage(
        SlotRenderers.shouldDrawCompactProgress(134, DATA_FRESH, 0.75f),
        "w >= 100 draws progress bar when FRESH and progress != null"
    );
    Test.assertMessage(
        SlotRenderers.shouldDrawCompactProgress(134, DATA_STALE, 0.75f),
        "STALE draws progress bar identically to FRESH"
    );
    Test.assertMessage(
        !SlotRenderers.shouldDrawCompactProgress(134, DATA_FRESH, null),
        "w >= 100 omits progress bar when progress == null"
    );

    // Fallback states always omit progress bars.
    var fallbackStates = [DATA_UNAVAILABLE, DATA_ERROR, DATA_UNAUTHORIZED, DATA_UNCONFIGURED] as Array<DataState>;
    for (var i = 0; i < fallbackStates.size(); i++) {
        Test.assertMessage(
            !SlotRenderers.shouldDrawCompactProgress(134, fallbackStates[i], 0.50f),
            "Fallback state must omit CompactMetric progress bar"
        );
    }

    return true;
}

(:test)
function testFallbackTokensLabelsAndIconsUseTheirRoles(logger as Test.Logger) as Boolean {
    var fonts = new FontBank();
    fonts.load();
    var icons = new IconBank();
    icons.sync([Rez.Drawables.IcHeartRate] as Array<Lang.ResourceId>);
    var ctx = new DrawContext(new DataLayer(), new UnitFormatter(), fonts, icons);
    var slot = SlotLayout.createSlots()[SlotLayout.SLOT_TOP_BANNER];
    var buf = Graphics.createBufferedBitmap({:width => Geometry.SCREEN_SIZE, :height => Geometry.SCREEN_SIZE});
    var dc = (buf.get() as Graphics.BufferedBitmap).getDc();
    try {
        Colors.fallbackNoData = 0x112233;
        Colors.fallbackError = 0x445566;
        Colors.fallbackUnauthorized = 0x778899;
        Colors.fallbackIcon = 0xAABBCC;
        var states = [DATA_UNAVAILABLE, DATA_ERROR, DATA_UNCONFIGURED, DATA_UNAUTHORIZED] as Array<DataState>;
        var tokens = ["--", "ERR", "CFG", "AUTH"] as Array<String>;
        var colors = [Colors.fallbackNoData, Colors.fallbackError, Colors.fallbackError, Colors.fallbackUnauthorized];
        ctx.reading.label = "UTC";
        for (var i = 0; i < states.size(); i++) {
            var out = new TileDrawRecorder(dc);
            SlotRenderers.drawFallbackState(out, slot, states[i], ctx);
            Test.assertEqualMessage(colors[i], out.textColor(tokens[i]), "Fallback token " + tokens[i]);
            Test.assertEqualMessage(Colors.fallbackNoData, out.textColor("UTC"), "Fallback label stays muted");
        }
        var heart = new TileDrawRecorder(dc);
        TileRegistry.drawSlot(TILE_HEART_RATE, heart, slot, ctx);
        Test.assertEqualMessage(Colors.fallbackIcon, heart.bitmapTints[0], "Missing heart rate mutes its icon");
    } finally {
        ColorSchemes.apply(0);
    }
    return true;
}

(:test)
function testUniformFallbackColorsAndIconPolicy(logger as Test.Logger) as Boolean {
    Test.assertEqualMessage(Colors.fallbackNoData, SlotRenderers.fallbackColor(DATA_UNAVAILABLE), "UNAVAILABLE HP color");
    Test.assertEqualMessage(Colors.fallbackError, SlotRenderers.fallbackColor(DATA_ERROR), "ERROR HP color");
    Test.assertEqualMessage(Colors.fallbackUnauthorized, SlotRenderers.fallbackColor(DATA_UNAUTHORIZED), "UNAUTHORIZED HP color");
    Test.assertEqualMessage(Colors.fallbackError, SlotRenderers.fallbackColor(DATA_UNCONFIGURED), "UNCONFIGURED HP color");

    // Fallback keeps monochrome icons (non-null iconTint) and never draws multicolor sprites (null iconTint).
    Test.assertMessage(
        SlotRenderers.shouldDrawFallbackIcon(Rez.Drawables.IcBodyBattery, 0xDCE5EE),
        "HP fallback keeps monochrome icon"
    );
    Test.assertMessage(
        !SlotRenderers.shouldDrawFallbackIcon(Rez.Drawables.IcBodyBattery, null),
        "HP fallback must never draw untinted multicolor sprite"
    );
    Test.assertMessage(
        !SlotRenderers.shouldDrawFallbackIcon(null, 0xDCE5EE),
        "Null iconId draws no icon"
    );

    // Multi-stop Body Battery arc and 240-deg wrap-around sweep checks.
    Test.assertEqualMessage(0, SlotRenderers.arcLitSegments(0.0f, 24), "0.0 progress lights 0 segments");
    Test.assertEqualMessage(1, SlotRenderers.arcLitSegments(0.01f, 24), "Tiny positive progress lights >= 1 segment");
    Test.assertEqualMessage(24, SlotRenderers.arcLitSegments(1.0f, 24), "1.0 progress lights all segments");
    Test.assertEqualMessage(330, SlotRenderers.wrapDeg(-30), "wrapDeg normalizes negative angle");
    Test.assertEqualMessage(240, SlotRenderers.arcSweepDeg(210, 330, Graphics.ARC_CLOCKWISE), "210->330 CW is 240 deg");
    Test.assertEqualMessage(180, SlotRenderers.arcSweepDeg(180, 0, Graphics.ARC_CLOCKWISE), "180->0 CW is 180 deg");
    var leftColor = SlotRenderers.bodyBatterySegmentColor(0, 24);
    var rightColor = SlotRenderers.bodyBatterySegmentColor(23, 24);
    Test.assertEqual(Colors.gaugeLow, leftColor);
    Test.assertEqual(Colors.gaugeHigh, rightColor);

    // Round before reversing the stress ramp, even at a half-percent boundary.
    Test.assertEqual(SlotRenderers.gaugeRamp(13, 100), SlotRenderers.stepsProgressColor(0.125f));
    Test.assertEqual(SlotRenderers.gaugeRamp(87, 100), SlotRenderers.stressProgressColor(0.125f));
    Test.assertEqualMessage(Colors.gaugeLow, SlotRenderers.stepsProgressColor(0.0f), "Steps ramp 0% uses gaugeLow");
    Test.assertEqualMessage(Colors.gaugeHigh, SlotRenderers.stepsProgressColor(1.0f), "Steps ramp 100% uses gaugeHigh");
    Test.assertEqualMessage(Colors.gaugeHigh, SlotRenderers.stressProgressColor(0.0f), "Stress ramp 0% uses gaugeHigh");
    Test.assertEqualMessage(Colors.gaugeLow, SlotRenderers.stressProgressColor(1.0f), "Stress ramp 100% uses gaugeLow");
    Test.assertEqualMessage(Colors.gaugeHigh, SlotRenderers.stressSegmentColor(0, 60), "Stress dial tick 0 uses gaugeHigh");
    Test.assertEqualMessage(Colors.gaugeLow, SlotRenderers.stressSegmentColor(59, 60), "Stress dial last tick uses gaugeLow");

    return true;
}

(:test)
function testScalarSlotColorRoles(logger as Test.Logger) as Boolean {
    var data = new DataLayer();
    var fonts = new FontBank();
    fonts.load();
    var icons = new IconBank();
    icons.sync([Rez.Drawables.IcSteps, Rez.Drawables.IcHeartRate, Rez.Drawables.IcBodyBattery,
        Rez.Drawables.IcStress, Rez.Drawables.IcSunset] as Array<Lang.ResourceId>);
    var ctx = new DrawContext(data, new UnitFormatter(), fonts, icons);
    var slots = SlotLayout.createSlots();
    var buf = Graphics.createBufferedBitmap({:width => Geometry.SCREEN_SIZE, :height => Geometry.SCREEN_SIZE});
    var dc = (buf.get() as Graphics.BufferedBitmap).getDc();
    try {
        Colors.textValue = 0x112233;
        Colors.textLabel = 0x223344;
        Colors.tileSteps = 0x334455;
        Colors.tileHeart = 0x445566;
        Colors.tileBodyBattery = 0x556677;
        Colors.tileSun = 0x667788;
        Colors.gaugeLow = 0x778899;
        Colors.gaugeMid = 0x8899AA;
        Colors.gaugeHigh = 0x99AABB;
        Colors.gaugeTrack = 0xAABBCC;
        Colors.gaugeTrackInner = 0xBBCCDD;
        Colors.gaugeNotch = 0xCCDDEE;
        Colors.dialTick = 0xDDEEFF;

        data.updateSteps(500, 1000, 1000);
        var out = new TileDrawRecorder(dc);
        TileRegistry.drawSlot(TILE_STEPS, out, slots[SlotLayout.SLOT_COMPACT_RIGHT], ctx);
        Test.assertEqualMessage(Colors.textValue, out.textColor("500"), "Steps count");
        Test.assertEqualMessage(Colors.textLabel, out.textColor("50%"), "Steps percentage");
        Test.assertEqualMessage(Colors.tileSteps, out.bitmapTints[0], "Steps icon");
        Test.assertEqualMessage(Colors.gaugeTrack, out.bars[0][4], "Steps track");
        Test.assertEqualMessage(Colors.gaugeMid, out.bars[1][4], "Halfway to goal");

        data.updateHeartRate(80, 1000);
        out = new TileDrawRecorder(dc);
        TileRegistry.drawSlot(TILE_HEART_RATE, out, slots[SlotLayout.SLOT_COMPACT_LEFT], ctx);
        Test.assertEqualMessage(Colors.tileHeart, out.bitmapTints[0], "Heart icon");

        data.updateBodyBattery(50, 1000, 1000);
        out = new TileDrawRecorder(dc);
        TileRegistry.drawSlot(TILE_BODY_BATTERY, out, slots[SlotLayout.SLOT_CARD_TOP], ctx);
        Test.assertEqualMessage(Colors.tileBodyBattery, out.bitmapTints[0], "Body Battery icon");
        Test.assertEqualMessage(Colors.tileBodyBattery, out.bars[1][4], "Body Battery bar");
        out = new TileDrawRecorder(dc);
        TileRegistry.drawSlot(TILE_BODY_BATTERY, out, slots[SlotLayout.SLOT_GAUGE_LEFT], ctx);
        Test.assertEqualMessage(Colors.gaugeLow, out.arcColors[0], "Body Battery starts low");
        Test.assertMessage(out.arcColors.indexOf(Colors.gaugeTrack) != -1, "Outer gauge track");

        ctx.isAod = true;
        data.updateStress(40, 1000, 1000);
        out = new TileDrawRecorder(dc);
        TileRegistry.drawSlot(TILE_STRESS, out, slots[SlotLayout.SLOT_BOTTOM_DIAL], ctx);
        Test.assertEqualMessage(Colors.gaugeHigh, out.arcColors[0], "Stress starts high");
        Test.assertMessage(out.arcColors.indexOf(Colors.dialTick) != -1, "Unlit dial ticks");
        data.updateSunEvent(1736962440, 17, 34, false, 0.72f, 0.25f, 0.75f, 1736944440);
        out = new TileDrawRecorder(dc);
        TileRegistry.drawSlot(TILE_SUN_EVENT, out, slots[SlotLayout.SLOT_GAUGE_RIGHT], ctx);
        Test.assertEqualMessage(Colors.tileSun, out.bitmapTints[0], "Sun icon");
        Test.assertMessage(out.arcColors.indexOf(Colors.tileSun) != -1, "Daylight arc");
        Test.assertMessage(out.arcColors.indexOf(Colors.gaugeTrackInner) != -1, "Inner gauge track");
        Test.assertMessage(out.lineColors.indexOf(Colors.gaugeNotch) != -1, "Current time tick edge");
    } finally {
        ColorSchemes.apply(0);
    }
    return true;
}

(:test)
function testGradientTileIconMatchesProgressTipAndNumberKeepsValueColor(logger as Test.Logger) as Boolean {
    var data = new DataLayer();
    var fonts = new FontBank();
    var icons = new IconBank();
    fonts.load();
    icons.sync([Rez.Drawables.IcBodyBattery, Rez.Drawables.IcStress] as Array<Lang.ResourceId>);
    var ctx = new DrawContext(data, new UnitFormatter(), fonts, icons);
    var slots = SlotLayout.createSlots();
    var bufRef = Graphics.createBufferedBitmap({:width => 200, :height => 360});
    var dc = (bufRef.get() as Graphics.BufferedBitmap).getDc();

    var tracks = [
        Colors.gaugeTrack,
        Colors.gaugeTrackInner,
        Colors.dialTick,
    ] as Array<Number>;
    var tiles = [TILE_BODY_BATTERY, TILE_STRESS] as Array<TileId>;
    var targets = [SlotLayout.SLOT_GAUGE_LEFT, SlotLayout.SLOT_GAUGE_RIGHT, SlotLayout.SLOT_BOTTOM_DIAL] as Array<Number>;
    var scores = [1, 24, 85, 100] as Array<Number>;

    for (var t = 0; t < tiles.size(); t++) {
        for (var s = 0; s < targets.size(); s++) {
            for (var v = 0; v < scores.size(); v++) {
                if (tiles[t] == TILE_BODY_BATTERY) {
                    data.updateBodyBattery(scores[v], 1000, 1000);
                } else {
                    data.updateStress(scores[v], 1000, 1000);
                }
                var out = new TileDrawRecorder(dc);
                TileRegistry.drawSlot(tiles[t], out, slots[targets[s]], ctx);
                var where = "tile " + tiles[t] + " slot " + targets[s] + " score " + scores[v];

                var tip = out.lastLitArcColor(tracks);
                Test.assertMessage(tip != null, where + ": progress is drawn");
                Test.assertMessage(
                    out.bitmapTints.size() == 1 && out.bitmapTints[0] == tip,
                    where + ": icon tint matches the last lit progress color"
                );
                Test.assertEqualMessage(
                    Colors.textValue,
                    out.textColor(scores[v].format("%d")),
                    where + ": number keeps the value color"
                );
            }
        }
    }

    // Fallback keeps the muted icon.
    data.updateBodyBattery(null, 1000, 1000);
    var muted = new TileDrawRecorder(dc);
    TileRegistry.drawSlot(TILE_BODY_BATTERY, muted, slots[SlotLayout.SLOT_GAUGE_LEFT], ctx);
    Test.assertMessage(
        muted.bitmapTints.size() == 1 && muted.bitmapTints[0] == Colors.fallbackIcon,
        "Fallback BB icon stays muted"
    );

    return true;
}

(:test)
function testStepsPercentFitsCompactRightAndStressArcDrawSmoke(logger as Test.Logger) as Boolean {
    var data = new DataLayer();
    var fonts = new FontBank();
    var icons = new IconBank();
    fonts.load();
    icons.sync([Rez.Drawables.IcSteps, Rez.Drawables.IcStress] as Array<Lang.ResourceId>);
    var ctx = new DrawContext(data, new UnitFormatter(), fonts, icons);
    var slots = SlotLayout.createSlots();
    var s6 = slots[SlotLayout.SLOT_COMPACT_RIGHT];
    var s3 = slots[SlotLayout.SLOT_GAUGE_RIGHT];

    var bufRef = Graphics.createBufferedBitmap({:width => 200, :height => 360});
    var buf = bufRef.get() as Graphics.BufferedBitmap;
    var dc = buf.getDc();

    // Verify 5-digit step counts + 3-digit percents fit at full digit height inside s6.
    var iconW = (icons.get(Rez.Drawables.IcSteps) as Graphics.BitmapReference).getWidth();
    var valW = dc.getTextWidthInPixels("99 999", fonts.valTight as Graphics.FontReference);
    var subW = dc.getTextWidthInPixels("999%", fonts.uiSm as Graphics.FontReference);
    Test.assertMessage(
        iconW + 2 + valW + 2 + subW <= s6.w,
        "Worst-case 5-digit steps + 3-digit % must fit in compact_right at valTight"
    );

    // Smoke-render Stress solid gradient arc across edge progress values and fallback.
    var stressSamples = [0, 1, 24, 55, 100] as Array<Number>;
    for (var i = 0; i < stressSamples.size(); i++) {
        data.updateStress(stressSamples[i], 1000, 1000);
        TileRegistry.drawSlot(TILE_STRESS, dc, s3, ctx);
    }
    data.updateStress(null, 1000, 1000);
    TileRegistry.drawSlot(TILE_STRESS, dc, s3, ctx);

    // Smoke-render Steps across 0%, partial, >100%, and 4-digit % fallback-to-uiSm.
    data.updateSteps(0, 10000, 1000);
    TileRegistry.drawSlot(TILE_STEPS, dc, s6, ctx);
    data.updateSteps(5432, 10000, 1000);
    TileRegistry.drawSlot(TILE_STEPS, dc, s6, ctx);
    data.updateSteps(10342, 10000, 1000);
    TileRegistry.drawSlot(TILE_STEPS, dc, s6, ctx);
    data.updateSteps(15000, 1000, 1000);
    TileRegistry.drawSlot(TILE_STEPS, dc, s6, ctx);

    return true;
}

(:test)
function testWideCardCentersScalarReadingsClearOfTheDial(logger as Test.Logger) as Boolean {
    var slots = SlotLayout.createSlots();
    var data = new DataLayer();
    var fonts = new FontBank();
    fonts.load();
    var icons = new IconBank();
    icons.sync([Rez.Drawables.IcHeartRate, Rez.Drawables.IcBodyBattery] as Array<Lang.ResourceId>);
    var ctx = new DrawContext(data, new UnitFormatter(), fonts, icons);
    data.heartRate.state = DATA_FRESH;
    data.heartRate.value = 80;
    data.bodyBattery.state = DATA_FRESH;
    data.bodyBattery.value = 88;
    var valMd = fonts.valMd as Graphics.FontType;

    var bufRef = Graphics.createBufferedBitmap({:width => Geometry.SCREEN_SIZE, :height => Geometry.SCREEN_SIZE});
    var dc = (bufRef.get() as Graphics.BufferedBitmap).getDc();
    var cards = [slots[SlotLayout.SLOT_CARD_TOP], slots[SlotLayout.SLOT_CARD_BOTTOM]] as Array<SlotDef>;
    for (var i = 0; i < cards.size(); i++) {
        var card = cards[i];
        var left = SlotRenderers.wideCardContentLeft(card);
        var right = card.x + card.w - SlotRenderers.WIDE_PAD;
        var midY = card.y + (card.h / 2);

        // A single row: icon and value, centered both ways.
        var hr = new TileDrawRecorder(dc);
        TileRegistry.drawSlot(TILE_HEART_RATE, hr, card, ctx);
        Test.assertEqualMessage(1, hr.texts.size(), "Heart Rate draws its value and no label");
        var groupRight = hr.textXs[0] + dc.getTextWidthInPixels("80", valMd);
        Test.assertMessage((hr.iconXs[0] + groupRight - left - right).abs() <= 1, "The row is centered horizontally");
        Test.assertEqualMessage(midY + FontBank.VAL_MD_VCENTER_OFFSET, hr.textYs[hr.texts.indexOf("80")],
            "A single row is centered vertically");

        // A row over a bar: both centered, and the pair centered vertically.
        var bb = new TileDrawRecorder(dc);
        TileRegistry.drawSlot(TILE_BODY_BATTERY, bb, card, ctx);
        Test.assertEqualMessage(1, bb.texts.size(), "Body Battery draws its value and no label");
        var bar = bb.bars[0];
        Test.assertMessage((2 * bar[0] + bar[2] - left - right).abs() <= 1, "The bar is centered under the row");
        var rowCy = bb.textYs[bb.texts.indexOf("88")] - FontBank.VAL_MD_VCENTER_OFFSET;
        var inkTop = rowCy - 12;
        var inkBottom = bar[1] + bar[3];
        Test.assertMessage((inkTop + inkBottom - 2 * midY).abs() <= 2, "The row and bar are centered vertically");

        // bottom_dial (r=48) stays left of the lowest pixels.
        var dy = Geometry.BOTTOM_DIAL_CY - inkBottom;
        var dialRight = Geometry.BOTTOM_DIAL_CX + Math.sqrt((48 * 48 - dy * dy).toFloat()).toNumber();
        Test.assertMessage(dialRight < left, "The readings clear bottom_dial");
    }
    return true;
}

// Icon Tiles name themselves by their icon alone: no label or caption in any Slot they fit.
(:test)
function testIconTilesDrawOnlyTheirReadings(logger as Test.Logger) as Boolean {
    var slots = SlotLayout.createSlots();
    var data = new DataLayer();
    var fonts = new FontBank();
    fonts.load();
    var icons = new IconBank();
    var tiles = [TILE_BODY_BATTERY, TILE_STRESS, TILE_HEART_RATE, TILE_STEPS, TILE_SUN_EVENT] as Array<TileId>;
    var iconIds = [] as Array<Lang.ResourceId>;
    for (var t = 0; t < tiles.size(); t++) {
        iconIds.addAll(TileRegistry.getSlotIconIds(tiles[t], slots[SlotLayout.SLOT_TOP_BANNER]));
    }
    icons.sync(iconIds);
    var ctx = new DrawContext(data, new UnitFormatter(), fonts, icons);
    data.updateBodyBattery(88, 1000, 1000);
    data.updateStress(40, 1000, 1000);
    data.updateHeartRate(80, 1000);
    data.updateSteps(5432, 10000, 1000);
    data.updateSunEvent(1736962440, 17, 34, false, 0.72f, 0.25f, 0.75f, 1736944440);

    var bufRef = Graphics.createBufferedBitmap({:width => Geometry.SCREEN_SIZE, :height => Geometry.SCREEN_SIZE});
    var dc = (bufRef.get() as Graphics.BufferedBitmap).getDc();
    for (var t = 0; t < tiles.size(); t++) {
        var tileId = tiles[t];
        for (var i = 0; i < slots.size(); i++) {
            var slot = slots[i];
            if ((TileRegistry.getSupportedArchetypes(tileId) & slot.archetype) == 0) {
                continue;
            }
            var rec = new TileDrawRecorder(dc);
            TileRegistry.drawSlot(tileId, rec, slot, ctx);
            Test.assertMessage(ctx.reading.label == null, "Icon Tiles carry no label");
            Test.assertEqualMessage(1, rec.iconXs.size(), "Every Slot shows the icon");
            for (var j = 0; j < rec.texts.size(); j++) {
                var text = rec.texts[j];
                Test.assertMessage(text.equals(ctx.reading.value) ||
                    (tileId == TILE_STEPS && text.equals(ctx.reading.subValue)),
                    "Only the value, and Steps' percentage, are written out");
            }
        }
    }
    return true;
}
