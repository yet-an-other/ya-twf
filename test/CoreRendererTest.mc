import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Test;
import Toybox.Time;
import Toybox.Time.Gregorian;

(:test)
function testCoreRendererLerpColorEndpointsAndMidpoint(logger as Test.Logger) as Boolean {
    Test.assertEqualMessage(
        0xFFFFFF,
        CoreRenderer.lerpColor(0xFFFFFF, 0x969EA8, 0, 74),
        "step 0 must return top color"
    );
    Test.assertEqualMessage(
        0x969EA8,
        CoreRenderer.lerpColor(0xFFFFFF, 0x969EA8, 74, 74),
        "step == maxStep must return bottom color"
    );
    Test.assertEqualMessage(
        0xFFFFFF,
        CoreRenderer.lerpColor(0xFFFFFF, 0x969EA8, -5, 74),
        "negative step must clamp to top color"
    );
    Test.assertEqualMessage(
        0x969EA8,
        CoreRenderer.lerpColor(0xFFFFFF, 0x969EA8, 99, 74),
        "step above maxStep must clamp to bottom color"
    );
    Test.assertEqualMessage(
        0x804020,
        CoreRenderer.lerpColor(0xFF8040, 0x010000, 1, 2),
        "midpoint must interpolate R, G, and B channels independently"
    );
    Test.assertEqualMessage(
        0xFFA618,
        CoreRenderer.lerpColor(0xFFA618, 0xD84802, 1, 0),
        "zero maxStep must guard divide-by-zero and return top color"
    );

    return true;
}

(:test)
function testCoreRendererBatteryArcWeekdayAndBezelClearance(logger as Test.Logger) as Boolean {
    Test.assertEqualMessage(0, CoreRenderer.batteryLitSegments(-5.0f), "Negative battery lights 0 segments");
    Test.assertEqualMessage(0, CoreRenderer.batteryLitSegments(0.0f), "0% lights 0 segments");
    Test.assertEqualMessage(1, CoreRenderer.batteryLitSegments(1.0f), "1% lights at least 1 segment");
    Test.assertEqualMessage(14, CoreRenderer.batteryLitSegments(50.0f), "50% lights 14 of 27 segments");
    Test.assertEqualMessage(24, CoreRenderer.batteryLitSegments(89.0f), "89% lights 24 of 27 segments");
    Test.assertEqualMessage(27, CoreRenderer.batteryLitSegments(100.0f), "100% lights all 27 segments");
    Test.assertEqualMessage(27, CoreRenderer.batteryLitSegments(110.0f), "Over-100% clamps to 27 segments");
    Test.assertMessage(
        ((CoreRenderer.COLOR_BATTERY_LEFT >> 16) & 0xFF) > (CoreRenderer.COLOR_BATTERY_LEFT & 0xFF),
        "Low/left battery arc end must be warm orange"
    );
    Test.assertMessage(
        (CoreRenderer.COLOR_BATTERY_RIGHT & 0xFF) > ((CoreRenderer.COLOR_BATTERY_RIGHT >> 16) & 0xFF),
        "Full/right battery arc end must be cool cyan-blue"
    );
    Test.assertEqualMessage(
        CoreRenderer.COLOR_BATTERY_LEFT,
        CoreRenderer.batteryStatusColor(0.0f),
        "0% battery status matches leftmost warm orange segment"
    );
    Test.assertEqualMessage(
        CoreRenderer.COLOR_BATTERY_MID,
        CoreRenderer.batteryStatusColor(50.0f),
        "50% battery status matches midpoint segment"
    );
    Test.assertEqualMessage(
        CoreRenderer.COLOR_BATTERY_RIGHT,
        CoreRenderer.batteryStatusColor(100.0f),
        "100% battery status matches rightmost cyan segment"
    );
    Test.assertEqualMessage(
        CoreRenderer.batterySegmentColor(CoreRenderer.batteryLitSegments(89.0f) - 1),
        CoreRenderer.batteryStatusColor(89.0f),
        "89% battery status matches rightmost lit segment"
    );

    // Verify battery arc end segments stay inside locked (77, 7, 300, 68) and clear baked top chrome (y = x - 16).
    var lastEndDeg = CoreRenderer.CORE_BATTERY_ARC_START_DEG
        - ((CoreRenderer.CORE_BATTERY_SEGMENTS - 1) * CoreRenderer.CORE_BATTERY_SEG_STEP_DEG)
        - CoreRenderer.CORE_BATTERY_SEG_SPAN_DEG;
    Test.assertEqualMessage(130, CoreRenderer.CORE_BATTERY_ARC_START_DEG, "Leftmost battery segment starts at 130 deg");
    Test.assertEqualMessage(50, lastEndDeg, "Rightmost battery segment ends symmetrically at 50 deg");

    var radStart = Math.toRadians(CoreRenderer.CORE_BATTERY_ARC_START_DEG.toFloat());
    var rIn = Geometry.CORE_BATTERY_ARC_R_MID - (CoreRenderer.CORE_BATTERY_ARC_STROKE / 2);
    var rOut = Geometry.CORE_BATTERY_ARC_R_MID + (CoreRenderer.CORE_BATTERY_ARC_STROKE / 2);
    var leftInnerX = Geometry.SCREEN_CX + (rIn * Math.cos(radStart));
    var leftInnerY = Geometry.SCREEN_CY - (rIn * Math.sin(radStart));
    var leftOuterX = Geometry.SCREEN_CX + (rOut * Math.cos(radStart));
    var leftOuterY = Geometry.SCREEN_CY - (rOut * Math.sin(radStart));
    Test.assertMessage(leftOuterX >= 77.0 && leftInnerY <= 75.0, "Battery arc must stay inside locked (77, 7, 300, 68) rect");
    Test.assertMessage((leftInnerX - leftInnerY) > 16.0, "Battery arc inner endpoint must stay above baked top bezel chrome line");
    Test.assertMessage((leftOuterX - leftOuterY) > 16.0, "Battery arc outer endpoint must stay above baked top bezel chrome line");

    Test.assertEqualMessage(237, CoreRenderer.weekdayAngle(0), "First weekday slot angle");
    Test.assertEqualMessage(270, CoreRenderer.weekdayAngle(3), "Middle weekday slot centered at 6 o'clock");
    Test.assertEqualMessage(303, CoreRenderer.weekdayAngle(6), "Last weekday slot angle");

    // Verify weekday rotation respects Sunday, Monday, and Saturday week start days (plus fallback on invalid).
    Test.assertEqualMessage(Gregorian.DAY_SUNDAY, CoreRenderer.weekdayDayAtSlot(0, Gregorian.DAY_SUNDAY), "Sunday-start slot 0 is Sun");
    Test.assertEqualMessage(Gregorian.DAY_SATURDAY, CoreRenderer.weekdayDayAtSlot(6, Gregorian.DAY_SUNDAY), "Sunday-start slot 6 is Sat");
    Test.assertEqualMessage(Gregorian.DAY_MONDAY, CoreRenderer.weekdayDayAtSlot(0, Gregorian.DAY_MONDAY), "Monday-start slot 0 is Mon");
    Test.assertEqualMessage(Gregorian.DAY_THURSDAY, CoreRenderer.weekdayDayAtSlot(3, Gregorian.DAY_MONDAY), "Monday-start slot 3 is Thu");
    Test.assertEqualMessage(Gregorian.DAY_SUNDAY, CoreRenderer.weekdayDayAtSlot(6, Gregorian.DAY_MONDAY), "Monday-start slot 6 is Sun");
    Test.assertEqualMessage(Gregorian.DAY_SATURDAY, CoreRenderer.weekdayDayAtSlot(0, Gregorian.DAY_SATURDAY), "Saturday-start slot 0 is Sat");
    Test.assertEqualMessage(Gregorian.DAY_SUNDAY, CoreRenderer.weekdayDayAtSlot(1, Gregorian.DAY_SATURDAY), "Saturday-start slot 1 is Sun");
    Test.assertEqualMessage(Gregorian.DAY_FRIDAY, CoreRenderer.weekdayDayAtSlot(6, Gregorian.DAY_SATURDAY), "Saturday-start slot 6 is Fri");
    Test.assertEqualMessage(Gregorian.DAY_SUNDAY, CoreRenderer.weekdayDayAtSlot(0, 0), "Invalid firstDayOfWeek falls back to Sunday");
    for (var i = 0; i < 7; i++) {
        var deg = CoreRenderer.weekdayAngle(i);
        Test.assertMessage(
            deg >= CoreRenderer.CORE_WEEKDAY_ARC_START_DEG && deg <= CoreRenderer.CORE_WEEKDAY_ARC_END_DEG,
            "Weekday angle must stay inside locked 230..310 deg arc"
        );
    }

    // Verify all rectangular Core Elements stay strictly inside the round bezel.
    var rects = [
        [Geometry.CORE_BATTERY_STATUS_X, Geometry.CORE_BATTERY_STATUS_Y, CoreRenderer.CORE_BATTERY_STATUS_W, CoreRenderer.CORE_BATTERY_STATUS_H],
        [Geometry.CORE_BLUETOOTH_X, Geometry.CORE_BLUETOOTH_Y, CoreRenderer.CORE_BLUETOOTH_W, CoreRenderer.CORE_BLUETOOTH_H],
        [Geometry.CORE_CLOCK_X, Geometry.CORE_CLOCK_Y, CoreRenderer.CORE_CLOCK_W, CoreRenderer.CORE_CLOCK_H],
        [Geometry.CORE_DATE_MONTH_X, Geometry.CORE_DATE_Y, CoreRenderer.CORE_DATE_W, CoreRenderer.CORE_DATE_H],
        [Geometry.CORE_DATE_DAY_X, Geometry.CORE_DATE_Y, CoreRenderer.CORE_DATE_W, CoreRenderer.CORE_DATE_H],
    ] as Array<Array<Number> >;
    var rMaxSq = Geometry.SCREEN_CX * Geometry.SCREEN_CX;
    for (var i = 0; i < rects.size(); i++) {
        var r = rects[i];
        var xs = [r[0], r[0] + r[2]] as Array<Number>;
        var ys = [r[1], r[1] + r[3]] as Array<Number>;
        for (var xi = 0; xi < 2; xi++) {
            for (var yi = 0; yi < 2; yi++) {
                var dx = xs[xi] - Geometry.SCREEN_CX;
                var dy = ys[yi] - Geometry.SCREEN_CY;
                Test.assertMessage(
                    (dx * dx + dy * dy) <= rMaxSq,
                    "Core Element rect corner must stay inside the bezel"
                );
            }
        }
    }

    var secDx = Geometry.CORE_SECONDS_CX - Geometry.SCREEN_CX;
    var secDy = Geometry.CORE_SECONDS_CY - Geometry.SCREEN_CY;
    var secOuterDist = Math.sqrt((secDx * secDx + secDy * secDy).toFloat()) + CoreRenderer.CORE_SECONDS_R_OUTER;
    Test.assertMessage(secOuterDist < Geometry.SCREEN_CX.toFloat(), "core_seconds_dial must clear bezel");
    Test.assertMessage(
        (Geometry.CORE_SECONDS_CY + CoreRenderer.CORE_SECONDS_R_OUTER) < Geometry.CARD_TOP_Y,
        "core_seconds_dial must stay above card_top"
    );
    Test.assertMessage(
        (Geometry.CORE_CLOCK_X + CoreRenderer.CORE_CLOCK_W) > (Geometry.CORE_SECONDS_CX - CoreRenderer.CORE_SECONDS_DISC_R),
        "core_clock right edge must extend under core_seconds_dial so wide minute digits overlap the ring"
    );
    Test.assertMessage(
        (Geometry.CORE_BLUETOOTH_X + CoreRenderer.CORE_BLUETOOTH_W) < Geometry.CORE_CLOCK_X,
        "core_bluetooth must sit cleanly to the left of core_clock"
    );
    Test.assertMessage(
        (Geometry.CORE_BATTERY_STATUS_Y + CoreRenderer.CORE_BATTERY_STATUS_H) < Geometry.TOP_BANNER_Y,
        "core_battery_status must stay clear above top_banner"
    );
    Test.assertMessage(Geometry.CORE_BATTERY_ARC_R_OUTER < Geometry.SCREEN_CX, "core_battery_arc must clear bezel");
    Test.assertMessage(Geometry.CORE_WEEKDAY_ARC_R_OUTER < Geometry.SCREEN_CX, "core_weekday_arc must clear bezel");

    return true;
}

(:test)
function testCoreRendererBluetoothSyncColors(logger as Test.Logger) as Boolean {
    Test.assertEqualMessage(0x5A6577, CoreRenderer.bluetoothStatusColor(null), "Unknown sync is gray");
    Test.assertEqualMessage(0x18B8FF, CoreRenderer.bluetoothStatusColor(true), "Successful sync keeps the original blue");
    Test.assertEqualMessage(0xF04444, CoreRenderer.bluetoothStatusColor(false), "Failed sync is red");
    return true;
}

(:test)
function testCoreRendererDisconnectedPhoneAddsWhiteSlash(logger as Test.Logger) as Boolean {
    var icons = new IconBank();
    icons.loadCore();
    var ctx = new DrawContext(new DataLayer(), new UnitFormatter(), new FontBank(), icons);
    var sync = CoreRenderer.bluetoothStatusColor(ctx.data.lastWatchClusterSyncSucceeded());
    var bufRef = Graphics.createBufferedBitmap({:width => Geometry.SCREEN_SIZE, :height => Geometry.SCREEN_SIZE});
    var dc = (bufRef.get() as Graphics.BufferedBitmap).getDc();

    var connected = new TileDrawRecorder(dc);
    CoreRenderer.drawBluetoothStatus(connected, true, ctx);
    Test.assertEqualMessage(1, connected.bitmapTints.size(), "A connected phone draws only the rune");
    Test.assertEqualMessage(sync, connected.bitmapTints[0], "The connected rune takes the sync color");

    var disconnected = new TileDrawRecorder(dc);
    CoreRenderer.drawBluetoothStatus(disconnected, false, ctx);
    Test.assertEqualMessage(2, disconnected.bitmapTints.size(), "A disconnected phone adds the slash");
    Test.assertEqualMessage(sync, disconnected.bitmapTints[0], "The cut rune keeps the sync color");
    Test.assertEqualMessage(0xFFFFFF, disconnected.bitmapTints[1], "The slash is white, unlike every sync color");
    return true;
}

(:test)
function testCoreRendererSecondsTickGradientAndDimming(logger as Test.Logger) as Boolean {
    var upperRight = CoreRenderer.secondsTickColor(8, 59);
    var lowerLeft = CoreRenderer.secondsTickColor(38, 59);
    var litTick = CoreRenderer.secondsTickColor(10, 10);
    var unlitTick = CoreRenderer.secondsTickColor(10, 9);

    Test.assertMessage(
        ((upperRight >> 16) & 0xFF) > (upperRight & 0xFF),
        "Upper-right seconds ticks must be warm orange"
    );
    Test.assertMessage(
        (lowerLeft & 0xFF) > ((lowerLeft >> 16) & 0xFF),
        "Lower-left seconds ticks must be cool cyan"
    );
    Test.assertMessage(
        ((litTick >> 16) & 0xFF) > ((unlitTick >> 16) & 0xFF),
        "Unlit ticks past current second must dim relative to lit ticks"
    );

    return true;
}

(:test)
function testCoreRendererAodShiftClearanceAndDrawSmoke(logger as Test.Logger) as Boolean {
    // Verify AOD-visible Core Elements (including battery and weekday arcs) stay inside the bezel across all 12 shifts.
    var aodRects = [
        [Geometry.CORE_BATTERY_STATUS_X, Geometry.CORE_BATTERY_STATUS_Y, CoreRenderer.CORE_BATTERY_STATUS_W, CoreRenderer.CORE_BATTERY_STATUS_H],
        [Geometry.CORE_CLOCK_X, Geometry.CORE_CLOCK_Y, CoreRenderer.CORE_CLOCK_W, CoreRenderer.CORE_CLOCK_H],
        [Geometry.CORE_DATE_MONTH_X, Geometry.CORE_DATE_Y, CoreRenderer.CORE_DATE_W, CoreRenderer.CORE_DATE_H],
        [Geometry.CORE_DATE_DAY_X, Geometry.CORE_DATE_Y, CoreRenderer.CORE_DATE_W, CoreRenderer.CORE_DATE_H],
    ] as Array<Array<Number> >;
    for (var s = 0; s < SlotLayout.AOD_SHIFT_COUNT; s++) {
        var dx = SlotLayout.aodShiftX(s);
        var dy = SlotLayout.aodShiftY(s);
        var shiftMag = Math.sqrt((dx * dx + dy * dy).toFloat());
        Test.assertMessage(
            (Geometry.SCREEN_CX.toFloat() - (Geometry.CORE_BATTERY_ARC_R_OUTER.toFloat() + shiftMag)) >= 3.0f,
            "Shifted core_battery_arc must keep >= +3px bezel clearance"
        );
        Test.assertMessage(
            (Geometry.SCREEN_CX.toFloat() - (Geometry.CORE_WEEKDAY_ARC_R_OUTER.toFloat() + shiftMag)) >= 3.0f,
            "Shifted core_weekday_arc must keep >= +3px bezel clearance"
        );
        for (var i = 0; i < aodRects.size(); i++) {
            var r = aodRects[i];
            var xs = [r[0] + dx, r[0] + r[2] - 1 + dx] as Array<Number>;
            var ys = [r[1] + dy, r[1] + r[3] - 1 + dy] as Array<Number>;
            for (var xi = 0; xi < 2; xi++) {
                for (var yi = 0; yi < 2; yi++) {
                    var px = xs[xi] - Geometry.SCREEN_CX;
                    var py = ys[yi] - Geometry.SCREEN_CY;
                    var clearance = Geometry.SCREEN_CX.toFloat() - Math.sqrt((px * px + py * py).toFloat());
                    Test.assertMessage(clearance >= 1.21f, "Shifted AOD Core Element must clear bezel");
                }
            }
        }
    }

    // Smoke-render shifted normal-mode AOD Core Elements across all 12 shifts.
    var fonts = new FontBank();
    var icons = new IconBank();
    fonts.load();
    icons.loadCore();
    var ctx = new DrawContext(new DataLayer(), new UnitFormatter(), fonts, icons);
    ctx.isAod = true;
    var bufRef = Graphics.createBufferedBitmap({:width => Geometry.SCREEN_SIZE, :height => Geometry.SCREEN_SIZE});
    var dc = (bufRef.get() as Graphics.BufferedBitmap).getDc();
    var clockTime = System.getClockTime();
    var dateInfo = Gregorian.info(Time.now(), Time.FORMAT_SHORT);

    for (var m = 0; m < SlotLayout.AOD_SHIFT_COUNT; m++) {
        CoreRenderer.drawAod(dc, clockTime, dateInfo, 89.0f, (m % 2) == 0, ctx, SlotLayout.aodShiftX(m), SlotLayout.aodShiftY(m));
    }

    return true;
}
