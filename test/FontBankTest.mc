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

(:test)
function testCoreRendererLerpColorEndpointsAndMidpoint(logger as Test.Logger) as Boolean {
    Test.assertEqualMessage(
        0xFFFFFF,
        CoreRenderer.lerpColor(0xFFFFFF, 0x969EA8, 0, 74),
        "step 0 must return top color"
    );
    Test.assertEqualMessage(
        0x969EA8,
        CoreRenderer.lerpColor(0xFFFFFF, 0x969EA8, 74, 74),
        "step == maxStep must return bottom color"
    );
    Test.assertEqualMessage(
        0xFFFFFF,
        CoreRenderer.lerpColor(0xFFFFFF, 0x969EA8, -5, 74),
        "negative step must clamp to top color"
    );
    Test.assertEqualMessage(
        0x969EA8,
        CoreRenderer.lerpColor(0xFFFFFF, 0x969EA8, 99, 74),
        "step above maxStep must clamp to bottom color"
    );
    Test.assertEqualMessage(
        0x804020,
        CoreRenderer.lerpColor(0xFF8040, 0x010000, 1, 2),
        "midpoint must interpolate R, G, and B channels independently"
    );
    Test.assertEqualMessage(
        0xFFA618,
        CoreRenderer.lerpColor(0xFFA618, 0xD84802, 1, 0),
        "zero maxStep must guard divide-by-zero and return top color"
    );

    return true;
}
