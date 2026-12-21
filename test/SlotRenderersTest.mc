import Toybox.Graphics;
import Toybox.Lang;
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
        SlotRenderers.compactMetricMode(134),
        "s6 wide_steps (134px) uses horizontal row"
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
function testUniformFallbackColorsAndIconPolicy(logger as Test.Logger) as Boolean {
    Test.assertEqualMessage(0x64748B, SlotRenderers.fallbackColor(DATA_UNAVAILABLE), "UNAVAILABLE HP color");
    Test.assertEqualMessage(0xD97706, SlotRenderers.fallbackColor(DATA_ERROR), "ERROR HP color");
    Test.assertEqualMessage(0xE05252, SlotRenderers.fallbackColor(DATA_UNAUTHORIZED), "UNAUTHORIZED HP color");
    Test.assertEqualMessage(0xD97706, SlotRenderers.fallbackColor(DATA_UNCONFIGURED), "UNCONFIGURED HP color");
    Test.assertEqualMessage(0x5A6577, SlotRenderers.COLOR_FALLBACK_ICON, "Fallback monochrome icon tint");
    Test.assertEqualMessage(0x64748B, SlotRenderers.COLOR_FALLBACK_LABEL, "Fallback muted label color");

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
    Test.assertMessage(((leftColor >> 16) & 0xFF) > (leftColor & 0xFF), "Left BB arc segment is warm orange");
    Test.assertMessage((rightColor & 0xFF) > ((rightColor >> 16) & 0xFF), "Right BB arc segment is cool cyan");

    // Progress ramps: Steps orange->blue, Stress blue->orange.
    Test.assertEqualMessage(SlotRenderers.COLOR_BB_LEFT, SlotRenderers.orangeToBlueProgressColor(0.0f), "Steps ramp 0% is orange");
    Test.assertEqualMessage(SlotRenderers.COLOR_BB_RIGHT, SlotRenderers.orangeToBlueProgressColor(1.0f), "Steps ramp 100% is blue");
    Test.assertEqualMessage(SlotRenderers.COLOR_BB_RIGHT, SlotRenderers.blueToOrangeProgressColor(0.0f), "Stress ramp 0% is blue");
    Test.assertEqualMessage(SlotRenderers.COLOR_BB_LEFT, SlotRenderers.blueToOrangeProgressColor(1.0f), "Stress ramp 100% is orange");
    Test.assertEqualMessage(SlotRenderers.COLOR_BB_RIGHT, SlotRenderers.stressSegmentColor(0, 60), "Stress dial tick 0 is blue");
    Test.assertEqualMessage(SlotRenderers.COLOR_BB_LEFT, SlotRenderers.stressSegmentColor(59, 60), "Stress dial last tick is orange");

    return true;
}

(:test)
function testStepsPercentFitsCompactRightAndStressArcDrawsCleanly(logger as Test.Logger) as Boolean {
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

    // Verify 5-digit step counts + 3-digit percents fit at full digit height inside s6 (w=134).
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
function testSlotRenderersAodColorsIconPolicyAndAllArchetypes(logger as Test.Logger) as Boolean {
    // AOD text colors stay strictly in #585858..#666666 and monochrome icon tint is #555555.
    Test.assertEqualMessage(0x555555, SlotRenderers.COLOR_AOD_ICON, "AOD monochrome icon tint must be #555555");
    var valR = (SlotRenderers.COLOR_AOD_VALUE_TEXT >> 16) & 0xFF;
    var subR = (SlotRenderers.COLOR_AOD_SUB_TEXT >> 16) & 0xFF;
    Test.assertMessage(valR >= 0x58 && valR <= 0x66, "AOD value text must be inside #585858..#666666");
    Test.assertMessage(subR >= 0x58 && subR <= 0x66, "AOD sub/fallback text must be inside #585858..#666666");

    // Live AOD keeps tintable monochrome icons (tinted #555555) and drops untinted multicolor sprites.
    Test.assertMessage(
        SlotRenderers.shouldDrawIcon(false, true, Rez.Drawables.IcBodyBattery, 0x36C4DC),
        "Live AOD keeps monochrome icon"
    );
    Test.assertEqualMessage(
        0x555555,
        SlotRenderers.resolveIconTint(false, true, Rez.Drawables.IcBodyBattery, 0x36C4DC),
        "Live AOD tints monochrome icon to #555555"
    );
    Test.assertMessage(
        !SlotRenderers.shouldDrawIcon(false, true, Rez.Drawables.FlagAUT, null),
        "Live AOD skips untinted multicolor flag"
    );
    Test.assertMessage(
        !SlotRenderers.shouldDrawIcon(false, true, Rez.Drawables.IcWxRain, null),
        "Live AOD skips untinted multicolor weather icon"
    );

    // Fallback AOD is strictly text-only (no icons, even monochrome) and dimmed gray.
    Test.assertMessage(
        !SlotRenderers.shouldDrawIcon(true, true, Rez.Drawables.IcBodyBattery, 0x36C4DC),
        "AOD fallback omits monochrome icon (text-only)"
    );
    Test.assertEqualMessage(
        SlotRenderers.COLOR_AOD_SUB_TEXT,
        SlotRenderers.resolveValueColor(true, true, DATA_UNAUTHORIZED),
        "AOD fallback UNAUTHORIZED uses dimmed gray, not red"
    );
    Test.assertEqualMessage(
        SlotRenderers.COLOR_AOD_SUB_TEXT,
        SlotRenderers.resolveValueColor(true, true, DATA_ERROR),
        "AOD fallback ERROR uses dimmed gray, not amber"
    );
    Test.assertEqualMessage(
        SlotRenderers.COLOR_AOD_VALUE_TEXT,
        SlotRenderers.resolveValueColor(false, true, DATA_FRESH),
        "AOD live value uses dimmed value gray"
    );

    // Smoke-render all 5 Slot Archetypes in live and fallback AOD states across all scalar Tiles.
    var data = new DataLayer();
    var fonts = new FontBank();
    var icons = new IconBank();
    fonts.load();
    icons.loadCore();
    var slots = SlotLayout.createSlots();
    var bindings = [
        TILE_LOCATION, TILE_WORLD_CLOCK, TILE_BODY_BATTERY, TILE_STRESS,
        TILE_WEATHER, TILE_HEART_RATE, TILE_STEPS, TILE_FX, TILE_SUN_EVENT,
    ] as Array<TileId>;
    var ctx = new DrawContext(data, new UnitFormatter(), fonts, icons);
    ctx.isAod = true;

    data.location.state = DATA_FRESH;
    data.location.cityName = "SAN FRANCISCO, USA";
    data.location.countryCode = "USA";
    data.updateWorldClock(20, 8, "NYC", 5000);
    data.updateBodyBattery(100, 5000, 5000);
    data.updateStress(100, 5000, 5000);
    data.updateHeartRate(188, 5000);
    data.updateSteps(99999, 10000, 5000);
    data.updateSunEvent(5600, 20, 8, false, 0.75f, 0.25f, 0.75f, 5000);
    data.updateDeviceWeather("rain", -18.0f, 3.333f, 0.60f, 0.20f, 1010.0f, 5000, 5000);
    TileRegistry.syncIcons(bindings, slots, ctx, true);

    var bufRef = Graphics.createBufferedBitmap({:width => 454, :height => 454});
    var dc = (bufRef.get() as Graphics.BufferedBitmap).getDc();
    for (var i = 0; i < slots.size(); i++) {
        TileRegistry.drawSlot(bindings[i], dc, slots[i], ctx);
    }

    // Fallback AOD across all 5 archetypes (text-only dimmed tokens).
    var emptyData = new DataLayer();
    var fallbackCtx = new DrawContext(emptyData, new UnitFormatter(), fonts, icons);
    fallbackCtx.isAod = true;
    for (var i = 0; i < slots.size(); i++) {
        TileRegistry.drawSlot(bindings[i], dc, slots[i], fallbackCtx);
    }

    return true;
}
