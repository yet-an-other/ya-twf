import Toybox.Lang;
import Toybox.Test;

(:test)
function testCompactMetricSubWidthAndProgressRules(logger as Test.Logger) as Boolean {
    // Sub-width threshold: w < 80 stacks vertically with no progress bar; w >= 80 draws horizontal row + progress bar.
    Test.assertEqualMessage(
        SlotRenderers.COMPACT_STACK,
        SlotRenderers.compactMetricMode(64),
        "compact_left (64px) uses vertical stack"
    );
    Test.assertEqualMessage(
        SlotRenderers.COMPACT_STACK,
        SlotRenderers.compactMetricMode(79),
        "79px still uses vertical stack"
    );
    Test.assertEqualMessage(
        SlotRenderers.COMPACT_ROW,
        SlotRenderers.compactMetricMode(80),
        "80px switches to horizontal row"
    );
    Test.assertEqualMessage(
        SlotRenderers.COMPACT_ROW,
        SlotRenderers.compactMetricMode(100),
        "compact_right (100px) uses horizontal row"
    );

    // Narrow CompactMetric never draws a progress bar even with live progress.
    Test.assertMessage(
        !SlotRenderers.shouldDrawCompactProgress(64, DATA_FRESH, 0.75f),
        "w < 80 omits progress bar even when progress != null"
    );
    Test.assertMessage(
        !SlotRenderers.shouldDrawCompactProgress(79, DATA_FRESH, 0.50f),
        "79px omits progress bar"
    );

    // Wide CompactMetric draws progress bar for FRESH and STALE when progress != null.
    Test.assertMessage(
        SlotRenderers.shouldDrawCompactProgress(100, DATA_FRESH, 0.75f),
        "w >= 80 draws progress bar when FRESH and progress != null"
    );
    Test.assertMessage(
        SlotRenderers.shouldDrawCompactProgress(100, DATA_STALE, 0.75f),
        "STALE draws progress bar identically to FRESH"
    );
    Test.assertMessage(
        !SlotRenderers.shouldDrawCompactProgress(100, DATA_FRESH, null),
        "w >= 80 omits progress bar when progress == null"
    );

    // Fallback states always omit progress bars.
    var fallbackStates = [DATA_UNAVAILABLE, DATA_ERROR, DATA_UNAUTHORIZED, DATA_UNCONFIGURED] as Array<DataState>;
    for (var i = 0; i < fallbackStates.size(); i++) {
        Test.assertMessage(
            !SlotRenderers.shouldDrawCompactProgress(100, fallbackStates[i], 0.50f),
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

    // Multi-stop Body Battery arc helper checks.
    Test.assertEqualMessage(0, SlotRenderers.arcLitSegments(0.0f, 18), "0.0 progress lights 0 segments");
    Test.assertEqualMessage(1, SlotRenderers.arcLitSegments(0.01f, 18), "Tiny positive progress lights >= 1 segment");
    Test.assertEqualMessage(18, SlotRenderers.arcLitSegments(1.0f, 18), "1.0 progress lights all segments");
    var leftColor = SlotRenderers.bodyBatterySegmentColor(0, 18);
    var rightColor = SlotRenderers.bodyBatterySegmentColor(17, 18);
    Test.assertMessage(((leftColor >> 16) & 0xFF) > (leftColor & 0xFF), "Left BB arc segment is warm orange");
    Test.assertMessage((rightColor & 0xFF) > ((rightColor >> 16) & 0xFF), "Right BB arc segment is cool cyan");

    return true;
}
