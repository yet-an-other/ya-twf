import Toybox.Lang;
import Toybox.System;
import Toybox.Test;
import Toybox.Time.Gregorian;

(:test)
function testUnitFormatter24HourClockEdgeCases(logger as Test.Logger) as Boolean {
    var fmt = new UnitFormatter();
    fmt.onDeviceSettingChanged(:is24Hour, true);

    Test.assertEqualMessage("00:00", fmt.formatClockTime(0, 0), "24h midnight");
    Test.assertEqualMessage("00:05", fmt.formatClockTime(0, 5), "24h midnight leading-zero min");
    Test.assertEqualMessage("07:08", fmt.formatClockTime(7, 8), "24h single-digit hour and min");
    Test.assertEqualMessage("12:00", fmt.formatClockTime(12, 0), "24h noon");
    Test.assertEqualMessage("14:08", fmt.formatClockTime(14, 8), "24h afternoon leading-zero min");
    Test.assertEqualMessage("23:59", fmt.formatClockTime(23, 59), "24h end of day");

    Test.assertEqualMessage("07", fmt.formatClockHour(7), "24h hour component");
    Test.assertEqualMessage("08", fmt.formatClockMinute(8), "24h minute component");

    return true;
}

(:test)
function testUnitFormatter12HourClockEdgeCases(logger as Test.Logger) as Boolean {
    var fmt = new UnitFormatter();
    var changed = fmt.onDeviceSettingChanged(:is24Hour, false);
    Test.assertMessage(changed, "onDeviceSettingChanged(:is24Hour, false) should report handled");
    Test.assertMessage(!fmt.is24Hour(), "UnitFormatter should switch to 12-hour mode");

    Test.assertEqualMessage("12:00", fmt.formatClockTime(0, 0), "12h midnight");
    Test.assertEqualMessage("12:05", fmt.formatClockTime(0, 5), "12h after midnight leading-zero min");
    Test.assertEqualMessage("1:00", fmt.formatClockTime(1, 0), "12h single-digit morning hour");
    Test.assertEqualMessage("9:09", fmt.formatClockTime(9, 9), "12h single-digit hour and min");
    Test.assertEqualMessage("10:15", fmt.formatClockTime(10, 15), "12h two-digit morning hour");
    Test.assertEqualMessage("11:59", fmt.formatClockTime(11, 59), "12h before noon");
    Test.assertEqualMessage("12:00", fmt.formatClockTime(12, 0), "12h noon");
    Test.assertEqualMessage("12:05", fmt.formatClockTime(12, 5), "12h after noon leading-zero min");
    Test.assertEqualMessage("1:05", fmt.formatClockTime(13, 5), "12h single-digit afternoon hour");
    Test.assertEqualMessage("2:08", fmt.formatClockTime(14, 8), "12h afternoon leading-zero min");
    Test.assertEqualMessage("9:00", fmt.formatClockTime(21, 0), "12h single-digit evening hour");
    Test.assertEqualMessage("10:30", fmt.formatClockTime(22, 30), "12h two-digit evening hour");
    Test.assertEqualMessage("11:59", fmt.formatClockTime(23, 59), "12h end of day");

    Test.assertEqualMessage("2", fmt.formatClockHour(14), "12h hour component");
    Test.assertEqualMessage("08", fmt.formatClockMinute(8), "12h minute component");

    return true;
}

(:test)
function testUnitFormatterDeviceSettingUpdates(logger as Test.Logger) as Boolean {
    var fmt = new UnitFormatter();
    Test.assertMessage(fmt.onDeviceSettingChanged(:is24Hour, false), "Switching to 12h returns true");
    Test.assertMessage(!fmt.is24Hour(), "Cached flag should be false");

    Test.assertMessage(
        fmt.onDeviceSettingChanged(:temperatureUnits, System.UNIT_STATUTE),
        "Switching temperatureUnits to statute returns true"
    );
    Test.assertEqualMessage(System.UNIT_STATUTE, fmt.temperatureUnits(), "Cached temperatureUnits should be statute");

    Test.assertMessage(
        fmt.onDeviceSettingChanged(:distanceUnits, System.UNIT_STATUTE),
        "Switching distanceUnits to statute returns true"
    );
    Test.assertEqualMessage(System.UNIT_STATUTE, fmt.distanceUnits(), "Cached distanceUnits should be statute");

    Test.assertMessage(
        fmt.onDeviceSettingChanged(:firstDayOfWeek, Gregorian.DAY_MONDAY),
        "Switching firstDayOfWeek to Monday returns true"
    );
    Test.assertEqualMessage(Gregorian.DAY_MONDAY, fmt.firstDayOfWeek(), "Cached firstDayOfWeek should be Monday");

    Test.assertMessage(!fmt.onDeviceSettingChanged(:weightUnits, System.UNIT_METRIC), "Unrelated setting returns false");
    Test.assertMessage(!fmt.onDeviceSettingChanged(:is24Hour, "invalid"), "Wrong value type for is24Hour returns false");
    Test.assertMessage(!fmt.onDeviceSettingChanged(:temperatureUnits, 99), "Out-of-range temperatureUnits returns false");
    Test.assertMessage(!fmt.onDeviceSettingChanged(:distanceUnits, "statute"), "Wrong type for distanceUnits returns false");
    Test.assertMessage(!fmt.onDeviceSettingChanged(:firstDayOfWeek, 0), "Out-of-range firstDayOfWeek 0 returns false");
    Test.assertMessage(!fmt.onDeviceSettingChanged(:firstDayOfWeek, 8), "Out-of-range firstDayOfWeek 8 returns false");
    Test.assertMessage(!fmt.onDeviceSettingChanged(:firstDayOfWeek, "mon"), "Wrong type for firstDayOfWeek returns false");
    Test.assertMessage(!fmt.is24Hour(), "Ignored updates must not alter cached is24Hour");
    Test.assertEqualMessage(System.UNIT_STATUTE, fmt.temperatureUnits(), "Ignored updates must not alter temperatureUnits");
    Test.assertEqualMessage(System.UNIT_STATUTE, fmt.distanceUnits(), "Ignored updates must not alter distanceUnits");
    Test.assertEqualMessage(Gregorian.DAY_MONDAY, fmt.firstDayOfWeek(), "Ignored updates must not alter firstDayOfWeek");

    Test.assertMessage(fmt.onDeviceSettingChanged(:is24Hour, true), "Switching back to 24h returns true");
    Test.assertMessage(fmt.is24Hour(), "Cached flag should be true");
    Test.assertEqualMessage("00:05", fmt.formatClockTime(0, 5), "Formatting reflects switched 24h mode");

    return true;
}

(:test)
function testUnitFormatterTemperatureConversions(logger as Test.Logger) as Boolean {
    var fmt = new UnitFormatter();
    fmt.onDeviceSettingChanged(:temperatureUnits, System.UNIT_METRIC);

    Test.assertEqualMessage("0°C", fmt.formatTemperature(0.0f), "Metric freezing point");
    Test.assertEqualMessage("0°C", fmt.formatTemperature(-0.2f), "Metric negative zero must normalize to 0°C");
    Test.assertEqualMessage("18°C", fmt.formatTemperature(18.0f), "Metric reference temperature");
    Test.assertEqualMessage("18°C", fmt.formatTemperature(18.4f), "Metric rounds down below half");
    Test.assertEqualMessage("19°C", fmt.formatTemperature(18.6f), "Metric rounds up above half");
    Test.assertEqualMessage("-18°C", fmt.formatTemperature(-18.4f), "Metric negative rounds toward zero");
    Test.assertEqualMessage("-19°C", fmt.formatTemperature(-18.6f), "Metric negative rounds away from zero");
    Test.assertEqualMessage("-40°C", fmt.formatTemperature(-40), "Metric integer input");

    fmt.onDeviceSettingChanged(:temperatureUnits, System.UNIT_STATUTE);
    Test.assertEqualMessage("32°F", fmt.formatTemperature(0.0f), "Statute freezing point");
    Test.assertEqualMessage("64°F", fmt.formatTemperature(18.0f), "Statute 18C -> 64.4F -> 64F");
    Test.assertEqualMessage("212°F", fmt.formatTemperature(100.0f), "Statute boiling point");
    Test.assertEqualMessage("-40°F", fmt.formatTemperature(-40.0f), "Statute -40 crossover");
    Test.assertEqualMessage("0°F", fmt.formatTemperature(-17.9f), "Statute negative zero normalizes to 0°F");

    return true;
}

(:test)
function testUnitFormatterWindSpeedAndPressure(logger as Test.Logger) as Boolean {
    var fmt = new UnitFormatter();
    fmt.onDeviceSettingChanged(:distanceUnits, System.UNIT_METRIC);

    Test.assertEqualMessage("0 km/h", fmt.formatWindSpeed(0.0f), "Zero wind metric");
    Test.assertEqualMessage("0 km/h", fmt.formatWindSpeed(-2.5f), "Negative wind clamps to 0 km/h");
    Test.assertEqualMessage("12 km/h", fmt.formatWindSpeed(3.333f), "Reference 3.333 m/s -> 12 km/h");
    fmt.onDeviceSettingChanged(:temperatureUnits, System.UNIT_METRIC);
    Test.assertEqualMessage("11", fmt.formatTemperatureValue(11.4f), "Metric temperature digits");
    Test.assertEqualMessage("°C", fmt.formatTemperatureUnit(), "Metric temperature unit");
    Test.assertEqualMessage("-5", fmt.formatTemperatureValue(-4.6f), "Negative metric temperature digits");
    Test.assertEqualMessage("11°", fmt.formatShortTemperature(11.4f), "Short metric temp");
    Test.assertEqualMessage("-5°", fmt.formatShortTemperature(-4.6f), "Negative short metric temp");
    fmt.onDeviceSettingChanged(:temperatureUnits, System.UNIT_STATUTE);
    Test.assertEqualMessage("52", fmt.formatTemperatureValue(11.0f), "Statute temperature digits");
    Test.assertEqualMessage("°F", fmt.formatTemperatureUnit(), "Statute temperature unit");
    Test.assertEqualMessage("52°", fmt.formatShortTemperature(11.0f), "Short statute temp");
    fmt.onDeviceSettingChanged(:temperatureUnits, System.UNIT_METRIC);

    fmt.onDeviceSettingChanged(:distanceUnits, System.UNIT_METRIC);
    Test.assertEqualMessage("12", fmt.formatWindSpeedValue(3.333f), "Metric wind value");
    Test.assertEqualMessage("km", fmt.formatWindSpeedShortUnit(), "Metric short wind unit");
    Test.assertEqualMessage("36 km/h", fmt.formatWindSpeed(10), "Integer 10 m/s -> 36 km/h");

    fmt.onDeviceSettingChanged(:distanceUnits, System.UNIT_STATUTE);
    Test.assertEqualMessage("0 mph", fmt.formatWindSpeed(0.0f), "Zero wind statute");
    Test.assertEqualMessage("0 mph", fmt.formatWindSpeed(-1.0f), "Negative wind clamps to 0 mph");
    Test.assertEqualMessage("10", fmt.formatWindSpeedValue(4.4704f), "Statute wind value");
    Test.assertEqualMessage("mph", fmt.formatWindSpeedShortUnit(), "Statute short wind unit");
    Test.assertEqualMessage("10 mph", fmt.formatWindSpeed(4.4704f), "4.4704 m/s -> 10 mph");
    Test.assertEqualMessage("22 mph", fmt.formatWindSpeed(10.0f), "10 m/s -> 22.37 mph -> 22 mph");

    // Explicit wind unit overrides (km/h, mph, m/s, kn) ignore watch distanceUnits.
    Test.assertMessage(fmt.setWindUnit(UnitFormatter.WIND_UNIT_MPS), "Switch to m/s returns true");
    Test.assertEqualMessage("0", fmt.formatWindSpeedValue(-1.0f), "Negative m/s clamps to 0");
    Test.assertEqualMessage("3", fmt.formatWindSpeedValue(3.333f), "3.333 m/s -> 3");
    Test.assertEqualMessage("m/s", fmt.formatWindSpeedShortUnit(), "m/s short unit");
    Test.assertEqualMessage("10 m/s", fmt.formatWindSpeed(10.0f), "10 m/s formatted");

    Test.assertMessage(fmt.setWindUnit(UnitFormatter.WIND_UNIT_KN), "Switch to kn returns true");
    Test.assertEqualMessage("6", fmt.formatWindSpeedValue(3.333f), "3.333 m/s -> 6.48 kn -> 6");
    Test.assertEqualMessage("kn", fmt.formatWindSpeedShortUnit(), "kn short unit");
    Test.assertEqualMessage("19 kn", fmt.formatWindSpeed(10.0f), "10 m/s -> 19.44 kn -> 19 kn");

    fmt.onDeviceSettingChanged(:distanceUnits, System.UNIT_METRIC);
    Test.assertMessage(fmt.setWindUnit(UnitFormatter.WIND_UNIT_MPH), "Explicit mph overrides metric watch");
    Test.assertEqualMessage("mph", fmt.formatWindSpeedShortUnit(), "Explicit mph short unit on metric watch");
    Test.assertEqualMessage("22 mph", fmt.formatWindSpeed(10.0f), "Explicit mph value on metric watch");

    fmt.onDeviceSettingChanged(:distanceUnits, System.UNIT_STATUTE);
    Test.assertMessage(fmt.setWindUnit(UnitFormatter.WIND_UNIT_KMH), "Explicit km/h overrides statute watch");
    Test.assertEqualMessage("km", fmt.formatWindSpeedShortUnit(), "Explicit km short unit on statute watch");
    Test.assertEqualMessage("36 km/h", fmt.formatWindSpeed(10.0f), "Explicit km/h value on statute watch");

    Test.assertMessage(fmt.setWindUnit(99), "Invalid wind unit falls back to Auto");
    Test.assertEqualMessage(UnitFormatter.WIND_UNIT_AUTO, fmt.windUnit(), "Out-of-range wind unit clamps to Auto");
    Test.assertEqualMessage("mph", fmt.formatWindSpeedShortUnit(), "Auto follows statute watch setting");

    Test.assertEqualMessage("0 hPa", fmt.formatPressure(-10.0f), "Negative pressure clamps to 0 hPa");
    Test.assertEqualMessage("1013 hPa", fmt.formatPressure(1013.25f), "Standard atmosphere hPa");
    Test.assertEqualMessage("999 hPa", fmt.formatPressure(998.6f), "Pressure rounds half up");

    Test.assertEqualMessage("0", fmt.formatPrecipPercentValue(-0.1f), "Negative precip value clamps to 0");
    Test.assertEqualMessage("20", fmt.formatPrecipPercentValue(0.20f), "Reference precip value");
    Test.assertEqualMessage("100", fmt.formatPrecipPercentValue(0.996f), "Precip value rounds to 100");
    Test.assertEqualMessage("0%", fmt.formatPrecipProbability(-0.1f), "Negative precip clamps to 0%");
    Test.assertEqualMessage("0%", fmt.formatPrecipProbability(0.0f), "Zero precip probability");
    Test.assertEqualMessage("20%", fmt.formatPrecipProbability(0.20f), "Reference 20% precip probability");
    Test.assertEqualMessage("16%", fmt.formatPrecipProbability(0.156f), "Precip probability rounds nearest percent");
    Test.assertEqualMessage("100%", fmt.formatPrecipProbability(1.0f), "Full precip probability");
    Test.assertEqualMessage("100%", fmt.formatPrecipProbability(1.25f), "Over-1.0 precip clamps to 100%");

    return true;
}

(:test)
function testUnitFormatterCompactStepsAndFallbackTokens(logger as Test.Logger) as Boolean {
    var fmt = new UnitFormatter();

    Test.assertEqualMessage("0", fmt.formatSteps(-50), "Negative steps clamp to 0");
    Test.assertEqualMessage("0", fmt.formatSteps(0), "Zero steps");
    Test.assertEqualMessage("42", fmt.formatSteps(42), "Two-digit steps");
    Test.assertEqualMessage("999", fmt.formatSteps(999), "Max ungrouped steps");
    Test.assertEqualMessage("1 000", fmt.formatSteps(1000), "First grouped thousands");
    Test.assertEqualMessage("10 342", fmt.formatSteps(10342), "Reference step count");
    Test.assertEqualMessage("99 999", fmt.formatSteps(99999), "Max-width grouped steps");
    Test.assertEqualMessage("100K", fmt.formatSteps(100000), "Six-digit steps compact to K");
    Test.assertEqualMessage("124K", fmt.formatSteps(123600), "Compact K rounds nearest thousand");

    Test.assertEqualMessage("--", fmt.formatFallbackToken(DATA_UNAVAILABLE), "UNAVAILABLE token");
    Test.assertEqualMessage("ERR", fmt.formatFallbackToken(DATA_ERROR), "ERROR token");
    Test.assertEqualMessage("CFG", fmt.formatFallbackToken(DATA_UNCONFIGURED), "UNCONFIGURED token");
    Test.assertEqualMessage("AUTH", fmt.formatFallbackToken(DATA_UNAUTHORIZED), "UNAUTHORIZED token");
    Test.assertEqualMessage("", fmt.formatFallbackToken(DATA_FRESH), "FRESH has empty fallback token");
    Test.assertEqualMessage("", fmt.formatFallbackToken(DATA_STALE), "STALE has empty fallback token");

    return true;
}

(:test)
function testUnitFormatterCoreElementHelpers(logger as Test.Logger) as Boolean {
    var fmt = new UnitFormatter();

    Test.assertEqualMessage("00", fmt.formatClockSecond(0), "Zero second padded");
    Test.assertEqualMessage("09", fmt.formatClockSecond(9), "Single-digit second padded");
    Test.assertEqualMessage("38", fmt.formatClockSecond(38), "Reference second");
    Test.assertEqualMessage("59", fmt.formatClockSecond(59), "Max second");

    Test.assertEqualMessage("0%", fmt.formatBatteryPercent(-5.0f), "Negative battery clamps to 0%");
    Test.assertEqualMessage("0%", fmt.formatBatteryPercent(0.0f), "Empty battery");
    Test.assertEqualMessage("89%", fmt.formatBatteryPercent(89.4f), "Reference battery rounds down");
    Test.assertEqualMessage("90%", fmt.formatBatteryPercent(89.6f), "Battery rounds up");
    Test.assertEqualMessage("100%", fmt.formatBatteryPercent(100.0f), "Full battery");
    Test.assertEqualMessage("100%", fmt.formatBatteryPercent(105.0f), "Over-100 battery clamps to 100%");

    Test.assertEqualMessage("JAN", fmt.formatMonthShort(1), "January");
    Test.assertEqualMessage("SEP", fmt.formatMonthShort(9), "Reference September");
    Test.assertEqualMessage("DEC", fmt.formatMonthShort(12), "December");
    Test.assertEqualMessage("--", fmt.formatMonthShort(0), "Invalid month 0");
    Test.assertEqualMessage("--", fmt.formatMonthShort(13), "Invalid month 13");

    Test.assertEqualMessage("1", fmt.formatDayOfMonth(1), "First day of month");
    Test.assertEqualMessage("11", fmt.formatDayOfMonth(11), "Reference day of month");
    Test.assertEqualMessage("31", fmt.formatDayOfMonth(31), "Max day of month");
    Test.assertEqualMessage("--", fmt.formatDayOfMonth(0), "Invalid day 0");
    Test.assertEqualMessage("--", fmt.formatDayOfMonth(32), "Invalid day 32");

    return true;
}

(:test)
function testUnitFormatterFxRateAndDeltaFormatting(logger as Test.Logger) as Boolean {
    var fmt = new UnitFormatter();

    // Spot rate formatting scales precision cleanly across FX magnitudes.
    Test.assertEqualMessage("--", fmt.formatFxRate(0.0f), "Zero FX rate formats as --");
    Test.assertEqualMessage("--", fmt.formatFxRate(-1.08f), "Negative FX rate formats as --");
    Test.assertEqualMessage("0.00648", fmt.formatFxRate(0.00648f), "Sub-0.01 rate uses 5 decimals");
    Test.assertEqualMessage("0.06", fmt.formatFxRate(0.0648f), "0.01..1000 rate uses 2 decimals");
    Test.assertEqualMessage("1.08", fmt.formatFxRate(1.08426f), "Major pair rounds to 2 decimals");
    Test.assertEqualMessage("1.09", fmt.formatFxRate(1.0888f), "Major pair 1.0888 rounds to 1.09");
    Test.assertEqualMessage("24.85", fmt.formatFxRate(24.854f), "10..1000 rate uses 2 decimals");
    Test.assertEqualMessage("154.32", fmt.formatFxRate(154.321f), "JPY pair uses 2 decimals");
    Test.assertEqualMessage("1426", fmt.formatFxRate(1425.6f), "Large >=1000 rate rounds to integer");

    // Percent delta formatting shows explicit +/- sign, never -0.0%, and exact 0.0% for zero.
    Test.assertEqualMessage("+0.8", fmt.formatFxDeltaValue(0.8f), "FX digits exclude the separately drawn percent sign");
    Test.assertEqualMessage("0.0", fmt.formatFxDeltaValue(-0.04f), "Rounded FX digits omit the minus sign");
    Test.assertEqualMessage("0.0%", fmt.formatFxDelta(0.0f), "Exact zero formats as 0.0%");
    Test.assertEqualMessage("0.0%", fmt.formatFxDelta(-0.04f), "Tiny negative avoids -0.0%");
    Test.assertEqualMessage("0.0%", fmt.formatFxDelta(0.04f), "Tiny positive rounds to 0.0%");
    Test.assertEqualMessage("-0.4%", fmt.formatFxDelta(-0.4f), "Reference -0.4% delta");
    Test.assertEqualMessage("+0.4%", fmt.formatFxDelta(0.4f), "Positive +0.4% delta");
    Test.assertEqualMessage("-9.9%", fmt.formatFxDelta(-9.9f), "Max-width fixture -9.9% delta");
    Test.assertEqualMessage("+12.3%", fmt.formatFxDelta(12.34f), "Double-digit positive delta");

    return true;
}
