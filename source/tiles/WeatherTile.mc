import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;

// Stateless Tier 2 custom Tile for Weather (custom WideCard + TileReading delegation for compact archetypes; ADR-0003).
module WeatherTile {
    const COLOR_SECONDARY_ICON = 0xC4D3E0;
    const COLOR_TEMP_LOW = 0x38BDF8;
    const COLOR_TEMP_MID = 0xE5D36C;
    const COLOR_TEMP_HIGH = 0xFF5A26;
    const COLOR_TEMP_DOT_HALO = 0x070B12;
    const COLOR_TEMP_DOT = 0xFFFFFF;

    // Preallocated constant tint options avoid per-frame Dictionary allocations on 1 Hz draw paths.
    var _secondaryIconOpts as {:tintColor as Graphics.ColorType} = {:tintColor => COLOR_SECONDARY_ICON};

    const HERO_ICON_TOP_OFFSET = 11;
    const COMPACT_CARD_ICON_TOP_OFFSET = 5; // Keeps 30x24 sprite at y=297..321, clear of bottom_dial (y>=323).
    const TEMP_LEFT_OFFSET = 64;
    const COMPACT_CARD_LEFT_OFFSET = 36;    // Clears bottom_dial r=48 mask (x<=271.5) in card_bottom (236+36=272).
    const TEMP_ROW_CY_OFFSET = 17;
    const RANGE_BAR_TARGET_RIGHT_SPAN = 65;
    const RANGE_BAR_MIN_GAP = 8;
    const RANGE_BAR_MIN_W = 36;
    const RANGE_BAR_HEIGHT = 4;
    const RANGE_BAR_SLICES = 8;

    const SEC_LEFT_OFFSET = 62;
    const SEC_LEFT_OFFSET_TIGHT = 59;
    const SEC_ROW_CY_OFFSET = 49;
    const SEC_UNIT_DY = 4;
    const SEC_ICON_GAP = 3;
    const SEC_ICON_GAP_TIGHT = 2;
    const SEC_UNIT_GAP = 2;
    const SEC_UNIT_GAP_TIGHT = 1;
    const SEC_PCT_GAP = 1;
    const SEC_MIN_MID_GAP = 5;
    const SEC_MIN_MID_GAP_TIGHT = 3;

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

    // Hide the precipitation icon when 100% shares the row with a 3-letter wind unit (e.g. "mph").
    function shouldHidePrecipIcon(precipVal as String?, windUnit as String?, hasWind as Boolean) as Boolean {
        return hasWind &&
            precipVal != null &&
            (precipVal as String).length() >= 3 &&
            windUnit != null &&
            (windUnit as String).length() >= 3;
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

    function wideCardSecondaryLeftX(slot as SlotDef) as Number {
        var offset = (slot.slotIndex == SlotLayout.SLOT_CARD_BOTTOM) ? COMPACT_CARD_LEFT_OFFSET : SEC_LEFT_OFFSET;
        return slot.x + offset;
    }

    // Precipitation X on the bottom row: reflows left to leftX when wind is absent, else right-aligns to rightEdge.
    function computeWideCardPrecipX(
        leftX as Number,
        rightEdge as Number,
        hasWind as Boolean,
        precipW as Number
    ) as Number {
        return hasWind ? (rightEdge - precipW) : leftX;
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

        _drawWideCard(dc, slot, snap, ctx);
    }

    function _drawWideCard(dc as Dc, slot as SlotDef, snap as WeatherSnapshot, ctx as DrawContext) as Void {
        var isCompactCard = (slot.slotIndex == SlotLayout.SLOT_CARD_BOTTOM);
        var iconRef = ctx.icons.get(_resolveConditionIconId(snap.icon, !isCompactCard));
        if (iconRef != null) {
            var iconTop = isCompactCard ? COMPACT_CARD_ICON_TOP_OFFSET : HERO_ICON_TOP_OFFSET;
            dc.drawBitmap(slot.x, slot.y + iconTop, iconRef);
        }

        var uiSm = ctx.fonts.uiSm;
        var windVal = formatWindValue(snap, ctx.fmt);
        var precipVal = formatPrecipValue(snap, ctx.fmt);
        var hasBottom = (uiSm != null && (windVal != null || precipVal != null));

        var tempC = snap.temperatureC as Float;
        var tempText = ctx.fmt.formatTemperature(tempC);
        var valMd = ctx.fonts.valMd;
        var tempX = slot.x + (isCompactCard ? COMPACT_CARD_LEFT_OFFSET : TEMP_LEFT_OFFSET);
        var rightEdge = slot.x + slot.w - 1;
        var tempCy = hasBottom ? (slot.y + TEMP_ROW_CY_OFFSET) : (slot.y + (slot.h / 2));

        var tempFont = valMd as Graphics.FontType?;
        if (tempFont == null || (dc.getTextWidthInPixels(tempText, tempFont) > (rightEdge - tempX) && uiSm != null)) {
            tempFont = uiSm;
        }
        var tempW = 0;
        if (tempFont != null) {
            tempW = dc.getTextWidthInPixels(tempText, tempFont);
            dc.setColor(SlotRenderers.COLOR_VALUE_TEXT, Graphics.COLOR_TRANSPARENT);
            dc.drawText(
                tempX,
                tempCy + ctx.fonts.vCenterOffset(tempFont),
                tempFont,
                tempText,
                Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER
            );
        }

        if (uiSm != null && snap.lowTempC != null && snap.highTempC != null) {
            _drawTempRange(
                dc,
                slot,
                tempX + tempW,
                rightEdge,
                tempCy,
                tempC,
                snap.lowTempC as Float,
                snap.highTempC as Float,
                uiSm,
                ctx.fmt
            );
        }

        if (hasBottom && uiSm != null) {
            _drawBottomRow(dc, slot, rightEdge, windVal, ctx.fmt.formatWindSpeedShortUnit(), precipVal, uiSm, ctx);
        }
    }

    function _drawTempRange(
        dc as Dc,
        slot as SlotDef,
        tempRightX as Number,
        rightEdge as Number,
        tempCy as Number,
        tempC as Float,
        lowC as Float,
        highC as Float,
        uiSm as Graphics.FontType,
        fmt as UnitFormatter
    ) as Void {
        if (!(highC >= lowC) || !(tempC == tempC)) {
            return;
        }

        var barX = tempRightX + RANGE_BAR_MIN_GAP;
        var targetBarX = slot.x + slot.w - RANGE_BAR_TARGET_RIGHT_SPAN;
        if (barX < targetBarX) {
            barX = targetBarX;
        }
        var barW = rightEdge - barX;
        if (barW < RANGE_BAR_MIN_W) {
            return;
        }

        var lowText = fmt.formatShortTemperature(lowC);
        var highText = fmt.formatShortTemperature(highC);
        if (dc.getTextWidthInPixels(lowText, uiSm) + 4 + dc.getTextWidthInPixels(highText, uiSm) > barW) {
            return;
        }

        var labelCy = tempCy - 5;
        dc.setColor(COLOR_TEMP_LOW, Graphics.COLOR_TRANSPARENT);
        dc.drawText(barX, labelCy, uiSm, lowText, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.setColor(COLOR_TEMP_HIGH, Graphics.COLOR_TRANSPARENT);
        dc.drawText(rightEdge, labelCy, uiSm, highText, Graphics.TEXT_JUSTIFY_RIGHT | Graphics.TEXT_JUSTIFY_VCENTER);

        var barY = tempCy + 6;
        dc.setColor(COLOR_TEMP_LOW, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(barX, barY + 1, 1, RANGE_BAR_HEIGHT - 2);
        dc.setColor(COLOR_TEMP_HIGH, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(barX + barW - 1, barY + 1, 1, RANGE_BAR_HEIGHT - 2);

        var innerX = barX + 1;
        var innerW = barW - 2;
        var maxStep = (RANGE_BAR_SLICES - 1) * 2;
        for (var i = 0; i < RANGE_BAR_SLICES; i++) {
            var sx0 = innerX + ((innerW * i) / RANGE_BAR_SLICES);
            var sx1 = innerX + ((innerW * (i + 1)) / RANGE_BAR_SLICES);
            if (sx1 > sx0) {
                dc.setColor(_tempRangeColor(i * 2, maxStep), Graphics.COLOR_TRANSPARENT);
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

    function _tempRangeColor(step as Number, maxStep as Number) as Number {
        var mid = maxStep / 2;
        if (step <= mid) {
            return CoreRenderer.lerpColor(COLOR_TEMP_LOW, COLOR_TEMP_MID, step, mid);
        }
        return CoreRenderer.lerpColor(COLOR_TEMP_MID, COLOR_TEMP_HIGH, step - mid, maxStep - mid);
    }

    function _drawBottomRow(
        dc as Dc,
        slot as SlotDef,
        rightEdge as Number,
        windVal as String?,
        windUnit as String,
        precipVal as String?,
        uiSm as Graphics.FontType,
        ctx as DrawContext
    ) as Void {
        var valMd = ctx.fonts.valMd;
        var numFont = (valMd != null) ? (valMd as Graphics.FontType) : uiSm;
        var botCy = slot.y + SEC_ROW_CY_OFFSET;
        var hasWind = (windVal != null);
        var hasPrecip = (precipVal != null);

        var windIcon = hasWind ? ctx.icons.get(Rez.Drawables.IcWind) : null;
        var hidePrecipByRule = hasPrecip && shouldHidePrecipIcon(precipVal, windUnit, hasWind);
        var precipIcon = (hasPrecip && !hidePrecipByRule) ? ctx.icons.get(Rez.Drawables.IcPrecip) : null;

        var leftX = wideCardSecondaryLeftX(slot);
        var tightLeftX = (slot.slotIndex == SlotLayout.SLOT_CARD_BOTTOM) ? leftX : (slot.x + SEC_LEFT_OFFSET_TIGHT);
        var iconGap = SEC_ICON_GAP;
        var windUnitGap = SEC_UNIT_GAP;

        var windIconW = (windIcon != null) ? windIcon.getWidth() : 0;
        var precipIconW = (precipIcon != null) ? precipIcon.getWidth() : 0;
        var windValW = hasWind ? dc.getTextWidthInPixels(windVal as String, numFont) : 0;
        var windUnitW = hasWind ? dc.getTextWidthInPixels(windUnit, uiSm) : 0;
        var precipValW = hasPrecip ? dc.getTextWidthInPixels(precipVal as String, numFont) : 0;
        var pctW = hasPrecip ? dc.getTextWidthInPixels("%", uiSm) : 0;

        if (hasWind && hasPrecip) {
            var windW = _measurePairWidth(windIconW, iconGap, windValW, windUnitGap, windUnitW);
            var precipW = _measurePairWidth(precipIconW, iconGap, precipValW, SEC_PCT_GAP, pctW);
            var drawPrecip = true;

            if (leftX + windW + SEC_MIN_MID_GAP + precipW > rightEdge) {
                leftX = tightLeftX;
                iconGap = SEC_ICON_GAP_TIGHT;
                windUnitGap = SEC_UNIT_GAP_TIGHT;
                windW = _measurePairWidth(windIconW, iconGap, windValW, windUnitGap, windUnitW);
                precipW = _measurePairWidth(precipIconW, iconGap, precipValW, SEC_PCT_GAP, pctW);

                if (leftX + windW + SEC_MIN_MID_GAP_TIGHT + precipW > rightEdge && precipIcon != null) {
                    precipIcon = null;
                    precipIconW = 0;
                    precipW = _measurePairWidth(0, iconGap, precipValW, SEC_PCT_GAP, pctW);
                }

                if (leftX + windW + SEC_MIN_MID_GAP_TIGHT + precipW > rightEdge && numFont != uiSm) {
                    numFont = uiSm;
                    windValW = dc.getTextWidthInPixels(windVal as String, uiSm);
                    precipValW = dc.getTextWidthInPixels(precipVal as String, uiSm);
                    windW = _measurePairWidth(windIconW, iconGap, windValW, windUnitGap, windUnitW);
                    precipIcon = hidePrecipByRule ? null : ctx.icons.get(Rez.Drawables.IcPrecip);
                    precipIconW = (precipIcon != null) ? precipIcon.getWidth() : 0;
                    precipW = _measurePairWidth(precipIconW, iconGap, precipValW, SEC_PCT_GAP, pctW);
                    if (leftX + windW + SEC_MIN_MID_GAP_TIGHT + precipW > rightEdge && precipIcon != null) {
                        precipIcon = null;
                        precipIconW = 0;
                        precipW = _measurePairWidth(0, iconGap, precipValW, SEC_PCT_GAP, pctW);
                    }
                }

                if (leftX + windW + SEC_MIN_MID_GAP_TIGHT + precipW > rightEdge && windIcon != null) {
                    windIcon = null;
                    windIconW = 0;
                    windW = _measurePairWidth(0, iconGap, windValW, windUnitGap, windUnitW);
                }
                if (leftX + windW + SEC_MIN_MID_GAP_TIGHT + precipW > rightEdge) {
                    drawPrecip = false;
                }
            }

            var unitCy = (numFont == valMd) ? (botCy + SEC_UNIT_DY) : botCy;
            _drawMetricWithUnit(
                dc, leftX, botCy, unitCy, windIcon, iconGap,
                windVal as String, windValW, windUnitGap, windUnit, numFont, uiSm, ctx.fonts
            );
            if (drawPrecip) {
                var precipX = computeWideCardPrecipX(leftX, rightEdge, true, precipW);
                _drawMetricWithUnit(
                    dc, precipX, botCy, unitCy, precipIcon, iconGap,
                    precipVal as String, precipValW, SEC_PCT_GAP, "%", numFont, uiSm, ctx.fonts
                );
            }
            return;
        }

        // Single secondary item reflows to the left edge under temperature.
        var singleIcon = hasWind ? windIcon : precipIcon;
        var singleIconW = hasWind ? windIconW : precipIconW;
        var singleVal = hasWind ? (windVal as String) : (precipVal as String);
        var singleValW = hasWind ? windValW : precipValW;
        var singleUnit = hasWind ? windUnit : "%";
        var singleUnitW = hasWind ? windUnitW : pctW;
        var singleUnitGap = hasWind ? windUnitGap : SEC_PCT_GAP;
        var singleW = _measurePairWidth(singleIconW, iconGap, singleValW, singleUnitGap, singleUnitW);

        if (leftX + singleW > rightEdge && numFont != uiSm) {
            numFont = uiSm;
            singleValW = dc.getTextWidthInPixels(singleVal, uiSm);
            singleW = _measurePairWidth(singleIconW, iconGap, singleValW, singleUnitGap, singleUnitW);
        }
        var singleX = hasWind ? leftX : computeWideCardPrecipX(leftX, rightEdge, false, singleW);
        var singleUnitCy = (numFont == valMd) ? (botCy + SEC_UNIT_DY) : botCy;
        _drawMetricWithUnit(
            dc, singleX, botCy, singleUnitCy, singleIcon, iconGap,
            singleVal, singleValW, singleUnitGap, singleUnit, numFont, uiSm, ctx.fonts
        );
    }

    function _measurePairWidth(
        iconW as Number,
        iconGap as Number,
        valW as Number,
        unitGap as Number,
        unitW as Number
    ) as Number {
        return ((iconW > 0) ? (iconW + iconGap) : 0) + valW + unitGap + unitW;
    }

    function _drawMetricWithUnit(
        dc as Dc,
        x as Number,
        cy as Number,
        unitCy as Number,
        iconRef as Graphics.BitmapReference?,
        iconGap as Number,
        valText as String,
        valW as Number,
        unitGap as Number,
        unitText as String,
        numFont as Graphics.FontType,
        uiSm as Graphics.FontType,
        fonts as FontBank
    ) as Void {
        var cursorX = x;
        if (iconRef != null) {
            dc.drawBitmap2(cursorX, cy - (iconRef.getHeight() / 2), iconRef, _secondaryIconOpts);
            cursorX += iconRef.getWidth() + iconGap;
        }
        dc.setColor(SlotRenderers.COLOR_VALUE_TEXT, Graphics.COLOR_TRANSPARENT);
        dc.drawText(
            cursorX,
            cy + fonts.vCenterOffset(numFont),
            numFont,
            valText,
            Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER
        );
        dc.setColor(SlotRenderers.COLOR_SUB_TEXT, Graphics.COLOR_TRANSPARENT);
        dc.drawText(
            cursorX + valW + unitGap,
            unitCy,
            uiSm,
            unitText,
            Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER
        );
    }
}
