import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time.Gregorian;

module CoreRenderer {
    const SCREEN_CX = 227;
    const SCREEN_CY = 227;

    // Locked 454x454 Core Element bounds (ADR-0001 / slot-geometry prototype).
    const CORE_BATTERY_ARC_R_INNER = 202;
    const CORE_BATTERY_ARC_R_OUTER = 220;
    const CORE_BATTERY_ARC_R_MID = 211;
    const CORE_BATTERY_ARC_STROKE = 16;
    // Inset 3 deg inside 133..47 so 16px-wide end segments stay <= y=75 and stay inside the battery panel.
    const CORE_BATTERY_ARC_START_DEG = 130;
    const CORE_BATTERY_SEGMENTS = 27;
    const CORE_BATTERY_SEG_SPAN_DEG = 2;
    const CORE_BATTERY_SEG_STEP_DEG = 3;

    const CORE_BATTERY_STATUS_X = 187;
    const CORE_BATTERY_STATUS_Y = 25;
    const CORE_BATTERY_STATUS_W = 80;
    const CORE_BATTERY_STATUS_H = 30;

    // 25x35 icon has 1px top margin; y=101 aligns its top ink pixel with clockHp's top row (y=102).
    const CORE_BLUETOOTH_X = 41;
    const CORE_BLUETOOTH_Y = 101;
    const CORE_BLUETOOTH_W = 25;
    const CORE_BLUETOOTH_H = 35;

    const CORE_CLOCK_X = 67;
    const CORE_CLOCK_Y = 98;
    const CORE_CLOCK_W = 298;
    const CORE_CLOCK_H = 90;

    const CORE_SECONDS_CX = 395;
    const CORE_SECONDS_CY = 171;
    const CORE_SECONDS_R_INNER = 34;
    const CORE_SECONDS_R_OUTER = 47;
    const CORE_SECONDS_DISC_R = 47;
    const CORE_SECONDS_TICK_R_MID = 40;
    const CORE_SECONDS_TICK_STROKE = 10;
    const CORE_SECONDS_TICK_SPAN_DEG = 3;

    const CORE_DATE_MONTH_X = 119;
    const CORE_DATE_DAY_X = 277;
    const CORE_DATE_Y = 367;
    const CORE_DATE_W = 58;
    const CORE_DATE_H = 30;

    const CORE_WEEKDAY_ARC_R_INNER = 196;
    const CORE_WEEKDAY_ARC_R_OUTER = 220;
    const CORE_WEEKDAY_ARC_TEXT_R = 210;
    const CORE_WEEKDAY_ARC_START_DEG = 230;
    const CORE_WEEKDAY_ARC_END_DEG = 310;
    const CORE_WEEKDAY_CENTER_DEG = 270;
    const CORE_WEEKDAY_STEP_DEG = 11;

    // Palette sampled from reference/watchface-reference.jpeg (battery ramp reversed: low/left orange -> full/right cyan-blue).
    const COLOR_BATTERY_LEFT = 0xEB8418;
    const COLOR_BATTERY_MID = 0xB8AC66;
    const COLOR_BATTERY_RIGHT = 0x36C4DC;
    const COLOR_BATTERY_UNLIT_BASE = 0x09131C;

    const COLOR_BT_SYNC_OK = 0x18B8FF;
    const COLOR_BT_SYNC_FAILED = 0xF04444;
    const COLOR_BT_SYNC_UNKNOWN = 0x5A6577;
    const COLOR_BT_SLASH = 0xFFFFFF;

    // Top-to-bottom metallic silver and warm orange ramps sampled from reference/watchface-reference.jpeg.
    const COLOR_CLOCK_HOURS_TOP = 0xFFFFFF;
    const COLOR_CLOCK_HOURS_BOTTOM = 0x969EA8;
    const COLOR_CLOCK_MINUTES_TOP = 0xFFA618;
    const COLOR_CLOCK_MINUTES_BOTTOM = 0xD84802;
    const COLOR_CLOCK_SHADOW_OUTER = 0x020C14;
    const COLOR_CLOCK_SHADOW_INNER = 0x010408;

    const COLOR_SECONDS_DISC = 0x040B13;
    const COLOR_SECONDS_ORANGE = 0xFA9018;
    const COLOR_SECONDS_MID = 0xD8DDD0;
    const COLOR_SECONDS_CYAN = 0x24CCF0;
    const COLOR_SECONDS_TEXT = 0xFFFFFF;

    const COLOR_DATE_TEXT = 0x9EB5C3;
    const COLOR_WEEKDAY_INACTIVE = 0x849FAD;
    const COLOR_WEEKDAY_ACTIVE = 0xFA8C16;

    const CLOCK_GRADIENT_BAND_H = 3;

    const WEEKDAY_LETTERS as Array<String> = ["S", "M", "T", "W", "T", "F", "S"];

    // Quarter-wave sin(0..90 deg) in 6-degree steps scaled by 1000 for 60 zero-trig seconds ticks.
    const SIN_6DEG_1000 as Array<Number> = [
        0, 105, 208, 309, 407, 500, 588, 669,
        743, 809, 866, 914, 951, 978, 995, 1000,
    ];

    function lerpColor(topColor as Number, bottomColor as Number, step as Number, maxStep as Number) as Number {
        if (maxStep <= 0 || step <= 0) {
            return topColor;
        }
        if (step >= maxStep) {
            return bottomColor;
        }
        var r0 = (topColor >> 16) & 0xFF;
        var g0 = (topColor >> 8) & 0xFF;
        var b0 = topColor & 0xFF;
        var r1 = (bottomColor >> 16) & 0xFF;
        var g1 = (bottomColor >> 8) & 0xFF;
        var b1 = bottomColor & 0xFF;

        var r = r0 + (((r1 - r0) * step) / maxStep);
        var g = g0 + (((g1 - g0) * step) / maxStep);
        var b = b0 + (((b1 - b0) * step) / maxStep);
        return (r << 16) | (g << 8) | b;
    }

    function batteryLitSegments(battery as Numeric) as Number {
        var pct = Math.round(battery.toFloat()).toNumber();
        if (pct <= 0) {
            return 0;
        }
        if (pct >= 100) {
            return CORE_BATTERY_SEGMENTS;
        }
        var lit = ((pct * CORE_BATTERY_SEGMENTS) + 50) / 100;
        return lit < 1 ? 1 : lit;
    }

    function weekdayAngle(index as Number) as Number {
        return CORE_WEEKDAY_CENTER_DEG + ((index - 3) * CORE_WEEKDAY_STEP_DEG);
    }

    function drawHighPower(
        dc as Dc,
        clockTime as System.ClockTime,
        dateInfo as Gregorian.Info,
        battery as Numeric,
        phoneConnected as Boolean,
        ctx as DrawContext
    ) as Void {
        _drawCore(dc, clockTime, dateInfo, battery, phoneConnected, ctx, 0, 0, false);
    }

    function drawAod(
        dc as Dc,
        clockTime as System.ClockTime,
        dateInfo as Gregorian.Info,
        battery as Numeric,
        phoneConnected as Boolean,
        ctx as DrawContext,
        dx as Number,
        dy as Number
    ) as Void {
        _drawCore(dc, clockTime, dateInfo, battery, phoneConnected, ctx, dx, dy, true);
    }

    function _drawCore(
        dc as Dc,
        clockTime as System.ClockTime,
        dateInfo as Gregorian.Info,
        battery as Numeric,
        phoneConnected as Boolean,
        ctx as DrawContext,
        dx as Number,
        dy as Number,
        isAod as Boolean
    ) as Void {
        var fmt = ctx.fmt;
        var fonts = ctx.fonts;
        _drawBatteryArc(dc, battery, dx, dy);
        _drawBatteryStatus(dc, battery, fmt, fonts, dx, dy, batteryStatusColor(battery));
        var btTint = bluetoothStatusColor(ctx.data.lastWatchClusterSyncSucceeded());
        _drawBluetoothMarker(dc, ctx.icons, dx, dy, btTint, phoneConnected);
        _drawClock(dc, clockTime, fmt, fonts, dx, dy, isAod);
        if (!isAod) {
            drawSecondsDial(dc, clockTime.sec, fmt, fonts);
        }
        var month = dateInfo.month instanceof Number ? dateInfo.month as Number : 0;
        var dayOfWeek = dateInfo.day_of_week instanceof Number ? dateInfo.day_of_week as Number : 0;
        _drawDateField(dc, CORE_DATE_MONTH_X + dx, CORE_DATE_Y + dy, fmt.formatMonthShort(month), COLOR_DATE_TEXT, fonts);
        _drawDateField(dc, CORE_DATE_DAY_X + dx, CORE_DATE_Y + dy, fmt.formatDayOfMonth(dateInfo.day), COLOR_DATE_TEXT, fonts);
        _drawWeekdayArc(dc, dayOfWeek, fmt.firstDayOfWeek(), fonts, dx, dy);
    }

    function batterySegmentColor(index as Number) as Number {
        var midIdx = (CORE_BATTERY_SEGMENTS - 1) / 2;
        if (index <= 0) {
            return COLOR_BATTERY_LEFT;
        }
        if (index >= CORE_BATTERY_SEGMENTS - 1) {
            return COLOR_BATTERY_RIGHT;
        }
        return (index <= midIdx)
            ? lerpColor(COLOR_BATTERY_LEFT, COLOR_BATTERY_MID, index, midIdx)
            : lerpColor(COLOR_BATTERY_MID, COLOR_BATTERY_RIGHT, index - midIdx, midIdx);
    }

    function batteryStatusColor(battery as Numeric) as Number {
        var litCount = batteryLitSegments(battery);
        var idx = (litCount > 0) ? (litCount - 1) : 0;
        return batterySegmentColor(idx);
    }

    function drawBatteryArc(dc as Dc, battery as Numeric) as Void {
        _drawBatteryArc(dc, battery, 0, 0);
    }

    function _drawBatteryArc(dc as Dc, battery as Numeric, dx as Number, dy as Number) as Void {
        var litCount = batteryLitSegments(battery);
        dc.setPenWidth(CORE_BATTERY_ARC_STROKE);

        for (var i = 0; i < CORE_BATTERY_SEGMENTS; i++) {
            var segColor = batterySegmentColor(i);
            if (i >= litCount) {
                segColor = lerpColor(COLOR_BATTERY_UNLIT_BASE, segColor, 2, 9);
            }
            var startDeg = CORE_BATTERY_ARC_START_DEG - (i * CORE_BATTERY_SEG_STEP_DEG);
            var endDeg = startDeg - CORE_BATTERY_SEG_SPAN_DEG;
            dc.setColor(segColor, Graphics.COLOR_TRANSPARENT);
            dc.drawArc(
                SCREEN_CX + dx,
                SCREEN_CY + dy,
                CORE_BATTERY_ARC_R_MID,
                Graphics.ARC_CLOCKWISE,
                startDeg,
                endDeg
            );
        }

        dc.setPenWidth(1);
    }

    function drawBatteryStatus(
        dc as Dc,
        battery as Numeric,
        fmt as UnitFormatter,
        fonts as FontBank
    ) as Void {
        _drawBatteryStatus(dc, battery, fmt, fonts, 0, 0, batteryStatusColor(battery));
    }

    function _drawBatteryStatus(
        dc as Dc,
        battery as Numeric,
        fmt as UnitFormatter,
        fonts as FontBank,
        dx as Number,
        dy as Number,
        color as Number
    ) as Void {
        var font = fonts.valMd;
        if (font == null) {
            return;
        }

        var pctText = fmt.formatBatteryPercent(battery);
        var bx = CORE_BATTERY_STATUS_X + dx;
        var by = CORE_BATTERY_STATUS_Y + dy;
        var centerX = bx + (CORE_BATTERY_STATUS_W / 2);
        var textY = by + (CORE_BATTERY_STATUS_H / 2) + FontBank.VAL_MD_VCENTER_OFFSET + 1;
        var justify = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;

        dc.setClip(bx, by, CORE_BATTERY_STATUS_W, CORE_BATTERY_STATUS_H);
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.drawText(centerX, textY, font, pctText, justify);
        dc.clearClip();
    }

    function bluetoothStatusColor(syncSucceeded as Boolean?) as Number {
        if (syncSucceeded == null) {
            return COLOR_BT_SYNC_UNKNOWN;
        }
        return syncSucceeded ? COLOR_BT_SYNC_OK : COLOR_BT_SYNC_FAILED;
    }

    function drawBluetoothStatus(dc as Dc, phoneConnected as Boolean, ctx as DrawContext) as Void {
        var tint = bluetoothStatusColor(ctx.data.lastWatchClusterSyncSucceeded());
        _drawBluetoothMarker(dc, ctx.icons, 0, 0, tint, phoneConnected);
    }

    function _drawBluetoothMarker(
        dc as Dc,
        icons as IconBank,
        dx as Number,
        dy as Number,
        tint as Number,
        phoneConnected as Boolean
    ) as Void {
        var btRef = phoneConnected ? icons.bluetooth : icons.bluetoothOff;
        if (btRef == null) {
            return;
        }

        var boxX = CORE_BLUETOOTH_X + dx;
        var boxY = CORE_BLUETOOTH_Y + dy;
        var btW = btRef.getWidth();
        var btH = btRef.getHeight();
        var btX = boxX + ((CORE_BLUETOOTH_W - btW) / 2);
        var btY = boxY + ((CORE_BLUETOOTH_H - btH) / 2);

        dc.setClip(boxX, boxY, CORE_BLUETOOTH_W, CORE_BLUETOOTH_H);
        dc.drawBitmap2(btX, btY, btRef, { :tintColor => tint });
        var slash = icons.bluetoothSlash;
        if (!phoneConnected && slash != null) {
            dc.drawBitmap2(btX, btY, slash, { :tintColor => COLOR_BT_SLASH });
        }
        dc.clearClip();
    }

    function drawClock(
        dc as Dc,
        clockTime as System.ClockTime,
        fmt as UnitFormatter,
        fonts as FontBank
    ) as Void {
        _drawClock(dc, clockTime, fmt, fonts, 0, 0, false);
    }

    function _drawClock(
        dc as Dc,
        clockTime as System.ClockTime,
        fmt as UnitFormatter,
        fonts as FontBank,
        dx as Number,
        dy as Number,
        isAod as Boolean
    ) as Void {
        var font = fonts.clockHp;
        if (font == null) {
            return;
        }

        var hourColon = fmt.formatClockHour(clockTime.hour) + ":";
        var minuteText = fmt.formatClockMinute(clockTime.min);
        var fullText = hourColon + minuteText;
        var totalWidth = dc.getTextWidthInPixels(fullText, font);
        var fontHeight = dc.getFontHeight(font);

        var clipX = CORE_CLOCK_X + dx;
        var clipY = CORE_CLOCK_Y + dy;
        var drawX = clipX + ((CORE_CLOCK_W - totalWidth) / 2);
        var drawY = clipY + ((CORE_CLOCK_H - fontHeight) / 2);

        dc.setClip(clipX, clipY, CORE_CLOCK_W, CORE_CLOCK_H);
        if (isAod) {
            dc.setColor(COLOR_CLOCK_MINUTES_TOP, Graphics.COLOR_TRANSPARENT);
            dc.drawText(drawX + totalWidth, drawY, font, minuteText, Graphics.TEXT_JUSTIFY_RIGHT);
        } else {
            // Two-step drop shadow behind the numerals inside locked core_clock bounds.
            dc.setColor(COLOR_CLOCK_SHADOW_OUTER, Graphics.COLOR_TRANSPARENT);
            dc.drawText(drawX + 1, drawY + 3, font, fullText, Graphics.TEXT_JUSTIFY_LEFT);
            dc.setColor(COLOR_CLOCK_SHADOW_INNER, Graphics.COLOR_TRANSPARENT);
            dc.drawText(drawX + 1, drawY + 2, font, fullText, Graphics.TEXT_JUSTIFY_LEFT);
        }

        // Horizontal clipped gradient bands keep ClockHp as a single unlocked BMFont.
        var maxStep = fontHeight > 1 ? fontHeight - 1 : 1;
        for (var offset = 0; offset < fontHeight; offset += CLOCK_GRADIENT_BAND_H) {
            var bandH = CLOCK_GRADIENT_BAND_H;
            if (offset + bandH > fontHeight) {
                bandH = fontHeight - offset;
            }
            var sampleY = offset + (bandH / 2);

            dc.setClip(clipX, drawY + offset, CORE_CLOCK_W, bandH);

            dc.setColor(
                lerpColor(COLOR_CLOCK_HOURS_TOP, COLOR_CLOCK_HOURS_BOTTOM, sampleY, maxStep),
                Graphics.COLOR_TRANSPARENT
            );
            dc.drawText(drawX, drawY, font, hourColon, Graphics.TEXT_JUSTIFY_LEFT);

            if (!isAod) {
                dc.setColor(
                    lerpColor(COLOR_CLOCK_MINUTES_TOP, COLOR_CLOCK_MINUTES_BOTTOM, sampleY, maxStep),
                    Graphics.COLOR_TRANSPARENT
                );
                dc.drawText(drawX + totalWidth, drawY, font, minuteText, Graphics.TEXT_JUSTIFY_RIGHT);
            }
        }

        dc.clearClip();
    }

    // Diagonal gradient: upper-right orange -> neutral silver -> lower-left cyan; unlit ticks dim toward disc.
    function secondsTickColor(tick as Number, second as Number) as Number {
        var dx = 0;
        var dy = 0;
        if (tick <= 15) {
            dx = SIN_6DEG_1000[tick];
            dy = -SIN_6DEG_1000[15 - tick];
        } else if (tick <= 30) {
            var q1 = tick - 15;
            dx = SIN_6DEG_1000[15 - q1];
            dy = SIN_6DEG_1000[q1];
        } else if (tick <= 45) {
            var q2 = tick - 30;
            dx = -SIN_6DEG_1000[q2];
            dy = SIN_6DEG_1000[15 - q2];
        } else {
            var q3 = tick - 45;
            dx = -SIN_6DEG_1000[15 - q3];
            dy = -SIN_6DEG_1000[q3];
        }

        var grad = dx - dy;
        var color = (grad >= 0)
            ? lerpColor(COLOR_SECONDS_MID, COLOR_SECONDS_ORANGE, grad, 1414)
            : lerpColor(COLOR_SECONDS_MID, COLOR_SECONDS_CYAN, -grad, 1414);
        if (tick > second) {
            color = lerpColor(COLOR_SECONDS_DISC, color, 3, 8);
        }
        return color;
    }

    function drawSecondsDial(
        dc as Dc,
        second as Number,
        fmt as UnitFormatter,
        fonts as FontBank
    ) as Void {
        dc.setColor(COLOR_SECONDS_DISC, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(CORE_SECONDS_CX, CORE_SECONDS_CY, CORE_SECONDS_DISC_R);

        dc.setPenWidth(CORE_SECONDS_TICK_STROKE);
        for (var t = 0; t < 60; t++) {
            var startDeg = 91 - (t * 6);
            if (startDeg < 0) {
                startDeg += 360;
            }
            var endDeg = startDeg - CORE_SECONDS_TICK_SPAN_DEG;
            if (endDeg < 0) {
                endDeg += 360;
            }
            dc.setColor(secondsTickColor(t, second), Graphics.COLOR_TRANSPARENT);
            dc.drawArc(
                CORE_SECONDS_CX,
                CORE_SECONDS_CY,
                CORE_SECONDS_TICK_R_MID,
                Graphics.ARC_CLOCKWISE,
                startDeg,
                endDeg
            );
        }
        dc.setPenWidth(1);

        var font = fonts.valMd;
        if (font != null) {
            dc.setColor(COLOR_SECONDS_TEXT, Graphics.COLOR_TRANSPARENT);
            dc.drawText(
                CORE_SECONDS_CX,
                CORE_SECONDS_CY + FontBank.VAL_MD_VCENTER_OFFSET,
                font,
                fmt.formatClockSecond(second),
                Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER
            );
        }
    }

    function drawDateMonth(dc as Dc, month as Number, fmt as UnitFormatter, fonts as FontBank) as Void {
        _drawDateField(dc, CORE_DATE_MONTH_X, CORE_DATE_Y, fmt.formatMonthShort(month), COLOR_DATE_TEXT, fonts);
    }

    function drawDateDay(dc as Dc, day as Number, fmt as UnitFormatter, fonts as FontBank) as Void {
        _drawDateField(dc, CORE_DATE_DAY_X, CORE_DATE_Y, fmt.formatDayOfMonth(day), COLOR_DATE_TEXT, fonts);
    }

    function _drawDateField(
        dc as Dc,
        x as Number,
        y as Number,
        text as String,
        color as Number,
        fonts as FontBank
    ) as Void {
        var font = fonts.valMd;
        if (font == null) {
            return;
        }
        dc.setClip(x, y, CORE_DATE_W, CORE_DATE_H);
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.drawText(
            x + (CORE_DATE_W / 2),
            y + (CORE_DATE_H / 2) + FontBank.VAL_MD_VCENTER_OFFSET,
            font,
            text,
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER
        );
        dc.clearClip();
    }

    function weekdayDayAtSlot(slotIndex as Number, firstDayOfWeek as Number) as Number {
        var start = (firstDayOfWeek >= Gregorian.DAY_SUNDAY && firstDayOfWeek <= Gregorian.DAY_SATURDAY)
            ? firstDayOfWeek
            : Gregorian.DAY_SUNDAY;
        return ((start - 1 + slotIndex) % 7) + 1;
    }

    function drawWeekdayArc(dc as Dc, dayOfWeek as Number, firstDayOfWeek as Number, fonts as FontBank) as Void {
        _drawWeekdayArc(dc, dayOfWeek, firstDayOfWeek, fonts, 0, 0);
    }

    function _drawWeekdayArc(
        dc as Dc,
        dayOfWeek as Number,
        firstDayOfWeek as Number,
        fonts as FontBank,
        dx as Number,
        dy as Number
    ) as Void {
        var font = fonts.weekdayArc;
        if (font == null) {
            return;
        }
        for (var i = 0; i < 7; i++) {
            var dow = weekdayDayAtSlot(i, firstDayOfWeek);
            var color = (dayOfWeek == dow) ? COLOR_WEEKDAY_ACTIVE : COLOR_WEEKDAY_INACTIVE;
            dc.setColor(color, Graphics.COLOR_TRANSPARENT);
            dc.drawRadialText(
                SCREEN_CX + dx,
                SCREEN_CY + dy,
                font,
                WEEKDAY_LETTERS[dow - 1],
                Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER,
                weekdayAngle(i),
                CORE_WEEKDAY_ARC_TEXT_R,
                Graphics.RADIAL_TEXT_DIRECTION_COUNTER_CLOCKWISE
            );
        }
    }
}
