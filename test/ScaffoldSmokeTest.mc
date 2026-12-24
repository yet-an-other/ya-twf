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

function schemeSettings() as Dictionary<String, Object?> {
    return {
        "wcUrl" => WcTestHelper.OFFLINE_URL, "wUnit" => UnitFormatter.WIND_UNIT_KN,
        "s0" => 0, "s1" => 0, "s2" => 0, "s3" => 0, "s4" => 0,
        "s5" => 0, "s6" => 0, "s7" => 0, "s8" => 0,
    } as Dictionary<String, Object?>;
}

(:test)
function testColorSchemeSwitchOnLiveView(logger as Test.Logger) as Boolean {
    var view = new WatchfaceView();
    var buf = Graphics.createBufferedBitmap({:width => Geometry.SCREEN_SIZE, :height => Geometry.SCREEN_SIZE});
    var dc = (buf.get() as Graphics.BufferedBitmap).getDc();
    var settings = schemeSettings();
    settings["s2"] = TILE_STEPS;
    var ids = activeSchemeIds();
    var other = ids[ids.size() - 1];
    var missing = 1;
    while (ids.indexOf(missing) != -1) {
        missing++;
    }
    ids.addAll([0, other, missing, other, -1] as Array<Number>);
    var previous = null as Graphics.BitmapType?;
    var previousId = 0;
    try {
        for (var i = 0; i < ids.size(); i++) {
            var id = ids[i];
            settings["scheme"] = id;
            view.applyConfig(ConfigLoader.parse(settings, view.getSlotBindings().slots));
            if (i == 0) {
                view.onLayout(dc);
            }
            Test.assertEqual(TILE_STEPS, view.getSlotBindings().tiles[SlotLayout.SLOT_GAUGE_LEFT]);
            Test.assertEqual(UnitFormatter.WIND_UNIT_KN, view.getUnitFormatter().windUnit());

            var frame = new TileDrawRecorder(dc);
            view.renderForDisplayMode(frame, System.DISPLAY_MODE_HIGH_POWER);
            var backdrop = frame.bitmaps[0];
            Test.assertEqual(Geometry.SCREEN_SIZE, backdrop.getWidth());
            Test.assertEqual(Geometry.SCREEN_SIZE, backdrop.getHeight());
            var expected = (id == missing || id == -1) ? 0 : id;
            if (expected != previousId) {
                Test.assertMessage(previous != backdrop, "Replace the backdrop on a Color Scheme switch");
            }
            previous = backdrop;
            previousId = expected;

            var aod = new TileDrawRecorder(dc);
            view.renderForDisplayMode(aod, System.DISPLAY_MODE_LOW_POWER);
            // Resolve expectations only after both draws, so a missed settings reload fails.
            ColorSchemes.apply(expected);
            Test.assertEqual(ColorSchemes.backdrop(expected), ColorSchemes.backdrop(id));
            Test.assert(frame.textColors.indexOf(Colors.dateText) != -1);
            Test.assert(frame.textColors.indexOf(Colors.clockShadowOuter) != -1);
            Test.assertEqual(Colors.batteryLow, frame.arcColors[0]);
            var sync = view.getDataLayer().lastWatchClusterSyncSucceeded();
            var tint = sync == null ? Colors.connectionUnknown : (sync ? Colors.connectionSynced : Colors.connectionFailed);
            Test.assertEqual(tint, frame.bitmapTints[0]);
            Test.assertMessage(frame.arcColors.indexOf(Colors.gaugeTrack) != -1, "Steps track in scheme " + id);
            Test.assertEqual(Colors.clockMinutesAlwaysOn, aod.textColors[1]);
            Test.assertMessage(aod.arcColors.indexOf(Colors.gaugeTrack) != -1, "Always-On Steps track in scheme " + id);
        }
    } finally {
        ColorSchemes.apply(0);
    }
    return true;
}

(:test)
function testSchemeAlwaysOnFromFirstLayout(logger as Test.Logger) as Boolean {
    var view = new WatchfaceView();
    var buf = Graphics.createBufferedBitmap({:width => Geometry.SCREEN_SIZE, :height => Geometry.SCREEN_SIZE});
    var dc = (buf.get() as Graphics.BufferedBitmap).getDc();
    var settings = schemeSettings();
    var ids = activeSchemeIds();
    var id = ids[ids.size() - 1];
    settings["scheme"] = id.toString();
    try {
        view.applyConfig(ConfigLoader.parse(settings, view.getSlotBindings().slots));
        view.onLayout(dc);
        var frame = new TileDrawRecorder(dc);
        view.renderForDisplayMode(frame, System.DISPLAY_MODE_LOW_POWER);
        ColorSchemes.apply(id);
        Test.assertEqual(Graphics.COLOR_BLACK, frame.clearColor);
        Test.assertEqualMessage(Colors.clockMinutesAlwaysOn, frame.textColors[1], "Solid minutes follow the battery percentage");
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

    var settings = schemeSettings();
    settings["s4"] = TILE_HEART_RATE;
    settings["s6"] = TILE_STEPS;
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
