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
    var bitmaps as Array<Graphics.BitmapType> = [];
    var fills as Array<Array<Number>> = []; // [x, y, w, h, color] per fillRectangle
    private var _fg as Number = 0;
    var horizontalLine as Boolean = false;

    function initialize(dc as Graphics.Dc) {
        Dc.initialize();
        _dc = dc;
    }

    function setPenWidth(width as Numeric) as Void {
        _dc.setPenWidth(width);
    }

    function drawLine(x1 as Numeric, y1 as Numeric, x2 as Numeric, y2 as Numeric) as Void {
        _dc.drawLine(x1, y1, x2, y2);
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
    }

    function fillRectangle(x as Numeric, y as Numeric, width as Numeric, height as Numeric) as Void {
        _dc.fillRectangle(x, y, width, height);
        fills.add([x.toNumber(), y.toNumber(), width.toNumber(), height.toNumber(), _fg] as Array<Number>);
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
        bitmapTints.add((options != null) ? (options[:tintColor] as Number?) : null);
    }

    function drawBitmap(x as Numeric, y as Numeric, bitmap as Graphics.BitmapType) as Void {
        _dc.drawBitmap(x, y, bitmap);
        bitmaps.add(bitmap);
    }

    function drawScaledBitmap(x as Numeric, y as Numeric, w as Numeric, h as Numeric, bitmap as Graphics.BitmapType) as Void {
        _dc.drawScaledBitmap(x, y, w, h, bitmap);
        bitmaps.add(bitmap);
    }
}
