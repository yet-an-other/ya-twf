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
    const RIGHT_PAD = 6;
    const SPARK_RIGHT_PAD = 8;
    const CARD_BOTTOM_SPARK_LEFT_OFFSET = 38; // Clears bottom_dial r=48 mask (x<=271.5 at y=353; 236+38=274).
    const TOP_ROW_CY_OFFSET = 16;
    const PAIR_RATE_GAP = 12;
    const PAIR_RATE_GAP_TIGHT = 6;
    const SPARK_TOP_OFFSET = 31;
    const SPARK_BOTTOM_OFFSET = 44;
    const SPARK_FILL_BASE_OFFSET = 50;
    const DELTA_CY_OFFSET = 53;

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
            ? CARD_BOTTOM_SPARK_LEFT_OFFSET
            : PAIR_LEFT_PAD;
        return slot.x + offset;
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

    function fillReading(reading as TileReading, slot as SlotDef, ctx as DrawContext) as Void {
        var snap = ctx.data.fx;
        reading.state = snap.state;
        reading.iconId = null;
        reading.iconTint = null;
        reading.progress = null;
        reading.subValue = null;

        if (_isLiveSnap(snap)) {
            reading.label = snap.pair;
            reading.value = ctx.fmt.formatFxRate(snap.rate as Float);
            reading.useUnicodeFont = true;
            return;
        }

        reading.value = null;
        reading.label = snap.fallbackLabel();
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
        var pairX = slot.x + PAIR_LEFT_PAD;
        var rightEdge = slot.x + slot.w - RIGHT_PAD;
        var topCy = slot.y + TOP_ROW_CY_OFFSET;

        // Pin "<BC>/<TC> <rate>" in the top row clear of bottom_dial's mask regardless of sample count.
        var pairW = 0;
        if (uiSm != null) {
            dc.setColor(SlotRenderers.COLOR_SUB_TEXT, Graphics.COLOR_TRANSPARENT);
            dc.drawText(pairX, topCy, uiSm, snap.pair, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
            pairW = dc.getTextWidthInPixels(snap.pair, uiSm);
        }

        var rateText = ctx.fmt.formatFxRate(snap.rate as Float);
        var availMinW = rightEdge - (pairX + pairW + PAIR_RATE_GAP_TIGHT);
        var rateFont = valMd as Graphics.FontType?;
        if (rateFont == null || (dc.getTextWidthInPixels(rateText, rateFont) > availMinW && uiSm != null)) {
            rateFont = uiSm;
        }
        if (rateFont != null) {
            var rateW = dc.getTextWidthInPixels(rateText, rateFont);
            var gap = (pairX + pairW + PAIR_RATE_GAP + rateW <= rightEdge) ? PAIR_RATE_GAP : PAIR_RATE_GAP_TIGHT;
            dc.setColor(SlotRenderers.COLOR_VALUE_TEXT, Graphics.COLOR_TRANSPARENT);
            dc.drawText(
                pairX + pairW + gap,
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

        var sparkLeft = wideCardSparkLeftX(slot);
        var sparkRight = slot.x + slot.w - SPARK_RIGHT_PAD;
        var sparkTop = slot.y + SPARK_TOP_OFFSET;
        var sparkBottom = slot.y + SPARK_BOTTOM_OFFSET;
        var fillBase = slot.y + SPARK_FILL_BASE_OFFSET;

        if (mode == FX_SPARK_FLAT) {
            var midY = (sparkTop + sparkBottom) / 2;
            dc.setColor(COLOR_NEUTRAL, Graphics.COLOR_TRANSPARENT);
            dc.setPenWidth(2);
            dc.drawLine(sparkLeft, midY, sparkRight, midY);
            dc.setPenWidth(1);
            if (uiSm != null) {
                dc.drawText(
                    sparkRight,
                    slot.y + DELTA_CY_OFFSET,
                    uiSm,
                    "0.0%",
                    Graphics.TEXT_JUSTIFY_RIGHT | Graphics.TEXT_JUSTIFY_VCENTER
                );
            }
            return;
        }

        var count = rates.size();
        var trendColor = resolveTrendColor(mode, snap.deltaPercent);
        var poly = mapSparklinePoints(rates, sparkLeft, sparkRight, sparkTop, sparkBottom);
        poly.add([sparkRight, fillBase]);
        poly.add([sparkLeft, fillBase]);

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

        if (uiSm != null && snap.deltaPercent != null) {
            var deltaText = ctx.fmt.formatFxDelta(snap.deltaPercent as Float);
            dc.setColor(trendColor, Graphics.COLOR_TRANSPARENT);
            dc.drawText(
                sparkRight,
                slot.y + DELTA_CY_OFFSET,
                uiSm,
                deltaText,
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
