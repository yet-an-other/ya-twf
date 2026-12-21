import Toybox.Lang;

// Stateless Tier 1 scalar Tile for WatchCluster reverse-geocoded Location (ADR-0003; no Toybox.Graphics dependency).
module LocationTile {
    function fillReading(reading as TileReading, slot as SlotDef, ctx as DrawContext) as Void {
        var snap = ctx.data.location;
        reading.state = snap.state;
        reading.iconId = null;
        reading.iconTint = null;

        if ((snap.state == DATA_FRESH || snap.state == DATA_STALE) &&
            snap.cityName != null &&
            (snap.cityName as String).length() > 0) {
            reading.value = snap.cityName;
            reading.iconId = ctx.locationFlagId;
            reading.label = null;
            reading.useUnicodeFont = true;
            return;
        }

        reading.value = null;
        reading.useUnicodeFont = false;
        if (snap.state == DATA_ERROR || snap.state == DATA_UNAUTHORIZED || snap.state == DATA_UNCONFIGURED) {
            reading.label = "LOC";
        } else {
            reading.label = null;
        }
    }
}
