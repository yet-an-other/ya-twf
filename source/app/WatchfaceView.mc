import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

class WatchfaceView extends WatchUi.WatchFace {
    private var _bgRef as Graphics.BitmapReference?;
    private var _fonts as FontBank;
    private var _unitFormatter as UnitFormatter;
    private var _isAwake as Boolean = true;
    private var _displayMode as System.DisplayMode = System.DISPLAY_MODE_HIGH_POWER;

    function initialize() {
        WatchFace.initialize();
        _displayMode = System.getDisplayMode();
        _fonts = new FontBank();
        _unitFormatter = new UnitFormatter();
    }

    function onLayout(dc as Dc) as Void {
        _bgRef = WatchUi.loadResource(Rez.Drawables.BgBackdrop) as Graphics.BitmapReference;
        _fonts.load();
    }

    function onUpdate(dc as Dc) as Void {
        if (System.getDisplayMode() == System.DISPLAY_MODE_OFF) {
            return;
        }

        if (isAodMode()) {
            dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
            dc.clear();
            return;
        }

        if (_bgRef != null) {
            dc.drawBitmap(0, 0, _bgRef);
        } else {
            dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
            dc.clear();
        }

        dc.setAntiAlias(true);
        dc.setPenWidth(1);
        CoreRenderer.drawClock(dc, System.getClockTime(), _unitFormatter, _fonts);
    }

    function onEnterSleep() as Void {
        _isAwake = false;
    }

    function onExitSleep() as Void {
        _isAwake = true;
    }

    function isAodMode() as Boolean {
        return !_isAwake || _displayMode == System.DISPLAY_MODE_LOW_POWER;
    }

    function is24Hour() as Boolean {
        return _unitFormatter.is24Hour();
    }

    function onSettingsChanged() as Void {
        WatchUi.requestUpdate();
    }

    function onDeviceSettingChanged(aSymbol as Symbol, aValue as Object) as Void {
        if (_unitFormatter.onDeviceSettingChanged(aSymbol, aValue)) {
            WatchUi.requestUpdate();
        }
    }

    function onDisplayModeChanged() as Void {
        _displayMode = System.getDisplayMode();
        if (_displayMode != System.DISPLAY_MODE_OFF) {
            WatchUi.requestUpdate();
        }
    }
}
