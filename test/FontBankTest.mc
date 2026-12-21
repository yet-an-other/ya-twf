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
function testFontBankLoadsUnlockedClockAodReference(logger as Test.Logger) as Boolean {
    var fonts = new FontBank();
    Test.assertMessage(fonts.clockAod == null, "clockAod should be null before load()");

    fonts.load();
    Test.assertMessage(
        fonts.clockAod instanceof Graphics.FontReference,
        "clockAod must load as an unlocked Graphics.FontReference"
    );

    var aodFont = fonts.clockAod as Graphics.FontReference;
    var fontHeight = Graphics.getFontHeight(aodFont);
    Test.assertMessage(
        fontHeight > 0 && fontHeight <= CoreRenderer.CORE_CLOCK_H,
        "clockAod height must fit inside core_clock height"
    );

    var samples = ["00:00", "14:08", "18:58", "20:08", "23:59", "12:59", "9:09"] as Array<String>;
    for (var i = 0; i < samples.size(); i++) {
        var fitted = Graphics.fitTextToArea(
            samples[i],
            aodFont,
            CoreRenderer.CORE_CLOCK_W,
            CoreRenderer.CORE_CLOCK_H,
            false
        );
        Test.assertEqualMessage(samples[i], fitted, "clockAod string must fit inside core_clock bounds");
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

    var dial = fonts.timeDial as Graphics.FontReference;
    var tight = fonts.valTight as Graphics.FontReference;
    Test.assertEqualMessage("23:59", Graphics.fitTextToArea("23:59", valFont, 71, 32, false), "World time fits next to city");
    Test.assertEqualMessage("23:59", Graphics.fitTextToArea("23:59", dial, 59, 24, false), "Sun time fits inside ticks");
    Test.assertEqualMessage("99 999", Graphics.fitTextToArea("99 999", tight, 69, 24, false), "Steps fit beside progress");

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
function testFontBankLoadsUnlockedUiSmReference(logger as Test.Logger) as Boolean {
    var fonts = new FontBank();
    Test.assertMessage(fonts.uiSm == null, "uiSm should be null before load()");

    fonts.load();
    Test.assertMessage(
        fonts.uiSm instanceof Graphics.FontReference,
        "uiSm must load as an unlocked Graphics.FontReference"
    );

    var uiFont = fonts.uiSm as Graphics.FontReference;
    var uiHeight = Graphics.getFontHeight(uiFont);
    Test.assertMessage(uiHeight > 0 && uiHeight <= 22, "uiSm height must fit inside top_banner (22px)");

    Test.assertEqualMessage(
        "SAN FRANCISCO, USA",
        Graphics.fitTextToArea("SAN FRANCISCO, USA", uiFont, 238, 22, false),
        "Max-width location banner must fit top_banner"
    );
    Test.assertEqualMessage(
        "12 km/h · 20%",
        Graphics.fitTextToArea("12 km/h · 20%", uiFont, 194, 22, false),
        "Weather secondary string with middle dot must fit card_top"
    );
    Test.assertEqualMessage(
        "-18°C",
        Graphics.fitTextToArea("-18°C", uiFont, 100, 22, false),
        "Degree glyph must render in uiSm"
    );
    Test.assertEqualMessage(
        "EUR/USD 1.0888",
        Graphics.fitTextToArea("EUR/USD 1.0888", uiFont, 174, 22, false),
        "FX primary string must fit card_bottom"
    );
    Test.assertEqualMessage(
        "[a\\z]",
        Graphics.fitTextToArea("[a\\z]", uiFont, 100, 22, false),
        "Lowercase ASCII and escaped backslash must compile in uiSm"
    );

    return true;
}

(:test)
function testFontBankLoadsBannerUnicodeVectorFontWithUiSmFallback(logger as Test.Logger) as Boolean {
    var fonts = new FontBank();
    Test.assertMessage(fonts.bannerUnicode == null, "bannerUnicode should be null before load()");
    Test.assertMessage(fonts.bannerFont() == null, "bannerFont() is null before load()");

    fonts.load();
    Test.assertMessage(
        fonts.bannerUnicode instanceof Graphics.VectorFont,
        "bannerUnicode must load as a cached 16px Graphics.VectorFont"
    );
    Test.assertMessage(
        fonts.bannerFont() == fonts.bannerUnicode,
        "bannerFont() returns bannerUnicode when available"
    );

    var vecFont = fonts.bannerUnicode as Graphics.VectorFont;
    var height = Graphics.getFontHeight(vecFont);
    Test.assertMessage(height > 20 && height <= 32, "bannerUnicode height must fit inside top_banner (32px)");

    var bufRef = Graphics.createBufferedBitmap({:width => 250, :height => 30});
    var buf = bufRef.get() as Graphics.BufferedBitmap;
    var dc = buf.getDc();
    var samples = ["Vienna, Austria", "München, Deutschland", "Zürich, Schweiz", "Київ, Україна"] as Array<String>;
    for (var i = 0; i < samples.size(); i++) {
        var w = dc.getTextWidthInPixels(samples[i], vecFont);
        Test.assertMessage(w > 0, "bannerUnicode must measure localized non-ASCII city names");
    }

    // Fallback to uiSm when bannerUnicode is unavailable.
    fonts.bannerUnicode = null;
    Test.assertMessage(
        fonts.bannerFont() == fonts.uiSm,
        "bannerFont() must fall back to uiSm when bannerUnicode is null"
    );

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
    Test.assertEqualMessage(25, bt.getWidth(), "IcBluetooth width must be 25");
    Test.assertEqualMessage(35, bt.getHeight(), "IcBluetooth height must be 35");
    Test.assertMessage(
        bt.getWidth() <= CoreRenderer.CORE_BLUETOOTH_W && bt.getHeight() <= CoreRenderer.CORE_BLUETOOTH_H,
        "IcBluetooth must fit inside core_bluetooth bounds"
    );

    return true;
}

(:test)
function testIconBankSyncDeduplicatesAndDropsStaleHandles(logger as Test.Logger) as Boolean {
    var icons = new IconBank();
    icons.loadCore();
    Test.assertEqualMessage(0, icons.count(), "Slot icon bank starts empty");

    // Initial sync with duplicate resource IDs loads each once as unlocked BitmapReference.
    var initial = [
        Rez.Drawables.IcBodyBattery,
        Rez.Drawables.IcStress,
        Rez.Drawables.IcBodyBattery,
        Rez.Drawables.IcHeartRate,
    ] as Array<Lang.ResourceId>;
    icons.sync(initial);
    Test.assertEqualMessage(3, icons.count(), "Duplicate icon IDs must be deduplicated");
    Test.assertMessage(
        icons.get(Rez.Drawables.IcBodyBattery) instanceof Graphics.BitmapReference,
        "IcBodyBattery loads as unlocked BitmapReference"
    );
    Test.assertMessage(
        icons.get(Rez.Drawables.IcStress) instanceof Graphics.BitmapReference,
        "IcStress loads as unlocked BitmapReference"
    );
    Test.assertMessage(
        icons.get(Rez.Drawables.IcHeartRate) instanceof Graphics.BitmapReference,
        "IcHeartRate loads as unlocked BitmapReference"
    );
    Test.assertMessage(icons.get(Rez.Drawables.IcSteps) == null, "Unbound IcSteps is not loaded");
    Test.assertMessage(icons.bluetooth != null, "Core bluetooth icon stays loaded across sync");

    // Rebind drops stale handles (IcBodyBattery, IcStress) and loads newly bound IcSteps.
    icons.sync([Rez.Drawables.IcHeartRate, Rez.Drawables.IcSteps] as Array<Lang.ResourceId>);
    Test.assertEqualMessage(2, icons.count(), "Stale handles dropped on re-sync");
    Test.assertMessage(icons.get(Rez.Drawables.IcBodyBattery) == null, "Dropped IcBodyBattery released");
    Test.assertMessage(icons.get(Rez.Drawables.IcStress) == null, "Dropped IcStress released");
    Test.assertMessage(icons.get(Rez.Drawables.IcHeartRate) != null, "Retained IcHeartRate stays loaded");
    Test.assertMessage(
        icons.get(Rez.Drawables.IcSteps) instanceof Graphics.BitmapReference,
        "Newly bound IcSteps loaded"
    );

    // Syncing all-empty drops all Slot icons while keeping Core bluetooth icon.
    icons.sync([] as Array<Lang.ResourceId>);
    Test.assertEqualMessage(0, icons.count(), "Empty active list drops all Slot icon handles");
    Test.assertMessage(icons.bluetooth != null, "Core bluetooth icon stays loaded when all Slots are Empty");

    return true;
}
