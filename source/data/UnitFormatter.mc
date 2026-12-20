import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time.Gregorian;

enum DataState {
    DATA_FRESH,
    DATA_STALE,
    DATA_UNAVAILABLE,
    DATA_ERROR,
    DATA_UNAUTHORIZED,
    DATA_UNCONFIGURED,
}

class UnitFormatter {
    private static const MONTH_NAMES as Array<String> = [
        "JAN", "FEB", "MAR", "APR", "MAY", "JUN",
        "JUL", "AUG", "SEP", "OCT", "NOV", "DEC",
    ];
    static const WIND_UNIT_AUTO = 0;
    static const WIND_UNIT_KMH = 1;
    static const WIND_UNIT_MPH = 2;
    static const WIND_UNIT_MPS = 3;
    static const WIND_UNIT_KN = 4;

    private static const MPS_TO_KMH = 3.6f;
    private static const MPS_TO_MPH = 2.23693629f;
    private static const MPS_TO_KN = 1.94384449f;

    private var _is24Hour as Boolean = true;
    private var _temperatureUnits as System.UnitsSystem = System.UNIT_METRIC;
    private var _distanceUnits as System.UnitsSystem = System.UNIT_METRIC;
    private var _windUnit as Number = WIND_UNIT_AUTO;
    private var _firstDayOfWeek as Number = Gregorian.DAY_SUNDAY;

    function initialize() {
        refreshFromDeviceSettings();
    }

    function refreshFromDeviceSettings() as Void {
        var settings = System.getDeviceSettings();
        _is24Hour = settings.is24Hour;
        _temperatureUnits = settings.temperatureUnits;
        _distanceUnits = settings.distanceUnits;
        var parsedDow = _parseFirstDayOfWeek(settings.firstDayOfWeek);
        _firstDayOfWeek = (parsedDow != null) ? parsedDow : Gregorian.DAY_SUNDAY;
    }

    function is24Hour() as Boolean {
        return _is24Hour;
    }

    function temperatureUnits() as System.UnitsSystem {
        return _temperatureUnits;
    }

    function distanceUnits() as System.UnitsSystem {
        return _distanceUnits;
    }

    function windUnit() as Number {
        return _windUnit;
    }

    function setWindUnit(unit as Number) as Boolean {
        var resolved = (unit >= WIND_UNIT_AUTO && unit <= WIND_UNIT_KN) ? unit : WIND_UNIT_AUTO;
        if (resolved == _windUnit) {
            return false;
        }
        _windUnit = resolved;
        return true;
    }

    function firstDayOfWeek() as Number {
        return _firstDayOfWeek;
    }

    function onDeviceSettingChanged(aSymbol as Symbol, aValue as Object) as Boolean {
        if (aSymbol == :is24Hour && aValue instanceof Boolean) {
            _is24Hour = aValue as Boolean;
            return true;
        }
        if (aSymbol == :temperatureUnits) {
            var tempUnits = _parseUnitsSystem(aValue);
            if (tempUnits != null) {
                _temperatureUnits = tempUnits;
                return true;
            }
        }
        if (aSymbol == :distanceUnits) {
            var distUnits = _parseUnitsSystem(aValue);
            if (distUnits != null) {
                _distanceUnits = distUnits;
                return true;
            }
        }
        if (aSymbol == :firstDayOfWeek) {
            var dow = _parseFirstDayOfWeek(aValue);
            if (dow != null) {
                _firstDayOfWeek = dow;
                return true;
            }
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

    function formatClockSecond(second as Number) as String {
        return second.format("%02d");
    }

    function formatClockTime(hour24 as Number, minute as Number) as String {
        return formatClockHour(hour24) + ":" + formatClockMinute(minute);
    }

    function formatBatteryPercent(battery as Numeric) as String {
        var pct = Math.round(battery.toFloat()).toNumber();
        if (pct < 0) {
            pct = 0;
        } else if (pct > 100) {
            pct = 100;
        }
        return pct.format("%d") + "%";
    }

    function formatMonthShort(month as Number) as String {
        if (month < 1 || month > 12) {
            return "--";
        }
        return MONTH_NAMES[month - 1];
    }

    function formatDayOfMonth(day as Number) as String {
        if (day < 1 || day > 31) {
            return "--";
        }
        return day.format("%d");
    }

    function formatTemperature(celsius as Numeric) as String {
        return formatTemperatureValue(celsius) + formatTemperatureUnit();
    }

    function formatTemperatureUnit() as String {
        return (_temperatureUnits == System.UNIT_STATUTE) ? "°F" : "°C";
    }

    function formatTemperatureValue(celsius as Numeric) as String {
        var c = celsius.toFloat();
        var rounded = (_temperatureUnits == System.UNIT_STATUTE)
            ? Math.round((c * 9.0f) / 5.0f + 32.0f).toNumber()
            : Math.round(c).toNumber();
        return rounded.format("%d");
    }

    function formatShortTemperature(celsius as Numeric) as String {
        return formatTemperatureValue(celsius) + "°";
    }

    function formatWindSpeedValue(metersPerSec as Numeric) as String {
        var mps = metersPerSec.toFloat();
        if (!(mps >= 0.0f)) {
            mps = 0.0f;
        }
        var scaled = mps;
        switch (_resolvedWindUnit()) {
            case WIND_UNIT_KMH:
                scaled = mps * MPS_TO_KMH;
                break;
            case WIND_UNIT_MPH:
                scaled = mps * MPS_TO_MPH;
                break;
            case WIND_UNIT_KN:
                scaled = mps * MPS_TO_KN;
                break;
            default:
                break;
        }
        return Math.round(scaled).toNumber().format("%d");
    }

    function formatWindSpeedShortUnit() as String {
        switch (_resolvedWindUnit()) {
            case WIND_UNIT_MPH:
                return "mph";
            case WIND_UNIT_MPS:
                return "m/s";
            case WIND_UNIT_KN:
                return "kn";
            default:
                return "km";
        }
    }

    function formatWindSpeed(metersPerSec as Numeric) as String {
        var unit = " km/h";
        switch (_resolvedWindUnit()) {
            case WIND_UNIT_MPH:
                unit = " mph";
                break;
            case WIND_UNIT_MPS:
                unit = " m/s";
                break;
            case WIND_UNIT_KN:
                unit = " kn";
                break;
            default:
                break;
        }
        return formatWindSpeedValue(metersPerSec) + unit;
    }

    private function _resolvedWindUnit() as Number {
        if (_windUnit == WIND_UNIT_AUTO) {
            return (_distanceUnits == System.UNIT_STATUTE) ? WIND_UNIT_MPH : WIND_UNIT_KMH;
        }
        return _windUnit;
    }

    function formatPressure(hpa as Numeric) as String {
        var value = hpa.toFloat();
        if (!(value >= 0.0f)) {
            value = 0.0f;
        }
        var rounded = Math.round(value).toNumber();
        return rounded.format("%d") + " hPa";
    }

    function formatPrecipPercentValue(prob as Numeric) as String {
        var p = prob.toFloat();
        if (!(p >= 0.0f)) {
            p = 0.0f;
        } else if (p > 1.0f) {
            p = 1.0f;
        }
        return Math.round(p * 100.0f).toNumber().format("%d");
    }

    function formatPrecipProbability(prob as Numeric) as String {
        return formatPrecipPercentValue(prob) + "%";
    }

    function formatSteps(steps as Number) as String {
        if (steps <= 0) {
            return "0";
        }
        if (steps < 1000) {
            return steps.format("%d");
        }
        if (steps < 100000) {
            var thousands = steps / 1000;
            var rem = steps % 1000;
            return thousands.format("%d") + " " + rem.format("%03d");
        }
        var k = (steps + 500) / 1000;
        return k.format("%d") + "K";
    }

    function formatFxRate(rate as Numeric) as String {
        var r = rate.toFloat();
        if (!(r > 0.0f)) {
            return "--";
        }
        if (r >= 1000.0f) {
            return Math.round(r).toNumber().format("%d");
        }
        if (r >= 0.01f) {
            return r.format("%.2f");
        }
        return r.format("%.5f");
    }

    static function fxDeltaTenths(deltaPercent as Numeric) as Number {
        var d = deltaPercent.toFloat();
        if (!(d == d)) {
            return 0;
        }
        if (d > 999.9f) {
            d = 999.9f;
        } else if (d < -999.9f) {
            d = -999.9f;
        }
        return Math.round(d * 10.0f).toNumber();
    }

    function formatFxDeltaValue(deltaPercent as Numeric) as String {
        var tenths = fxDeltaTenths(deltaPercent);
        if (tenths == 0) {
            return "0.0";
        }
        var sign = (tenths > 0) ? "+" : "-";
        var absTenths = (tenths < 0) ? -tenths : tenths;
        var whole = absTenths / 10;
        var frac = absTenths % 10;
        return sign + whole.format("%d") + "." + frac.format("%d");
    }

    function formatFxDelta(deltaPercent as Numeric) as String {
        return formatFxDeltaValue(deltaPercent) + "%";
    }

    function formatFallbackToken(state as DataState) as String {
        switch (state) {
            case DATA_UNAVAILABLE:
                return "--";
            case DATA_ERROR:
                return "ERR";
            case DATA_UNCONFIGURED:
                return "CFG";
            case DATA_UNAUTHORIZED:
                return "AUTH";
            default:
                return "";
        }
    }

    private function _parseFirstDayOfWeek(aValue as Object?) as Number? {
        if (!(aValue instanceof Number)) {
            return null;
        }
        var raw = aValue as Number;
        if (raw >= Gregorian.DAY_SUNDAY && raw <= Gregorian.DAY_SATURDAY) {
            return raw;
        }
        return null;
    }

    private function _parseUnitsSystem(aValue as Object) as System.UnitsSystem? {
        if (!(aValue instanceof Number)) {
            return null;
        }
        var raw = aValue as Number;
        if (raw == System.UNIT_METRIC) {
            return System.UNIT_METRIC;
        }
        if (raw == System.UNIT_STATUTE) {
            return System.UNIT_STATUTE;
        }
        return null;
    }
}
