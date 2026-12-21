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
    const TOP_CARD_RIGHT_PAD = 4;
    const AOD_RIGHT_PAD = 4;
    const SPARK_DELTA_GAP = 6;
    const TOP_ROW_CY_OFFSET = 16;
    const CARD_BOTTOM_TOP_ROW_CY_OFFSET = 26; // 292 + 26 = 318, level with Steps.
    const DELTA_ROW_OFFSET = 32; // 23px of ink plus 9px between rows.
    const DELTA_RIGHT_SHIFT = 4;
    const PCT_GAP = 1;
    const PAIR_TOP_ALIGN_DY = -5;
    const PAIR_RATE_GAP = 10;
    const PAIR_RATE_GAP_TIGHT = 6;
    const SPARK_HALF_HEIGHT = 6;
    const SPARK_FILL_DEPTH = 8;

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

    // Only the sparkline is level with the dial. The pair and rate can extend left above it.
    function wideCardRateX(leftX as Number, rightEdge as Number, pairW as Number, rateW as Number) as Number {
        var preferredX = leftX + pairW + PAIR_RATE_GAP;
        return (preferredX + rateW <= rightEdge) ? preferredX : rightEdge - rateW;
    }

    function wideCardTopRowCy(slot as SlotDef) as Number {
        var offset = (slot.slotIndex == SlotLayout.SLOT_CARD_BOTTOM)
            ? CARD_BOTTOM_TOP_ROW_CY_OFFSET
            : TOP_ROW_CY_OFFSET;
        return slot.y + offset;
    }

    function wideCardDeltaCy(slot as SlotDef) as Number {
        return wideCardTopRowCy(slot) + DELTA_ROW_OFFSET;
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

    function formatAodPrimary(snap as FxSnapshot, fmt as UnitFormatter) as String {
        return snap.pair + " " + fmt.formatFxRate(snap.rate as Float);
    }

    function formatAodSecondary(snap as FxSnapshot, fmt as UnitFormatter) as String {
        var mode = resolveSparkMode(snap.historyRates);
        if (mode == FX_SPARK_TREND && snap.deltaPercent != null) {
            return fmt.formatFxDelta(snap.deltaPercent as Float);
        }
        return "0.0%";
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
            return;
        }

        reading.value = null;
        reading.label = formatDisplayPair(snap.fallbackLabel());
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

        if (ctx.isAod) {
            _drawWideCardAod(dc, slot, snap, ctx);
            return;
        }

        _drawWideCard(dc, slot, snap, ctx);
    }

    function _drawWideCardAod(dc as Dc, slot as SlotDef, snap as FxSnapshot, ctx as DrawContext) as Void {
        var uiSm = ctx.fonts.uiSm;
        if (uiSm == null) {
            return;
        }

        var leftX = wideCardSparkLeftX(slot);
        var rightEdge = slot.x + slot.w - AOD_RIGHT_PAD;
        var primary = formatAodPrimary(snap, ctx.fmt);
        var primaryW = dc.getTextWidthInPixels(primary, uiSm);
        var primaryX = (leftX + primaryW <= rightEdge) ? leftX : (rightEdge - primaryW);
        if (primaryX < slot.x + 2) {
            primaryX = slot.x + 2;
            primary = SlotRenderers.fitSingleLine(dc, primary, uiSm, rightEdge - primaryX, Graphics.getFontHeight(uiSm));
        }

        // Pin row 1 above bottom_dial (y=310, ink ends at 319 < 323) and row 2 to its right (x >= 278).
        dc.setColor(SlotRenderers.COLOR_AOD_VALUE_TEXT, Graphics.COLOR_TRANSPARENT);
        dc.drawText(
            primaryX,
            slot.y + 18,
            uiSm,
            primary,
            Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER
        );

        var secondary = formatAodSecondary(snap, ctx.fmt);
        dc.setColor(SlotRenderers.COLOR_AOD_SUB_TEXT, Graphics.COLOR_TRANSPARENT);
        dc.drawText(
            leftX,
            slot.y + 46,
            uiSm,
            secondary,
            Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER
        );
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
        var leftX = wideCardSparkLeftX(slot);
        var rightEdge = slot.x + slot.w - ((slot.slotIndex == SlotLayout.SLOT_CARD_TOP) ? TOP_CARD_RIGHT_PAD : 0);
        var topCy = wideCardTopRowCy(slot);

        var pairText = formatDisplayPair(snap.pair);
        var pairW = (uiSm != null) ? dc.getTextWidthInPixels(pairText, uiSm) : 0;
        var rateText = ctx.fmt.formatFxRate(snap.rate as Float);
        var rateFont = (rateText.length() > 5) ? ctx.fonts.valTight : valMd;
        if (rateFont == null) {
            rateFont = uiSm;
        }
        var rateW = (rateFont != null) ? dc.getTextWidthInPixels(rateText, rateFont) : 0;
        // Inset the quote instead of letting the shifted change cross the round bezel.
        var rateX = wideCardRateX(leftX, rightEdge - DELTA_RIGHT_SHIFT, pairW, rateW);

        if (uiSm != null) {
            var pairCy = (valMd != null) ? (topCy + PAIR_TOP_ALIGN_DY) : topCy;
            dc.setColor(SlotRenderers.COLOR_SUB_TEXT, Graphics.COLOR_TRANSPARENT);
            if (rateX - pairW - PAIR_RATE_GAP_TIGHT < slot.x) {
                // Stack the currency codes rather than shrinking a long rate.
                var codeX = rateX - PAIR_RATE_GAP;
                dc.drawText(codeX, pairCy - 8, uiSm, snap.pair.substring(0, 3), Graphics.TEXT_JUSTIFY_RIGHT | Graphics.TEXT_JUSTIFY_VCENTER);
                dc.drawText(codeX, pairCy + 8, uiSm, snap.pair.substring(4, 7), Graphics.TEXT_JUSTIFY_RIGHT | Graphics.TEXT_JUSTIFY_VCENTER);
            } else {
                var pairX = rateX - pairW - PAIR_RATE_GAP;
                dc.drawText((pairX < slot.x) ? slot.x : pairX, pairCy, uiSm, pairText, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
            }
        }

        if (rateFont != null) {
            dc.setColor(SlotRenderers.COLOR_VALUE_TEXT, Graphics.COLOR_TRANSPARENT);
            dc.drawText(
                rateX,
                topCy + ctx.fonts.vCenterOffset(rateFont),
                rateFont,
                rateText,
                Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER
            );
        }

        var rates = snap.historyRates;
        var mode = resolveSparkMode(rates);
        var deltaCy = wideCardDeltaCy(slot);
        var trendColor = resolveTrendColor(mode, snap.deltaPercent);
        var sparkRight = rightEdge;
        if (valMd != null) {
            var deltaText = (mode == FX_SPARK_TREND && snap.deltaPercent != null)
                ? ctx.fmt.formatFxDeltaValue(snap.deltaPercent as Float)
                : "0.0";
            var pctFont = (uiSm != null) ? uiSm : valMd;
            var valueW = dc.getTextWidthInPixels(deltaText, valMd);
            var deltaW = valueW + PCT_GAP + dc.getTextWidthInPixels("%", pctFont);
            var deltaX = rateX + ((rateW - deltaW) / 2) + DELTA_RIGHT_SHIFT;
            if (deltaX + deltaW > rightEdge) {
                deltaX = rightEdge - deltaW;
            }
            sparkRight = deltaX - SPARK_DELTA_GAP;
            var valueCy = deltaCy + ctx.fonts.vCenterOffset(valMd);
            var pctCy = (pctFont == valMd) ? valueCy : deltaCy + SlotRenderers.SMALL_TOP_ALIGN_DY;
            dc.setColor(trendColor, Graphics.COLOR_TRANSPARENT);
            dc.drawText(deltaX, valueCy, valMd, deltaText, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
            dc.setColor(SlotRenderers.COLOR_SUB_TEXT, Graphics.COLOR_TRANSPARENT);
            dc.drawText(deltaX + valueW + PCT_GAP, pctCy, pctFont, "%", Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        }

        if (mode == FX_SPARK_HIDDEN || sparkRight <= leftX + 4) {
            return;
        }
        if (mode == FX_SPARK_FLAT) {
            dc.setColor(COLOR_NEUTRAL, Graphics.COLOR_TRANSPARENT);
            dc.setPenWidth(2);
            dc.drawLine(leftX, deltaCy, sparkRight, deltaCy);
            dc.setPenWidth(1);
            return;
        }

        var count = rates.size();
        var poly = mapSparklinePoints(rates, leftX, sparkRight, deltaCy - SPARK_HALF_HEIGHT, deltaCy + SPARK_HALF_HEIGHT);
        poly.add([sparkRight, deltaCy + SPARK_FILL_DEPTH]);
        poly.add([leftX, deltaCy + SPARK_FILL_DEPTH]);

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
