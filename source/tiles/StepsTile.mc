import Toybox.Lang;
import Toybox.Math;

// Stateless Tier 1 scalar Tile for Steps (ADR-0003; no Toybox.Graphics dependency).
module StepsTile {
    const COLOR_ICON = 0xDCE5EE;
    const COLOR_ACCENT = 0x24CCF0;

    function fillReading(reading as TileReading, slot as SlotDef, ctx as DrawContext) as Void {
        reading.iconId = Rez.Drawables.IcSteps;
        reading.iconTint = COLOR_ICON;
        reading.label = "STEPS";
        reading.accentColor = COLOR_ACCENT;
        reading.arcPalette = ARC_PALETTE_SOLID;

        var snap = ctx.data.steps;
        reading.state = snap.state;
        if ((snap.state == DATA_FRESH || snap.state == DATA_STALE) && snap.steps != null) {
            var count = snap.steps as Number;
            reading.value = ctx.fmt.formatSteps(count);
            var goal = snap.stepGoal;
            if (goal != null && goal > 0) {
                var rawRatio = count.toFloat() / goal.toFloat();
                var ratio = rawRatio;
                if (ratio < 0.0f) {
                    ratio = 0.0f;
                } else if (ratio > 1.0f) {
                    ratio = 1.0f;
                }
                var pct = Math.round(rawRatio * 100.0f).toNumber();
                if (pct < 0) {
                    pct = 0;
                }
                reading.progress = ratio;
                reading.subValue = pct.format("%d") + "%";
                reading.accentColor = SlotRenderers.orangeToBlueProgressColor(ratio);
            }
        }
    }
}
