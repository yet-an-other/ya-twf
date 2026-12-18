import Toybox.Lang;

// Stateless Tier 1 scalar Tile for Stress (ADR-0003; no Toybox.Graphics dependency).
module StressTile {
    const COLOR_ICON = 0xFA8C16;
    const COLOR_ACCENT = 0xFA8C16;

    function fillReading(reading as TileReading, slot as SlotDef, ctx as DrawContext) as Void {
        reading.iconId = Rez.Drawables.IcStress;
        reading.iconTint = COLOR_ICON;
        reading.label = "STRESS";
        reading.accentColor = COLOR_ACCENT;
        reading.arcPalette = ARC_PALETTE_STRESS;

        var snap = ctx.data.stress;
        reading.state = snap.state;
        if ((snap.state == DATA_FRESH || snap.state == DATA_STALE) && snap.value != null) {
            var score = snap.value as Number;
            if (score < 0) {
                score = 0;
            } else if (score > 100) {
                score = 100;
            }
            var ratio = score.toFloat() / 100.0f;
            var levelColor = SlotRenderers.blueToOrangeProgressColor(ratio);
            reading.value = score.format("%d");
            reading.progress = ratio;
            reading.accentColor = levelColor;
            reading.iconTint = levelColor;
        }
    }
}
