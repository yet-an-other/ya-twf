import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Test;
import Toybox.WatchUi;

(:test)
function testCompiledBackdropAndLauncherResources(logger as Test.Logger) as Boolean {
    var appName = WatchUi.loadResource(Rez.Strings.AppName) as String;
    Test.assertEqualMessage("ya-twf", appName, "AppName string mismatch");

    var appVersion = WatchUi.loadResource(Rez.Strings.AppVersion) as String;
    Test.assertMessage(appVersion.length() > 0, "AppVersion must not be empty");

    // `make test` builds for one product per screen size, so that product's resource folder must win.
    var deviceName = WatchUi.loadResource(Rez.Strings.DeviceName) as String;
    Test.assertEqualMessage((Geometry.SCREEN_SIZE == 466) ? "fenix9pro51mm" : "fenix847mm", deviceName, "DeviceName is the product ID");

    var bgRef = WatchUi.loadResource(ColorSchemes.backdrop(0));
    Test.assertMessage(bgRef instanceof Graphics.BitmapReference, "Backdrop must load as unlocked BitmapReference");
    var bgTyped = bgRef as Graphics.BitmapReference;
    Test.assertEqualMessage(Geometry.SCREEN_SIZE, bgTyped.getWidth(), "Backdrop must be as wide as the screen");
    Test.assertEqualMessage(Geometry.SCREEN_SIZE, bgTyped.getHeight(), "Backdrop must be as tall as the screen");

    var aodDimRef = WatchUi.loadResource(Rez.Drawables.AodDim);
    Test.assertMessage(aodDimRef instanceof Graphics.BitmapReference, "AodDim must load as unlocked BitmapReference");
    var aodDimTyped = aodDimRef as Graphics.BitmapReference;
    Test.assertEqualMessage(4, aodDimTyped.getWidth(), "AodDim width must be 4");
    Test.assertEqualMessage(4, aodDimTyped.getHeight(), "AodDim height must be 4");

    var iconRef = WatchUi.loadResource(Rez.Drawables.LauncherIcon);
    Test.assertMessage(iconRef instanceof Graphics.BitmapReference, "LauncherIcon must load as BitmapReference");
    var iconTyped = iconRef as Graphics.BitmapReference;
    Test.assertEqualMessage(65, iconTyped.getWidth(), "LauncherIcon width must be 65");
    Test.assertEqualMessage(65, iconTyped.getHeight(), "LauncherIcon height must be 65");

    return true;
}

(:test)
function testColorSchemeSwitchOnLiveView(logger as Test.Logger) as Boolean {
    var view = new WatchfaceView();
    var buf = Graphics.createBufferedBitmap({:width => Geometry.SCREEN_SIZE, :height => Geometry.SCREEN_SIZE});
    var dc = (buf.get() as Graphics.BufferedBitmap).getDc();
    var settings = {
        "wcUrl" => WcTestHelper.OFFLINE_URL,
        "s0" => 0, "s1" => 0, "s2" => 0, "s3" => 0, "s4" => 0,
        "s5" => 0, "s6" => 0, "s7" => 0, "s8" => 0,
    } as Dictionary<String, Object?>;
    var ids = [0, 1, 0, 1, 99, -1] as Array<Number>;
    var previous = null as Graphics.BitmapType?;
    try {
        for (var i = 0; i < ids.size(); i++) {
            settings["scheme"] = ids[i];
            view.applyConfig(ConfigLoader.parse(settings, view.getSlotBindings().slots));
            if (i == 0) {
                view.onLayout(dc);
            }
            var frame = new TileDrawRecorder(dc);
            view.renderForDisplayMode(frame, System.DISPLAY_MODE_HIGH_POWER);
            var evergreen = ids[i] == 1;
            var backdrop = frame.bitmaps[0];
            Test.assertEqual(Geometry.SCREEN_SIZE, backdrop.getWidth());
            Test.assertEqual(Geometry.SCREEN_SIZE, backdrop.getHeight());
            if (i > 0 && (evergreen || ids[i - 1] == 1)) {
                Test.assertMessage(previous != backdrop, "Replace the backdrop on a Color Scheme switch");
            }
            previous = backdrop;
            Test.assert(frame.textColors.indexOf(evergreen ? 0xABB5A6 : 0x9EB5C3) != -1);
            Test.assert(frame.textColors.indexOf(evergreen ? 0x070C05 : 0x020C14) != -1);
            Test.assertEqual(evergreen ? 0xEF904B : 0xEB8418, frame.arcColors[0]);
            var sync = view.getDataLayer().lastWatchClusterSyncSucceeded();
            var tint = sync == null ? (evergreen ? 0x5F685A : 0x5A6577) : (evergreen ? 0x78E7B6 : 0x18B8FF);
            Test.assertEqual(sync == false ? 0xF04444 : tint, frame.bitmapTints[0]);
        }
    } finally {
        ColorSchemes.apply(0);
    }
    return true;
}

(:test)
function testAllSchemesKeepStepsAndWindUnit(logger as Test.Logger) as Boolean {
    var view = new WatchfaceView();
    var buf = Graphics.createBufferedBitmap({:width => Geometry.SCREEN_SIZE, :height => Geometry.SCREEN_SIZE});
    var dc = (buf.get() as Graphics.BufferedBitmap).getDc();
    var settings = {
        "wcUrl" => WcTestHelper.OFFLINE_URL, "wUnit" => UnitFormatter.WIND_UNIT_KN,
        "s0" => 0, "s1" => 0, "s2" => TILE_STEPS, "s3" => 0, "s4" => 0,
        "s5" => 0, "s6" => 0, "s7" => 0, "s8" => 0,
    } as Dictionary<String, Object?>;
    var minutes = [0xFFA618, 0xEEBC43, 0xF0A388, 0x44DBA4, 0xFE6CB2, 0xFE6749, 0x56D1C8, 0x5FC4F8];
    var tracks = [0x263544, 0x2E362A, 0x412E2D, 0x2B3444, 0x363042, 0x313338, 0x3E3022, 0x26363F];
    var previous = null as Graphics.BitmapType?;
    try {
        view.onLayout(dc);
        for (var i = 0; i <= minutes.size(); i++) {
            var id = i % minutes.size();
            settings["scheme"] = id;
            view.applyConfig(ConfigLoader.parse(settings, view.getSlotBindings().slots));
            Test.assertEqual(TILE_STEPS, view.getSlotBindings().tiles[SlotLayout.SLOT_GAUGE_LEFT]);
            Test.assertEqual(UnitFormatter.WIND_UNIT_KN, view.getUnitFormatter().windUnit());

            var frame = new TileDrawRecorder(dc);
            view.renderForDisplayMode(frame, System.DISPLAY_MODE_HIGH_POWER);
            var backdrop = frame.bitmaps[0];
            Test.assert(previous != backdrop);
            Test.assertEqual(Geometry.SCREEN_SIZE, backdrop.getWidth());
            Test.assertEqual(Geometry.SCREEN_SIZE, backdrop.getHeight());
            previous = backdrop;
            Test.assertMessage(frame.arcColors.indexOf(tracks[id]) != -1, "Steps track in scheme " + id);

            frame = new TileDrawRecorder(dc);
            view.renderForDisplayMode(frame, System.DISPLAY_MODE_LOW_POWER);
            Test.assertEqual(minutes[id], frame.textColors[1]);
            Test.assertMessage(frame.arcColors.indexOf(tracks[id]) != -1, "Always-On Steps track in scheme " + id);
        }
    } finally {
        ColorSchemes.apply(0);
    }
    return true;
}

(:test)
function testEvergreenAlwaysOnFromFirstLayout(logger as Test.Logger) as Boolean {
    var view = new WatchfaceView();
    var buf = Graphics.createBufferedBitmap({:width => Geometry.SCREEN_SIZE, :height => Geometry.SCREEN_SIZE});
    var dc = (buf.get() as Graphics.BufferedBitmap).getDc();
    var settings = {
        "scheme" => "1", "wcUrl" => WcTestHelper.OFFLINE_URL,
        "s0" => 0, "s1" => 0, "s2" => 0, "s3" => 0, "s4" => 0,
        "s5" => 0, "s6" => 0, "s7" => 0, "s8" => 0,
    } as Dictionary<String, Object?>;
    try {
        view.applyConfig(ConfigLoader.parse(settings, view.getSlotBindings().slots));
        view.onLayout(dc);
        var frame = new TileDrawRecorder(dc);
        view.renderForDisplayMode(frame, System.DISPLAY_MODE_LOW_POWER);
        Test.assertEqual(Graphics.COLOR_BLACK, frame.clearColor);
        Test.assertEqualMessage(0xEEBC43, frame.textColors[1], "Solid minutes follow the battery percentage");
        Test.assertEqualMessage(1, frame.bitmaps.size(), "Only the dimming overlay is drawn");
        Test.assertEqual(4, frame.bitmaps[0].getWidth());
        Test.assertEqual(Geometry.SCREEN_SIZE, frame.bitmapRects[0][2]);
        Test.assertEqual(Geometry.SCREEN_SIZE, frame.bitmapRects[0][3]);
    } finally {
        ColorSchemes.apply(0);
    }
    return true;
}

(:test)
function testSplitBackdropSurvivesEmptySlots(logger as Test.Logger) as Boolean {
    var view = new WatchfaceView();
    var buf = Graphics.createBufferedBitmap({:width => Geometry.SCREEN_SIZE, :height => Geometry.SCREEN_SIZE});
    var dc = (buf.get() as Graphics.BufferedBitmap).getDc();
    view.onLayout(dc);

    var settings = {
        "wcUrl" => WcTestHelper.OFFLINE_URL,
        "s0" => 0, "s1" => 0, "s2" => 0, "s3" => 0, "s4" => TILE_HEART_RATE,
        "s5" => 0, "s6" => TILE_STEPS, "s7" => 0, "s8" => 0,
    } as Dictionary<String, Object?>;
    var slots = view.getSlotBindings().slots;
    view.applyConfig(ConfigLoader.parse(settings, slots));
    var frame = new TileDrawRecorder(dc);
    view.renderForDisplayMode(frame, System.DISPLAY_MODE_HIGH_POWER);
    var backdrop = frame.bitmaps[0];

    // Empty the right panel, then both. Neither change should replace the backdrop.
    var keys = ["s4", "s6"] as Array<String>;
    for (var i = 0; i < keys.size(); i++) {
        var key = keys[i];
        settings[key] = TILE_EMPTY;
        view.applyConfig(ConfigLoader.parse(settings, slots));
        frame = new TileDrawRecorder(dc);
        view.renderForDisplayMode(frame, System.DISPLAY_MODE_HIGH_POWER);
        Test.assertMessage(frame.bitmaps[0] == backdrop, "Keep the split backdrop after clearing " + key);
    }
    return true;
}

(:test)
function testAppBackgroundSafeForwardingAndInitialView(logger as Test.Logger) as Boolean {
    var app = new YaTwfApp();

    // Background process never calls getInitialView(); forwarding must be a safe no-op.
    app.onSettingsChanged();
    app.onDisplayModeChanged();
    app.onDeviceSettingChanged(:is24Hour, false);
    app.onDeviceSettingChanged(:phoneConnected, false);
    app.onDeviceSettingChanged(:temperatureUnits, System.UNIT_STATUTE);
    app.onDeviceSettingChanged(:distanceUnits, System.UNIT_STATUTE);

    var initial = app.getInitialView();
    Test.assertEqualMessage(1, initial.size(), "getInitialView must return a single View");
    Test.assertMessage(initial[0] instanceof WatchfaceView, "initial view must be WatchfaceView");

    var view = initial[0] as WatchfaceView;

    // Once foreground view exists, forwarding must succeed cleanly and update cached preferences/status.
    app.onSettingsChanged();
    app.onDisplayModeChanged();
    app.onDeviceSettingChanged(:is24Hour, false);
    Test.assertMessage(!view.is24Hour(), "Forwarded :is24Hour=false must update cached view preference");
    app.onDeviceSettingChanged(:is24Hour, true);
    Test.assertMessage(view.is24Hour(), "Forwarded :is24Hour=true must update cached view preference");
    app.onDeviceSettingChanged(:phoneConnected, false);
    Test.assertMessage(!view.isPhoneConnected(), "Forwarded :phoneConnected=false must update cached view status");
    app.onDeviceSettingChanged(:phoneConnected, true);
    Test.assertMessage(view.isPhoneConnected(), "Forwarded :phoneConnected=true must update cached view status");

    return true;
}

(:test)
function testWatchfaceViewSleepTransitions(logger as Test.Logger) as Boolean {
    var view = new WatchfaceView();

    view.onExitSleep();
    Test.assertMessage(!view.isAodMode(), "View should be in high-power mode after onExitSleep");

    view.onEnterSleep();
    Test.assertMessage(view.isAodMode(), "View should be in AOD mode after onEnterSleep");

    view.onExitSleep();
    Test.assertMessage(!view.isAodMode(), "View should return to high-power mode after onExitSleep");

    // Default compiled properties populate all 9 reference Slots (s0..s8 = 1..9).
    var expectedDefaultFeeds =
        DataFeeds.FEED_WC_LOCATION |
        DataFeeds.FEED_WORLD_CLOCK |
        DataFeeds.FEED_BODY_BATTERY |
        DataFeeds.FEED_STRESS_HISTORY |
        DataFeeds.FEED_WC_WEATHER |
        DataFeeds.FEED_DEVICE_WEATHER |
        DataFeeds.FEED_HEART_RATE |
        DataFeeds.FEED_ACTIVITY_METRICS |
        DataFeeds.FEED_WC_FX |
        DataFeeds.FEED_SUN_EVENTS;
    Test.assertEqualMessage(expectedDefaultFeeds, view.getActiveFeedMask(), "Default 9-Slot feed mask");
    Test.assertMessage(view.getSlotBindings().showBottomDialMask, "Populated bottom_dial masks the backdrop");

    // Rebinding all Slots to TILE_EMPTY drops all Data Feed demand cleanly.
    var slots = SlotLayout.createSlots();
    view.applyConfig(ConfigLoader.parse({
        "s0" => 0, "s1" => 0, "s2" => 0, "s3" => 0, "s4" => 0,
        "s5" => 0, "s6" => 0, "s7" => 0, "s8" => 0,
    } as Dictionary<String, Object?>, slots));
    Test.assertEqualMessage(DataFeeds.FEED_NONE, view.getActiveFeedMask(), "All-empty bindings demand zero Data Feeds");

    return true;
}

(:test)
function testWatchfaceViewDisplayModeStateMachineAndOffEarlyReturn(logger as Test.Logger) as Boolean {
    // isAod = (!isAwake || displayMode == DISPLAY_MODE_LOW_POWER).
    Test.assertMessage(
        !WatchfaceView.computeIsAod(true, System.DISPLAY_MODE_HIGH_POWER),
        "Awake + HIGH_POWER is not AOD"
    );
    Test.assertMessage(
        WatchfaceView.computeIsAod(false, System.DISPLAY_MODE_HIGH_POWER),
        "Asleep + HIGH_POWER is AOD"
    );
    Test.assertMessage(
        WatchfaceView.computeIsAod(true, System.DISPLAY_MODE_LOW_POWER),
        "Awake + LOW_POWER is AOD"
    );
    Test.assertMessage(
        WatchfaceView.computeIsAod(false, System.DISPLAY_MODE_LOW_POWER),
        "Asleep + LOW_POWER is AOD"
    );

    var view = new WatchfaceView();
    var bufRef = Graphics.createBufferedBitmap({:width => Geometry.SCREEN_SIZE, :height => Geometry.SCREEN_SIZE});
    var dc = (bufRef.get() as Graphics.BufferedBitmap).getDc();
    view.onLayout(dc);

    // Manual DND never forces AOD or blanks rendering.
    view.onExitSleep();
    view.onDeviceSettingChanged(:doNotDisturb, true);
    Test.assertMessage(!view.isAodMode(), "Manual DND must not force AOD while awake in HIGH_POWER");

    // DISPLAY_MODE_OFF returns immediately before refreshing DataLayer or drawing.
    var data = view.getDataLayer();
    data.heartRate.updatedAt = null;
    data.steps.updatedAt = null;
    data.requestImmediateRefresh();
    view.renderForDisplayMode(dc, System.DISPLAY_MODE_OFF);
    Test.assertMessage(
        data.heartRate.updatedAt == null && data.steps.updatedAt == null,
        "DISPLAY_MODE_OFF must return immediately before DataLayer refresh"
    );

    // Transition HIGH_POWER -> LOW_POWER -> OFF -> LOW_POWER -> HIGH_POWER cleanly renders both modes.
    view.renderForDisplayMode(dc, System.DISPLAY_MODE_HIGH_POWER);
    view.onEnterSleep();
    view.renderForDisplayMode(dc, System.DISPLAY_MODE_LOW_POWER);
    view.renderForDisplayMode(dc, System.DISPLAY_MODE_OFF);
    view.renderForDisplayMode(dc, System.DISPLAY_MODE_LOW_POWER);
    view.onExitSleep();
    view.renderForDisplayMode(dc, System.DISPLAY_MODE_HIGH_POWER);

    // Empty bottom_dial in AOD skips the opaque #000000 masking disc cleanly.
    var slots = SlotLayout.createSlots();
    view.applyConfig(ConfigLoader.parse({"s8" => TILE_EMPTY} as Dictionary<String, Object?>, slots));
    view.onEnterSleep();
    view.renderForDisplayMode(dc, System.DISPLAY_MODE_LOW_POWER);

    return true;
}
