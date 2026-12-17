import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;

module CoreRenderer {
    const CORE_CLOCK_X = 96;
    const CORE_CLOCK_Y = 104;
    const CORE_CLOCK_W = 258;
    const CORE_CLOCK_H = 80;

    const COLOR_CLOCK_HOURS_HP = 0xE2E6EA;
    const COLOR_CLOCK_MINUTES_HP = 0xFC7B0C;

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
        var totalWidth = dc.getTextWidthInPixels(hourColon + minuteText, font);

        var drawX = CORE_CLOCK_X + ((CORE_CLOCK_W - totalWidth) / 2);
        var drawY = CORE_CLOCK_Y + ((CORE_CLOCK_H - dc.getFontHeight(font)) / 2);

        dc.setColor(COLOR_CLOCK_HOURS_HP, Graphics.COLOR_TRANSPARENT);
        dc.drawText(drawX, drawY, font, hourColon, Graphics.TEXT_JUSTIFY_LEFT);

        // Right-align minutes to the measured full string width so spacing stays exact after ':'.
        dc.setColor(COLOR_CLOCK_MINUTES_HP, Graphics.COLOR_TRANSPARENT);
        dc.drawText(drawX + totalWidth, drawY, font, minuteText, Graphics.TEXT_JUSTIFY_RIGHT);
    }
}
