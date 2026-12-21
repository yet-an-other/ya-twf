import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.Test;

(:test)
function testSlotLayoutLockedGeometryAndBezelClearance(logger as Test.Logger) as Boolean {
    var slots = SlotLayout.createSlots();
    Test.assertEqualMessage(SlotLayout.SLOT_COUNT, slots.size(), "Must define exactly 9 Slots");

    var s0 = slots[SlotLayout.SLOT_TOP_BANNER];
    Test.assertEqualMessage(SlotLayout.ARCH_BANNER, s0.archetype, "s0 archetype");
    Test.assertEqualMessage(122, s0.x, "s0 x");
    Test.assertEqualMessage(58, s0.y, "s0 y");
    Test.assertEqualMessage(210, s0.w, "s0 w");
    Test.assertEqualMessage(32, s0.h, "s0 h");
    Test.assertEqualMessage(SlotLayout.ALIGN_LEFT, s0.align, "s0 align");

    var s1 = slots[SlotLayout.SLOT_SUB_CLOCK];
    Test.assertEqualMessage(SlotLayout.ARCH_BANNER, s1.archetype, "s1 archetype");
    Test.assertEqualMessage(156, s1.x, "s1 x");
    Test.assertEqualMessage(191, s1.y, "s1 y");
    Test.assertEqualMessage(142, s1.w, "s1 w");
    Test.assertEqualMessage(32, s1.h, "s1 h");
    Test.assertEqualMessage(SlotLayout.ALIGN_CENTER, s1.align, "s1 align");

    var s2 = slots[SlotLayout.SLOT_GAUGE_LEFT];
    Test.assertEqualMessage(SlotLayout.ARCH_ARC_GAUGE, s2.archetype, "s2 archetype");
    Test.assertEqualMessage(15, s2.x, "s2 x");
    Test.assertEqualMessage(199, s2.y, "s2 y");
    Test.assertEqualMessage(114, s2.w, "s2 w");
    Test.assertEqualMessage(93, s2.h, "s2 h");
    Test.assertEqualMessage(72, s2.cx, "s2 cx");
    Test.assertEqualMessage(256, s2.cy, "s2 cy");
    Test.assertEqualMessage(50, s2.rInner, "s2 rInner");
    Test.assertEqualMessage(56, s2.rOuter, "s2 rOuter");
    Test.assertEqualMessage(210, s2.startDeg, "s2 startDeg");
    Test.assertEqualMessage(330, s2.endDeg, "s2 endDeg");
    Test.assertEqualMessage(Graphics.ARC_CLOCKWISE, s2.direction, "s2 direction");

    var s3 = slots[SlotLayout.SLOT_GAUGE_RIGHT];
    Test.assertEqualMessage(SlotLayout.ARCH_ARC_GAUGE, s3.archetype, "s3 archetype");
    Test.assertEqualMessage(26, s3.x, "s3 x");
    Test.assertEqualMessage(210, s3.y, "s3 y");
    Test.assertEqualMessage(92, s3.w, "s3 w");
    Test.assertEqualMessage(82, s3.h, "s3 h");
    Test.assertEqualMessage(72, s3.cx, "s3 cx");
    Test.assertEqualMessage(256, s3.cy, "s3 cy");
    Test.assertEqualMessage(40, s3.rInner, "s3 rInner");
    Test.assertEqualMessage(45, s3.rOuter, "s3 rOuter");
    Test.assertEqualMessage(210, s3.startDeg, "s3 startDeg");
    Test.assertEqualMessage(330, s3.endDeg, "s3 endDeg");

    var s4 = slots[SlotLayout.SLOT_CARD_TOP];
    Test.assertEqualMessage(SlotLayout.ARCH_WIDE_CARD, s4.archetype, "s4 archetype");
    Test.assertEqualMessage(232, s4.x, "s4 x");
    Test.assertEqualMessage(224, s4.y, "s4 y");
    Test.assertEqualMessage(208, s4.w, "s4 w");
    Test.assertEqualMessage(68, s4.h, "s4 h");

    var s5 = slots[SlotLayout.SLOT_COMPACT_LEFT];
    Test.assertEqualMessage(SlotLayout.ARCH_COMPACT_METRIC, s5.archetype, "s5 archetype");
    Test.assertEqualMessage(136, s5.x, "s5 x");
    Test.assertEqualMessage(226, s5.y, "s5 y");
    Test.assertEqualMessage(82, s5.w, "s5 w");
    Test.assertEqualMessage(68, s5.h, "s5 h");

    var weatherCard = SlotLayout.createTopCard(TILE_WEATHER);
    Test.assertEqualMessage(SlotLayout.SLOT_CARD_TOP, weatherCard.slotIndex, "Weather uses card_top");
    Test.assertEqualMessage(s4.x + s4.w, weatherCard.x + weatherCard.w, "Weather keeps the right edge");
    Test.assertEqualMessage(s5.x + s5.w + 4, weatherCard.x, "Weather leaves 4px clear of compact_left");

    var s6 = slots[SlotLayout.SLOT_COMPACT_RIGHT];
    Test.assertEqualMessage(SlotLayout.ARCH_COMPACT_METRIC, s6.archetype, "s6 archetype");
    Test.assertEqualMessage(42, s6.x, "s6 x");
    Test.assertEqualMessage(306, s6.y, "s6 y");
    Test.assertEqualMessage(134, s6.w, "s6 w");
    Test.assertEqualMessage(42, s6.h, "s6 h");

    var s7 = slots[SlotLayout.SLOT_CARD_BOTTOM];
    Test.assertEqualMessage(SlotLayout.ARCH_WIDE_CARD, s7.archetype, "s7 archetype");
    Test.assertEqualMessage(236, s7.x, "s7 x");
    Test.assertEqualMessage(292, s7.y, "s7 y");
    Test.assertEqualMessage(174, s7.w, "s7 w");
    Test.assertEqualMessage(62, s7.h, "s7 h");

    var fxCard = SlotLayout.createBottomCard(TILE_FX);
    Test.assertEqualMessage(SlotLayout.SLOT_CARD_BOTTOM, fxCard.slotIndex, "FX uses card_bottom");
    Test.assertEqualMessage(168, fxCard.w, "FX narrows the lower card to clear the bezel");
    Test.assertEqualMessage(70, fxCard.h, "FX has room for a full-size second row");

    var s8 = slots[SlotLayout.SLOT_BOTTOM_DIAL];
    Test.assertEqualMessage(SlotLayout.ARCH_CIRCULAR_DIAL, s8.archetype, "s8 archetype");
    Test.assertEqualMessage(179, s8.x, "s8 x");
    Test.assertEqualMessage(323, s8.y, "s8 y");
    Test.assertEqualMessage(96, s8.w, "s8 w");
    Test.assertEqualMessage(96, s8.h, "s8 h");
    Test.assertEqualMessage(227, s8.cx, "s8 cx");
    Test.assertEqualMessage(371, s8.cy, "s8 cy");
    Test.assertEqualMessage(37, s8.rInner, "s8 rInner");
    Test.assertEqualMessage(48, s8.rOuter, "s8 rOuter");

    // Every Slot must maintain >= +4.2px clearance inside the 454x454 circular bezel (r=227) at rest.
    var variants = slots.slice(0, slots.size());
    variants.add(fxCard);
    variants.add(weatherCard);
    for (var i = 0; i < variants.size(); i++) {
        var slot = variants[i];
        if (i < slots.size()) {
            Test.assertEqualMessage(i, slot.slotIndex, "Slot index must match its position");
        }
        if (slot.archetype == SlotLayout.ARCH_CIRCULAR_DIAL) {
            var ddx = slot.cx - 227;
            var ddy = slot.cy - 227;
            var dialClearance = 227.0f - (Math.sqrt((ddx * ddx + ddy * ddy).toFloat()) + slot.rOuter);
            Test.assertMessage(dialClearance >= 4.2f, "CircularDial must have >= 4.2px bezel clearance");
        } else {
            var xs = [slot.x, slot.x + slot.w] as Array<Number>;
            var ys = [slot.y, slot.y + slot.h] as Array<Number>;
            var aodDx = [-3, 3] as Array<Number>;
            var aodDy = [-4, 3] as Array<Number>;
            for (var xi = 0; xi < 2; xi++) {
                for (var yi = 0; yi < 2; yi++) {
                    var cx = xs[xi] - 227;
                    var cy = ys[yi] - 227;
                    var clearance = 227.0f - Math.sqrt((cx * cx + cy * cy).toFloat());
                    Test.assertMessage(clearance >= 4.2f, "Slot corner must have >= 4.2px bezel clearance");
                    for (var sx = 0; sx < 2; sx++) {
                        for (var sy = 0; sy < 2; sy++) {
                            var scx = cx + aodDx[sx];
                            var scy = cy + aodDy[sy];
                            var aodClearance = 227.0f - Math.sqrt((scx * scx + scy * scy).toFloat());
                            Test.assertMessage(aodClearance >= 0.0f, "Slot corner must clear bezel under worst-case AOD shift");
                        }
                    }
                }
            }
        }
    }

    // s6 (wide_steps) must clear s8 (bottom_dial) cleanly with zero overlap masking needed.
    var s6NearX = (s8.cx < s6.x) ? s6.x : ((s8.cx > s6.x + s6.w) ? (s6.x + s6.w) : s8.cx);
    var s6NearY = (s8.cy < s6.y) ? s6.y : ((s8.cy > s6.y + s6.h) ? (s6.y + s6.h) : s8.cy);
    var s6DialGap = Math.sqrt(((s6NearX - s8.cx) * (s6NearX - s8.cx) + (s6NearY - s8.cy) * (s6NearY - s8.cy)).toFloat()) - s8.rOuter;
    Test.assertMessage(s6DialGap >= 6.0f, "s6 must clear bottom_dial by >= 6px");

    return true;
}

(:test)
function testConditionalInnerDividerFlagsAcrossEmptyCombinations(logger as Test.Logger) as Boolean {
    var flags = new DividerFlags();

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
    SlotLayout.computeDividerFlags(allPopulated, flags);
    Test.assertMessage(flags.showBottomDialMask, "All populated: bottom dial mask ON");
    Test.assertMessage(flags.showCenterVertical, "All populated: center vertical ON");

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
    SlotLayout.computeDividerFlags(dialEmpty, flags);
    Test.assertMessage(!flags.showBottomDialMask, "Dial empty: bottom dial mask OFF");
    Test.assertMessage(flags.showCenterVertical, "Dial empty: center vertical ON");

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
    SlotLayout.computeDividerFlags(cardBottomEmpty, flags);
    Test.assertMessage(flags.showCenterVertical, "Left + right populated: center vertical ON");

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
    SlotLayout.computeDividerFlags(leftHalfEmpty, flags);
    Test.assertMessage(!flags.showCenterVertical, "No left-half Slot populated: center vertical OFF");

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
    SlotLayout.computeDividerFlags(rightHalfEmpty, flags);
    Test.assertMessage(!flags.showCenterVertical, "Right-half empty: center vertical OFF");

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
    SlotLayout.computeDividerFlags(bottomPairOnly, flags);
    Test.assertMessage(flags.showCenterVertical, "compact_right + card_bottom: center vertical ON");

    return true;
}

(:test)
function testTileRegistryArchetypesFeedsComplicationsAndIcons(logger as Test.Logger) as Boolean {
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

    // All v1 Tiles return empty complication lists.
    var allTileIds = [
        TILE_EMPTY, TILE_LOCATION, TILE_WORLD_CLOCK, TILE_BODY_BATTERY, TILE_STRESS,
        TILE_WEATHER, TILE_HEART_RATE, TILE_STEPS, TILE_FX, TILE_SUN_EVENT,
    ] as Array<TileId>;
    for (var i = 0; i < allTileIds.size(); i++) {
        Test.assertEqualMessage(
            0,
            TileRegistry.getComplicationTypes(allTileIds[i], archWide).size(),
            "v1 Tiles must return empty complication list"
        );
    }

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

    Test.assertEqualMessage(13, TileRegistry.getIconIds(TILE_WEATHER, archWide).size(), "Weather WideCard loads 10 conditions and 3 metric icons");
    Test.assertEqualMessage(10, TileRegistry.getIconIds(TILE_WEATHER, archBanner).size(), "Weather Banner icons");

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

    var slots = SlotLayout.createSlots();
    var variants = slots.slice(0, slots.size());
    variants.add(SlotLayout.createTopCard(TILE_WEATHER));
    variants.add(SlotLayout.createBottomCard(TILE_FX));

    // The nearest pixels on gauge_left and card_top are 227 - sqrt(215² + 65²) px from the bezel.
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
                var ddx = scratch.cx - 227;
                var ddy = scratch.cy - 227;
                var dialClearance = 227.0f - (Math.sqrt((ddx * ddx + ddy * ddy).toFloat()) + scratch.rOuter);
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
                        var px = pxXs[xi] - 227;
                        var py = pxYs[yi] - 227;
                        var pxClearance = 227.0f - Math.sqrt((px * px + py * py).toFloat());
                        Test.assertMessage(pxClearance >= minPixelClearance, "Shifted Slot pixels are too close to the bezel");
                        var ex = exXs[xi] - 227;
                        var ey = exYs[yi] - 227;
                        var exClearance = 227.0f - Math.sqrt((ex * ex + ey * ey).toFloat());
                        Test.assertMessage(exClearance >= minExclusive, "Shifted Slot outer corner must clear bezel");
                    }
                }
            }
        }
    }

    return true;
}
