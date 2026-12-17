import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;

class WatchfaceView extends WatchUi.WatchFace {
    private var _bgRef as Graphics.BitmapReference?;
    private var _fonts as FontBank;
    private var _icons as IconBank;
    private var _unitFormatter as UnitFormatter;
    private var _isAwake as Boolean = true;
    private var _phoneConnected as Boolean = false;
    private var _displayMode as System.DisplayMode = System.DISPLAY_MODE_HIGH_POWER;

    function initialize() {
        WatchFace.initialize();
        _displayMode = System.getDisplayMode();
        _fonts = new FontBank();
        _icons = new IconBank();
        _unitFormatter = new UnitFormatter();
        _refreshPhoneConnected();
    }

    function onLayout(dc as Dc) as Void {
        _bgRef = WatchUi.loadResource(Rez.Drawables.BgBackdrop) as Graphics.BitmapReference;
        _fonts.load();
        _icons.loadCore();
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
        var clockTime = System.getClockTime();
        var dateInfo = Gregorian.info(Time.now(), Time.FORMAT_SHORT);
        var stats = System.getSystemStats();
        CoreRenderer.drawHighPower(
            dc,
            clockTime,
            dateInfo,
            stats.battery,
            _phoneConnected,
            _unitFormatter,
            _fonts,
            _icons
        );
    }

    function onEnterSleep() as Void {
        _isAwake = false;
    }

    function onExitSleep() as Void {
        _isAwake = true;
        _refreshPhoneConnected();
    }

    function isAodMode() as Boolean {
        return !_isAwake || _displayMode == System.DISPLAY_MODE_LOW_POWER;
    }

    function is24Hour() as Boolean {
        return _unitFormatter.is24Hour();
    }

    function isPhoneConnected() as Boolean {
        return _phoneConnected;
    }

    function onSettingsChanged() as Void {
        _refreshPhoneConnected();
        WatchUi.requestUpdate();
    }

    function onDeviceSettingChanged(aSymbol as Symbol, aValue as Object) as Void {
        var changed = false;
        if (aSymbol == :phoneConnected && aValue instanceof Boolean) {
            _phoneConnected = aValue as Boolean;
            changed = true;
        } else if (_unitFormatter.onDeviceSettingChanged(aSymbol, aValue)) {
            changed = true;
        }
        if (changed) {
            WatchUi.requestUpdate();
        }
    }

    function onDisplayModeChanged() as Void {
        _displayMode = System.getDisplayMode();
        _refreshPhoneConnected();
        if (_displayMode != System.DISPLAY_MODE_OFF) {
            WatchUi.requestUpdate();
        }
    }

    private function _refreshPhoneConnected() as Void {
        _phoneConnected = System.getDeviceSettings().phoneConnected;
    }
}
