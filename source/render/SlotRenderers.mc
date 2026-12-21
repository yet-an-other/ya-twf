import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;

// Five shared high-power Slot Archetype renderers and uniform fallback renderer (ADR-0003).
module SlotRenderers {
    enum CompactMetricMode {
        COMPACT_STACK = 0,
        COMPACT_ROW = 1,
    }

    const FLAG_WIDTH = 24;
    const FLAG_HEIGHT = 18;
    const FLAG_GAP = 6;

    const COMPACT_WIDE_MIN_WIDTH = 100;
    const COMPACT_ROW_CY_OFFSET = 12;
    const SMALL_TOP_ALIGN_DY = -4; // Align 14px percentages with the top of the 23px digits.

    // Palette matching reference/watchface-reference.jpeg and 4D-1 layout.
    const COLOR_VALUE_TEXT = 0xF2F6FA;
    const COLOR_SUB_TEXT = 0x9EB5C3;

    // AOD palette: dimmed #585858..#666666 text and #555555 monochrome icon tint (ADR-0005).
    const COLOR_AOD_VALUE_TEXT = 0x666666;
    const COLOR_AOD_SUB_TEXT = 0x585858;
    const COLOR_AOD_ICON = 0x555555;

    const COLOR_FALLBACK_UNAVAILABLE = 0x64748B;
    const COLOR_FALLBACK_ERROR = 0xD97706;
    const COLOR_FALLBACK_UNAUTHORIZED = 0xE05252;
    const COLOR_FALLBACK_UNCONFIGURED = 0xD97706;
    const COLOR_FALLBACK_ICON = 0x5A6577;
    const COLOR_FALLBACK_LABEL = 0x64748B;

    const COLOR_ARC_TRACK = 0x263544;
    const COLOR_ARC_TRACK_INNER = 0x1B2936;
    const COLOR_ARC_NOTCH = 0x050C14;
    const COLOR_BB_LEFT = 0xFA8C16;
    const COLOR_BB_MID = 0xD8E27A;
    const COLOR_BB_RIGHT = 0x24CCF0;

    const COLOR_BAR_TRACK = 0x263544;

    const COLOR_DIAL_DISC_HP = 0x070B12;
    const COLOR_DIAL_TICK_MUTED = 0x2D3C4C;

    const ARC_BB_SEGMENTS = 24;
    const ARC_BB_STEP_DEG = 10;
    const ARC_BB_SPAN_DEG = 8;
    const ARC_GRADIENT_STEP_DEG = 6;

    const DIAL_TICK_COUNT = 60;
    const DIAL_TICK_SPAN_DEG = 3;

    function isLiveState(state as DataState) as Boolean {
        return state == DATA_FRESH || state == DATA_STALE;
    }

    function wrapDeg(deg as Number) as Number {
        var norm = deg % 360;
        if (norm < 0) {
            norm += 360;
        }
        return norm;
    }

    function arcSweepDeg(startDeg as Number, endDeg as Number, direction as Graphics.ArcDirection) as Number {
        var sweep = (direction == Graphics.ARC_CLOCKWISE)
            ? wrapDeg(startDeg - endDeg)
            : wrapDeg(endDeg - startDeg);
        return sweep == 0 ? 360 : sweep;
    }

    function compactMetricMode(slotWidth as Number) as CompactMetricMode {
        return (slotWidth < COMPACT_WIDE_MIN_WIDTH) ? COMPACT_STACK : COMPACT_ROW;
    }

    function shouldDrawCompactProgress(
        slotWidth as Number,
        state as DataState,
        progress as Float?
    ) as Boolean {
        return slotWidth >= COMPACT_WIDE_MIN_WIDTH && isLiveState(state) && progress != null;
    }

    function fallbackColor(state as DataState) as Number {
        switch (state) {
            case DATA_UNAVAILABLE:
                return COLOR_FALLBACK_UNAVAILABLE;
            case DATA_ERROR:
                return COLOR_FALLBACK_ERROR;
            case DATA_UNAUTHORIZED:
                return COLOR_FALLBACK_UNAUTHORIZED;
            case DATA_UNCONFIGURED:
                return COLOR_FALLBACK_UNCONFIGURED;
            default:
                return COLOR_FALLBACK_UNAVAILABLE;
        }
    }

    function shouldDrawFallbackIcon(iconId as Lang.ResourceId?, iconTint as Number?) as Boolean {
        return shouldDrawIcon(true, false, iconId, iconTint);
    }

    function shouldDrawIcon(
        isFallback as Boolean,
        isAod as Boolean,
        iconId as Lang.ResourceId?,
        iconTint as Number?
    ) as Boolean {
        if (iconId == null) {
            return false;
        }
        if (isAod) {
            // Live AOD keeps tintable monochrome icons only; AOD fallback is strictly text-only (ADR-0005).
            return !isFallback && iconTint != null;
        }
        return isFallback ? (iconTint != null) : true;
    }

    function resolveIconTint(
        isFallback as Boolean,
        isAod as Boolean,
        iconId as Lang.ResourceId?,
        iconTint as Number?
    ) as Number? {
        if (!shouldDrawIcon(isFallback, isAod, iconId, iconTint)) {
            return null;
        }
        return _iconTintFor(isFallback, isAod, iconTint);
    }

    function _iconTintFor(isFallback as Boolean, isAod as Boolean, iconTint as Number?) as Number? {
        if (isAod) {
            return COLOR_AOD_ICON;
        }
        return isFallback ? COLOR_FALLBACK_ICON : iconTint;
    }

    function resolveValueColor(isFallback as Boolean, isAod as Boolean, state as DataState) as Number {
        if (isAod) {
            return isFallback ? COLOR_AOD_SUB_TEXT : COLOR_AOD_VALUE_TEXT;
        }
        return isFallback ? fallbackColor(state) : COLOR_VALUE_TEXT;
    }

    function resolveSubColor(isFallback as Boolean, isAod as Boolean) as Number {
        if (isAod) {
            return COLOR_AOD_SUB_TEXT;
        }
        return isFallback ? COLOR_FALLBACK_LABEL : COLOR_SUB_TEXT;
    }

    function arcLitSegments(progress as Float, segmentCount as Number) as Number {
        if (segmentCount <= 0 || progress <= 0.0f) {
            return 0;
        }
        if (progress >= 1.0f) {
            return segmentCount;
        }
        var lit = Math.round(progress * segmentCount.toFloat()).toNumber();
        return lit < 1 ? 1 : lit;
    }

    function rampOrangeToBlue(step as Number, maxStep as Number) as Number {
        if (maxStep <= 0 || step <= 0) {
            return COLOR_BB_LEFT;
        }
        if (step >= maxStep) {
            return COLOR_BB_RIGHT;
        }
        var mid = maxStep / 2;
        if (step <= mid) {
            return CoreRenderer.lerpColor(COLOR_BB_LEFT, COLOR_BB_MID, step, mid);
        }
        return CoreRenderer.lerpColor(COLOR_BB_MID, COLOR_BB_RIGHT, step - mid, maxStep - mid);
    }

    function orangeToBlueProgressColor(progress as Float) as Number {
        var clamped = _clampProgress(progress);
        return rampOrangeToBlue(Math.round(clamped * 100.0f).toNumber(), 100);
    }

    function blueToOrangeProgressColor(progress as Float) as Number {
        var clamped = _clampProgress(progress);
        return rampOrangeToBlue(100 - Math.round(clamped * 100.0f).toNumber(), 100);
    }

    function bodyBatterySegmentColor(index as Number, segmentCount as Number) as Number {
        return rampOrangeToBlue(index, segmentCount - 1);
    }

    function stressSegmentColor(index as Number, segmentCount as Number) as Number {
        return rampOrangeToBlue((segmentCount - 1) - index, segmentCount - 1);
    }

    function render(dc as Dc, slot as SlotDef, reading as TileReading, ctx as DrawContext) as Void {
        if (!isLiveState(reading.state) || reading.value == null) {
            drawFallbackState(dc, slot, reading.state, ctx);
            return;
        }
        _drawArchetype(
            dc,
            slot,
            reading,
            ctx,
            false,
            reading.value as String,
            resolveValueColor(false, ctx.isAod, reading.state)
        );
    }

    // Tier 2 custom Tiles set optional ctx.reading identity fields and call drawFallbackState directly.
    function drawFallbackState(dc as Dc, slot as SlotDef, state as DataState, ctx as DrawContext) as Void {
        var token = ctx.fmt.formatFallbackToken(state);
        if (token.length() == 0) {
            token = "--";
        }
        _drawArchetype(dc, slot, ctx.reading, ctx, true, token, resolveValueColor(true, ctx.isAod, state));
    }

    function _drawArchetype(
        dc as Dc,
        slot as SlotDef,
        reading as TileReading,
        ctx as DrawContext,
        isFallback as Boolean,
        text as String,
        textColor as Number
    ) as Void {
        var iconRef = null as Graphics.BitmapReference?;
        var iconTint = null as Number?;
        if (shouldDrawIcon(isFallback, ctx.isAod, reading.iconId, reading.iconTint)) {
            iconRef = ctx.icons.get(reading.iconId);
            iconTint = _iconTintFor(isFallback, ctx.isAod, reading.iconTint);
        }

        switch (slot.archetype) {
            case SlotLayout.ARCH_BANNER:
                _drawBanner(dc, slot, reading, ctx, isFallback, text, textColor, iconRef, iconTint);
                break;
            case SlotLayout.ARCH_ARC_GAUGE:
                _drawArcGauge(dc, slot, reading, ctx, isFallback, text, textColor, iconRef, iconTint);
                break;
            case SlotLayout.ARCH_COMPACT_METRIC:
                _drawCompactMetric(dc, slot, reading, ctx, isFallback, text, textColor, iconRef, iconTint);
                break;
            case SlotLayout.ARCH_WIDE_CARD:
                _drawWideCard(dc, slot, reading, ctx, isFallback, text, textColor, iconRef, iconTint);
                break;
            case SlotLayout.ARCH_CIRCULAR_DIAL:
                _drawCircularDial(dc, slot, reading, ctx, isFallback, text, textColor, iconRef, iconTint);
                break;
            default:
                break;
        }
    }

    // Return the full line to the city rather than shorten it for a flag.
    function drawLocationFlag(
        dc as Dc,
        flag as Graphics.BitmapReference,
        x as Number,
        centerY as Number,
        width as Number,
        cityWidth as Number
    ) as Number {
        var available = width - FLAG_WIDTH - FLAG_GAP;
        if (cityWidth > available) {
            return width;
        }
        dc.drawScaledBitmap(x + width - FLAG_WIDTH, centerY - (FLAG_HEIGHT / 2), FLAG_WIDTH, FLAG_HEIGHT, flag);
        return available;
    }

    function _drawBanner(
        dc as Dc,
        slot as SlotDef,
        reading as TileReading,
        ctx as DrawContext,
        isFallback as Boolean,
        text as String,
        textColor as Number,
        iconRef as Graphics.BitmapReference?,
        iconTint as Number?
    ) as Void {
        var uiSm = ctx.fonts.uiSm;
        var iconGap = 5;
        var font = uiSm as Graphics.FontType?;
        if (!isFallback && reading.useUnicodeFont) {
            font = ctx.fonts.bannerFont();
        } else if (!isFallback) {
            var available = slot.w - ((iconRef != null) ? iconRef.getWidth() + iconGap : 0);
            font = pickFont(dc, text, available, ctx.fonts.valMd, uiSm);
        }
        if (font == null || Graphics.getFontHeight(font) > slot.h) {
            font = uiSm;
        }
        if (font == null) {
            return;
        }
        var centerY = slot.y + (slot.h / 2);

        var lineW = slot.w;
        if (iconRef != null && reading.iconId == ctx.locationFlagId) {
            lineW = drawLocationFlag(dc, iconRef, slot.x, centerY, slot.w, dc.getTextWidthInPixels(text, font));
        } else if (iconRef != null) {
            var iconW = iconRef.getWidth();
            var totalW = iconW + iconGap + dc.getTextWidthInPixels(text, font);
            var startX = (slot.align == SlotLayout.ALIGN_CENTER) ? (slot.x + ((slot.w - totalW) / 2)) : slot.x;
            _drawIcon(dc, startX, centerY - (iconRef.getHeight() / 2), iconRef, iconTint);
            dc.setColor(textColor, Graphics.COLOR_TRANSPARENT);
            dc.drawText(startX + iconW + iconGap, centerY + ctx.fonts.vCenterOffset(font), font, text,
                Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
            return;
        }

        var label = reading.label;
        if (label != null && label.length() > 0) {
            var gap = 10;
            var labelFont = reading.isTime ? ctx.fonts.bannerFont() : uiSm;
            if (labelFont == null || Graphics.getFontHeight(labelFont) > slot.h) {
                labelFont = uiSm;
            }
            if (labelFont == null) {
                return;
            }
            var labelW = dc.getTextWidthInPixels(label, labelFont);
            var textW = dc.getTextWidthInPixels(text, font);
            if (labelW + gap + textW > slot.w && uiSm != null) {
                labelFont = uiSm;
                labelW = dc.getTextWidthInPixels(label, labelFont);
                if (labelW + gap + textW > slot.w) {
                    font = uiSm;
                    textW = dc.getTextWidthInPixels(text, font);
                }
            }
            var totalW = labelW + gap + textW;
            var startX = (slot.align == SlotLayout.ALIGN_CENTER) ? (slot.x + ((slot.w - totalW) / 2)) : slot.x;
            dc.setColor(resolveSubColor(isFallback, ctx.isAod), Graphics.COLOR_TRANSPARENT);
            dc.drawText(startX, centerY, labelFont, label, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
            dc.setColor(textColor, Graphics.COLOR_TRANSPARENT);
            dc.drawText(startX + labelW + gap, centerY + ctx.fonts.vCenterOffset(font), font, text,
                Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
            return;
        }

        var drawText = fitSingleLine(dc, text, font, lineW, slot.h);
        var justify = (slot.align == SlotLayout.ALIGN_CENTER) ? Graphics.TEXT_JUSTIFY_CENTER : Graphics.TEXT_JUSTIFY_LEFT;
        var drawX = (slot.align == SlotLayout.ALIGN_CENTER) ? (slot.x + (lineW / 2)) : slot.x;
        dc.setColor(textColor, Graphics.COLOR_TRANSPARENT);
        dc.drawText(drawX, centerY + ctx.fonts.vCenterOffset(font), font, drawText, justify | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    function _drawArcGauge(
        dc as Dc,
        slot as SlotDef,
        reading as TileReading,
        ctx as DrawContext,
        isFallback as Boolean,
        text as String,
        textColor as Number,
        iconRef as Graphics.BitmapReference?,
        iconTint as Number?
    ) as Void {
        var isInner = (slot.slotIndex == SlotLayout.SLOT_GAUGE_RIGHT);
        if (!ctx.isAod) {
            var trackColor = isInner ? COLOR_ARC_TRACK_INNER : COLOR_ARC_TRACK;
            if (isFallback) {
                _drawArcGaugeRing(dc, slot, 0.0f, trackColor, trackColor, reading.arcPalette, false);
            } else {
                _drawArcGaugeRing(dc, slot, _clampProgress(reading.progress), trackColor, reading.accentColor, reading.arcPalette, true);
            }
        }

        // Outer ring sits in upper center (or dead center if inner ring is empty); inner ring sits below.
        var rowY = isInner ? (slot.cy + 17) : (ctx.innerRingOccupied ? (slot.cy - 11) : slot.cy);
        var valColor = (!ctx.isAod && !isFallback && isInner) ? reading.accentColor : textColor;
        var gap = 3;
        var iconW = (iconRef != null) ? iconRef.getWidth() : 0;
        var maxTextW = 72 - ((iconRef != null) ? (iconW + gap) : 0);
        var primary = (!isFallback && reading.arcPalette != ARC_PALETTE_SOLID && text.length() == 3)
            ? ctx.fonts.valTight : ctx.fonts.valMd;
        var font = pickFont(dc, text, maxTextW, primary, ctx.fonts.uiSm);
        if (font == null) {
            return;
        }

        var textW = dc.getTextWidthInPixels(text, font);
        var totalW = (iconRef != null) ? (iconW + gap + textW) : textW;
        var startX = slot.cx - (totalW / 2);

        if (iconRef != null) {
            _drawIcon(dc, startX, rowY - (iconRef.getHeight() / 2), iconRef, iconTint);
            startX += iconW + gap;
        }

        dc.setColor(valColor, Graphics.COLOR_TRANSPARENT);
        dc.drawText(
            startX,
            rowY + ctx.fonts.vCenterOffset(font),
            font,
            text,
            Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER
        );
    }

    function _drawCompactMetric(
        dc as Dc,
        slot as SlotDef,
        reading as TileReading,
        ctx as DrawContext,
        isFallback as Boolean,
        text as String,
        textColor as Number,
        iconRef as Graphics.BitmapReference?,
        iconTint as Number?
    ) as Void {
        var uiSm = ctx.fonts.uiSm;
        var label = (isFallback && ctx.isAod) ? null : reading.label;
        var labelColor = resolveSubColor(isFallback, ctx.isAod);

        if (compactMetricMode(slot.w) == COMPACT_STACK) {
            // Narrow CompactMetric (w < 100): vertical icon-or-label over value, no subValue or bar.
            if (iconRef != null) {
                _drawIcon(dc, slot.x + ((slot.w - iconRef.getWidth()) / 2), slot.y + 11, iconRef, iconTint);
            } else if (label != null && label.length() > 0 && uiSm != null) {
                dc.setColor(labelColor, Graphics.COLOR_TRANSPARENT);
                dc.drawText(slot.x + (slot.w / 2), slot.y + 19, uiSm, label, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            }

            var stackFont = pickFont(dc, text, slot.w, ctx.fonts.valMd, uiSm);
            if (stackFont != null) {
                var stackY = (isFallback && ctx.isAod) ? (slot.y + (slot.h / 2)) : (slot.y + 46);
                dc.setColor(textColor, Graphics.COLOR_TRANSPARENT);
                dc.drawText(
                    slot.x + (slot.w / 2),
                    stackY + ctx.fonts.vCenterOffset(stackFont),
                    stackFont,
                    text,
                    Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER
                );
            }
            return;
        }

        // Wide CompactMetric (w >= 100): horizontal upper row + right-aligned subValue + full progress bar.
        var rowCy = slot.y + COMPACT_ROW_CY_OFFSET;
        var padX = (iconRef != null) ? 0 : 2;
        var gap = 2;
        var sub = (!isFallback && reading.subValue != null && uiSm != null) ? (reading.subValue as String) : null;
        var subW = 0;
        var subReserve = 0;
        if (sub != null && uiSm != null) {
            subW = dc.getTextWidthInPixels(sub, uiSm);
            subReserve = subW + 2;
        }
        var valueEndX = slot.x + padX;
        var valFont = null as Graphics.FontType?;
        if (iconRef != null) {
            var iconW = iconRef.getWidth();
            var primary = (!isFallback && reading.iconId == Rez.Drawables.IcSteps) ? ctx.fonts.valTight : ctx.fonts.valMd;
            var rowFont = pickFont(dc, text, slot.w - padX - iconW - gap - subReserve, primary, uiSm);
            valFont = rowFont;
            if (rowFont != null) {
                var startX = slot.x + padX;
                _drawIcon(dc, startX, rowCy - (iconRef.getHeight() / 2), iconRef, iconTint);
                dc.setColor(textColor, Graphics.COLOR_TRANSPARENT);
                dc.drawText(
                    startX + iconW + gap,
                    rowCy + ctx.fonts.vCenterOffset(rowFont),
                    rowFont,
                    text,
                    Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER
                );
                valueEndX = startX + iconW + gap + dc.getTextWidthInPixels(text, rowFont);
            }
        } else if (label != null && label.length() > 0 && uiSm != null) {
            var prefix = label + " ";
            var prefixW = dc.getTextWidthInPixels(prefix, uiSm);
            var startX = slot.x + padX;
            valFont = uiSm;
            dc.setColor(labelColor, Graphics.COLOR_TRANSPARENT);
            dc.drawText(startX, rowCy, uiSm, prefix, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
            dc.setColor(textColor, Graphics.COLOR_TRANSPARENT);
            dc.drawText(startX + prefixW, rowCy, uiSm, text, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
            valueEndX = startX + prefixW + dc.getTextWidthInPixels(text, uiSm);
        } else {
            var bareFont = pickFont(dc, text, slot.w - padX - subReserve, ctx.fonts.valMd, uiSm);
            valFont = bareFont;
            if (bareFont != null) {
                dc.setColor(textColor, Graphics.COLOR_TRANSPARENT);
                dc.drawText(
                    slot.x + padX,
                    rowCy + ctx.fonts.vCenterOffset(bareFont),
                    bareFont,
                    text,
                    Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER
                );
                valueEndX = slot.x + padX + dc.getTextWidthInPixels(text, bareFont);
            }
        }

        if (sub != null && uiSm != null && valueEndX + 2 + subW <= slot.x + slot.w) {
            var subCy = (valFont != null && valFont != uiSm) ? (rowCy + SMALL_TOP_ALIGN_DY) : rowCy;
            dc.setColor(labelColor, Graphics.COLOR_TRANSPARENT);
            dc.drawText(slot.x + slot.w, subCy, uiSm, sub, Graphics.TEXT_JUSTIFY_RIGHT | Graphics.TEXT_JUSTIFY_VCENTER);
        }

        if (!ctx.isAod && !isFallback && shouldDrawCompactProgress(slot.w, reading.state, reading.progress)) {
            var barX = slot.x + 2;
            var barW = slot.w - 2;
            if (barW > 12) {
                _drawProgressBar(dc, barX, slot.y + slot.h - 9, barW, 7, _clampProgress(reading.progress), reading.accentColor);
            }
        }
    }

    function _drawWideCard(
        dc as Dc,
        slot as SlotDef,
        reading as TileReading,
        ctx as DrawContext,
        isFallback as Boolean,
        text as String,
        textColor as Number,
        iconRef as Graphics.BitmapReference?,
        iconTint as Number?
    ) as Void {
        var topCy = slot.y + 17;
        var cursorX = slot.x + 6;
        var uiSm = ctx.fonts.uiSm;
        var label = reading.label;
        var isFlag = reading.iconId != null && reading.iconId == ctx.locationFlagId;

        var subColor = resolveSubColor(isFallback, ctx.isAod);
        // Pin primary row in the upper half (y=slot.y..slot.y+31) clear of bottom_dial's mask.
        if (iconRef != null && !isFlag) {
            _drawIcon(dc, cursorX, topCy - (iconRef.getHeight() / 2), iconRef, iconTint);
            cursorX += iconRef.getWidth() + 6;
        } else if (isFallback && label != null && label.length() > 0 && uiSm != null) {
            dc.setColor(subColor, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cursorX, topCy, uiSm, label, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
            cursorX += dc.getTextWidthInPixels(label, uiSm) + 8;
        }

        var maxW = (slot.x + slot.w - 6) - cursorX;
        var valFont = (!isFallback && reading.useUnicodeFont)
            ? ctx.fonts.bannerFont()
            : pickFont(dc, text, maxW, ctx.fonts.valMd, uiSm);
        if (valFont != null) {
            if (isFlag && iconRef != null) {
                maxW = drawLocationFlag(dc, iconRef, cursorX, topCy, maxW, dc.getTextWidthInPixels(text, valFont));
            }
            var drawText = (!isFallback && reading.useUnicodeFont)
                ? fitSingleLine(dc, text, valFont, maxW, Graphics.getFontHeight(valFont))
                : text;
            dc.setColor(textColor, Graphics.COLOR_TRANSPARENT);
            dc.drawText(
                cursorX,
                topCy + ctx.fonts.vCenterOffset(valFont),
                valFont,
                drawText,
                Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER
            );
            cursorX += dc.getTextWidthInPixels(drawText, valFont) + 6;
        }

        if (isFallback) {
            return;
        }

        if (label != null && label.length() > 0 && uiSm != null) {
            var labelW = dc.getTextWidthInPixels(label, uiSm);
            if (cursorX + labelW <= slot.x + slot.w - 4) {
                dc.setColor(subColor, Graphics.COLOR_TRANSPARENT);
                dc.drawText(slot.x + slot.w - 6, topCy, uiSm, label, Graphics.TEXT_JUSTIFY_RIGHT | Graphics.TEXT_JUSTIFY_VCENTER);
            }
        }

        if (!ctx.isAod && reading.progress != null) {
            var barX = slot.x + 42;
            var barW = slot.w - 48;
            if (barW > 24) {
                _drawProgressBar(dc, barX, slot.y + 42, barW, 6, _clampProgress(reading.progress), reading.accentColor);
            }
        } else if (reading.subValue != null && uiSm != null) {
            dc.setColor(subColor, Graphics.COLOR_TRANSPARENT);
            dc.drawText(
                slot.x + slot.w - 6,
                slot.y + 44,
                uiSm,
                reading.subValue as String,
                Graphics.TEXT_JUSTIFY_RIGHT | Graphics.TEXT_JUSTIFY_VCENTER
            );
        }
    }

    function isDialTickInRange(tickIndex as Number, startFrac as Float, endFrac as Float) as Boolean {
        if (startFrac < 0.0f || endFrac < 0.0f) {
            return false;
        }
        if (endFrac - startFrac >= 1.0f) {
            return true;
        }
        if (startFrac == endFrac) {
            return false;
        }
        // 24h solar clock: tick 0 = 12:00 (top, 0.5), tick 30 = 00:00 (bottom, 0.0).
        var tickFrac = ((tickIndex + (DIAL_TICK_COUNT / 2)) % DIAL_TICK_COUNT).toFloat() / DIAL_TICK_COUNT.toFloat();
        if (startFrac < endFrac) {
            return tickFrac >= startFrac && tickFrac <= endFrac;
        }
        return tickFrac >= startFrac || tickFrac <= endFrac;
    }

    function _drawCircularDial(
        dc as Dc,
        slot as SlotDef,
        reading as TileReading,
        ctx as DrawContext,
        isFallback as Boolean,
        text as String,
        textColor as Number,
        iconRef as Graphics.BitmapReference?,
        iconTint as Number?
    ) as Void {
        if (!ctx.isAod) {
            if (isFallback) {
                _drawDialTicks(dc, slot, null, null, null, COLOR_DIAL_TICK_MUTED, ARC_PALETTE_SOLID, false);
            } else {
                _drawDialTicks(
                    dc,
                    slot,
                    reading.progress,
                    reading.dialArcStart,
                    reading.dialArcEnd,
                    reading.accentColor,
                    reading.arcPalette,
                    true
                );
            }
        }

        var hasTopHeader = false;
        var uiSm = ctx.fonts.uiSm;
        var showLabel = !(isFallback && ctx.isAod);
        if (iconRef != null) {
            _drawIcon(dc, slot.cx - (iconRef.getWidth() / 2), slot.cy - 24, iconRef, iconTint);
            hasTopHeader = true;
        } else if (showLabel && reading.label != null && (reading.label as String).length() > 0 && uiSm != null) {
            dc.setColor(resolveSubColor(isFallback, ctx.isAod), Graphics.COLOR_TRANSPARENT);
            dc.drawText(
                slot.cx,
                slot.cy - 15,
                uiSm,
                reading.label as String,
                Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER
            );
            hasTopHeader = true;
        }

        var primaryFont = (!isFallback && reading.isTime) ? ctx.fonts.timeDial : ctx.fonts.valMd;
        var font = pickFont(dc, text, (slot.rInner * 2) - 4, primaryFont, ctx.fonts.uiSm);
        if (font != null) {
            var textY = (hasTopHeader ? (slot.cy + 10) : slot.cy) + ctx.fonts.vCenterOffset(font);
            dc.setColor(textColor, Graphics.COLOR_TRANSPARENT);
            dc.drawText(slot.cx, textY, font, text, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        }
    }

    function _drawArcGaugeRing(
        dc as Dc,
        slot as SlotDef,
        progress as Float,
        trackColor as Number,
        accentColor as Number,
        palette as ArcPalette,
        drawActive as Boolean
    ) as Void {
        var rMid = (slot.rInner + slot.rOuter) / 2;
        var stroke = slot.rOuter - slot.rInner;
        var totalSweep = arcSweepDeg(slot.startDeg, slot.endDeg, slot.direction);
        dc.setPenWidth(stroke);

        if (drawActive && palette == ARC_PALETTE_BODY_BATTERY) {
            var litCount = arcLitSegments(progress, ARC_BB_SEGMENTS);
            for (var i = 0; i < ARC_BB_SEGMENTS; i++) {
                var segStart = wrapDeg(slot.startDeg - (i * ARC_BB_STEP_DEG));
                var segEnd = wrapDeg(segStart - ARC_BB_SPAN_DEG);
                var segColor = (i < litCount) ? bodyBatterySegmentColor(i, ARC_BB_SEGMENTS) : trackColor;
                dc.setColor(segColor, Graphics.COLOR_TRANSPARENT);
                dc.drawArc(slot.cx, slot.cy, rMid, slot.direction, segStart, segEnd);
            }
        } else if (palette == ARC_PALETTE_STRESS) {
            dc.setColor(trackColor, Graphics.COLOR_TRANSPARENT);
            dc.drawArc(slot.cx, slot.cy, rMid, slot.direction, slot.startDeg, slot.endDeg);

            if (drawActive) {
                var sweepDeg = Math.round(progress * totalSweep.toFloat()).toNumber();
                // Analytic guard: never call drawArc with startDeg == endDeg.
                if (sweepDeg >= 1) {
                    if (sweepDeg > totalSweep) {
                        sweepDeg = totalSweep;
                    }
                    var offset = 0;
                    while (offset < sweepDeg) {
                        var nextOffset = offset + ARC_GRADIENT_STEP_DEG;
                        // Overlap adjacent slices by 1 deg so anti-aliased edges leave zero seams.
                        var sliceEndOffset = (nextOffset < sweepDeg) ? (nextOffset + 1) : sweepDeg;
                        var midOffset = offset + ((sliceEndOffset - offset) / 2);
                        var segStart = (slot.direction == Graphics.ARC_CLOCKWISE)
                            ? wrapDeg(slot.startDeg - offset)
                            : wrapDeg(slot.startDeg + offset);
                        var segEnd = (slot.direction == Graphics.ARC_CLOCKWISE)
                            ? wrapDeg(slot.startDeg - sliceEndOffset)
                            : wrapDeg(slot.startDeg + sliceEndOffset);
                        dc.setColor(rampOrangeToBlue(totalSweep - midOffset, totalSweep), Graphics.COLOR_TRANSPARENT);
                        dc.drawArc(slot.cx, slot.cy, rMid, slot.direction, segStart, segEnd);
                        offset = nextOffset;
                    }
                }
            }
        } else {
            dc.setColor(trackColor, Graphics.COLOR_TRANSPARENT);
            dc.drawArc(slot.cx, slot.cy, rMid, slot.direction, slot.startDeg, slot.endDeg);

            if (drawActive) {
                var sweepDeg = Math.round(progress * totalSweep.toFloat()).toNumber();
                // Analytic guard: never call drawArc with startDeg == endDeg.
                if (sweepDeg >= 1) {
                    if (sweepDeg > totalSweep) {
                        sweepDeg = totalSweep;
                    }
                    var activeEnd = (slot.direction == Graphics.ARC_CLOCKWISE)
                        ? wrapDeg(slot.startDeg - sweepDeg)
                        : wrapDeg(slot.startDeg + sweepDeg);
                    dc.setColor(accentColor, Graphics.COLOR_TRANSPARENT);
                    dc.drawArc(slot.cx, slot.cy, rMid, slot.direction, slot.startDeg, activeEnd);
                }
            }

            dc.setPenWidth(2);
            dc.setColor(COLOR_ARC_NOTCH, Graphics.COLOR_TRANSPARENT);
            for (var q = 1; q <= 3; q++) {
                var offset = (totalSweep * q) / 4;
                var notchDeg = (slot.direction == Graphics.ARC_CLOCKWISE)
                    ? wrapDeg(slot.startDeg - offset)
                    : wrapDeg(slot.startDeg + offset);
                _drawRadialTick(dc, slot.cx, slot.cy, slot.rInner - 1, slot.rOuter + 1, notchDeg);
            }
        }

        dc.setPenWidth(1);
    }

    function _drawDialTicks(
        dc as Dc,
        slot as SlotDef,
        progress as Float?,
        arcStart as Float?,
        arcEnd as Float?,
        accentColor as Number,
        palette as ArcPalette,
        drawActive as Boolean
    ) as Void {
        var rMid = (slot.rInner + slot.rOuter) / 2;
        var stroke = slot.rOuter - slot.rInner;
        var useRange = drawActive && arcStart != null && arcEnd != null;
        var litCount = (!useRange && drawActive && progress != null)
            ? arcLitSegments(_clampProgress(progress), DIAL_TICK_COUNT)
            : 0;

        dc.setPenWidth(stroke);
        for (var t = 0; t < DIAL_TICK_COUNT; t++) {
            var startDeg = 91 - (t * 6);
            if (startDeg < 0) {
                startDeg += 360;
            }
            var endDeg = startDeg - DIAL_TICK_SPAN_DEG;
            if (endDeg < 0) {
                endDeg += 360;
            }
            var isLit = useRange
                ? isDialTickInRange(t, arcStart as Float, arcEnd as Float)
                : (t < litCount);
            var color = COLOR_DIAL_TICK_MUTED;
            if (isLit) {
                if (palette == ARC_PALETTE_BODY_BATTERY) {
                    color = bodyBatterySegmentColor(t, DIAL_TICK_COUNT);
                } else if (palette == ARC_PALETTE_STRESS) {
                    color = stressSegmentColor(t, DIAL_TICK_COUNT);
                } else {
                    color = accentColor;
                }
            }
            dc.setColor(color, Graphics.COLOR_TRANSPARENT);
            dc.drawArc(slot.cx, slot.cy, rMid, Graphics.ARC_CLOCKWISE, startDeg, endDeg);
        }
        dc.setPenWidth(1);
    }

    function _drawRadialTick(
        dc as Dc,
        cx as Number,
        cy as Number,
        r0 as Number,
        r1 as Number,
        deg as Number
    ) as Void {
        var rad = Math.toRadians(deg.toFloat());
        var cosA = Math.cos(rad);
        var sinA = Math.sin(rad);
        var x0 = cx + Math.round(r0 * cosA).toNumber();
        var y0 = cy - Math.round(r0 * sinA).toNumber();
        var x1 = cx + Math.round(r1 * cosA).toNumber();
        var y1 = cy - Math.round(r1 * sinA).toNumber();
        dc.drawLine(x0, y0, x1, y1);
    }

    function _drawProgressBar(
        dc as Dc,
        x as Number,
        y as Number,
        w as Number,
        h as Number,
        progress as Float,
        accentColor as Number
    ) as Void {
        var radius = h / 2;
        dc.setColor(COLOR_BAR_TRACK, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(x, y, w, h, radius);

        if (progress > 0.0f) {
            var fillW = Math.round(progress * w.toFloat()).toNumber();
            if (fillW < h) {
                fillW = h;
            }
            if (fillW > w) {
                fillW = w;
            }
            dc.setColor(accentColor, Graphics.COLOR_TRANSPARENT);
            dc.fillRoundedRectangle(x, y, fillW, h, radius);
        }
    }

    function _drawIcon(
        dc as Dc,
        x as Number,
        y as Number,
        iconRef as Graphics.BitmapReference,
        tintColor as Number?
    ) as Void {
        if (tintColor != null) {
            dc.drawBitmap2(x, y, iconRef, {:tintColor => tintColor});
        } else {
            dc.drawBitmap(x, y, iconRef);
        }
    }

    function fitSingleLine(
        dc as Dc,
        text as String,
        font as Graphics.FontType,
        maxWidth as Number,
        maxHeight as Number
    ) as String {
        if (maxWidth <= 0 || dc.getTextWidthInPixels(text, font) <= maxWidth) {
            return text;
        }
        var fitted = Graphics.fitTextToArea(text, font, maxWidth, maxHeight, true);
        return (fitted != null && fitted.length() > 0) ? fitted : text;
    }

    function pickFont(
        dc as Dc,
        text as String,
        maxWidth as Number,
        primary as Graphics.FontType?,
        fallback as Graphics.FontType?
    ) as Graphics.FontType? {
        if (primary != null && dc.getTextWidthInPixels(text, primary) <= maxWidth) {
            return primary;
        }
        if (fallback != null) {
            return fallback;
        }
        return primary;
    }

    function _clampProgress(progress as Float?) as Float {
        if (progress == null || progress <= 0.0f) {
            return 0.0f;
        }
        if (progress >= 1.0f) {
            return 1.0f;
        }
        return progress;
    }
}
