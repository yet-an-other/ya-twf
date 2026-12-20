import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;

// Stateless Tier 2 custom Tile for WatchCluster FX Exchange Rate (custom WideCard sparkline + Banner delegation; ADR-0003).
module FxTile {
    enum FxSparkMode {
        FX_SPARK_HIDDEN = 0,
        FX_SPARK_FLAT = 1,
        FX_SPARK_TREND = 2,
    }

    const COLOR_UP = 0x22C55E;
    const COLOR_DOWN = 0xEF4444;
    const COLOR_NEUTRAL = 0x64748B;

    // Pre-blended opaque dark RGB fills over #060A11 so Dc.setFill() never leaks onto downstream Slots or bottom_dial.
    const COLOR_FILL_UP = 0x0D3723;
    const COLOR_FILL_DOWN = 0x43191E;
    const COLOR_FILL_NEUTRAL = 0x191F29;

    const PAIR_LEFT_PAD = 6;
    const CARD_BOTTOM_LEFT_OFFSET = 42; // 236+42=278: mirrors Steps (176) around cx=227 and clears bottom_dial r=48 (275).
    const RIGHT_PAD = 4;
    const SPARK_DELTA_GAP = 6;
    const TOP_ROW_CY_OFFSET = 16;
    const CARD_BOTTOM_TOP_ROW_CY_OFFSET = 26; // 292+26=318: matches Steps rowCy=318 on the left side.
    const PAIR_TOP_ALIGN_DY = -3;             // Aligns uiSm pair top ink (y-7) with valMd rate top ink (y-10).
    const PAIR_RATE_GAP = 10;
    const PAIR_RATE_GAP_TIGHT = 6;
    const SPARK_TOP_OFFSET = 33;
    const SPARK_BOTTOM_OFFSET = 45;
    const SPARK_FILL_BASE_OFFSET = 48;
    const DELTA_CY_OFFSET = 41;
    const CARD_BOTTOM_SPARK_TOP_OFFSET = 42;
    const CARD_BOTTOM_SPARK_BOTTOM_OFFSET = 53;
    const CARD_BOTTOM_SPARK_FILL_BASE_OFFSET = 55;
    const CARD_BOTTOM_DELTA_CY_OFFSET = 49;

    function resolveSparkMode(rates as Array<Float>?) as FxSparkMode {
        if (rates == null || rates.size() < 2) {
            return FX_SPARK_HIDDEN;
        }
        var minVal = rates[0];
        var maxVal = rates[0];
        for (var i = 1; i < rates.size(); i++) {
            var v = rates[i];
            if (v < minVal) {
                minVal = v;
            }
            if (v > maxVal) {
                maxVal = v;
            }
        }
        return (maxVal > minVal) ? FX_SPARK_TREND : FX_SPARK_FLAT;
    }

    function resolveTrendColor(mode as FxSparkMode, deltaPercent as Float?) as Number {
        if (mode != FX_SPARK_TREND || deltaPercent == null) {
            return COLOR_NEUTRAL;
        }
        var tenths = UnitFormatter.fxDeltaTenths(deltaPercent as Float);
        if (tenths > 0) {
            return COLOR_UP;
        }
        if (tenths < 0) {
            return COLOR_DOWN;
        }
        return COLOR_NEUTRAL;
    }

    function wideCardSparkLeftX(slot as SlotDef) as Number {
        var offset = (slot.slotIndex == SlotLayout.SLOT_CARD_BOTTOM)
            ? CARD_BOTTOM_LEFT_OFFSET
            : PAIR_LEFT_PAD;
        return slot.x + offset;
    }

    function wideCardTopRowCy(slot as SlotDef) as Number {
        var offset = (slot.slotIndex == SlotLayout.SLOT_CARD_BOTTOM)
            ? CARD_BOTTOM_TOP_ROW_CY_OFFSET
            : TOP_ROW_CY_OFFSET;
        return slot.y + offset;
    }

    function mapSparklinePoints(
        rates as Array<Float>,
        leftX as Number,
        rightX as Number,
        topY as Number,
        bottomY as Number
    ) as Array<Graphics.Point2D> {
        var count = rates.size();
        var pts = new Array<Graphics.Point2D>[count];
        if (count == 0) {
            return pts;
        }

        var minVal = rates[0];
        var maxVal = rates[0];
        for (var i = 1; i < count; i++) {
            var v = rates[i];
            if (v < minVal) {
                minVal = v;
            }
            if (v > maxVal) {
                maxVal = v;
            }
        }

        var span = maxVal - minVal;
        var hasSpan = (span > 0.0f);
        var midY = (topY + bottomY) / 2;
        var width = rightX - leftX;
        var height = bottomY - topY;
        var denom = (count > 1) ? (count - 1) : 1;

        for (var i = 0; i < count; i++) {
            var px = leftX + ((width * i) / denom);
            var py = midY;
            if (hasSpan) {
                var norm = (rates[i] - minVal) / span;
                py = bottomY - Math.round(norm * height.toFloat()).toNumber();
                if (py < topY) {
                    py = topY;
                } else if (py > bottomY) {
                    py = bottomY;
                }
            }
            pts[i] = [px, py];
        }
        return pts;
    }

    function formatDisplayPair(pair as String) as String {
        var slash = pair.find("/");
        if (slash == null) {
            return pair;
        }
        var idx = slash as Number;
        return pair.substring(0, idx) + " / " + pair.substring(idx + 1, pair.length());
    }

    function fillReading(reading as TileReading, slot as SlotDef, ctx as DrawContext) as Void {
        var snap = ctx.data.fx;
        reading.state = snap.state;
        reading.iconId = null;
        reading.iconTint = null;
        reading.progress = null;
        reading.subValue = null;

        if (_isLiveSnap(snap)) {
            reading.label = formatDisplayPair(snap.pair);
            reading.value = ctx.fmt.formatFxRate(snap.rate as Float);
            reading.useUnicodeFont = true;
            return;
        }

        reading.value = null;
        reading.label = formatDisplayPair(snap.fallbackLabel());
        reading.useUnicodeFont = false;
    }

    function draw(dc as Dc, slot as SlotDef, ctx as DrawContext) as Void {
        if (slot.archetype != SlotLayout.ARCH_WIDE_CARD) {
            fillReading(ctx.reading, slot, ctx);
            SlotRenderers.render(dc, slot, ctx.reading, ctx);
            return;
        }

        var snap = ctx.data.fx;
        if (!_isLiveSnap(snap)) {
            fillReading(ctx.reading, slot, ctx);
            SlotRenderers.drawFallbackState(dc, slot, snap.state, ctx);
            return;
        }

        _drawWideCard(dc, slot, snap, ctx);
    }

    function _isLiveSnap(snap as FxSnapshot) as Boolean {
        return SlotRenderers.isLiveState(snap.state) &&
            snap.validPair &&
            snap.rate != null &&
            (snap.rate as Float) > 0.0f;
    }

    function _drawWideCard(dc as Dc, slot as SlotDef, snap as FxSnapshot, ctx as DrawContext) as Void {
        var uiSm = ctx.fonts.uiSm;
        var valMd = ctx.fonts.valMd;
        var isCardBottom = (slot.slotIndex == SlotLayout.SLOT_CARD_BOTTOM);
        var leftX = wideCardSparkLeftX(slot);
        var rightEdge = slot.x + slot.w - RIGHT_PAD;
        var topCy = wideCardTopRowCy(slot);

        var pairText = formatDisplayPair(snap.pair);
        var pairW = (uiSm != null) ? dc.getTextWidthInPixels(pairText, uiSm) : 0;
        var rateText = ctx.fmt.formatFxRate(snap.rate as Float);
        var availMinW = rightEdge - (leftX + pairW + PAIR_RATE_GAP_TIGHT);
        var rateFont = valMd as Graphics.FontType?;
        if (rateFont == null || (dc.getTextWidthInPixels(rateText, rateFont) > availMinW && uiSm != null)) {
            rateFont = uiSm;
        }

        if (uiSm != null) {
            var pairCy = (rateFont != null && rateFont == valMd) ? (topCy + PAIR_TOP_ALIGN_DY) : topCy;
            dc.setColor(SlotRenderers.COLOR_SUB_TEXT, Graphics.COLOR_TRANSPARENT);
            dc.drawText(leftX, pairCy, uiSm, pairText, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        }

        if (rateFont != null) {
            var rateW = dc.getTextWidthInPixels(rateText, rateFont);
            var gap = (leftX + pairW + PAIR_RATE_GAP + rateW <= rightEdge) ? PAIR_RATE_GAP : PAIR_RATE_GAP_TIGHT;
            dc.setColor(SlotRenderers.COLOR_VALUE_TEXT, Graphics.COLOR_TRANSPARENT);
            dc.drawText(
                leftX + pairW + gap,
                topCy + ctx.fonts.vCenterOffset(rateFont),
                rateFont,
                rateText,
                Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER
            );
        }

        // Leave lower area blank until >= 2 hourly samples accumulate so no layout jump occurs at hour 2.
        var rates = snap.historyRates;
        var mode = resolveSparkMode(rates);
        if (mode == FX_SPARK_HIDDEN) {
            return;
        }

        var sparkTop = slot.y + (isCardBottom ? CARD_BOTTOM_SPARK_TOP_OFFSET : SPARK_TOP_OFFSET);
        var sparkBottom = slot.y + (isCardBottom ? CARD_BOTTOM_SPARK_BOTTOM_OFFSET : SPARK_BOTTOM_OFFSET);
        var fillBase = slot.y + (isCardBottom ? CARD_BOTTOM_SPARK_FILL_BASE_OFFSET : SPARK_FILL_BASE_OFFSET);
        var deltaCy = slot.y + (isCardBottom ? CARD_BOTTOM_DELTA_CY_OFFSET : DELTA_CY_OFFSET);

        var deltaText = null as String?;
        if (mode == FX_SPARK_FLAT) {
            deltaText = "0.0%";
        } else if (snap.deltaPercent != null) {
            deltaText = ctx.fmt.formatFxDelta(snap.deltaPercent as Float);
        }
        var deltaW = (uiSm != null && deltaText != null) ? dc.getTextWidthInPixels(deltaText as String, uiSm) : 0;
        var sparkRight = (deltaW > 0) ? (rightEdge - deltaW - SPARK_DELTA_GAP) : rightEdge;

        if (mode == FX_SPARK_FLAT) {
            dc.setColor(COLOR_NEUTRAL, Graphics.COLOR_TRANSPARENT);
            if (sparkRight > leftX + 4) {
                var midY = (sparkTop + sparkBottom) / 2;
                dc.setPenWidth(2);
                dc.drawLine(leftX, midY, sparkRight, midY);
                dc.setPenWidth(1);
            }
            if (uiSm != null && deltaText != null) {
                dc.drawText(
                    rightEdge,
                    deltaCy,
                    uiSm,
                    deltaText as String,
                    Graphics.TEXT_JUSTIFY_RIGHT | Graphics.TEXT_JUSTIFY_VCENTER
                );
            }
            return;
        }

        var count = rates.size();
        var trendColor = resolveTrendColor(mode, snap.deltaPercent);
        if (sparkRight > leftX + 4) {
            var poly = mapSparklinePoints(rates, leftX, sparkRight, sparkTop, sparkBottom);
            poly.add([sparkRight, fillBase]);
            poly.add([leftX, fillBase]);

            dc.setColor(_fillColorForTrend(trendColor), Graphics.COLOR_TRANSPARENT);
            dc.fillPolygon(poly);

            dc.setColor(trendColor, Graphics.COLOR_TRANSPARENT);
            dc.setPenWidth(2);
            for (var i = 1; i < count; i++) {
                var p0 = poly[i - 1];
                var p1 = poly[i];
                dc.drawLine(p0[0], p0[1], p1[0], p1[1]);
            }
            dc.setPenWidth(1);
        }

        if (uiSm != null && deltaText != null) {
            dc.setColor(trendColor, Graphics.COLOR_TRANSPARENT);
            dc.drawText(
                rightEdge,
                deltaCy,
                uiSm,
                deltaText as String,
                Graphics.TEXT_JUSTIFY_RIGHT | Graphics.TEXT_JUSTIFY_VCENTER
            );
        }
    }

    function _fillColorForTrend(trendColor as Number) as Number {
        if (trendColor == COLOR_UP) {
            return COLOR_FILL_UP;
        }
        if (trendColor == COLOR_DOWN) {
            return COLOR_FILL_DOWN;
        }
        return COLOR_FILL_NEUTRAL;
    }
}
