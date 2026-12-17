import Toybox.Lang;
import Toybox.System;

class UnitFormatter {
    private var _is24Hour as Boolean = true;

    function initialize() {
        refreshFromDeviceSettings();
    }

    function refreshFromDeviceSettings() as Void {
        _is24Hour = System.getDeviceSettings().is24Hour;
    }

    function is24Hour() as Boolean {
        return _is24Hour;
    }

    function onDeviceSettingChanged(aSymbol as Symbol, aValue as Object) as Boolean {
        if (aSymbol == :is24Hour && aValue instanceof Boolean) {
            _is24Hour = aValue as Boolean;
            return true;
        }
        return false;
    }

    function formatClockHour(hour24 as Number) as String {
        if (_is24Hour) {
            return hour24.format("%02d");
        }
        var hour12 = hour24 % 12;
        if (hour12 == 0) {
            hour12 = 12;
        }
        return hour12.format("%d");
    }

    function formatClockMinute(minute as Number) as String {
        return minute.format("%02d");
    }

    function formatClockTime(hour24 as Number, minute as Number) as String {
        return formatClockHour(hour24) + ":" + formatClockMinute(minute);
    }
}
