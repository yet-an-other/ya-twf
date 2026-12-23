import Toybox.Lang;

enum ArcPalette {
    ARC_PALETTE_SOLID = 0,
    ARC_PALETTE_BODY_BATTERY = 1,
    ARC_PALETTE_STRESS = 2,
}

// Single preallocated scratch object reused across all Tier 1 scalar Tiles each frame (ADR-0003).
class TileReading {
    var state as DataState = DATA_UNAVAILABLE;
    var value as String? = null;
    var label as String? = null;
    var subValue as String? = null;
    var iconId as Lang.ResourceId? = null;
    var iconTint as Number? = null;
    var progress as Float? = null;
    var dialArcStart as Float? = null;
    var dialArcEnd as Float? = null;
    var markerFrac as Float? = null; // Position on the dialArcStart..dialArcEnd day scale, such as the current time.
    var accentColor as Number = 0xFFFFFF;
    var arcPalette as ArcPalette = ARC_PALETTE_SOLID;
    var useUnicodeFont as Boolean = false;
    var isTime as Boolean = false;

    function initialize() {
    }

    function reset() as Void {
        state = DATA_UNAVAILABLE;
        value = null;
        label = null;
        subValue = null;
        iconId = null;
        iconTint = null;
        progress = null;
        dialArcStart = null;
        dialArcEnd = null;
        markerFrac = null;
        accentColor = 0xFFFFFF;
        arcPalette = ARC_PALETTE_SOLID;
        useUnicodeFont = false;
        isTime = false;
    }
}

// Single preallocated context passed to Tiles and SlotRenderers with zero per-frame allocation.
class DrawContext {
    var data as DataLayer;
    var fmt as UnitFormatter;
    var fonts as FontBank;
    var icons as IconBank;
    var flagCountry as String? = null;
    var locationFlagId as Lang.ResourceId? = null;
    var reading as TileReading;
    var isAod as Boolean = false;
    var innerRingOccupied as Boolean = true;

    function initialize(
        data as DataLayer,
        fmt as UnitFormatter,
        fonts as FontBank,
        icons as IconBank
    ) {
        self.data = data;
        self.fmt = fmt;
        self.fonts = fonts;
        self.icons = icons;
        self.reading = new TileReading();
    }
}
