import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Test;

(:test)
function testFontBankLoadsUnlockedClockHpReference(logger as Test.Logger) as Boolean {
    var fonts = new FontBank();
    Test.assertMessage(fonts.clockHp == null, "clockHp should be null before load()");

    fonts.load();
    Test.assertMessage(
        fonts.clockHp instanceof Graphics.FontReference,
        "clockHp must load as an unlocked Graphics.FontReference"
    );

    var clockFont = fonts.clockHp as Graphics.FontReference;
    var fontHeight = Graphics.getFontHeight(clockFont);
    Test.assertMessage(
        fontHeight > 0 && fontHeight <= CoreRenderer.CORE_CLOCK_H,
        "clockHp height must fit inside core_clock height"
    );

    // Verify compiled BMFont fits core_clock bounds for worst-case 12h and 24h strings.
    var samples = ["00:00", "14:08", "18:58", "20:08", "23:59", "12:59", "9:09"] as Array<String>;
    for (var i = 0; i < samples.size(); i++) {
        var fitted = Graphics.fitTextToArea(
            samples[i],
            clockFont,
            CoreRenderer.CORE_CLOCK_W,
            CoreRenderer.CORE_CLOCK_H,
            false
        );
        Test.assertEqualMessage(samples[i], fitted, "clockHp string must fit inside core_clock bounds");
    }

    return true;
}

(:test)
function testFontBankLoadsUnlockedValMdAndWeekdayVectorFont(logger as Test.Logger) as Boolean {
    var fonts = new FontBank();
    Test.assertMessage(fonts.valMd == null, "valMd should be null before load()");
    Test.assertMessage(fonts.weekdayArc == null, "weekdayArc should be null before load()");

    fonts.load();
    Test.assertMessage(
        fonts.valMd instanceof Graphics.FontReference,
        "valMd must load as an unlocked Graphics.FontReference"
    );
    Test.assertMessage(
        fonts.weekdayArc instanceof Graphics.VectorFont,
        "weekdayArc must load as a cached Graphics.VectorFont"
    );

    var valFont = fonts.valMd as Graphics.FontReference;
    var valHeight = Graphics.getFontHeight(valFont);
    Test.assertMessage(
        valHeight > 0 && valHeight <= CoreRenderer.CORE_DATE_H,
        "valMd height must fit inside core_date height"
    );

    var months = ["JAN", "MAY", "AUG", "SEP", "DEC"] as Array<String>;
    for (var i = 0; i < months.size(); i++) {
        Test.assertEqualMessage(
            months[i],
            Graphics.fitTextToArea(months[i], valFont, CoreRenderer.CORE_DATE_W, CoreRenderer.CORE_DATE_H, false),
            "Month string must fit core_date_month bounds"
        );
    }

    var days = ["1", "11", "28", "31"] as Array<String>;
    for (var i = 0; i < days.size(); i++) {
        Test.assertEqualMessage(
            days[i],
            Graphics.fitTextToArea(days[i], valFont, CoreRenderer.CORE_DATE_W, CoreRenderer.CORE_DATE_H, false),
            "Day string must fit core_date_day bounds"
        );
    }

    var seconds = ["00", "38", "58", "59"] as Array<String>;
    for (var i = 0; i < seconds.size(); i++) {
        Test.assertEqualMessage(
            seconds[i],
            Graphics.fitTextToArea(seconds[i], valFont, 48, CoreRenderer.CORE_DATE_H, false),
            "Seconds string must fit inside core_seconds_dial inner diameter"
        );
    }

    var batterySamples = ["0%", "89%", "100%"] as Array<String>;
    for (var i = 0; i < batterySamples.size(); i++) {
        Test.assertEqualMessage(
            batterySamples[i],
            Graphics.fitTextToArea(
                batterySamples[i],
                valFont,
                CoreRenderer.CORE_BATTERY_STATUS_W,
                CoreRenderer.CORE_BATTERY_STATUS_H,
                false
            ),
            "Battery percent must fit core_battery_status bounds"
        );
    }

    var compactSamples = ["--", "ERR", "CFG", "AUTH", "99 999", "-18°C"] as Array<String>;
    for (var i = 0; i < compactSamples.size(); i++) {
        Test.assertEqualMessage(
            compactSamples[i],
            Graphics.fitTextToArea(compactSamples[i], valFont, 100, CoreRenderer.CORE_DATE_H, false),
            "ValMd filter must cover fallback tokens, steps, and signed temperatures"
        );
    }

    return true;
}

(:test)
function testIconBankLoadsUnlockedBluetoothReference(logger as Test.Logger) as Boolean {
    var icons = new IconBank();
    Test.assertMessage(icons.bluetooth == null, "bluetooth icon should be null before loadCore()");

    icons.loadCore();
    Test.assertMessage(
        icons.bluetooth instanceof Graphics.BitmapReference,
        "bluetooth must load as an unlocked Graphics.BitmapReference"
    );

    var bt = icons.bluetooth as Graphics.BitmapReference;
    Test.assertEqualMessage(16, bt.getWidth(), "IcBluetooth width must be 16");
    Test.assertEqualMessage(22, bt.getHeight(), "IcBluetooth height must be 22");
    Test.assertMessage(
        bt.getWidth() <= CoreRenderer.CORE_BLUETOOTH_W && bt.getHeight() <= CoreRenderer.CORE_BLUETOOTH_H,
        "IcBluetooth must fit inside core_bluetooth bounds"
    );

    return true;
}
