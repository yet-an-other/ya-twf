import Toybox.Lang;

// Stateless Tier 1 scalar Tile for Heart Rate (ADR-0003; no Toybox.Graphics dependency).
module HeartRateTile {
    function fillReading(reading as TileReading, slot as SlotDef, ctx as DrawContext) as Void {
        reading.iconId = Rez.Drawables.IcHeartRate;
        reading.iconTint = Colors.tileHeart;
        reading.accentColor = Colors.tileHeart;

        var snap = ctx.data.heartRate;
        reading.state = snap.state;
        if ((snap.state == DATA_FRESH || snap.state == DATA_STALE) && snap.value != null) {
            reading.value = (snap.value as Number).format("%d");
        }
    }
}
