import Toybox.Graphics;
import Toybox.Lang;

// Raw locked pixel bounds and optional arc/dial geometry for one configurable Slot (ADR-0001).
class SlotDef {
    var slotIndex as Number;
    var archetype as Number;
    var x as Number;
    var y as Number;
    var w as Number;
    var h as Number;
    var align as Number;
    var cx as Number;
    var cy as Number;
    var rInner as Number;
    var rOuter as Number;
    var startDeg as Number;
    var endDeg as Number;
    var direction as Graphics.ArcDirection;

    function initialize(
        slotIndex as Number,
        archetype as Number,
        x as Number,
        y as Number,
        w as Number,
        h as Number,
        align as Number,
        cx as Number,
        cy as Number,
        rInner as Number,
        rOuter as Number,
        startDeg as Number,
        endDeg as Number,
        direction as Graphics.ArcDirection
    ) {
        self.slotIndex = slotIndex;
        self.archetype = archetype;
        self.x = x;
        self.y = y;
        self.w = w;
        self.h = h;
        self.align = align;
        self.cx = cx;
        self.cy = cy;
        self.rInner = rInner;
        self.rOuter = rOuter;
        self.startDeg = startDeg;
        self.endDeg = endDeg;
        self.direction = direction;
    }
}

// The backdrop split and bottom dial mask depend only on Slot bindings.
class DividerFlags {
    var showBottomDialMask as Boolean = false;
    var showCenterVertical as Boolean = false;

    function initialize() {
    }
}

module SlotLayout {
    // 5-bit Slot Archetype bitmask constants.
    const ARCH_BANNER = 1 << 0;
    const ARCH_ARC_GAUGE = 1 << 1;
    const ARCH_COMPACT_METRIC = 1 << 2;
    const ARCH_WIDE_CARD = 1 << 3;
    const ARCH_CIRCULAR_DIAL = 1 << 4;
    const ARCH_ALL = ARCH_BANNER | ARCH_ARC_GAUGE | ARCH_COMPACT_METRIC | ARCH_WIDE_CARD | ARCH_CIRCULAR_DIAL;

    const ALIGN_LEFT = 0;
    const ALIGN_CENTER = 1;

    const SLOT_TOP_BANNER = 0;
    const SLOT_SUB_CLOCK = 1;
    const SLOT_GAUGE_LEFT = 2;
    const SLOT_GAUGE_RIGHT = 3;
    const SLOT_CARD_TOP = 4;
    const SLOT_COMPACT_LEFT = 5;
    const SLOT_COMPACT_RIGHT = 6;
    const SLOT_CARD_BOTTOM = 7;
    const SLOT_BOTTOM_DIAL = 8;
    const SLOT_COUNT = 9;

    const AOD_SHIFT_COUNT = 12;

    // Locked ADR-0005 12-point bezel-safe antipodal shift table indexed by clockTime.min % 12.
    const AOD_SHIFT_DX as Array<Number> = [0, 0, -3, 3, -2, 2, 3, -3, 2, -2, 3, -3];
    const AOD_SHIFT_DY as Array<Number> = [-4, 3, -2, 1, -3, 2, -2, 1, -3, 2, 0, 0];

    function aodShiftIndex(minute as Number) as Number {
        var idx = minute % AOD_SHIFT_COUNT;
        return (idx < 0) ? (idx + AOD_SHIFT_COUNT) : idx;
    }

    function aodShiftX(minute as Number) as Number {
        return AOD_SHIFT_DX[aodShiftIndex(minute)];
    }

    function aodShiftY(minute as Number) as Number {
        return AOD_SHIFT_DY[aodShiftIndex(minute)];
    }

    function createScratchSlot() as SlotDef {
        return new SlotDef(0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, Graphics.ARC_CLOCKWISE);
    }

    function copyShifted(src as SlotDef, dx as Number, dy as Number, out as SlotDef) as Void {
        out.slotIndex = src.slotIndex;
        out.archetype = src.archetype;
        out.x = src.x + dx;
        out.y = src.y + dy;
        out.w = src.w;
        out.h = src.h;
        out.align = src.align;
        out.cx = src.cx + dx;
        out.cy = src.cy + dy;
        out.rInner = src.rInner;
        out.rOuter = src.rOuter;
        out.startDeg = src.startDeg;
        out.endDeg = src.endDeg;
        out.direction = src.direction;
    }

    // Locked 454x454 Slot table (ADR-0001 / 4D-1 dual-ring health quadrant, >= +4.2px bezel clearance).
    function createSlots() as Array<SlotDef> {
        return [
            createTopBanner(TILE_LOCATION),
            new SlotDef(SLOT_SUB_CLOCK, ARCH_BANNER, 156, 191, 142, 32, ALIGN_CENTER, 0, 0, 0, 0, 0, 0, Graphics.ARC_CLOCKWISE),
            new SlotDef(SLOT_GAUGE_LEFT, ARCH_ARC_GAUGE, 15, 199, 114, 93, ALIGN_CENTER, 72, 256, 50, 56, 210, 330, Graphics.ARC_CLOCKWISE),
            new SlotDef(SLOT_GAUGE_RIGHT, ARCH_ARC_GAUGE, 26, 210, 92, 82, ALIGN_CENTER, 72, 256, 40, 45, 210, 330, Graphics.ARC_CLOCKWISE),
            createTopCard(TILE_EMPTY),
            new SlotDef(SLOT_COMPACT_LEFT, ARCH_COMPACT_METRIC, 136, 226, 82, 68, ALIGN_CENTER, 0, 0, 0, 0, 0, 0, Graphics.ARC_CLOCKWISE),
            createCompactRight(TILE_EMPTY),
            createBottomCard(TILE_EMPTY),
            new SlotDef(SLOT_BOTTOM_DIAL, ARCH_CIRCULAR_DIAL, 179, 323, 96, 96, ALIGN_CENTER, 227, 371, 37, 48, 0, 0, Graphics.ARC_CLOCKWISE),
        ] as Array<SlotDef>;
    }

    // Location keeps its flag at the right edge; every other Tile centers under the battery arc.
    function createTopBanner(tileId as TileId) as SlotDef {
        var align = (tileId == TILE_LOCATION) ? ALIGN_LEFT : ALIGN_CENTER;
        return new SlotDef(SLOT_TOP_BANNER, ARCH_BANNER, 122, 58, 210, 32, align, 0, 0, 0, 0, 0, 0, Graphics.ARC_CLOCKWISE);
    }

    // Weather's card edge crosses the panel split at x=227, leaving 4px clear of compact_left.
    const WEATHER_CARD_X = 222;
    // Its clip reaches this much further left, so wide readings can grow the card instead of shrinking digits.
    // At full growth the condition icon still clears a three-digit compact_left value, which is drawn later.
    const WEATHER_CARD_GROW = 30;

    function createTopCard(tileId as TileId) as SlotDef {
        var x = (tileId == TILE_WEATHER) ? WEATHER_CARD_X - WEATHER_CARD_GROW : 232;
        return new SlotDef(SLOT_CARD_TOP, ARCH_WIDE_CARD, x, 224, 440 - x, 68,
            ALIGN_LEFT, 0, 0, 0, 0, 0, 0, Graphics.ARC_CLOCKWISE);
    }

    // Weather's range line needs 3px more below its row. The slot moves 1px right so its lower corner
    // still clears the bezel at every AOD shift, and its bottom keeps 6px from bottom_dial.
    function createCompactRight(tileId as TileId) as SlotDef {
        var weather = (tileId == TILE_WEATHER);
        return new SlotDef(SLOT_COMPACT_RIGHT, ARCH_COMPACT_METRIC, weather ? 43 : 42, 306, weather ? 133 : 134, weather ? 45 : 42,
            ALIGN_LEFT, 0, 0, 0, 0, 0, 0, Graphics.ARC_CLOCKWISE);
    }

    // Trade 6px of width for 8px below the FX row while keeping the corner inside the round bezel.
    function createBottomCard(tileId as TileId) as SlotDef {
        var fx = (tileId == TILE_FX);
        return new SlotDef(SLOT_CARD_BOTTOM, ARCH_WIDE_CARD, 236, 292, fx ? 168 : 174, fx ? 70 : 62,
            ALIGN_LEFT, 0, 0, 0, 0, 0, 0, Graphics.ARC_CLOCKWISE);
    }

    function computeDividerFlags(bindings as Array<TileId>, out as DividerFlags) as Void {
        var leftOccupied =
            bindings[SLOT_GAUGE_LEFT] != TILE_EMPTY ||
            bindings[SLOT_GAUGE_RIGHT] != TILE_EMPTY ||
            bindings[SLOT_COMPACT_LEFT] != TILE_EMPTY ||
            bindings[SLOT_COMPACT_RIGHT] != TILE_EMPTY;
        var rightOccupied =
            bindings[SLOT_CARD_TOP] != TILE_EMPTY ||
            bindings[SLOT_CARD_BOTTOM] != TILE_EMPTY;

        out.showBottomDialMask = bindings[SLOT_BOTTOM_DIAL] != TILE_EMPTY;
        out.showCenterVertical = leftOccupied && rightOccupied;
    }
}
