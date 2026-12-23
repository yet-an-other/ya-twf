import Toybox.Lang;

// Stateless Tier 1 scalar Tile for Next Sun Event (ADR-0003; no Toybox.Graphics dependency).
module SunEventTile {
    const COLOR_ICON = 0xFA8C16;
    const COLOR_ACCENT = 0xFA8C16;

    function fillReading(reading as TileReading, slot as SlotDef, ctx as DrawContext) as Void {
        reading.iconTint = COLOR_ICON;
        reading.accentColor = COLOR_ACCENT;
        reading.arcPalette = ARC_PALETTE_SOLID;

        var snap = ctx.data.sunEvent;
        reading.state = snap.state;
        if ((snap.state == DATA_FRESH || snap.state == DATA_STALE) &&
            snap.nextHour != null &&
            snap.nextMinute != null) {
            var tag = snap.isNextSunrise ? "RISE" : "SET";
            reading.iconId = snap.isNextSunrise ? Rez.Drawables.IcSunrise : Rez.Drawables.IcSunset;
            reading.value = ctx.fmt.formatClockTime(snap.nextHour as Number, snap.nextMinute as Number);
            reading.label = tag;
            reading.subValue = tag;
            reading.progress = snap.progress;
            reading.dialArcStart = snap.dayStartFrac;
            reading.dialArcEnd = snap.dayEndFrac;
            reading.markerFrac = dayFraction(snap.dayStartFrac, snap.dayEndFrac, snap.progress, snap.isNextSunrise);
            reading.isTime = true;
            return;
        }

        reading.iconId = Rez.Drawables.IcSunrise;
        reading.label = "SUN";
        reading.value = null;
        reading.subValue = null;
        reading.progress = null;
        reading.dialArcStart = null;
        reading.dialArcEnd = null;
        reading.markerFrac = null;
        reading.isTime = false;
    }

    // Place now on the 24-hour scale from how far the current day or night has run.
    // The night runs from today's sunset to tomorrow's sunrise, so it wraps past midnight.
    function dayFraction(rise as Float?, set as Float?, progress as Float?, isNight as Boolean) as Float? {
        if (rise == null || set == null || progress == null) {
            return null;
        }
        var start = isNight ? set : rise;
        var span = isNight ? (1.0f - set + rise) : (set - rise);
        if (span < 0.0f) {
            span += 1.0f;
        }
        var frac = start + progress * span;
        return (frac >= 1.0f) ? frac - 1.0f : frac;
    }
}
