import Toybox.Lang;

// Stateless Tier 1 scalar Tile for World Clock preset city or UTC (ADR-0003; no Toybox.Graphics dependency).
module WorldClockTile {
    function fillReading(reading as TileReading, slot as SlotDef, ctx as DrawContext) as Void {
        var snap = ctx.data.worldClock;
        reading.state = snap.state;
        reading.iconId = null;
        reading.iconTint = null;
        reading.label = snap.code;
        reading.progress = null;

        if ((snap.state == DATA_FRESH || snap.state == DATA_STALE) &&
            snap.hour != null &&
            snap.minute != null) {
            reading.value = ctx.fmt.formatClockTime(snap.hour as Number, snap.minute as Number);
            reading.useUnicodeFont = true;
            return;
        }

        reading.value = null;
        reading.useUnicodeFont = false;
    }
}
