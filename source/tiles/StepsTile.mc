import Toybox.Lang;

// Stateless Tier 1 scalar Tile for Steps (ADR-0003; no Toybox.Graphics dependency).
module StepsTile {
    const COLOR_ICON = 0xDCE5EE;
    const COLOR_ACCENT = 0x94A3B8;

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
                var ratio = count.toFloat() / goal.toFloat();
                if (ratio < 0.0f) {
                    ratio = 0.0f;
                } else if (ratio > 1.0f) {
                    ratio = 1.0f;
                }
                reading.progress = ratio;
                reading.subValue = "/ " + ctx.fmt.formatSteps(goal);
            }
        }
    }
}
