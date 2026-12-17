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
        "clockHp height must fit inside core_clock 80px height"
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
