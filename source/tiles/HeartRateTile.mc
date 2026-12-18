import Toybox.Lang;

// Stateless Tier 1 scalar Tile for Heart Rate (ADR-0003; no Toybox.Graphics dependency).
module HeartRateTile {
    const COLOR_ICON = 0xF04444;
    const COLOR_ACCENT = 0xF04444;

    function fillReading(reading as TileReading, slot as SlotDef, ctx as DrawContext) as Void {
        reading.iconId = Rez.Drawables.IcHeartRate;
        reading.iconTint = COLOR_ICON;
        reading.label = "HR";
        reading.accentColor = COLOR_ACCENT;

        var snap = ctx.data.heartRate;
        reading.state = snap.state;
        if ((snap.state == DATA_FRESH || snap.state == DATA_STALE) && snap.value != null) {
            reading.value = (snap.value as Number).format("%d");
            reading.subValue = "BPM";
        }
    }
}
