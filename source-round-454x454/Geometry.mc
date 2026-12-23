// Positions that depend on the screen size, for 454x454 round screens (ADR-0007).
// Sizes that every screen shares stay in CoreRenderer and SlotLayout.
module Geometry {
    // Core Elements.
    const SCREEN_SIZE = 454;
    const SCREEN_CX = 227;
    const SCREEN_CY = 227;

    const CORE_BATTERY_ARC_R_INNER = 202;
    const CORE_BATTERY_ARC_R_OUTER = 220;
    const CORE_BATTERY_ARC_R_MID = 211;

    const CORE_BATTERY_STATUS_X = 187;
    const CORE_BATTERY_STATUS_Y = 25;

    // 25x35 icon has 1px top margin; one pixel into the box aligns its top ink pixel with clockHp's top row.
    const CORE_BLUETOOTH_X = 41;
    const CORE_BLUETOOTH_Y = 101;

    const CORE_CLOCK_X = 67;
    const CORE_CLOCK_Y = 98;

    const CORE_SECONDS_CX = 395;
    const CORE_SECONDS_CY = 171;

    const CORE_DATE_MONTH_X = 119;
    const CORE_DATE_DAY_X = 277;
    const CORE_DATE_Y = 367;

    const CORE_WEEKDAY_ARC_R_INNER = 196;
    const CORE_WEEKDAY_ARC_R_OUTER = 220;
    const CORE_WEEKDAY_ARC_TEXT_R = 210;

    // Slots.
    const TOP_BANNER_X = 122;
    const TOP_BANNER_Y = 58;

    const SUB_CLOCK_X = 156;
    const SUB_CLOCK_Y = 191;

    // gauge_left and gauge_right are concentric rings, each inside its own clip.
    const GAUGE_CX = 72;
    const GAUGE_CY = 256;
    const GAUGE_LEFT_X = 15;
    const GAUGE_LEFT_Y = 199;
    const GAUGE_LEFT_W = 114;
    const GAUGE_LEFT_H = 93;
    const GAUGE_LEFT_R_INNER = 50;
    const GAUGE_LEFT_R_OUTER = 56;
    const GAUGE_RIGHT_X = 26;
    const GAUGE_RIGHT_Y = 210;
    const GAUGE_RIGHT_W = 92;
    const GAUGE_RIGHT_H = 82;
    const GAUGE_RIGHT_R_INNER = 40;
    const GAUGE_RIGHT_R_OUTER = 45;
    const GAUGE_TEXT_MAX_W = 72; // Icon and value inside the inner ring.

    const CARD_TOP_X = 232;
    const CARD_TOP_Y = 224;
    const CARD_TOP_RIGHT = 440;
    const WEATHER_CARD_X = 222; // Crosses the panel split at SCREEN_CX, leaving 4px clear of compact_left.

    const COMPACT_LEFT_X = 136;
    const COMPACT_LEFT_Y = 226;

    const COMPACT_RIGHT_X = 42;
    const COMPACT_RIGHT_Y = 306;
    const COMPACT_RIGHT_W = 134;

    const CARD_BOTTOM_X = 236;
    const CARD_BOTTOM_Y = 292;
    const CARD_BOTTOM_W = 174;

    const BOTTOM_DIAL_CX = 227;
    const BOTTOM_DIAL_CY = 371;
}
