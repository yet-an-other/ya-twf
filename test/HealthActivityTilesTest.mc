import Toybox.Lang;
import Toybox.Math;
import Toybox.Test;

(:test)
function testBodyBatteryTileReadingFreshStaleAndUnavailable(logger as Test.Logger) as Boolean {
    var data = new DataLayer();
    var ctx = new DrawContext(data, new UnitFormatter(), new FontBank(), new IconBank());
    var slots = SlotLayout.createSlots();
    var gaugeLeft = slots[SlotLayout.SLOT_GAUGE_LEFT];

    // Unavailable still populates monochrome identity icon + non-null tint for muted fallback.
    TileRegistry.fillTileReading(TILE_BODY_BATTERY, ctx.reading, gaugeLeft, ctx);
    Test.assertEqualMessage(DATA_UNAVAILABLE, ctx.reading.state, "Unavailable BB state");
    Test.assertMessage(ctx.reading.value == null, "Unavailable BB has null value");
    Test.assertMessage(ctx.reading.progress == null, "Unavailable BB has null progress");
    Test.assertEqualMessage(Rez.Drawables.IcBodyBattery, ctx.reading.iconId, "Unavailable BB keeps iconId");
    Test.assertMessage(ctx.reading.iconTint != null, "Unavailable BB keeps non-null monochrome iconTint");
    Test.assertEqualMessage(ARC_PALETTE_BODY_BATTERY, ctx.reading.arcPalette, "BB uses multi-stop arc palette");

    // Fresh score 85 -> value "85", progress 0.85, multi-stop palette.
    data.updateBodyBattery(85, 1000, 1100);
    TileRegistry.fillTileReading(TILE_BODY_BATTERY, ctx.reading, gaugeLeft, ctx);
    Test.assertEqualMessage(DATA_FRESH, ctx.reading.state, "Fresh BB state");
    Test.assertEqualMessage("85", ctx.reading.value, "Fresh BB value");
    Test.assertMessage(ctx.reading.progress != null, "Fresh BB progress populated");
    Test.assertMessage(Math.abs((ctx.reading.progress as Float) - 0.85f) < 0.001f, "Fresh BB progress is 0.85");
    Test.assertEqualMessage(ARC_PALETTE_BODY_BATTERY, ctx.reading.arcPalette, "Fresh BB keeps multi-stop palette");

    // Stale score (> 15 min) populates identical value, progress, and styling metadata.
    data.updateBodyBattery(60, 1000, 2000);
    TileRegistry.fillTileReading(TILE_BODY_BATTERY, ctx.reading, slots[SlotLayout.SLOT_TOP_BANNER], ctx);
    Test.assertEqualMessage(DATA_STALE, ctx.reading.state, "Stale BB state");
    Test.assertEqualMessage("60", ctx.reading.value, "Stale BB value");
    Test.assertMessage(Math.abs((ctx.reading.progress as Float) - 0.60f) < 0.001f, "Stale BB progress is 0.60");
    Test.assertEqualMessage(Rez.Drawables.IcBodyBattery, ctx.reading.iconId, "Stale BB keeps iconId");

    // Out-of-range scores clamp cleanly to 0..100.
    data.updateBodyBattery(120, 2000, 2000);
    TileRegistry.fillTileReading(TILE_BODY_BATTERY, ctx.reading, gaugeLeft, ctx);
    Test.assertEqualMessage("100", ctx.reading.value, "Over-100 BB clamps to 100");
    Test.assertMessage(Math.abs((ctx.reading.progress as Float) - 1.0f) < 0.001f, "Over-100 BB clamps progress to 1.0");

    return true;
}

(:test)
function testStressTileReadingFreshStaleAndUnavailable(logger as Test.Logger) as Boolean {
    var data = new DataLayer();
    var ctx = new DrawContext(data, new UnitFormatter(), new FontBank(), new IconBank());
    var slots = SlotLayout.createSlots();
    var gaugeRight = slots[SlotLayout.SLOT_GAUGE_RIGHT];

    TileRegistry.fillTileReading(TILE_STRESS, ctx.reading, gaugeRight, ctx);
    Test.assertEqualMessage(DATA_UNAVAILABLE, ctx.reading.state, "Unavailable Stress state");
    Test.assertMessage(ctx.reading.value == null, "Unavailable Stress has null value");
    Test.assertEqualMessage(Rez.Drawables.IcStress, ctx.reading.iconId, "Unavailable Stress keeps iconId");
    Test.assertMessage(ctx.reading.iconTint != null, "Unavailable Stress keeps non-null monochrome tint");

    data.updateStress(24, 1000, 1200);
    TileRegistry.fillTileReading(TILE_STRESS, ctx.reading, gaugeRight, ctx);
    Test.assertEqualMessage(DATA_FRESH, ctx.reading.state, "Fresh Stress state");
    Test.assertEqualMessage("24", ctx.reading.value, "Fresh Stress value");
    Test.assertMessage(ctx.reading.progress != null, "Fresh Stress has bounded progress");
    Test.assertMessage(Math.abs((ctx.reading.progress as Float) - 0.24f) < 0.001f, "Fresh Stress progress is 0.24");
    Test.assertEqualMessage(ARC_PALETTE_STRESS, ctx.reading.arcPalette, "Stress uses solid gradient arc palette");
    Test.assertMessage((ctx.reading.accentColor & 0xFF) > ((ctx.reading.accentColor >> 16) & 0xFF), "Low stress accent is cool blue-leaning");
    Test.assertEqualMessage(ctx.reading.accentColor, ctx.reading.iconTint, "Live stress icon tint matches level color");

    data.updateStress(90, 1000, 1200);
    TileRegistry.fillTileReading(TILE_STRESS, ctx.reading, gaugeRight, ctx);
    Test.assertMessage(((ctx.reading.accentColor >> 16) & 0xFF) > (ctx.reading.accentColor & 0xFF), "High stress accent shifts orange");

    data.updateStress(45, 1000, 2000);
    TileRegistry.fillTileReading(TILE_STRESS, ctx.reading, slots[SlotLayout.SLOT_BOTTOM_DIAL], ctx);
    Test.assertEqualMessage(DATA_STALE, ctx.reading.state, "Stale Stress state");
    Test.assertEqualMessage("45", ctx.reading.value, "Stale Stress value");
    Test.assertMessage(Math.abs((ctx.reading.progress as Float) - 0.45f) < 0.001f, "Stale Stress progress is 0.45");

    return true;
}

(:test)
function testHeartRateAndStepsTileReadingsAndScratchReuse(logger as Test.Logger) as Boolean {
    var data = new DataLayer();
    var ctx = new DrawContext(data, new UnitFormatter(), new FontBank(), new IconBank());
    var slots = SlotLayout.createSlots();

    // Prime scratch reading with Body Battery first to verify TileRegistry resets between Slots.
    data.updateBodyBattery(85, 1000, 1000);
    TileRegistry.fillTileReading(TILE_BODY_BATTERY, ctx.reading, slots[SlotLayout.SLOT_GAUGE_LEFT], ctx);
    Test.assertEqualMessage(ARC_PALETTE_BODY_BATTERY, ctx.reading.arcPalette, "Scratch primed with BB palette");

    // Heart Rate reuses the same scratch reading and must not inherit BB's progress or palette.
    data.updateHeartRate(72, 1000);
    TileRegistry.fillTileReading(TILE_HEART_RATE, ctx.reading, slots[SlotLayout.SLOT_COMPACT_LEFT], ctx);
    Test.assertEqualMessage(DATA_FRESH, ctx.reading.state, "Fresh HR state");
    Test.assertEqualMessage("72", ctx.reading.value, "Fresh HR value");
    Test.assertMessage(ctx.reading.subValue == null, "HR omits BPM subValue");
    Test.assertMessage(ctx.reading.progress == null, "Unbounded HR has null progress");
    Test.assertEqualMessage(ARC_PALETTE_SOLID, ctx.reading.arcPalette, "Scratch palette reset for HR");
    Test.assertEqualMessage(Rez.Drawables.IcHeartRate, ctx.reading.iconId, "HR iconId");
    Test.assertMessage(ctx.reading.iconTint != null, "HR monochrome tint set");

    // Unavailable HR keeps icon identity.
    data.updateHeartRate(null, 1001);
    TileRegistry.fillTileReading(TILE_HEART_RATE, ctx.reading, slots[SlotLayout.SLOT_COMPACT_LEFT], ctx);
    Test.assertEqualMessage(DATA_UNAVAILABLE, ctx.reading.state, "Unavailable HR state");
    Test.assertMessage(ctx.reading.value == null, "Unavailable HR value null");
    Test.assertEqualMessage(Rez.Drawables.IcHeartRate, ctx.reading.iconId, "Unavailable HR keeps iconId");

    // Steps formats count, shows % to target, clamps goal progress to 0..1, and shifts orange -> blue.
    data.updateSteps(10342, 10000, 1000);
    TileRegistry.fillTileReading(TILE_STEPS, ctx.reading, slots[SlotLayout.SLOT_COMPACT_RIGHT], ctx);
    Test.assertEqualMessage(DATA_FRESH, ctx.reading.state, "Fresh Steps state");
    Test.assertEqualMessage("10 342", ctx.reading.value, "Reference steps formatted with thin space");
    Test.assertEqualMessage("103%", ctx.reading.subValue, "Steps subValue shows percent to target");
    Test.assertMessage(ctx.reading.progress != null, "Steps progress populated when goal > 0");
    Test.assertMessage(Math.abs((ctx.reading.progress as Float) - 1.0f) < 0.001f, "Steps over goal clamps to 1.0");
    Test.assertEqualMessage(SlotRenderers.COLOR_BB_RIGHT, ctx.reading.accentColor, "Steps >= 100% is fully blue");
    Test.assertEqualMessage(Rez.Drawables.IcSteps, ctx.reading.iconId, "Steps iconId");

    data.updateSteps(0, 10000, 1001);
    TileRegistry.fillTileReading(TILE_STEPS, ctx.reading, slots[SlotLayout.SLOT_COMPACT_RIGHT], ctx);
    Test.assertEqualMessage("0%", ctx.reading.subValue, "Zero steps shows 0%");
    Test.assertEqualMessage(SlotRenderers.COLOR_BB_LEFT, ctx.reading.accentColor, "Steps 0% starts pure orange");

    data.updateSteps(2500, 10000, 1001);
    TileRegistry.fillTileReading(TILE_STEPS, ctx.reading, slots[SlotLayout.SLOT_COMPACT_RIGHT], ctx);
    Test.assertEqualMessage("2 500", ctx.reading.value, "Partial steps formatted");
    Test.assertEqualMessage("25%", ctx.reading.subValue, "2500/10000 shows 25%");
    Test.assertMessage(Math.abs((ctx.reading.progress as Float) - 0.25f) < 0.001f, "2500/10000 progress is 0.25");
    var lowBlue = ctx.reading.accentColor & 0xFF;

    data.updateSteps(5100, 8000, 1002);
    TileRegistry.fillTileReading(TILE_STEPS, ctx.reading, slots[SlotLayout.SLOT_COMPACT_RIGHT], ctx);
    Test.assertEqualMessage("64%", ctx.reading.subValue, "Round the percentage against the user's 8000-step goal");
    Test.assertMessage(Math.abs((ctx.reading.progress as Float) - 0.6375f) < 0.001f, "Bar uses the unrounded ratio");
    Test.assertMessage((ctx.reading.accentColor & 0xFF) > lowBlue, "More progress shifts bar color bluer");

    // Zero or null step goal leaves progress and subValue null without divide-by-zero.
    data.updateSteps(5000, 0, 1002);
    TileRegistry.fillTileReading(TILE_STEPS, ctx.reading, slots[SlotLayout.SLOT_COMPACT_RIGHT], ctx);
    Test.assertEqualMessage("5 000", ctx.reading.value, "Steps formatted with zero goal");
    Test.assertMessage(ctx.reading.progress == null, "Zero goal yields null progress");
    Test.assertMessage(ctx.reading.subValue == null, "Zero goal yields null percent subValue");

    data.updateSteps(5000, null, 1003);
    TileRegistry.fillTileReading(TILE_STEPS, ctx.reading, slots[SlotLayout.SLOT_COMPACT_RIGHT], ctx);
    Test.assertMessage(ctx.reading.progress == null, "Null goal yields null progress");
    Test.assertMessage(ctx.reading.subValue == null, "Null goal yields null percent subValue");

    data.updateSteps(null, 10000, 1004);
    TileRegistry.fillTileReading(TILE_STEPS, ctx.reading, slots[SlotLayout.SLOT_COMPACT_RIGHT], ctx);
    Test.assertEqualMessage(DATA_UNAVAILABLE, ctx.reading.state, "Unavailable Steps state");
    Test.assertMessage(ctx.reading.value == null, "Unavailable Steps null value");
    Test.assertEqualMessage(Rez.Drawables.IcSteps, ctx.reading.iconId, "Unavailable Steps keeps iconId");

    return true;
}
