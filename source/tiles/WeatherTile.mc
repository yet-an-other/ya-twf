import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;

// Stateless Tier 2 custom Tile for Weather (custom WideCard + TileReading delegation for compact archetypes; ADR-0003).
module WeatherTile {
    const TEMP_EXTREME_HIGH_C = 30.0f;

    const HERO_ICON_WIDTH = 67; // Several condition sprites fill this width, so gaps are measured from the sprite edge.
    const HERO_INSET = 12;
    const ICON_TOP_OFFSET = 5; // Compact sprite ends above the bottom dial.
    const COMPACT_CARD_LEFT_OFFSET = 38;
    const METRIC_ICON_WIDTH = 10;
    const VALUE_GAP = 2;
    const COLUMN_GAP = 2;
    const PRECIP_WIDTH = 56; // Icon, two valMd digits and "%".
    const PRECIP_100_WIDTH = 63; // Three valTight digits.
    const RANGE_BAR_TARGET_RIGHT_SPAN = 65;
    const RANGE_LABEL_GAP = 6;
    const RANGE_BAR_HEIGHT = 4;
    const RANGE_BAR_SLICES = 8;
    const TOP_MIN_GAP = 10; // card_top keeps this much space on both sides of the readings before it grows.
    const VAL_MD_DIGIT_BOTTOM = 11; // The 23px valMd digits end 11px below the row center.
    const BANNER_ICON_GAP = 4;
    const BANNER_RANGE_GAP = 12;
    const COMPACT_ICON_GAP = 2;
    const COMPACT_MIN_GAP = 3; // Two-digit readings leave 4px before the umbrella.
    const COMPACT_RANGE_CY = 38; // In the 45px Weather variant of compact_right, 7px below the digits.
    const RANGE_LINE_GAP = 4;
    const RANGE_LINE_MIN_BAR = 16;
    const RANGE_LINE_BAR_DY = 1; // Level with the middle of the uiSm digits.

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

    function resolveTempHighColor(highC as Float) as Number {
        return (highC > TEMP_EXTREME_HIGH_C) ? Colors.weatherHot : Colors.weatherWarm;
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

    // card_top's nominal left edge. Its clip reaches SlotLayout.WEATHER_CARD_GROW further left.
    function topCardAnchor(slot as SlotDef) as Number {
        return slot.x + SlotLayout.WEATHER_CARD_GROW;
    }

    // A negative reading moves its minus sign into the icon slot: -1 minus, 1 plus, 0 keeps the thermometer.
    function temperatureSign(value as String) as Number {
        if (value.length() > 1 && value.find("-") == 0) {
            return -1;
        }
        return value.equals("0") ? 0 : 1;
    }

    function unsignedTemperature(value as String) as String {
        return (temperatureSign(value) < 0) ? value.substring(1, value.length()) as String : value;
    }

    // Icon slot, valMd value and uiSm unit, as _drawFullMetric draws them.
    function metricWidth(dc as Dc, fonts as FontBank, value as String, unit as String) as Number {
        var md = fonts.valMd;
        var sm = fonts.uiSm;
        if (md == null || sm == null) {
            return 0;
        }
        return METRIC_ICON_WIDTH + 2 * VALUE_GAP + dc.getTextWidthInPixels(value, md) + dc.getTextWidthInPixels(unit, sm);
    }

    // The range keeps its degree signs and widens past its usual span when the labels need it.
    function rangeBarWidth(dc as Dc, uiSm as Graphics.FontType, lowText as String, highText as String) as Number {
        var w = dc.getTextWidthInPixels(lowText, uiSm) + RANGE_LABEL_GAP + dc.getTextWidthInPixels(highText, uiSm) + 1;
        return (w > RANGE_BAR_TARGET_RIGHT_SPAN) ? w : RANGE_BAR_TARGET_RIGHT_SPAN;
    }

    function precipColumnWidth(precip as String, precipW as Number) as Number {
        var col = (precip.length() == 3) ? PRECIP_100_WIDTH : PRECIP_WIDTH;
        return (precipW > col) ? precipW : col;
    }

    // room is the furthest-right left edge at which every reading row still touches its right neighbour.
    // The card grows left until both gaps reach TOP_MIN_GAP, up to the clip. Past that, the gaps shrink; the digits never do.
    function topCardGrow(anchor as Number, room as Number) as Number {
        var grow = 2 * TOP_MIN_GAP - (room - (anchor + HERO_INSET + HERO_ICON_WIDTH));
        if (grow < 0) {
            return 0;
        }
        return (grow > SlotLayout.WEATHER_CARD_GROW) ? SlotLayout.WEATHER_CARD_GROW : grow;
    }

    // Left edge of the readings, centred between the condition icon and the right column.
    function topCardMetricX(anchor as Number, room as Number) as Number {
        var heroRight = anchor + HERO_INSET - topCardGrow(anchor, room) + HERO_ICON_WIDTH;
        return heroRight + (room - heroRight) / 2;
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

    // compact_right is wide enough for a row with precipitation and the day's range below it.
    function usesCompactRow(slot as SlotDef) as Boolean {
        return slot.archetype == SlotLayout.ARCH_COMPACT_METRIC &&
            SlotRenderers.compactMetricMode(slot.w) == SlotRenderers.COMPACT_ROW;
    }

    function draw(dc as Dc, slot as SlotDef, ctx as DrawContext) as Void {
        var snap = ctx.data.weather;
        if (slot.archetype != SlotLayout.ARCH_WIDE_CARD) {
            var live = SlotRenderers.isLiveState(snap.state) && snap.temperatureC != null;
            if (live && slot.archetype == SlotLayout.ARCH_BANNER && _drawBanner(dc, slot, snap, ctx)) {
                return;
            }
            if (live && usesCompactRow(slot)) {
                _drawCompactRow(dc, slot, snap, ctx);
                return;
            }
            fillReading(ctx.reading, slot, ctx);
            SlotRenderers.render(dc, slot, ctx.reading, ctx);
            return;
        }

        if (!SlotRenderers.isLiveState(snap.state) || snap.temperatureC == null) {
            fillReading(ctx.reading, slot, ctx);
            // The fallback token keeps to the card's nominal rect, not the room card_top may grow into.
            var grow = (slot.slotIndex == SlotLayout.SLOT_CARD_TOP) ? SlotLayout.WEATHER_CARD_GROW : 0;
            slot.x += grow;
            slot.w -= grow;
            SlotRenderers.drawFallbackState(dc, slot, snap.state, ctx);
            slot.x -= grow;
            slot.w += grow;
            return;
        }

        if (slot.slotIndex == SlotLayout.SLOT_CARD_BOTTOM) {
            _drawBottomCard(dc, slot, snap, ctx);
        } else {
            _drawTopCard(dc, slot, snap, ctx);
        }
    }

    // Readings stay in valMd and sit centred between the condition icon and the right column (range, precipitation).
    function _drawTopCard(dc as Dc, slot as SlotDef, snap as WeatherSnapshot, ctx as DrawContext) as Void {
        var fonts = ctx.fonts;
        var uiSm = fonts.uiSm;
        if (uiSm == null || fonts.valMd == null) {
            return;
        }
        var right = slot.x + slot.w;
        var anchor = topCardAnchor(slot);
        var wind = formatWindValue(snap, ctx.fmt);
        var precip = formatPrecipValue(snap, ctx.fmt);
        var hasSecondary = wind != null || precip != null;
        var tempCy = slot.y + (hasSecondary ? 18 : slot.h / 2);
        var secCy = slot.y + 54;
        var temp = snap.temperatureC as Float;
        var tempText = ctx.fmt.formatTemperatureValue(temp);
        var sign = temperatureSign(tempText);
        var tempValue = unsignedTemperature(tempText);
        var tempUnit = ctx.fmt.formatTemperatureUnit();

        // The right column stays pinned to the edge; the readings fit in what is left.
        var low = snap.lowTempC;
        var high = snap.highTempC;
        var lowText = null as String?;
        var highText = null as String?;
        var tempEdge = right;
        if (low != null && high != null && high >= low && temp == temp) {
            lowText = ctx.fmt.formatShortTemperature(low);
            highText = ctx.fmt.formatShortTemperature(high);
            tempEdge = right - rangeBarWidth(dc, uiSm, lowText, highText);
        }
        var room = tempEdge - metricWidth(dc, fonts, tempValue, tempUnit);
        var windUnit = (wind != null) ? ctx.fmt.formatWindSpeedUnit(true) : "";
        var precipW = (precip != null) ? metricWidth(dc, fonts, precip, "%") : 0;
        var precipX = right;
        if (wind != null) {
            var windEdge = right;
            if (precip != null) {
                var col = precipColumnWidth(precip, precipW);
                precipX = right - col + (col - precipW) / 2;
                windEdge = precipX;
            }
            var windRoom = windEdge - metricWidth(dc, fonts, wind, windUnit);
            room = (windRoom < room) ? windRoom : room;
        } else if (precip != null) {
            var precipRoom = right - precipW;
            room = (precipRoom < room) ? precipRoom : room;
        }

        var left = topCardMetricX(anchor, room);
        if (lowText != null && highText != null) {
            _drawTempRange(dc, tempEdge, right - 1, tempCy, temp, low as Float, high as Float, lowText, highText, uiSm);
        }
        var condition = ctx.icons.get(resolveHeroConditionIconId(snap.icon));
        if (condition != null) {
            dc.drawBitmap(anchor + HERO_INSET - topCardGrow(anchor, room), slot.y + ICON_TOP_OFFSET, condition);
        }
        _drawFullMetric(dc, ctx, left, tempCy, tempValue, tempUnit, Rez.Drawables.IcTemp, sign);
        if (wind != null) {
            _drawFullMetric(dc, ctx, left, secCy, wind, windUnit, Rez.Drawables.IcWind, 0);
            if (precip != null) {
                _drawFullMetric(dc, ctx, precipX, secCy, precip, "%", Rez.Drawables.IcPrecip, 0);
            }
        } else if (precip != null) {
            _drawFullMetric(dc, ctx, left, secCy, precip, "%", Rez.Drawables.IcPrecip, 0);
        }
    }

    // The lower card cannot grow past the bottom dial, so its readings narrow their font when needed.
    function _drawBottomCard(dc as Dc, slot as SlotDef, snap as WeatherSnapshot, ctx as DrawContext) as Void {
        var right = slot.x + slot.w;
        var wind = formatWindValue(snap, ctx.fmt);
        var precip = formatPrecipValue(snap, ctx.fmt);
        var hasSecondary = wind != null || precip != null;
        var tempCy = slot.y + (hasSecondary ? 15 : slot.h / 2);
        var secCy = slot.y + 47;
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
        var left = slot.x + COMPACT_CARD_LEFT_OFFSET;
        var condition = ctx.icons.get(resolveConditionIconId(snap.icon));
        if (condition != null) {
            dc.drawBitmap(slot.x, slot.y + ICON_TOP_OFFSET, condition);
        }

        _drawMetric(dc, ctx, left, tempRight, tempCy, ctx.fmt.formatTemperatureValue(temp),
            ctx.fmt.formatTemperatureUnit(), Rez.Drawables.IcTemp);
        if (wind != null) {
            _drawMetric(dc, ctx, left, windRight, secCy, wind, ctx.fmt.formatWindSpeedUnit(true), Rez.Drawables.IcWind);
        }
        if (precip != null) {
            _drawMetric(dc, ctx, (wind != null) ? precipLeft : left, right, secCy, precip, "%", Rez.Drawables.IcPrecip);
        }
    }

    // Condition, temperature and, when the Banner has room, the day's range. False leaves it to the generic Banner.
    function _drawBanner(dc as Dc, slot as SlotDef, snap as WeatherSnapshot, ctx as DrawContext) as Boolean {
        var md = ctx.fonts.valMd;
        var sm = ctx.fonts.uiSm;
        if (md == null || sm == null) {
            return false;
        }
        var temp = snap.temperatureC as Float;
        var value = ctx.fmt.formatTemperatureValue(temp);
        var unit = ctx.fmt.formatTemperatureUnit();
        var icon = ctx.icons.get(resolveConditionIconId(snap.icon));
        var iconW = (icon != null) ? icon.getWidth() + BANNER_ICON_GAP : 0;
        var valueW = dc.getTextWidthInPixels(value, md);
        var total = iconW + valueW + VALUE_GAP + dc.getTextWidthInPixels(unit, sm);
        if (total > slot.w) {
            return false;
        }

        var low = snap.lowTempC;
        var high = snap.highTempC;
        var lowText = "";
        var highText = "";
        var rangeW = 0;
        if (low != null && high != null && high >= low && temp == temp) {
            lowText = ctx.fmt.formatShortTemperature(low);
            highText = ctx.fmt.formatShortTemperature(high);
            rangeW = rangeBarWidth(dc, sm, lowText, highText);
            if (total + BANNER_RANGE_GAP + rangeW > slot.w) {
                rangeW = 0;
            } else {
                total += BANNER_RANGE_GAP + rangeW;
            }
        }

        var x = (slot.align == SlotLayout.ALIGN_CENTER) ? slot.x + ((slot.w - total) / 2) : slot.x;
        var cy = slot.y + (slot.h / 2);
        if (icon != null) {
            dc.drawBitmap(x, cy - (icon.getHeight() / 2), icon);
        }
        _drawValueUnit(dc, ctx, x + iconW, cy, value, unit);
        if (rangeW > 0) {
            var barX = x + total - rangeW;
            _drawTempRange(dc, barX, barX + rangeW - 1, cy, temp, low as Float, high as Float, lowText, highText, sm);
        }
        return true;
    }

    // Condition and temperature with precipitation at the right, and the day's range on one line below.
    function _drawCompactRow(dc as Dc, slot as SlotDef, snap as WeatherSnapshot, ctx as DrawContext) as Void {
        var md = ctx.fonts.valMd;
        var sm = ctx.fonts.uiSm;
        if (md == null || sm == null) {
            return;
        }
        var rowCy = slot.y + SlotRenderers.COMPACT_ROW_CY_OFFSET;
        var temp = snap.temperatureC as Float;
        var x = slot.x;
        var right = slot.x + slot.w;
        var icon = ctx.icons.get(resolveConditionIconId(snap.icon));
        if (icon != null) {
            dc.drawBitmap(x, rowCy - (icon.getHeight() / 2), icon);
            x += icon.getWidth() + COMPACT_ICON_GAP;
        }
        // The unit letter would leave no room for precipitation; the range below drops it too.
        var tempText = ctx.fmt.formatShortTemperature(temp);
        dc.setColor(Colors.textValue, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, rowCy + ctx.fonts.vCenterOffset(md), md, tempText, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        var tempEnd = x + dc.getTextWidthInPixels(tempText, md);

        var precip = formatPrecipValue(snap, ctx.fmt);
        if (precip != null) {
            var precipX = right - metricWidth(dc, ctx.fonts, precip, "%");
            if (precipX >= tempEnd + COMPACT_MIN_GAP) {
                _drawFullMetric(dc, ctx, precipX, rowCy, precip, "%", Rez.Drawables.IcPrecip, 0);
            }
        }

        var low = snap.lowTempC;
        var high = snap.highTempC;
        if (low != null && high != null && high >= low && temp == temp) {
            // From under the digits to under the end of precipitation.
            _drawTempRangeLine(dc, x, right - 1, slot.y + COMPACT_RANGE_CY, temp, low, high,
                ctx.fmt.formatShortTemperature(low), ctx.fmt.formatShortTemperature(high), sm);
        }
    }

    // valMd value and a uiSm unit aligned with the top of its digits. Returns the right edge.
    function _drawValueUnit(dc as Dc, ctx as DrawContext, x as Number, cy as Number, value as String, unit as String) as Number {
        var md = ctx.fonts.valMd as Graphics.FontType;
        var sm = ctx.fonts.uiSm as Graphics.FontType;
        var valueW = dc.getTextWidthInPixels(value, md);
        dc.setColor(Colors.textValue, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, cy + ctx.fonts.vCenterOffset(md), md, value, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.setColor(Colors.textLabel, Graphics.COLOR_TRANSPARENT);
        var unitX = x + valueW + VALUE_GAP;
        dc.drawText(unitX, cy + SlotRenderers.SMALL_TOP_ALIGN_DY, sm, unit, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        return unitX + dc.getTextWidthInPixels(unit, sm);
    }

    // Always valMd. A non-zero sign replaces the icon with a 10px minus or plus.
    function _drawFullMetric(
        dc as Dc, ctx as DrawContext, x as Number, cy as Number,
        value as String, unit as String, iconId as Lang.ResourceId, sign as Number
    ) as Void {
        var md = ctx.fonts.valMd;
        var sm = ctx.fonts.uiSm;
        if (md == null || sm == null) {
            return;
        }
        if (sign != 0) {
            _drawTemperatureSign(dc, x, cy, sign);
        } else {
            var icon = ctx.icons.get(iconId);
            if (icon != null) {
                _drawMetricIcon(dc, ctx, x, cy + VAL_MD_DIGIT_BOTTOM, icon, iconId);
            }
        }
        var tx = x + METRIC_ICON_WIDTH + VALUE_GAP;
        dc.setColor(Colors.textValue, Graphics.COLOR_TRANSPARENT);
        dc.drawText(tx, cy + ctx.fonts.vCenterOffset(md), md, value, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.setColor(Colors.textLabel, Graphics.COLOR_TRANSPARENT);
        dc.drawText(tx + dc.getTextWidthInPixels(value, md) + VALUE_GAP, cy + SlotRenderers.SMALL_TOP_ALIGN_DY, sm, unit,
            Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    function _drawMetricIcon(
        dc as Dc, ctx as DrawContext, x as Number, bottom as Number,
        icon as Graphics.BitmapReference, iconId as Lang.ResourceId
    ) as Void {
        var y = bottom - icon.getHeight();
        if (iconId == Rez.Drawables.IcTemp) {
            dc.drawBitmap2(x, y, icon, { :tintColor => Colors.weatherThermometer });
            var outline = ctx.icons.get(Rez.Drawables.IcTempOutline);
            if (outline != null) {
                var tint = CoreRenderer.lerpColor(Colors.weatherThermometer, 0xFFFFFF, 3, 10);
                dc.drawBitmap2(x, y, outline, { :tintColor => tint });
            }
        } else {
            var color = (iconId == Rez.Drawables.IcWind) ? Colors.weatherWind : Colors.weatherRain;
            dc.drawBitmap2(x, y, icon, { :tintColor => color });
        }
    }

    // The sign takes the thermometer's 10px, so the temperature digits stay aligned with the wind digits below.
    function _drawTemperatureSign(dc as Dc, x as Number, cy as Number, sign as Number) as Void {
        dc.setColor((sign < 0) ? Colors.weatherCold : Colors.weatherThermometer, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(x, cy - 1, METRIC_ICON_WIDTH, 2);
        if (sign > 0) {
            dc.fillRectangle(x + 4, cy - 5, 2, 10);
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
        // The 14px digits end 6px below the row center.
        var digitBottom = cy + (small ? 6 : VAL_MD_DIGIT_BOTTOM);
        _drawMetricIcon(dc, ctx, x, digitBottom, icon, iconId);
        x += icon.getWidth() + VALUE_GAP;
        dc.setColor(Colors.textValue, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, cy + ctx.fonts.vCenterOffset(font), font, value,
            Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        var unitCy = small ? cy : cy + SlotRenderers.SMALL_TOP_ALIGN_DY;
        dc.setColor(Colors.textLabel, Graphics.COLOR_TRANSPARENT);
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
        dc.setColor(Colors.weatherCold, Graphics.COLOR_TRANSPARENT);
        dc.drawText(barX, labelCy, uiSm, lowText, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.setColor(highColor, Graphics.COLOR_TRANSPARENT);
        dc.drawText(rightEdge, labelCy, uiSm, highText, Graphics.TEXT_JUSTIFY_RIGHT | Graphics.TEXT_JUSTIFY_VCENTER);

        _drawRangeBar(dc, barX, barW, tempCy + 6, tempC, lowC, highC, highColor);
    }

    // Low and high labels at the ends of one line, with the bar between them.
    function _drawTempRangeLine(
        dc as Dc,
        x as Number,
        rightEdge as Number,
        cy as Number,
        tempC as Float,
        lowC as Float,
        highC as Float,
        lowText as String,
        highText as String,
        uiSm as Graphics.FontType
    ) as Void {
        var highColor = resolveTempHighColor(highC);
        dc.setColor(Colors.weatherCold, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, cy, uiSm, lowText, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.setColor(highColor, Graphics.COLOR_TRANSPARENT);
        dc.drawText(rightEdge, cy, uiSm, highText, Graphics.TEXT_JUSTIFY_RIGHT | Graphics.TEXT_JUSTIFY_VCENTER);
        var barX = x + dc.getTextWidthInPixels(lowText, uiSm) + RANGE_LINE_GAP;
        var barW = rightEdge - dc.getTextWidthInPixels(highText, uiSm) - RANGE_LINE_GAP - barX;
        if (barW >= RANGE_LINE_MIN_BAR) {
            _drawRangeBar(dc, barX, barW, cy - (RANGE_BAR_HEIGHT / 2) + RANGE_LINE_BAR_DY, tempC, lowC, highC, highColor);
        }
    }

    function _drawRangeBar(
        dc as Dc,
        barX as Number,
        barW as Number,
        barY as Number,
        tempC as Float,
        lowC as Float,
        highC as Float,
        highColor as Number
    ) as Void {
        dc.setColor(Colors.weatherCold, Graphics.COLOR_TRANSPARENT);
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
        dc.setColor(Colors.weatherMarkerHalo, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(dotX, dotY, 4);
        dc.setColor(Colors.weatherMarker, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(dotX, dotY, 2);
    }

    function _tempRangeColor(step as Number, maxStep as Number, highColor as Number) as Number {
        var mid = maxStep / 2;
        if (step <= mid) {
            return CoreRenderer.lerpColor(Colors.weatherCold, Colors.weatherMild, step, mid);
        }
        return CoreRenderer.lerpColor(Colors.weatherMild, highColor, step - mid, maxStep - mid);
    }

}
