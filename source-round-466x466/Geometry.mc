// Positions that depend on the screen size, for 466x466 round screens (ADR-0007).
// Sizes that every screen shares stay in CoreRenderer and SlotLayout.
// Inner edges keep their 454x454 distance from the screen center. Outer edges follow the bezel.
module Geometry {
    // Core Elements.
    const SCREEN_SIZE = 466;
    const SCREEN_CX = 233;
    const SCREEN_CY = 233;

    const CORE_BATTERY_ARC_R_INNER = 208;
    const CORE_BATTERY_ARC_R_OUTER = 226;
    const CORE_BATTERY_ARC_R_MID = 217;

    const CORE_BATTERY_STATUS_X = 193;
    const CORE_BATTERY_STATUS_Y = 25;

    // 25x35 icon has 1px top margin; one pixel into the box aligns its top ink pixel with clockHp's top row.
    const CORE_BLUETOOTH_X = 43;
    const CORE_BLUETOOTH_Y = 107;

    const CORE_CLOCK_X = 73;
    const CORE_CLOCK_Y = 104;

    const CORE_SECONDS_CX = 407;
    const CORE_SECONDS_CY = 177;

    const CORE_DATE_MONTH_X = 125;
    const CORE_DATE_DAY_X = 283;
    const CORE_DATE_Y = 379;

    const CORE_WEEKDAY_ARC_R_INNER = 202;
    const CORE_WEEKDAY_ARC_R_OUTER = 226;
    const CORE_WEEKDAY_ARC_TEXT_R = 216;

    // Slots.
    const TOP_BANNER_X = 128;
    const TOP_BANNER_Y = 61;

    const SUB_CLOCK_X = 162;
    const SUB_CLOCK_Y = 197;

    // gauge_left and gauge_right are concentric rings, each inside its own clip.
    const GAUGE_CX = 75;
    const GAUGE_CY = 262;
    const GAUGE_LEFT_X = 15;
    const GAUGE_LEFT_Y = 202;
    const GAUGE_LEFT_W = 120;
    const GAUGE_LEFT_H = 96;
    const GAUGE_LEFT_R_INNER = 53;
    const GAUGE_LEFT_R_OUTER = 59;
    const GAUGE_RIGHT_X = 26;
    const GAUGE_RIGHT_Y = 213;
    const GAUGE_RIGHT_W = 98;
    const GAUGE_RIGHT_H = 85;
    const GAUGE_RIGHT_R_INNER = 43;
    const GAUGE_RIGHT_R_OUTER = 48;
    const GAUGE_TEXT_MAX_W = 78; // Icon and value inside the inner ring.

    const CARD_TOP_X = 238;
    const CARD_TOP_Y = 230;
    const CARD_TOP_RIGHT = 452;
    const WEATHER_CARD_X = 228; // Crosses the panel split at SCREEN_CX, leaving 4px clear of compact_left.

    const COMPACT_LEFT_X = 142;
    const COMPACT_LEFT_Y = 232;

    const COMPACT_RIGHT_X = 43;
    const COMPACT_RIGHT_Y = 315;
    const COMPACT_RIGHT_W = 139;

    const CARD_BOTTOM_X = 242;
    const CARD_BOTTOM_Y = 301;
    const CARD_BOTTOM_W = 179;

    const BOTTOM_DIAL_CX = 233;
    const BOTTOM_DIAL_CY = 383;
}
