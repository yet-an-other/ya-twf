import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;

// Stateless Tier 2 custom Tile for Weather (custom WideCard + TileReading delegation for compact archetypes; ADR-0003).
module WeatherTile {
    const COLOR_TEMP_LOW = 0x38BDF8;
    const COLOR_TEMP_MID = 0xE5D36C;
    const COLOR_TEMP_HIGH = 0xFA8C16;
    const COLOR_TEMP_EXTREME_HIGH = 0xF04444;
    const TEMP_EXTREME_HIGH_C = 30.0f;
    const COLOR_TEMP_DOT_HALO = 0x070B12;
    const COLOR_TEMP_DOT = 0xFFFFFF;

    const HERO_ICON_WIDTH = 67;
    const HERO_INSET = 12;
    const HERO_GAP = 8;
    const MIN_HERO_GAP = 4;
    const ICON_TOP_OFFSET = 5; // Compact sprite ends above the bottom dial.
    const COMPACT_CARD_LEFT_OFFSET = 38;
    const METRIC_ICON_WIDTH = 10;
    const VALUE_GAP = 2;
    const COLUMN_GAP = 2;
    const PRECIP_WIDTH = 56; // Icon, two valMd digits and "%".
    const PRECIP_100_WIDTH = 63; // Three valTight digits.
    const RANGE_BAR_TARGET_RIGHT_SPAN = 65;
    const RANGE_BAR_HEIGHT = 4;
    const RANGE_BAR_SLICES = 8;

    function resolveConditionIconId(icon as String?) as Lang.ResourceId {
        return _resolveConditionIconId(icon, false);
    }

    function resolveHeroConditionIconId(icon as String?) as Lang.ResourceId {
        return _resolveConditionIconId(icon, true);
    }

    function _resolveConditionIconId(icon as String?, hero as Boolean) as Lang.ResourceId {
        if (icon != null) {
            var s = icon as String;
            if (s.equals("clear-day")) {
                return hero ? Rez.Drawables.IcWxLgClearDay : Rez.Drawables.IcWxClearDay;
            }
            if (s.equals("clear-night")) {
                return hero ? Rez.Drawables.IcWxLgClearNight : Rez.Drawables.IcWxClearNight;
            }
            if (s.equals("cloudy")) {
                return hero ? Rez.Drawables.IcWxLgCloudy : Rez.Drawables.IcWxCloudy;
            }
            if (s.equals("fog")) {
                return hero ? Rez.Drawables.IcWxLgFog : Rez.Drawables.IcWxFog;
            }
            if (s.equals("partly-cloudy-day")) {
                return hero ? Rez.Drawables.IcWxLgPartlyCloudyDay : Rez.Drawables.IcWxPartlyCloudyDay;
            }
            if (s.equals("partly-cloudy-night")) {
                return hero ? Rez.Drawables.IcWxLgPartlyCloudyNight : Rez.Drawables.IcWxPartlyCloudyNight;
            }
            if (s.equals("rain")) {
                return hero ? Rez.Drawables.IcWxLgRain : Rez.Drawables.IcWxRain;
            }
            if (s.equals("snow")) {
                return hero ? Rez.Drawables.IcWxLgSnow : Rez.Drawables.IcWxSnow;
            }
            if (s.equals("sleet")) {
                return hero ? Rez.Drawables.IcWxLgSleet : Rez.Drawables.IcWxSleet;
            }
            if (s.equals("wind")) {
                return hero ? Rez.Drawables.IcWxLgWind : Rez.Drawables.IcWxWind;
            }
        }
        return hero ? Rez.Drawables.IcWxLgCloudy : Rez.Drawables.IcWxCloudy;
    }

    function shouldShowPrecip(snap as WeatherSnapshot) as Boolean {
        if (snap.precipProbability == null) {
            return false;
        }
        if (snap.source == WEATHER_SOURCE_WATCHCLUSTER &&
            snap.weatherProvider != null &&
            (snap.weatherProvider as String).equals(ConfigLoader.WP_NAME_OPEN_WEATHER)) {
            return false;
        }
        return true;
    }

    function formatWindValue(snap as WeatherSnapshot, fmt as UnitFormatter) as String? {
        return (snap.windSpeedMps != null) ? fmt.formatWindSpeedValue(snap.windSpeedMps as Float) : null;
    }

    function formatPrecipValue(snap as WeatherSnapshot, fmt as UnitFormatter) as String? {
        return shouldShowPrecip(snap) ? fmt.formatPrecipPercentValue(snap.precipProbability as Float) : null;
    }

    function formatAodSecondary(snap as WeatherSnapshot, fmt as UnitFormatter) as String? {
        var wind = (snap.windSpeedMps != null) ? fmt.formatWindSpeed(snap.windSpeedMps as Float) : null;
        var precip = shouldShowPrecip(snap) ? fmt.formatPrecipProbability(snap.precipProbability as Float) : null;
        if (wind != null && precip != null) {
            return wind + " · " + precip;
        }
        return (wind != null) ? wind : precip;
    }

    function resolveTempHighColor(highC as Float) as Number {
        return (highC > TEMP_EXTREME_HIGH_C) ? COLOR_TEMP_EXTREME_HIGH : COLOR_TEMP_HIGH;
    }

    function computeTempRangeFraction(tempC as Float, lowC as Float, highC as Float) as Float {
        if (!(highC > lowC)) {
            return 0.5f;
        }
        var frac = (tempC - lowC) / (highC - lowC);
        if (!(frac >= 0.0f)) {
            return 0.0f;
        }
        if (frac > 1.0f) {
            return 1.0f;
        }
        return frac;
    }

    function metricLeftLimit(dc as Dc, fonts as FontBank, right as Number, value as String, unit as String) as Number {
        var md = fonts.valMd;
        var sm = fonts.uiSm;
        if (md == null || sm == null) {
            return right;
        }
        return right - METRIC_ICON_WIDTH - 2 * VALUE_GAP
            - dc.getTextWidthInPixels(value, md) - dc.getTextWidthInPixels(unit, sm);
    }

    function wideCardMetricX(slot as SlotDef, tempLimit as Number, windLimit as Number) as Number {
        if (slot.slotIndex == SlotLayout.SLOT_CARD_BOTTOM) {
            return slot.x + COMPACT_CARD_LEFT_OFFSET;
        }
        // Leave 2px beyond the minimum column gap on both rows when the icon can move.
        var limit = ((tempLimit < windLimit) ? tempLimit : windLimit) - 2;
        var preferred = slot.x + HERO_INSET + HERO_ICON_WIDTH + HERO_GAP;
        var minimum = slot.x + HERO_ICON_WIDTH + MIN_HERO_GAP;
        if (limit < minimum) {
            return minimum;
        }
        return (limit < preferred) ? limit : preferred;
    }

    function heroX(slot as SlotDef, left as Number) as Number {
        var x = left - HERO_ICON_WIDTH - HERO_GAP;
        return (x < slot.x) ? slot.x : x;
    }

    function fillReading(reading as TileReading, slot as SlotDef, ctx as DrawContext) as Void {
        var snap = ctx.data.weather;
        reading.state = snap.state;
        reading.iconTint = null;
        reading.progress = null;
        reading.subValue = null;

        if ((snap.state == DATA_FRESH || snap.state == DATA_STALE) && snap.temperatureC != null) {
            reading.value = ctx.fmt.formatTemperature(snap.temperatureC as Float);
            reading.iconId = resolveConditionIconId(snap.icon);
            reading.label = null;
            return;
        }

        reading.value = null;
        reading.iconId = null;
        reading.label = (snap.state == DATA_ERROR || snap.state == DATA_UNAUTHORIZED) ? "WX" : null;
    }

    function draw(dc as Dc, slot as SlotDef, ctx as DrawContext) as Void {
        if (slot.archetype != SlotLayout.ARCH_WIDE_CARD) {
            fillReading(ctx.reading, slot, ctx);
            SlotRenderers.render(dc, slot, ctx.reading, ctx);
            return;
        }

        var snap = ctx.data.weather;
        if (!SlotRenderers.isLiveState(snap.state) || snap.temperatureC == null) {
            fillReading(ctx.reading, slot, ctx);
            SlotRenderers.drawFallbackState(dc, slot, snap.state, ctx);
            return;
        }

        if (ctx.isAod) {
            _drawWideCardAod(dc, slot, snap, ctx);
            return;
        }

        _drawWideCard(dc, slot, snap, ctx);
    }

    function _drawWideCardAod(dc as Dc, slot as SlotDef, snap as WeatherSnapshot, ctx as DrawContext) as Void {
        var bottom = slot.slotIndex == SlotLayout.SLOT_CARD_BOTTOM;
        // Clear bottom_dial's r=48 overlap when Weather is bound to card_bottom.
        var left = slot.x + (bottom ? 42 : 12);
        var maxW = (slot.x + slot.w - 4) - left;
        var tempText = ctx.fmt.formatTemperature(snap.temperatureC as Float);
        var secText = formatAodSecondary(snap, ctx.fmt);
        var tempCy = slot.y + ((secText != null) ? (bottom ? 16 : 18) : (slot.h / 2));

        var tempFont = SlotRenderers.pickFont(dc, tempText, maxW, ctx.fonts.valMd, ctx.fonts.uiSm);
        if (tempFont != null) {
            dc.setColor(SlotRenderers.COLOR_AOD_VALUE_TEXT, Graphics.COLOR_TRANSPARENT);
            dc.drawText(
                left,
                tempCy + ctx.fonts.vCenterOffset(tempFont),
                tempFont,
                tempText,
                Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER
            );
        }

        var uiSm = ctx.fonts.uiSm;
        if (secText != null && uiSm != null) {
            var fitted = SlotRenderers.fitSingleLine(dc, secText, uiSm, maxW, Graphics.getFontHeight(uiSm));
            dc.setColor(SlotRenderers.COLOR_AOD_SUB_TEXT, Graphics.COLOR_TRANSPARENT);
            dc.drawText(
                left,
                slot.y + (bottom ? 44 : 46),
                uiSm,
                fitted,
                Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER
            );
        }
    }

    function _drawWideCard(dc as Dc, slot as SlotDef, snap as WeatherSnapshot, ctx as DrawContext) as Void {
        var bottom = slot.slotIndex == SlotLayout.SLOT_CARD_BOTTOM;
        var right = slot.x + slot.w;
        var wind = formatWindValue(snap, ctx.fmt);
        var precip = formatPrecipValue(snap, ctx.fmt);
        var hasSecondary = wind != null || precip != null;
        var tempCy = slot.y + (hasSecondary ? (bottom ? 15 : 18) : slot.h / 2);
        var secCy = slot.y + (bottom ? 47 : 54);
        var temp = snap.temperatureC as Float;
        var low = snap.lowTempC;
        var high = snap.highTempC;
        var uiSm = ctx.fonts.uiSm;
        var tempRight = right;
        if (uiSm != null && low != null && high != null && high >= low && temp == temp) {
            var lowText = ctx.fmt.formatShortTemperature(low);
            var highText = ctx.fmt.formatShortTemperature(high);
            var barX = right - RANGE_BAR_TARGET_RIGHT_SPAN;
            var available = right - 1 - barX - 4;
            var labelW = dc.getTextWidthInPixels(lowText, uiSm) + dc.getTextWidthInPixels(highText, uiSm);
            // Drop degree signs before dropping the range on three-digit days.
            if (labelW > available) {
                lowText = ctx.fmt.formatTemperatureValue(low);
                highText = ctx.fmt.formatTemperatureValue(high);
                labelW = dc.getTextWidthInPixels(lowText, uiSm) + dc.getTextWidthInPixels(highText, uiSm);
            }
            if (labelW <= available) {
                _drawTempRange(dc, barX, right - 1, tempCy, temp, low, high, lowText, highText, uiSm);
                tempRight = barX - COLUMN_GAP;
            }
        }
        var precipLeft = right - ((precip != null && precip.length() == 3) ? PRECIP_100_WIDTH : PRECIP_WIDTH);
        var windRight = (precip != null) ? precipLeft - COLUMN_GAP : right;
        var tempValue = ctx.fmt.formatTemperatureValue(temp);
        var tempUnit = ctx.fmt.formatTemperatureUnit();
        var windUnit = (wind != null) ? ctx.fmt.formatWindSpeedUnit(true) : "";
        var tempLimit = bottom ? right : metricLeftLimit(dc, ctx.fonts, tempRight, tempValue, tempUnit);
        var windLimit = (bottom || wind == null) ? right : metricLeftLimit(dc, ctx.fonts, windRight, wind, windUnit);
        var left = wideCardMetricX(slot, tempLimit, windLimit);
        var condition = ctx.icons.get(_resolveConditionIconId(snap.icon, !bottom));
        if (condition != null) {
            var x = bottom ? slot.x : heroX(slot, left);
            var down = (!bottom && x < slot.x + HERO_INSET) ? 2 : 0;
            dc.drawBitmap(x, slot.y + ICON_TOP_OFFSET + down, condition);
        }

        _drawMetric(dc, ctx, left, tempRight, tempCy, tempValue, tempUnit, Rez.Drawables.IcTemp);
        if (wind != null) {
            _drawMetric(dc, ctx, left, windRight, secCy, wind, windUnit, Rez.Drawables.IcWind);
        }
        if (precip != null) {
            _drawMetric(dc, ctx, (wind != null) ? precipLeft : left, right, secCy, precip, "%", Rez.Drawables.IcPrecip);
        }
    }

    function _drawMetric(
        dc as Dc, ctx as DrawContext, left as Number, right as Number, cy as Number,
        value as String, unit as String, iconId as Lang.ResourceId
    ) as Void {
        var icon = ctx.icons.get(iconId);
        var font = ctx.fonts.valMd;
        var uiSm = ctx.fonts.uiSm;
        if (icon == null || font == null || uiSm == null) {
            return;
        }

        var available = right - left - icon.getWidth() - 2 * VALUE_GAP - dc.getTextWidthInPixels(unit, uiSm);
        var width = dc.getTextWidthInPixels(value, font);
        if (width > available && ctx.fonts.valTight != null) {
            font = ctx.fonts.valTight as Graphics.FontReference;
            width = dc.getTextWidthInPixels(value, font);
        }
        if (width > available) {
            font = uiSm;
            width = dc.getTextWidthInPixels(value, font);
        }
        if (width > available) {
            return;
        }
        // Only precipitation is centered within its column.
        var x = (iconId == Rez.Drawables.IcPrecip) ? left + ((available - width) / 2) : left;
        var small = font == uiSm;
        // The 14px and 23px digits end 6px and 11px below the row center.
        var digitBottom = cy + (small ? 6 : 11);
        dc.drawBitmap(x, digitBottom - icon.getHeight(), icon);
        x += icon.getWidth() + VALUE_GAP;
        dc.setColor(SlotRenderers.COLOR_VALUE_TEXT, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, cy + ctx.fonts.vCenterOffset(font), font, value,
            Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        var unitCy = small ? cy : cy + SlotRenderers.SMALL_TOP_ALIGN_DY;
        dc.setColor(SlotRenderers.COLOR_SUB_TEXT, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x + width + VALUE_GAP, unitCy, uiSm, unit,
            Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    function _drawTempRange(
        dc as Dc,
        barX as Number,
        rightEdge as Number,
        tempCy as Number,
        tempC as Float,
        lowC as Float,
        highC as Float,
        lowText as String,
        highText as String,
        uiSm as Graphics.FontType
    ) as Void {
        var barW = rightEdge - barX;
        var labelCy = tempCy - 5;
        var highColor = resolveTempHighColor(highC);
        dc.setColor(COLOR_TEMP_LOW, Graphics.COLOR_TRANSPARENT);
        dc.drawText(barX, labelCy, uiSm, lowText, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.setColor(highColor, Graphics.COLOR_TRANSPARENT);
        dc.drawText(rightEdge, labelCy, uiSm, highText, Graphics.TEXT_JUSTIFY_RIGHT | Graphics.TEXT_JUSTIFY_VCENTER);

        var barY = tempCy + 6;
        dc.setColor(COLOR_TEMP_LOW, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(barX, barY + 1, 1, RANGE_BAR_HEIGHT - 2);
        dc.setColor(highColor, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(barX + barW - 1, barY + 1, 1, RANGE_BAR_HEIGHT - 2);

        var innerX = barX + 1;
        var innerW = barW - 2;
        var maxStep = (RANGE_BAR_SLICES - 1) * 2;
        for (var i = 0; i < RANGE_BAR_SLICES; i++) {
            var sx0 = innerX + ((innerW * i) / RANGE_BAR_SLICES);
            var sx1 = innerX + ((innerW * (i + 1)) / RANGE_BAR_SLICES);
            if (sx1 > sx0) {
                dc.setColor(_tempRangeColor(i * 2, maxStep, highColor), Graphics.COLOR_TRANSPARENT);
                dc.fillRectangle(sx0, barY, sx1 - sx0, RANGE_BAR_HEIGHT);
            }
        }

        var frac = computeTempRangeFraction(tempC, lowC, highC);
        var dotMinX = barX + 4;
        var dotSpan = barW - 8;
        var dotX = dotMinX + Math.round(frac * dotSpan.toFloat()).toNumber();
        var dotY = barY + (RANGE_BAR_HEIGHT / 2);
        dc.setColor(COLOR_TEMP_DOT_HALO, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(dotX, dotY, 4);
        dc.setColor(COLOR_TEMP_DOT, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(dotX, dotY, 2);
    }

    function _tempRangeColor(step as Number, maxStep as Number, highColor as Number) as Number {
        var mid = maxStep / 2;
        if (step <= mid) {
            return CoreRenderer.lerpColor(COLOR_TEMP_LOW, COLOR_TEMP_MID, step, mid);
        }
        return CoreRenderer.lerpColor(COLOR_TEMP_MID, highColor, step - mid, maxStep - mid);
    }

}
