import Toybox.Graphics;
import Toybox.Lang;

// BufferedBitmap has no pixel readback. Record what the renderer sends to the real Dc.
(:test)
class TileDrawRecorder extends Graphics.Dc {
    private var _dc as Graphics.Dc;
    var texts as Array<String> = [];
    var textColors as Array<Number> = []; // foreground color per entry in texts
    var arcColors as Array<Number> = []; // foreground color per drawArc
    var bitmapTints as Array<Number?> = []; // tintColor per drawBitmap2 (kept out of bitmaps)
    var tintedBitmaps as Array<Graphics.BitmapType> = [];
    var circleColors as Array<Number> = [];
    var bitmaps as Array<Graphics.BitmapType> = [];
    var fills as Array<Array<Number>> = []; // [x, y, w, h, color] per fillRectangle
    var textXs as Array<Number> = []; // x per entry in texts
    var textYs as Array<Number> = []; // y per entry in texts
    var arcs as Array<Array<Number>> = []; // [r, degreeStart, degreeEnd, color] per drawArc
    var bitmapRects as Array<Array<Number>> = []; // [x, y, w, h] per entry in bitmaps
    var iconXs as Array<Number> = []; // x per drawBitmap2
    var bars as Array<Array<Number>> = []; // [x, y, w, h, color] per fillRoundedRectangle
    var lineColors as Array<Number> = []; // foreground color per drawLine
    var polygonColor as Number? = null;
    private var _fg as Number = 0;
    private var _bg as Number = 0;
    var clearColor as Number?;
    var horizontalLine as Boolean = false;
    var lastClipHeight as Number = 0;

    function initialize(dc as Graphics.Dc) {
        Dc.initialize();
        _dc = dc;
    }

    function setAntiAlias(enabled as Boolean) as Void {
        _dc.setAntiAlias(enabled);
    }

    function getFontHeight(font as Graphics.FontType) as Number {
        return _dc.getFontHeight(font);
    }

    function drawRadialText(x as Numeric, y as Numeric, font as Graphics.VectorFont, text as String,
                            justification as Graphics.TextJustification or Number, angle as Numeric,
                            radius as Numeric, direction as Graphics.RadialTextDirection) as Void {
        _dc.drawRadialText(x, y, font, text, justification, angle, radius, direction);
    }

    function setPenWidth(width as Numeric) as Void {
        _dc.setPenWidth(width);
    }

    function setClip(x as Numeric, y as Numeric, width as Numeric, height as Numeric) as Void {
        _dc.setClip(x, y, width, height);
        lastClipHeight = height.toNumber();
    }

    function clearClip() as Void {
        _dc.clearClip();
    }

    function drawLine(x1 as Numeric, y1 as Numeric, x2 as Numeric, y2 as Numeric) as Void {
        _dc.drawLine(x1, y1, x2, y2);
        lineColors.add(_fg);
        if (y1 == y2 && x1 != x2) {
            horizontalLine = true;
        }
    }

    function getTextWidthInPixels(text as String, font as Graphics.FontType) as Number {
        return _dc.getTextWidthInPixels(text, font);
    }

    function setColor(fg as Graphics.ColorType, bg as Graphics.ColorType) as Void {
        _dc.setColor(fg, bg);
        _fg = fg as Number;
        _bg = bg as Number;
    }

    function clear() as Void {
        _dc.clear();
        clearColor = _bg;
    }

    function getWidth() as Number {
        return _dc.getWidth();
    }

    function getHeight() as Number {
        return _dc.getHeight();
    }

    function fillRectangle(x as Numeric, y as Numeric, width as Numeric, height as Numeric) as Void {
        _dc.fillRectangle(x, y, width, height);
        fills.add([x.toNumber(), y.toNumber(), width.toNumber(), height.toNumber(), _fg] as Array<Number>);
    }

    function fillPolygon(points as Array) as Void {
        _dc.fillPolygon(points as Array<[Numeric, Numeric]>);
        polygonColor = _fg;
    }

    function fillCircle(x as Numeric, y as Numeric, radius as Numeric) as Void {
        _dc.fillCircle(x, y, radius);
        circleColors.add(_fg);
    }

    function fillRoundedRectangle(x as Numeric, y as Numeric, width as Numeric, height as Numeric, radius as Numeric) as Void {
        _dc.fillRoundedRectangle(x, y, width, height, radius);
        bars.add([x.toNumber(), y.toNumber(), width.toNumber(), height.toNumber(), _fg] as Array<Number>);
    }

    function hasFill(width as Number, height as Number, color as Number) as Boolean {
        for (var i = 0; i < fills.size(); i++) {
            var f = fills[i];
            if (f[2] == width && f[3] == height && f[4] == color) {
                return true;
            }
        }
        return false;
    }

    function drawText(x as Numeric, y as Numeric, font as Graphics.FontType, text as Object?,
                      justification as Graphics.TextJustification or Number) as Void {
        _dc.drawText(x, y, font, text, justification);
        if (text instanceof String) {
            texts.add(text);
            textColors.add(_fg);
            textXs.add(x.toNumber());
            textYs.add(y.toNumber());
        }
    }

    function textColor(text as String) as Number? {
        var i = texts.indexOf(text);
        return (i == -1) ? null : textColors[i];
    }

    function drawArc(x as Numeric, y as Numeric, r as Numeric, attr as Graphics.ArcDirection,
                     degreeStart as Numeric, degreeEnd as Numeric) as Void {
        _dc.drawArc(x, y, r, attr, degreeStart, degreeEnd);
        arcColors.add(_fg);
        arcs.add([r.toNumber(), degreeStart.toNumber(), degreeEnd.toNumber(), _fg] as Array<Number>);
    }

    // Last arc drawn in a color other than the given track colors (the leading edge of the progress mark).
    function lastLitArcColor(trackColors as Array<Number>) as Number? {
        for (var i = arcColors.size() - 1; i >= 0; i--) {
            if (trackColors.indexOf(arcColors[i]) == -1) {
                return arcColors[i];
            }
        }
        return null;
    }

    function drawBitmap2(x as Numeric, y as Numeric, bitmap as Graphics.BitmapType, options as {
        :bitmapX as Number, :bitmapY as Number, :bitmapWidth as Number, :bitmapHeight as Number,
        :tintColor as Graphics.ColorType, :filterMode as Graphics.FilterMode, :transform as Graphics.AffineTransform
    } or Null) as Void {
        _dc.drawBitmap2(x, y, bitmap, options);
        iconXs.add(x.toNumber());
        tintedBitmaps.add(bitmap);
        bitmapTints.add((options != null) ? (options[:tintColor] as Number?) : null);
    }

    function tintOf(bitmap as Graphics.BitmapType?) as Number? {
        var i = tintedBitmaps.indexOf(bitmap);
        return (i == -1) ? null : bitmapTints[i];
    }

    function drawBitmap(x as Numeric, y as Numeric, bitmap as Graphics.BitmapType) as Void {
        _dc.drawBitmap(x, y, bitmap);
        bitmaps.add(bitmap);
        bitmapRects.add([x.toNumber(), y.toNumber(), bitmap.getWidth(), bitmap.getHeight()] as Array<Number>);
    }

    function drawScaledBitmap(x as Numeric, y as Numeric, w as Numeric, h as Numeric, bitmap as Graphics.BitmapType) as Void {
        _dc.drawScaledBitmap(x, y, w, h, bitmap);
        bitmaps.add(bitmap);
        bitmapRects.add([x.toNumber(), y.toNumber(), w.toNumber(), h.toNumber()] as Array<Number>);
    }
}
