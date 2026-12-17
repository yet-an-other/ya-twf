import Toybox.Lang;
import Toybox.Test;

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

    Test.assertMessage(!fmt.onDeviceSettingChanged(:distanceUnits, 0), "Unrelated setting returns false");
    Test.assertMessage(!fmt.onDeviceSettingChanged(:is24Hour, "invalid"), "Wrong value type returns false");
    Test.assertMessage(!fmt.is24Hour(), "Ignored updates must not alter cached flag");

    Test.assertMessage(fmt.onDeviceSettingChanged(:is24Hour, true), "Switching back to 24h returns true");
    Test.assertMessage(fmt.is24Hour(), "Cached flag should be true");
    Test.assertEqualMessage("00:05", fmt.formatClockTime(0, 5), "Formatting reflects switched 24h mode");

    return true;
}
