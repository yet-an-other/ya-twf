import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.Test;

// Expected [x, y, w, h, cx, cy, rInner, rOuter] of s0..s8 for the screen under test (ADR-0007).
function expectedSlotGeometry() as Array<Array<Number> > {
    if (Geometry.SCREEN_SIZE == 466) {
        return [
            [128, 61, 210, 32, 0, 0, 0, 0],
            [162, 197, 142, 32, 0, 0, 0, 0],
            [15, 202, 120, 96, 75, 262, 53, 59],
            [26, 213, 98, 85, 75, 262, 43, 48],
            [238, 230, 214, 68, 0, 0, 0, 0],
            [142, 232, 82, 68, 0, 0, 0, 0],
            [43, 315, 139, 42, 0, 0, 0, 0],
            [242, 301, 179, 62, 0, 0, 0, 0],
            [185, 335, 96, 96, 233, 383, 37, 48],
        ] as Array<Array<Number> >;
    }
    return [
        [122, 58, 210, 32, 0, 0, 0, 0],
        [156, 191, 142, 32, 0, 0, 0, 0],
        [15, 199, 114, 93, 72, 256, 50, 56],
        [26, 210, 92, 82, 72, 256, 40, 45],
        [232, 224, 208, 68, 0, 0, 0, 0],
        [136, 226, 82, 68, 0, 0, 0, 0],
        [42, 306, 134, 42, 0, 0, 0, 0],
        [236, 292, 174, 62, 0, 0, 0, 0],
        [179, 323, 96, 96, 227, 371, 37, 48],
    ] as Array<Array<Number> >;
}

// Exercise all four Tile-specific variants through the same bind as a settings change.
function boundSlotVariants() as Array<SlotDef> {
    var bound = new SlotBindings();
    var ctx = new DrawContext(new DataLayer(), new UnitFormatter(), new FontBank(), new IconBank());
    bound.bind([
        TILE_BODY_BATTERY, TILE_EMPTY, TILE_EMPTY, TILE_EMPTY, TILE_WEATHER,
        TILE_EMPTY, TILE_WEATHER, TILE_FX, TILE_EMPTY,
    ] as Array<TileId>, ctx);
    return bound.slots;
}

(:test)
function testSlotLayoutLockedGeometryAndBezelClearance(logger as Test.Logger) as Boolean {
    var slots = SlotLayout.createSlots();
    var bound = boundSlotVariants();
    Test.assertEqualMessage(SlotLayout.SLOT_COUNT, slots.size(), "Must define exactly 9 Slots");
    var expected = expectedSlotGeometry();
    for (var i = 0; i < slots.size(); i++) {
        var s = slots[i];
        var actual = [s.x, s.y, s.w, s.h, s.cx, s.cy, s.rInner, s.rOuter] as Array<Number>;
        for (var k = 0; k < actual.size(); k++) {
            Test.assertEqualMessage(expected[i][k], actual[k], "s" + i + " geometry field " + k);
        }
    }

    var s0 = slots[SlotLayout.SLOT_TOP_BANNER];
    Test.assertEqualMessage(SlotLayout.ARCH_BANNER, s0.archetype, "s0 archetype");
    Test.assertEqualMessage(SlotLayout.ALIGN_LEFT, s0.align, "s0 align");
    Test.assertEqualMessage(SlotLayout.ALIGN_LEFT, SlotLayout.createTopBanner(TILE_LOCATION).align,
        "Location keeps its flag at the right edge of top_banner");
    Test.assertEqualMessage(SlotLayout.ALIGN_CENTER, bound[SlotLayout.SLOT_TOP_BANNER].align,
        "Other Tiles center in top_banner");

    var s1 = slots[SlotLayout.SLOT_SUB_CLOCK];
    Test.assertEqualMessage(SlotLayout.ARCH_BANNER, s1.archetype, "s1 archetype");
    Test.assertEqualMessage(SlotLayout.ALIGN_CENTER, s1.align, "s1 align");

    var s2 = slots[SlotLayout.SLOT_GAUGE_LEFT];
    Test.assertEqualMessage(SlotLayout.ARCH_ARC_GAUGE, s2.archetype, "s2 archetype");
    Test.assertEqualMessage(210, s2.startDeg, "s2 startDeg");
    Test.assertEqualMessage(330, s2.endDeg, "s2 endDeg");
    Test.assertEqualMessage(Graphics.ARC_CLOCKWISE, s2.direction, "s2 direction");

    var s3 = slots[SlotLayout.SLOT_GAUGE_RIGHT];
    Test.assertEqualMessage(SlotLayout.ARCH_ARC_GAUGE, s3.archetype, "s3 archetype");
    Test.assertEqualMessage(210, s3.startDeg, "s3 startDeg");
    Test.assertEqualMessage(330, s3.endDeg, "s3 endDeg");

    var s4 = slots[SlotLayout.SLOT_CARD_TOP];
    Test.assertEqualMessage(SlotLayout.ARCH_WIDE_CARD, s4.archetype, "s4 archetype");

    var s5 = slots[SlotLayout.SLOT_COMPACT_LEFT];
    Test.assertEqualMessage(SlotLayout.ARCH_COMPACT_METRIC, s5.archetype, "s5 archetype");

    var weatherCard = bound[SlotLayout.SLOT_CARD_TOP];
    Test.assertEqualMessage(SlotLayout.SLOT_CARD_TOP, weatherCard.slotIndex, "Weather uses card_top");
    Test.assertEqualMessage(s4.x + s4.w, weatherCard.x + weatherCard.w, "Weather keeps the right edge");
    Test.assertEqualMessage(s5.x + s5.w + 4, Geometry.WEATHER_CARD_X, "Weather's card edge leaves 4px clear of compact_left");
    Test.assertEqualMessage(Geometry.WEATHER_CARD_X - SlotLayout.WEATHER_CARD_GROW, weatherCard.x,
        "Weather's clip includes the room to grow left");

    var s6 = slots[SlotLayout.SLOT_COMPACT_RIGHT];
    Test.assertEqualMessage(SlotLayout.ARCH_COMPACT_METRIC, s6.archetype, "s6 archetype");

    var s7 = slots[SlotLayout.SLOT_CARD_BOTTOM];
    Test.assertEqualMessage(SlotLayout.ARCH_WIDE_CARD, s7.archetype, "s7 archetype");

    var fxCard = bound[SlotLayout.SLOT_CARD_BOTTOM];
    Test.assertEqualMessage(SlotLayout.SLOT_CARD_BOTTOM, fxCard.slotIndex, "FX uses card_bottom");
    Test.assertEqualMessage(s7.w - 6, fxCard.w, "FX narrows the lower card to clear the bezel");
    Test.assertEqualMessage(70, fxCard.h, "FX has room for a full-size second row");

    var s8 = slots[SlotLayout.SLOT_BOTTOM_DIAL];
    Test.assertEqualMessage(SlotLayout.ARCH_CIRCULAR_DIAL, s8.archetype, "s8 archetype");

    // Every Slot must maintain >= +4.2px clearance inside the round bezel at rest.
    var variants = slots.slice(0, slots.size());
    variants.add(fxCard);
    variants.add(weatherCard);
    for (var i = 0; i < variants.size(); i++) {
        var slot = variants[i];
        if (i < slots.size()) {
            Test.assertEqualMessage(i, slot.slotIndex, "Slot index must match its position");
        }
        if (slot.archetype == SlotLayout.ARCH_CIRCULAR_DIAL) {
            var ddx = slot.cx - Geometry.SCREEN_CX;
            var ddy = slot.cy - Geometry.SCREEN_CY;
            var dialClearance = Geometry.SCREEN_CX.toFloat() - (Math.sqrt((ddx * ddx + ddy * ddy).toFloat()) + slot.rOuter);
            Test.assertMessage(dialClearance >= 4.2f, "CircularDial must have >= 4.2px bezel clearance");
        } else {
            var xs = [slot.x, slot.x + slot.w] as Array<Number>;
            var ys = [slot.y, slot.y + slot.h] as Array<Number>;
            var aodDx = [-3, 3] as Array<Number>;
            var aodDy = [-4, 3] as Array<Number>;
            for (var xi = 0; xi < 2; xi++) {
                for (var yi = 0; yi < 2; yi++) {
                    var cx = xs[xi] - Geometry.SCREEN_CX;
                    var cy = ys[yi] - Geometry.SCREEN_CY;
                    var clearance = Geometry.SCREEN_CX.toFloat() - Math.sqrt((cx * cx + cy * cy).toFloat());
                    Test.assertMessage(clearance >= 4.2f, "Slot corner must have >= 4.2px bezel clearance");
                    for (var sx = 0; sx < 2; sx++) {
                        for (var sy = 0; sy < 2; sy++) {
                            var scx = cx + aodDx[sx];
                            var scy = cy + aodDy[sy];
                            var aodClearance = Geometry.SCREEN_CX.toFloat() - Math.sqrt((scx * scx + scy * scy).toFloat());
                            Test.assertMessage(aodClearance >= 0.0f, "Slot corner must clear bezel under worst-case AOD shift");
                        }
                    }
                }
            }
        }
    }

    // s6 (wide_steps) and its taller Weather variant must clear s8 (bottom_dial) cleanly with zero overlap masking needed.
    var s6Variants = [s6, bound[SlotLayout.SLOT_COMPACT_RIGHT]] as Array<SlotDef>;
    for (var v = 0; v < s6Variants.size(); v++) {
        var c = s6Variants[v];
        var s6NearX = (s8.cx < c.x) ? c.x : ((s8.cx > c.x + c.w) ? (c.x + c.w) : s8.cx);
        var s6NearY = (s8.cy < c.y) ? c.y : ((s8.cy > c.y + c.h) ? (c.y + c.h) : s8.cy);
        var s6DialGap = Math.sqrt(((s6NearX - s8.cx) * (s6NearX - s8.cx) + (s6NearY - s8.cy) * (s6NearY - s8.cy)).toFloat()) - s8.rOuter;
        Test.assertMessage(s6DialGap >= 6.0f, "s6 must clear bottom_dial by >= 6px");
    }

    return true;
}

(:test)
function testConditionalInnerDividerFlagsAcrossEmptyCombinations(logger as Test.Logger) as Boolean {
    var bound = new SlotBindings();
    var ctx = new DrawContext(new DataLayer(), new UnitFormatter(), new FontBank(), new IconBank());

    // All 9 Slots populated: split backdrop with the bottom dial.
    var allPopulated = [
        TILE_LOCATION,
        TILE_WORLD_CLOCK,
        TILE_BODY_BATTERY,
        TILE_STRESS,
        TILE_WEATHER,
        TILE_HEART_RATE,
        TILE_STEPS,
        TILE_FX,
        TILE_SUN_EVENT,
    ] as Array<TileId>;
    bound.bind(allPopulated, ctx);
    Test.assertMessage(ctx.innerRingOccupied, "Populated inner ring offsets the outer reading");
    Test.assertMessage(bound.showBottomDialMask, "All populated: bottom dial mask ON");
    Test.assertMessage(bound.showCenterVertical, "All populated: center vertical ON");

    // An empty bottom dial reveals the full split.
    var dialEmpty = [
        TILE_LOCATION,
        TILE_WORLD_CLOCK,
        TILE_BODY_BATTERY,
        TILE_STRESS,
        TILE_WEATHER,
        TILE_HEART_RATE,
        TILE_STEPS,
        TILE_FX,
        TILE_EMPTY,
    ] as Array<TileId>;
    bound.bind(dialEmpty, ctx);
    Test.assertMessage(!bound.showBottomDialMask, "Dial empty: bottom dial mask OFF");
    Test.assertMessage(bound.showCenterVertical, "Dial empty: center vertical ON");

    // Only card_top populated on right: center vertical ON.
    var cardBottomEmpty = [
        TILE_EMPTY,
        TILE_EMPTY,
        TILE_BODY_BATTERY,
        TILE_EMPTY,
        TILE_WEATHER,
        TILE_EMPTY,
        TILE_EMPTY,
        TILE_EMPTY,
        TILE_SUN_EVENT,
    ] as Array<TileId>;
    bound.bind(cardBottomEmpty, ctx);
    Test.assertMessage(!ctx.innerRingOccupied, "Empty inner ring centers the outer reading");
    Test.assertMessage(bound.showCenterVertical, "Left + right populated: center vertical ON");

    // Only right-half populated (banners + bottom_dial do NOT count as left-half).
    var leftHalfEmpty = [
        TILE_LOCATION,
        TILE_WORLD_CLOCK,
        TILE_EMPTY,
        TILE_EMPTY,
        TILE_WEATHER,
        TILE_EMPTY,
        TILE_EMPTY,
        TILE_FX,
        TILE_SUN_EVENT,
    ] as Array<TileId>;
    bound.bind(leftHalfEmpty, ctx);
    Test.assertMessage(!bound.showCenterVertical, "No left-half Slot populated: center vertical OFF");

    // Only left-half populated (right cards empty).
    var rightHalfEmpty = [
        TILE_EMPTY,
        TILE_EMPTY,
        TILE_BODY_BATTERY,
        TILE_STRESS,
        TILE_EMPTY,
        TILE_HEART_RATE,
        TILE_STEPS,
        TILE_EMPTY,
        TILE_EMPTY,
    ] as Array<TileId>;
    bound.bind(rightHalfEmpty, ctx);
    Test.assertMessage(!bound.showCenterVertical, "Right-half empty: center vertical OFF");

    // Single bottom-left compact_right + card_bottom with empty dial: center vertical ON.
    var bottomPairOnly = [
        TILE_EMPTY,
        TILE_EMPTY,
        TILE_EMPTY,
        TILE_EMPTY,
        TILE_EMPTY,
        TILE_EMPTY,
        TILE_STEPS,
        TILE_FX,
        TILE_EMPTY,
    ] as Array<TileId>;
    bound.bind(bottomPairOnly, ctx);
    Test.assertMessage(bound.showCenterVertical, "compact_right + card_bottom: center vertical ON");

    return true;
}

(:test)
function testTileRegistryArchetypesFeedsAndIcons(logger as Test.Logger) as Boolean {
    var archBanner = SlotLayout.ARCH_BANNER;
    var archArc = SlotLayout.ARCH_ARC_GAUGE;
    var archCompact = SlotLayout.ARCH_COMPACT_METRIC;
    var archWide = SlotLayout.ARCH_WIDE_CARD;
    var archDial = SlotLayout.ARCH_CIRCULAR_DIAL;
    var archAll = SlotLayout.ARCH_ALL;

    Test.assertEqualMessage(archAll, TileRegistry.getSupportedArchetypes(TILE_EMPTY), "TILE_EMPTY supports all archetypes");
    Test.assertEqualMessage(archBanner | archWide, TileRegistry.getSupportedArchetypes(TILE_LOCATION), "TILE_LOCATION archetypes");
    Test.assertEqualMessage(archBanner | archWide | archDial, TileRegistry.getSupportedArchetypes(TILE_WORLD_CLOCK), "TILE_WORLD_CLOCK archetypes");
    Test.assertEqualMessage(archAll, TileRegistry.getSupportedArchetypes(TILE_BODY_BATTERY), "TILE_BODY_BATTERY archetypes");
    Test.assertEqualMessage(archAll, TileRegistry.getSupportedArchetypes(TILE_STRESS), "TILE_STRESS archetypes");
    Test.assertEqualMessage(archBanner | archCompact | archWide | archDial, TileRegistry.getSupportedArchetypes(TILE_WEATHER), "TILE_WEATHER archetypes");
    Test.assertEqualMessage(archBanner | archCompact | archWide | archDial, TileRegistry.getSupportedArchetypes(TILE_HEART_RATE), "TILE_HEART_RATE archetypes");
    Test.assertEqualMessage(archAll, TileRegistry.getSupportedArchetypes(TILE_STEPS), "TILE_STEPS archetypes");
    Test.assertEqualMessage(archBanner | archWide, TileRegistry.getSupportedArchetypes(TILE_FX), "TILE_FX archetypes");
    Test.assertEqualMessage(archAll, TileRegistry.getSupportedArchetypes(TILE_SUN_EVENT), "TILE_SUN_EVENT archetypes");

    // Verify ArcGauge is strictly restricted to bounded 0..1 metrics (plus TILE_EMPTY).
    var unbounded = [TILE_LOCATION, TILE_WORLD_CLOCK, TILE_WEATHER, TILE_HEART_RATE, TILE_FX] as Array<TileId>;
    for (var i = 0; i < unbounded.size(); i++) {
        Test.assertEqualMessage(
            0,
            TileRegistry.getSupportedArchetypes(unbounded[i]) & archArc,
            "Unbounded Tile must omit ARCH_ARC_GAUGE"
        );
    }

    // Verify archetype-aware 32-bit Data Feed masks for TileId 0..9.
    Test.assertEqualMessage(DataFeeds.FEED_NONE, TileRegistry.getFeedMask(TILE_EMPTY, archBanner), "EMPTY feeds");
    Test.assertEqualMessage(DataFeeds.FEED_WC_LOCATION, TileRegistry.getFeedMask(TILE_LOCATION, archBanner), "LOCATION feeds");
    Test.assertEqualMessage(DataFeeds.FEED_WORLD_CLOCK, TileRegistry.getFeedMask(TILE_WORLD_CLOCK, archBanner), "WORLD_CLOCK feeds");
    Test.assertEqualMessage(DataFeeds.FEED_BODY_BATTERY, TileRegistry.getFeedMask(TILE_BODY_BATTERY, archArc), "BODY_BATTERY feeds");
    Test.assertEqualMessage(DataFeeds.FEED_STRESS_HISTORY, TileRegistry.getFeedMask(TILE_STRESS, archArc), "STRESS feeds");
    Test.assertEqualMessage(
        DataFeeds.FEED_WC_WEATHER | DataFeeds.FEED_DEVICE_WEATHER,
        TileRegistry.getFeedMask(TILE_WEATHER, archWide),
        "WEATHER feeds"
    );
    Test.assertEqualMessage(DataFeeds.FEED_HEART_RATE, TileRegistry.getFeedMask(TILE_HEART_RATE, archCompact), "HEART_RATE feeds");
    Test.assertEqualMessage(DataFeeds.FEED_ACTIVITY_METRICS, TileRegistry.getFeedMask(TILE_STEPS, archCompact), "STEPS feeds");
    Test.assertEqualMessage(DataFeeds.FEED_WC_FX, TileRegistry.getFeedMask(TILE_FX, archWide), "FX feeds");
    Test.assertEqualMessage(DataFeeds.FEED_SUN_EVENTS, TileRegistry.getFeedMask(TILE_SUN_EVENT, archDial), "SUN_EVENT feeds");

    // Empty bindings produce zero feed demand and zero icons.
    var slots = SlotLayout.createSlots();
    var allEmpty = [
        TILE_EMPTY, TILE_EMPTY, TILE_EMPTY, TILE_EMPTY, TILE_EMPTY,
        TILE_EMPTY, TILE_EMPTY, TILE_EMPTY, TILE_EMPTY,
    ] as Array<TileId>;
    Test.assertEqualMessage(DataFeeds.FEED_NONE, TileRegistry.computeFeedMask(allEmpty, slots), "All empty -> FEED_NONE");
    Test.assertEqualMessage(0, TileRegistry.collectActiveIconIds(allEmpty, slots).size(), "All empty -> zero icons");

    // Duplicate bindings across Slots deduplicate icon IDs and OR feeds cleanly.
    var dupBindings = [
        TILE_BODY_BATTERY,
        TILE_HEART_RATE,
        TILE_BODY_BATTERY,
        TILE_STRESS,
        TILE_STEPS,
        TILE_HEART_RATE,
        TILE_STEPS,
        TILE_EMPTY,
        TILE_STRESS,
    ] as Array<TileId>;
    var expectedMask = DataFeeds.FEED_BODY_BATTERY
        | DataFeeds.FEED_STRESS_HISTORY
        | DataFeeds.FEED_HEART_RATE
        | DataFeeds.FEED_ACTIVITY_METRICS;
    Test.assertEqualMessage(expectedMask, TileRegistry.computeFeedMask(dupBindings, slots), "Feed mask ORs unique active feeds");
    Test.assertEqualMessage(4, TileRegistry.collectActiveIconIds(dupBindings, slots).size(), "Duplicate Tiles must deduplicate icon IDs");

    return true;
}

(:test)
function testAodShiftTableBezelClearanceJumpsAndRollover(logger as Test.Logger) as Boolean {
    var expectedDx = [0, 0, -3, 3, -2, 2, 3, -3, 2, -2, 3, -3] as Array<Number>;
    var expectedDy = [-4, 3, -2, 1, -3, 2, -2, 1, -3, 2, 0, 0] as Array<Number>;

    Test.assertEqualMessage(12, SlotLayout.AOD_SHIFT_COUNT, "12-point AOD shift cycle");
    Test.assertEqualMessage(0, SlotLayout.aodShiftIndex(0), "Minute 0 maps to index 0");
    Test.assertEqualMessage(11, SlotLayout.aodShiftIndex(59), "Minute 59 maps to index 11");
    Test.assertEqualMessage(0, SlotLayout.aodShiftIndex(60), "60 % 12 == 0 avoids :59 -> :00 seam");
    Test.assertEqualMessage(11, SlotLayout.aodShiftIndex(-1), "Negative minute wraps cleanly");

    for (var i = 0; i < SlotLayout.AOD_SHIFT_COUNT; i++) {
        var dx = SlotLayout.aodShiftX(i);
        var dy = SlotLayout.aodShiftY(i);
        Test.assertEqualMessage(expectedDx[i], dx, "AOD shift dx matches ADR-0005");
        Test.assertEqualMessage(expectedDy[i], dy, "AOD shift dy matches ADR-0005");
        Test.assertMessage(dx >= -3 && dx <= 3, "dx stays inside [-3, +3]");
        Test.assertMessage(dy >= -4 && dy <= 3, "dy stays inside [-4, +3]");
        Test.assertMessage((dx * dx + dy * dy) <= 16, "Shift radius stays inside dx^2 + dy^2 <= 16");

        var nextIdx = (i + 1) % SlotLayout.AOD_SHIFT_COUNT;
        var jx = SlotLayout.aodShiftX(nextIdx) - dx;
        var jy = SlotLayout.aodShiftY(nextIdx) - dy;
        var jump = Math.sqrt((jx * jx + jy * jy).toFloat());
        Test.assertMessage(
            jump >= 4.12f && jump <= 7.00f,
            "Consecutive AOD jump (including 11 -> 0 rollover) must be 4.12px to 7.00px"
        );
    }

    // Verify 11 -> 0 rollover distance explicitly (3,0 -> -3,0 -> 0,-4 gives 5.0px).
    var rollDx = SlotLayout.aodShiftX(0) - SlotLayout.aodShiftX(11);
    var rollDy = SlotLayout.aodShiftY(0) - SlotLayout.aodShiftY(11);
    Test.assertEqualMessage(25, rollDx * rollDx + rollDy * rollDy, "11 -> 0 rollover jump must be exactly 5.0px");

    var variants = SlotLayout.createSlots();
    variants.addAll(boundSlotVariants());

    // Set by the nearest pixels on the 454x454 screen: gauge_left and card_top, 227 - sqrt(215² + 65²).
    var minPixelClearance = 2.389f;
    var scratch = SlotLayout.createScratchSlot();
    for (var i = 0; i < SlotLayout.AOD_SHIFT_COUNT; i++) {
        var dx = SlotLayout.aodShiftX(i);
        var dy = SlotLayout.aodShiftY(i);
        for (var s = 0; s < variants.size(); s++) {
            var src = variants[s];
            var origX = src.x;
            var origY = src.y;
            var origCx = src.cx;
            var origCy = src.cy;

            SlotLayout.copyShifted(src, dx, dy, scratch);

            Test.assertEqualMessage(origX, src.x, "copyShifted must not mutate source x");
            Test.assertEqualMessage(origY, src.y, "copyShifted must not mutate source y");
            Test.assertEqualMessage(origCx, src.cx, "copyShifted must not mutate source cx");
            Test.assertEqualMessage(origCy, src.cy, "copyShifted must not mutate source cy");
            Test.assertEqualMessage(origX + dx, scratch.x, "scratch x shifted");
            Test.assertEqualMessage(origY + dy, scratch.y, "scratch y shifted");
            Test.assertEqualMessage(origCx + dx, scratch.cx, "scratch cx shifted");
            Test.assertEqualMessage(origCy + dy, scratch.cy, "scratch cy shifted");
            Test.assertEqualMessage(src.w, scratch.w, "scratch w preserved");
            Test.assertEqualMessage(src.h, scratch.h, "scratch h preserved");

            if (scratch.archetype == SlotLayout.ARCH_CIRCULAR_DIAL) {
                var ddx = scratch.cx - Geometry.SCREEN_CX;
                var ddy = scratch.cy - Geometry.SCREEN_CY;
                var dialClearance = Geometry.SCREEN_CX.toFloat() - (Math.sqrt((ddx * ddx + ddy * ddy).toFloat()) + scratch.rOuter);
                Test.assertMessage(dialClearance >= minPixelClearance, "Shifted CircularDial is too close to the bezel");
            } else {
                // setClip excludes the right and bottom edges from the paintable pixels.
                var pxXs = [scratch.x, scratch.x + scratch.w - 1] as Array<Number>;
                var pxYs = [scratch.y, scratch.y + scratch.h - 1] as Array<Number>;
                // Exclusive outer rect corners: card_top (enlarged to h=68 in 772b184) clears +1.14px; all others >= +1.21px.
                var exXs = [scratch.x, scratch.x + scratch.w] as Array<Number>;
                var exYs = [scratch.y, scratch.y + scratch.h] as Array<Number>;
                var minExclusive = (scratch.slotIndex == SlotLayout.SLOT_CARD_TOP) ? 1.14f : 1.21f;
                for (var xi = 0; xi < 2; xi++) {
                    for (var yi = 0; yi < 2; yi++) {
                        var px = pxXs[xi] - Geometry.SCREEN_CX;
                        var py = pxYs[yi] - Geometry.SCREEN_CY;
                        var pxClearance = Geometry.SCREEN_CX.toFloat() - Math.sqrt((px * px + py * py).toFloat());
                        Test.assertMessage(pxClearance >= minPixelClearance, "Shifted Slot pixels are too close to the bezel");
                        var ex = exXs[xi] - Geometry.SCREEN_CX;
                        var ey = exYs[yi] - Geometry.SCREEN_CY;
                        var exClearance = Geometry.SCREEN_CX.toFloat() - Math.sqrt((ex * ex + ey * ey).toFloat());
                        Test.assertMessage(exClearance >= minExclusive, "Shifted Slot outer corner must clear bezel");
                    }
                }
            }
        }
    }

    return true;
}
