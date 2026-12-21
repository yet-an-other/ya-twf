import Toybox.Graphics;
import Toybox.Lang;

// BufferedBitmap has no pixel readback. Record what the renderer sends to the real Dc.
(:test)
class TileDrawRecorder extends Graphics.Dc {
    private var _dc as Graphics.Dc;
    var texts as Array<String> = [];
    var bitmaps as Array<Graphics.BitmapType> = [];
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
    }

    function drawText(x as Numeric, y as Numeric, font as Graphics.FontType, text as Object?,
                      justification as Graphics.TextJustification or Number) as Void {
        _dc.drawText(x, y, font, text, justification);
        if (text instanceof String) {
            texts.add(text);
        }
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
