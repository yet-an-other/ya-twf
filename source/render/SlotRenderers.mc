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

    // WideCard layout. card_bottom's readings start at x=266, just right of bottom_dial at their lowest pixel (y=342).
    const WIDE_PAD = 6;
    const WIDE_BOTTOM_LEFT_INSET = 30;
    const WIDE_LEAD_GAP = 6;
    const WIDE_CAPTION_GAP = 6;
    const WIDE_STACK_SHIFT = 7; // Row center above the card center when a bar or sub-value follows.
    const WIDE_BAR_DY = 20; // 11px below the digits.
    const WIDE_BAR_H = 6;
    const WIDE_BAR_MAX_W = 120;
    const WIDE_SUB_DY = 24;
    const CITY_PAD = 4;
    const CITY_TOP_FLAG_DY = 9;
    const CITY_TOP_TEXT_DY = 46;
    const CITY_BOTTOM_FLAG_INSET = 3;
    const CITY_BOTTOM_TEXT_DY = 18;
    const CARD_BOTTOM_CORNER_DX = 93; // The bottom panel's top edge turns down at x=329.

    const COMPACT_WIDE_MIN_WIDTH = 100;
    const COMPACT_ROW_CY_OFFSET = 12;
    const SMALL_TOP_ALIGN_DY = -4; // Align 14px percentages with the top of the 23px digits.

    // Palette matching reference/watchface-reference.jpeg and 4D-1 layout.
    const COLOR_VALUE_TEXT = 0xF2F6FA;
    const COLOR_SUB_TEXT = 0x9EB5C3;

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
        return iconId != null && iconTint != null;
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

    // Stress arc slice color at an offset (deg) from the gauge start.
    function stressArcColorAt(offsetDeg as Number, totalSweep as Number) as Number {
        return rampOrangeToBlue(totalSweep - offsetDeg, totalSweep);
    }

    // Color of the last lit piece of a gradient (Body Battery or Stress) gauge or dial, which the icon echoes.
    // Null for solid palettes, archetypes without a gradient mark, or nothing lit; the Tile's iconTint then applies.
    function gradientTipColor(slot as SlotDef, reading as TileReading) as Number? {
        var palette = reading.arcPalette;
        if (palette == ARC_PALETTE_SOLID || reading.progress == null) {
            return null;
        }
        var progress = _clampProgress(reading.progress);
        if (slot.archetype == SlotLayout.ARCH_ARC_GAUGE) {
            if (palette == ARC_PALETTE_BODY_BATTERY) {
                var lit = arcLitSegments(progress, ARC_BB_SEGMENTS);
                return (lit > 0) ? bodyBatterySegmentColor(lit - 1, ARC_BB_SEGMENTS) : null;
            }
            var totalSweep = arcSweepDeg(slot.startDeg, slot.endDeg, slot.direction);
            var sweepDeg = Math.round(progress * totalSweep.toFloat()).toNumber();
            if (sweepDeg < 1) {
                return null;
            }
            if (sweepDeg > totalSweep) {
                sweepDeg = totalSweep;
            }
            // Mirror _drawArcGaugeRing: the last slice starts on a step boundary and is colored at its midpoint.
            var lastOffset = ((sweepDeg - 1) / ARC_GRADIENT_STEP_DEG) * ARC_GRADIENT_STEP_DEG;
            return stressArcColorAt(lastOffset + ((sweepDeg - lastOffset) / 2), totalSweep);
        }
        if (slot.archetype == SlotLayout.ARCH_CIRCULAR_DIAL) {
            var litTicks = arcLitSegments(progress, DIAL_TICK_COUNT);
            if (litTicks == 0) {
                return null;
            }
            return (palette == ARC_PALETTE_BODY_BATTERY)
                ? bodyBatterySegmentColor(litTicks - 1, DIAL_TICK_COUNT)
                : stressSegmentColor(litTicks - 1, DIAL_TICK_COUNT);
        }
        return null;
    }

    function render(dc as Dc, slot as SlotDef, reading as TileReading, ctx as DrawContext) as Void {
        if (!isLiveState(reading.state) || reading.value == null) {
            drawFallbackState(dc, slot, reading.state, ctx);
            return;
        }
        _drawArchetype(dc, slot, reading, ctx, false, reading.value as String, COLOR_VALUE_TEXT);
    }

    // Tier 2 custom Tiles set optional ctx.reading identity fields and call drawFallbackState directly.
    function drawFallbackState(dc as Dc, slot as SlotDef, state as DataState, ctx as DrawContext) as Void {
        var token = ctx.fmt.formatFallbackToken(state);
        if (token.length() == 0) {
            token = "--";
        }
        _drawArchetype(dc, slot, ctx.reading, ctx, true, token, fallbackColor(state));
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
        if (isFallback) {
            if (shouldDrawFallbackIcon(reading.iconId, reading.iconTint)) {
                iconRef = ctx.icons.get(reading.iconId);
                iconTint = COLOR_FALLBACK_ICON;
            }
        } else if (reading.iconId != null) {
            iconRef = ctx.icons.get(reading.iconId);
            iconTint = reading.iconTint;
            var tipColor = (iconTint != null) ? gradientTipColor(slot, reading) : null;
            if (tipColor != null) {
                iconTint = tipColor;
            }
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
            font = _pickFont(dc, text, available, ctx.fonts.valMd, uiSm);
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
            dc.setColor(isFallback ? COLOR_FALLBACK_LABEL : COLOR_SUB_TEXT, Graphics.COLOR_TRANSPARENT);
            dc.drawText(startX, centerY, labelFont, label, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
            dc.setColor(textColor, Graphics.COLOR_TRANSPARENT);
            dc.drawText(startX + labelW + gap, centerY + ctx.fonts.vCenterOffset(font), font, text,
                Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
            return;
        }

        var drawText = _fitSingleLine(dc, text, font, lineW);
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
        var trackColor = isInner ? COLOR_ARC_TRACK_INNER : COLOR_ARC_TRACK;
        if (isFallback) {
            _drawArcGaugeRing(dc, slot, 0.0f, trackColor, trackColor, reading.arcPalette, false);
        } else if (reading.dialArcStart != null && reading.dialArcEnd != null) {
            _drawArcGaugeDay(dc, slot, reading, trackColor);
        } else {
            _drawArcGaugeRing(dc, slot, _clampProgress(reading.progress), trackColor, reading.accentColor, reading.arcPalette, true);
        }

        // Align the inner row and stacked CompactMetric value with the upper Weather card's wind row.
        var rowY = isInner ? (slot.cy + 22) : (ctx.innerRingOccupied ? (slot.cy - 11) : slot.cy);
        // Gradient palettes carry their level color on the icon and keep the number white.
        var valColor = (!isFallback && isInner && reading.arcPalette == ARC_PALETTE_SOLID) ? reading.accentColor : textColor;
        var gap = 3;
        var iconW = (iconRef != null) ? iconRef.getWidth() : 0;
        var maxTextW = 72 - ((iconRef != null) ? (iconW + gap) : 0);
        var primary = (!isFallback && reading.arcPalette != ARC_PALETTE_SOLID && text.length() == 3)
            ? ctx.fonts.valTight : ctx.fonts.valMd;
        var font = _pickFont(dc, text, maxTextW, primary, ctx.fonts.uiSm);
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
        var label = reading.label;
        var labelColor = isFallback ? COLOR_FALLBACK_LABEL : COLOR_SUB_TEXT;

        if (compactMetricMode(slot.w) == COMPACT_STACK) {
            // Narrow CompactMetric (w < 100): vertical icon-or-label over value, no subValue or bar.
            if (iconRef != null) {
                _drawIcon(dc, slot.x + ((slot.w - iconRef.getWidth()) / 2), slot.y + 11, iconRef, iconTint);
            } else if (label != null && label.length() > 0 && uiSm != null) {
                dc.setColor(labelColor, Graphics.COLOR_TRANSPARENT);
                dc.drawText(slot.x + (slot.w / 2), slot.y + 19, uiSm, label, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            }

            var stackFont = _pickFont(dc, text, slot.w, ctx.fonts.valMd, uiSm);
            if (stackFont != null) {
                dc.setColor(textColor, Graphics.COLOR_TRANSPARENT);
                dc.drawText(
                    slot.x + (slot.w / 2),
                    slot.y + 52 + ctx.fonts.vCenterOffset(stackFont),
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
            var rowFont = _pickFont(dc, text, slot.w - padX - iconW - gap - subReserve, primary, uiSm);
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
            var bareFont = _pickFont(dc, text, slot.w - padX - subReserve, ctx.fonts.valMd, uiSm);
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
            dc.setColor(COLOR_SUB_TEXT, Graphics.COLOR_TRANSPARENT);
            dc.drawText(slot.x + slot.w, subCy, uiSm, sub, Graphics.TEXT_JUSTIFY_RIGHT | Graphics.TEXT_JUSTIFY_VCENTER);
        }

        if (!isFallback && shouldDrawCompactProgress(slot.w, reading.state, reading.progress)) {
            var barX = slot.x + 2;
            var barW = slot.w - 2;
            if (barW > 12) {
                _drawProgressBar(dc, barX, slot.y + slot.h - 9, barW, 7, _clampProgress(reading.progress), reading.accentColor);
            }
        }
    }

    // card_bottom's lower half runs into bottom_dial, so its readings center right of the dial.
    function wideCardContentLeft(slot as SlotDef) as Number {
        return slot.x + ((slot.slotIndex == SlotLayout.SLOT_CARD_BOTTOM) ? WIDE_BOTTOM_LEFT_INSET : WIDE_PAD);
    }

    // Center the reading in the card: a leading icon or label, the value, and the label as a caption after an icon.
    // A progress bar or sub-value goes under the row, and the pair is centered vertically.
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
        if (!isFallback && reading.useUnicodeFont) {
            var isFlag = reading.iconId != null && reading.iconId == ctx.locationFlagId;
            _drawWideCardCity(dc, slot, ctx, text, textColor, isFlag ? iconRef : null);
            return;
        }

        var uiSm = ctx.fonts.uiSm;
        var left = wideCardContentLeft(slot);
        var right = slot.x + slot.w - WIDE_PAD;
        var label = reading.label;
        var hasLabel = label != null && label.length() > 0 && uiSm != null;

        var leadW = 0;
        var leadFont = null as Graphics.FontType?;
        if (iconRef != null) {
            leadW = iconRef.getWidth() + WIDE_LEAD_GAP;
        } else if (hasLabel) {
            leadFont = (!isFallback && reading.isTime) ? ctx.fonts.bannerFont() : uiSm;
            if (leadFont != null) {
                leadW = dc.getTextWidthInPixels(label as String, leadFont) + WIDE_LEAD_GAP;
            }
        }
        var caption = (!isFallback && iconRef != null && hasLabel) ? label : null;
        var captionW = (caption != null) ? WIDE_CAPTION_GAP + dc.getTextWidthInPixels(caption, uiSm as Graphics.FontType) : 0;
        var valFont = _pickFont(dc, text, (right - left) - leadW, ctx.fonts.valMd, uiSm);
        if (valFont == null) {
            return;
        }
        var valW = dc.getTextWidthInPixels(text, valFont);
        if (caption != null && leadW + valW + captionW > right - left) {
            caption = null;
            captionW = 0;
        }

        var hasBar = !isFallback && reading.progress != null;
        var sub = (!isFallback && !hasBar && uiSm != null) ? reading.subValue : null;
        var midY = slot.y + (slot.h / 2);
        var rowCy = (hasBar || sub != null) ? (midY - WIDE_STACK_SHIFT) : midY;
        var cx = (left + right) / 2;
        var x = cx - ((leadW + valW + captionW) / 2);

        if (iconRef != null) {
            _drawIcon(dc, x, rowCy - (iconRef.getHeight() / 2), iconRef, iconTint);
        } else if (leadFont != null) {
            dc.setColor(isFallback ? COLOR_FALLBACK_LABEL : COLOR_SUB_TEXT, Graphics.COLOR_TRANSPARENT);
            dc.drawText(x, rowCy, leadFont, label as String, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        }
        x += leadW;
        dc.setColor(textColor, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, rowCy + ctx.fonts.vCenterOffset(valFont), valFont, text, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        if (caption != null) {
            var captionCy = (valFont == uiSm) ? rowCy : (rowCy + SMALL_TOP_ALIGN_DY);
            dc.setColor(COLOR_SUB_TEXT, Graphics.COLOR_TRANSPARENT);
            dc.drawText(x + valW + WIDE_CAPTION_GAP, captionCy, uiSm as Graphics.FontType, caption,
                Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        }

        if (hasBar) {
            var barW = (right - left < WIDE_BAR_MAX_W) ? (right - left) : WIDE_BAR_MAX_W;
            _drawProgressBar(dc, cx - (barW / 2), rowCy + WIDE_BAR_DY, barW, WIDE_BAR_H,
                _clampProgress(reading.progress), reading.accentColor);
        } else if (sub != null) {
            dc.setColor(COLOR_SUB_TEXT, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, rowCy + WIDE_SUB_DY, uiSm as Graphics.FontType, sub,
                Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        }
    }

    // The city takes the whole width; the flag moves off its line.
    // card_top puts the flag above the name. card_bottom puts it below, ending at the backdrop corner above the date.
    function _drawWideCardCity(
        dc as Dc,
        slot as SlotDef,
        ctx as DrawContext,
        text as String,
        textColor as Number,
        flag as Graphics.BitmapReference?
    ) as Void {
        var maxW = slot.w - (2 * CITY_PAD);
        var font = cityFont(dc, ctx.fonts, text, maxW);
        if (font == null) {
            return;
        }
        var cx = slot.x + (slot.w / 2);
        var textCy = slot.y + (slot.h / 2);
        if (flag != null && slot.slotIndex == SlotLayout.SLOT_CARD_BOTTOM) {
            dc.drawScaledBitmap(slot.x + CARD_BOTTOM_CORNER_DX - FLAG_WIDTH, slot.y + slot.h - FLAG_HEIGHT - CITY_BOTTOM_FLAG_INSET,
                FLAG_WIDTH, FLAG_HEIGHT, flag);
            textCy = slot.y + CITY_BOTTOM_TEXT_DY;
        } else if (flag != null) {
            dc.drawScaledBitmap(cx - (FLAG_WIDTH / 2), slot.y + CITY_TOP_FLAG_DY, FLAG_WIDTH, FLAG_HEIGHT, flag);
            textCy = slot.y + CITY_TOP_TEXT_DY;
        }
        dc.setColor(textColor, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, textCy, font, _fitSingleLine(dc, text, font, maxW),
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // Step down to the compact city font before shortening a name.
    function cityFont(dc as Dc, fonts as FontBank, text as String, maxW as Number) as Graphics.FontType? {
        var font = fonts.bannerFont();
        if (font != null && dc.getTextWidthInPixels(text, font) <= maxW) {
            return font;
        }
        var compact = fonts.cityCompactFont();
        return (compact != null) ? compact : font;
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

        var hasTopHeader = false;
        var uiSm = ctx.fonts.uiSm;
        if (iconRef != null) {
            _drawIcon(dc, slot.cx - (iconRef.getWidth() / 2), slot.cy - 24, iconRef, iconTint);
            hasTopHeader = true;
        } else if (reading.label != null && (reading.label as String).length() > 0 && uiSm != null) {
            dc.setColor(isFallback ? COLOR_FALLBACK_LABEL : COLOR_SUB_TEXT, Graphics.COLOR_TRANSPARENT);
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
        var font = _pickFont(dc, text, (slot.rInner * 2) - 4, primaryFont, ctx.fonts.uiSm);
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
                        dc.setColor(stressArcColorAt(midOffset, totalSweep), Graphics.COLOR_TRANSPARENT);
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

            _drawArcNotches(dc, slot, totalSweep);
        }

        dc.setPenWidth(1);
    }

    function _arcDeg(slot as SlotDef, offset as Number) as Number {
        return (slot.direction == Graphics.ARC_CLOCKWISE)
            ? wrapDeg(slot.startDeg - offset)
            : wrapDeg(slot.startDeg + offset);
    }

    function _drawArcNotches(dc as Dc, slot as SlotDef, totalSweep as Number) as Void {
        dc.setPenWidth(2);
        dc.setColor(COLOR_ARC_NOTCH, Graphics.COLOR_TRANSPARENT);
        for (var q = 1; q <= 3; q++) {
            _drawRadialTick(dc, slot.cx, slot.cy, slot.rInner - 1, slot.rOuter + 1, _arcDeg(slot, (totalSweep * q) / 4));
        }
    }

    // The sweep is one day from midnight, with noon at the top and notches at 6, 12 and 18 hours.
    // Daylight lights from sunrise to sunset, and a tick marks the current time.
    function _drawArcGaugeDay(dc as Dc, slot as SlotDef, reading as TileReading, trackColor as Number) as Void {
        var rMid = (slot.rInner + slot.rOuter) / 2;
        var totalSweep = arcSweepDeg(slot.startDeg, slot.endDeg, slot.direction);
        dc.setPenWidth(slot.rOuter - slot.rInner);
        dc.setColor(trackColor, Graphics.COLOR_TRANSPARENT);
        dc.drawArc(slot.cx, slot.cy, rMid, slot.direction, slot.startDeg, slot.endDeg);

        var rise = Math.round(_clampProgress(reading.dialArcStart) * totalSweep.toFloat()).toNumber();
        var set = Math.round(_clampProgress(reading.dialArcEnd) * totalSweep.toFloat()).toNumber();
        dc.setColor(reading.accentColor, Graphics.COLOR_TRANSPARENT);
        if (set >= rise) {
            _drawArcSpan(dc, slot, rMid, rise, set);
        } else {
            // Daylight crosses midnight in the watch's time zone.
            _drawArcSpan(dc, slot, rMid, rise, totalSweep);
            _drawArcSpan(dc, slot, rMid, 0, set);
        }
        _drawArcNotches(dc, slot, totalSweep);

        if (reading.markerFrac != null) {
            var deg = _arcDeg(slot, Math.round(_clampProgress(reading.markerFrac) * totalSweep.toFloat()).toNumber());
            dc.setPenWidth(5);
            dc.setColor(COLOR_ARC_NOTCH, Graphics.COLOR_TRANSPARENT);
            _drawRadialTick(dc, slot.cx, slot.cy, slot.rInner - 2, slot.rOuter + 2, deg);
            dc.setPenWidth(3);
            dc.setColor(COLOR_VALUE_TEXT, Graphics.COLOR_TRANSPARENT);
            _drawRadialTick(dc, slot.cx, slot.cy, slot.rInner - 1, slot.rOuter + 1, deg);
        }
        dc.setPenWidth(1);
    }

    // Analytic guard: never call drawArc with startDeg == endDeg.
    function _drawArcSpan(dc as Dc, slot as SlotDef, rMid as Number, fromOffset as Number, toOffset as Number) as Void {
        if (toOffset - fromOffset >= 1) {
            dc.drawArc(slot.cx, slot.cy, rMid, slot.direction, _arcDeg(slot, fromOffset), _arcDeg(slot, toOffset));
        }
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

    // Cut after the last character that fits. fitTextToArea breaks at spaces and would drop a whole word.
    function _fitSingleLine(
        dc as Dc,
        text as String,
        font as Graphics.FontType,
        maxWidth as Number
    ) as String {
        if (maxWidth <= 0 || dc.getTextWidthInPixels(text, font) <= maxWidth) {
            return text;
        }
        // The bitmap fonts have no U+2026 glyph.
        var ellipsis = (font instanceof Graphics.VectorFont) ? "…" : "...";
        var room = maxWidth - dc.getTextWidthInPixels(ellipsis, font);
        var fits = 0;
        var tooLong = text.length();
        while (tooLong - fits > 1) {
            var mid = (fits + tooLong) / 2;
            if (dc.getTextWidthInPixels(text.substring(0, mid) as String, font) <= room) {
                fits = mid;
            } else {
                tooLong = mid;
            }
        }
        while (fits > 0 && (text.substring(fits - 1, fits) as String).equals(" ")) {
            fits--;
        }
        return (text.substring(0, fits) as String) + ellipsis;
    }

    function _pickFont(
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
