import Toybox.Graphics;
import Toybox.Lang;

// Stateless Tier 2 custom Tile for Weather (custom WideCard + TileReading delegation for compact archetypes; ADR-0003).
module WeatherTile {
    const COLOR_SECONDARY_ICON = 0xC4D3E0;
    const PRIMARY_ICON_GAP = 8;
    const SEC_LEFT_PAD = 8;
    const SEC_LEFT_PAD_BOTTOM = 38; // Clears bottom_dial r=48 mask at y=339..347 in card_bottom (x <= 269).
    const SEC_ICON_GAP = 4;
    const SEC_ITEM_GAP = 12;
    const SEC_ITEM_GAP_BOTTOM = 8;

    function resolveConditionIconId(icon as String?) as Lang.ResourceId {
        if (icon != null) {
            var s = icon as String;
            if (s.equals("clear-day")) {
                return Rez.Drawables.IcWxClearDay;
            }
            if (s.equals("clear-night")) {
                return Rez.Drawables.IcWxClearNight;
            }
            if (s.equals("cloudy")) {
                return Rez.Drawables.IcWxCloudy;
            }
            if (s.equals("fog")) {
                return Rez.Drawables.IcWxFog;
            }
            if (s.equals("partly-cloudy-day")) {
                return Rez.Drawables.IcWxPartlyCloudyDay;
            }
            if (s.equals("partly-cloudy-night")) {
                return Rez.Drawables.IcWxPartlyCloudyNight;
            }
            if (s.equals("rain")) {
                return Rez.Drawables.IcWxRain;
            }
            if (s.equals("snow")) {
                return Rez.Drawables.IcWxSnow;
            }
            if (s.equals("sleet")) {
                return Rez.Drawables.IcWxSleet;
            }
            if (s.equals("wind")) {
                return Rez.Drawables.IcWxWind;
            }
        }
        return Rez.Drawables.IcWxCloudy;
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

    function formatWindText(snap as WeatherSnapshot, fmt as UnitFormatter) as String? {
        return (snap.windSpeedMps != null) ? fmt.formatWindSpeed(snap.windSpeedMps as Float) : null;
    }

    function formatPrecipText(snap as WeatherSnapshot, fmt as UnitFormatter) as String? {
        return shouldShowPrecip(snap) ? fmt.formatPrecipProbability(snap.precipProbability as Float) : null;
    }

    function wideCardSecondaryLeftX(slot as SlotDef) as Number {
        var pad = (slot.slotIndex == SlotLayout.SLOT_CARD_BOTTOM) ? SEC_LEFT_PAD_BOTTOM : SEC_LEFT_PAD;
        return slot.x + pad;
    }

    function wideCardSecondaryGap(slot as SlotDef) as Number {
        return (slot.slotIndex == SlotLayout.SLOT_CARD_BOTTOM) ? SEC_ITEM_GAP_BOTTOM : SEC_ITEM_GAP;
    }

    // Computes precipitation X on the secondary row: starts at leftX when wind is absent (left-reflow).
    function computeWideCardPrecipX(leftX as Number, windW as Number?, windIconW as Number, itemGap as Number) as Number {
        if (windW == null) {
            return leftX;
        }
        return leftX + ((windIconW > 0) ? (windIconW + SEC_ICON_GAP) : 0) + (windW as Number) + itemGap;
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
        var topCy = slot.y + 18;
        var tempText = ctx.fmt.formatTemperature(snap.temperatureC as Float);
        var iconRef = ctx.icons.get(resolveConditionIconId(snap.icon));
        var iconW = (iconRef != null) ? iconRef.getWidth() : 0;
        var gap = (iconRef != null) ? PRIMARY_ICON_GAP : 0;
        var valMd = ctx.fonts.valMd;
        var uiSm = ctx.fonts.uiSm;

        var tempFont = valMd as Graphics.FontType?;
        if (tempFont == null || (iconW + gap + dc.getTextWidthInPixels(tempText, tempFont) > slot.w - 4 && uiSm != null)) {
            tempFont = uiSm;
        }

        var tempW = (tempFont != null) ? dc.getTextWidthInPixels(tempText, tempFont) : 0;
        var totalW = iconW + gap + tempW;
        var startX = slot.x + ((slot.w - totalW) / 2);
        if (startX < slot.x) {
            startX = slot.x;
        }

        if (iconRef != null) {
            dc.drawBitmap(startX, topCy - (iconRef.getHeight() / 2), iconRef);
        }
        if (tempFont != null) {
            dc.setColor(SlotRenderers.COLOR_VALUE_TEXT, Graphics.COLOR_TRANSPARENT);
            dc.drawText(
                startX + iconW + gap,
                topCy + ctx.fonts.vCenterOffset(tempFont),
                tempFont,
                tempText,
                Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER
            );
        }

        if (uiSm == null) {
            return;
        }
        var windText = formatWindText(snap, ctx.fmt);
        var precipText = formatPrecipText(snap, ctx.fmt);
        if (windText == null && precipText == null) {
            return;
        }

        var botCy = slot.y + 47;
        var leftX = wideCardSecondaryLeftX(slot);
        var windW = null as Number?;
        var windIconW = 0;

        if (windText != null) {
            var windIcon = ctx.icons.get(Rez.Drawables.IcWind);
            windIconW = (windIcon != null) ? windIcon.getWidth() : 0;
            windW = dc.getTextWidthInPixels(windText as String, uiSm);
            _drawSecondaryItem(dc, leftX, botCy, windIcon, windText as String, uiSm);
        }
        if (precipText != null) {
            var precipIcon = ctx.icons.get(Rez.Drawables.IcPrecip);
            var precipX = computeWideCardPrecipX(leftX, windW, windIconW, wideCardSecondaryGap(slot));
            _drawSecondaryItem(dc, precipX, botCy, precipIcon, precipText as String, uiSm);
        }
    }

    function _drawSecondaryItem(
        dc as Dc,
        x as Number,
        cy as Number,
        iconRef as Graphics.BitmapReference?,
        text as String,
        font as Graphics.FontType
    ) as Void {
        var textX = x;
        if (iconRef != null) {
            dc.drawBitmap2(x, cy - (iconRef.getHeight() / 2), iconRef, {:tintColor => COLOR_SECONDARY_ICON});
            textX += iconRef.getWidth() + SEC_ICON_GAP;
        }
        dc.setColor(SlotRenderers.COLOR_VALUE_TEXT, Graphics.COLOR_TRANSPARENT);
        dc.drawText(textX, cy, font, text, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
    }
}
