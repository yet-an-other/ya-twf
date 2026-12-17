import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;

module CoreRenderer {
    const CORE_CLOCK_X = 96;
    const CORE_CLOCK_Y = 104;
    const CORE_CLOCK_W = 258;
    const CORE_CLOCK_H = 80;

    // Top-to-bottom metallic silver and warm orange ramps sampled from reference/watchface-reference.jpeg.
    const COLOR_CLOCK_HOURS_TOP = 0xFFFFFF;
    const COLOR_CLOCK_HOURS_BOTTOM = 0x969EA8;
    const COLOR_CLOCK_MINUTES_TOP = 0xFFA618;
    const COLOR_CLOCK_MINUTES_BOTTOM = 0xD84802;

    const COLOR_CLOCK_SHADOW_OUTER = 0x020C14;
    const COLOR_CLOCK_SHADOW_INNER = 0x010408;

    const CLOCK_GRADIENT_BAND_H = 3;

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

    function drawClock(
        dc as Dc,
        clockTime as System.ClockTime,
        fmt as UnitFormatter,
        fonts as FontBank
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

        var drawX = CORE_CLOCK_X + ((CORE_CLOCK_W - totalWidth) / 2);
        var drawY = CORE_CLOCK_Y + ((CORE_CLOCK_H - fontHeight) / 2);

        // Two-step drop shadow behind the numerals inside locked core_clock bounds.
        dc.setClip(CORE_CLOCK_X, CORE_CLOCK_Y, CORE_CLOCK_W, CORE_CLOCK_H);
        dc.setColor(COLOR_CLOCK_SHADOW_OUTER, Graphics.COLOR_TRANSPARENT);
        dc.drawText(drawX + 1, drawY + 3, font, fullText, Graphics.TEXT_JUSTIFY_LEFT);
        dc.setColor(COLOR_CLOCK_SHADOW_INNER, Graphics.COLOR_TRANSPARENT);
        dc.drawText(drawX + 1, drawY + 2, font, fullText, Graphics.TEXT_JUSTIFY_LEFT);

        // Horizontal clipped gradient bands keep ClockHp as a single unlocked BMFont.
        var maxStep = fontHeight > 1 ? fontHeight - 1 : 1;
        for (var offset = 0; offset < fontHeight; offset += CLOCK_GRADIENT_BAND_H) {
            var bandH = CLOCK_GRADIENT_BAND_H;
            if (offset + bandH > fontHeight) {
                bandH = fontHeight - offset;
            }
            var sampleY = offset + (bandH / 2);

            dc.setClip(CORE_CLOCK_X, drawY + offset, CORE_CLOCK_W, bandH);

            dc.setColor(
                lerpColor(COLOR_CLOCK_HOURS_TOP, COLOR_CLOCK_HOURS_BOTTOM, sampleY, maxStep),
                Graphics.COLOR_TRANSPARENT
            );
            dc.drawText(drawX, drawY, font, hourColon, Graphics.TEXT_JUSTIFY_LEFT);

            // Right-align minutes to the measured full string width so spacing stays exact after ':'.
            dc.setColor(
                lerpColor(COLOR_CLOCK_MINUTES_TOP, COLOR_CLOCK_MINUTES_BOTTOM, sampleY, maxStep),
                Graphics.COLOR_TRANSPARENT
            );
            dc.drawText(drawX + totalWidth, drawY, font, minuteText, Graphics.TEXT_JUSTIFY_RIGHT);
        }

        dc.clearClip();
    }
}
