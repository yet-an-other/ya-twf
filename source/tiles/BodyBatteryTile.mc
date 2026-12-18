import Toybox.Lang;

// Stateless Tier 1 scalar Tile for Body Battery (ADR-0003; no Toybox.Graphics dependency).
module BodyBatteryTile {
    const COLOR_ICON = 0x36C4DC;
    const COLOR_ACCENT = 0x36C4DC;

    function fillReading(reading as TileReading, slot as SlotDef, ctx as DrawContext) as Void {
        reading.iconId = Rez.Drawables.IcBodyBattery;
        reading.iconTint = COLOR_ICON;
        reading.label = "BB";
        reading.accentColor = COLOR_ACCENT;
        reading.arcPalette = ARC_PALETTE_BODY_BATTERY;

        var snap = ctx.data.bodyBattery;
        reading.state = snap.state;
        if ((snap.state == DATA_FRESH || snap.state == DATA_STALE) && snap.value != null) {
            var score = snap.value as Number;
            if (score < 0) {
                score = 0;
            } else if (score > 100) {
                score = 100;
            }
            reading.value = score.format("%d");
            reading.progress = score.toFloat() / 100.0f;
            reading.subValue = "BODY BAT";
        }
    }
}
