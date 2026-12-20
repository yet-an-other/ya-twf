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

    for (var i = 0; i < 2; i++) {
        var id = (i == 0) ? Rez.Drawables.BgBackdrop : Rez.Drawables.BgBackdropSingle;
        var bgRef = WatchUi.loadResource(id);
        Test.assertMessage(bgRef instanceof Graphics.BitmapReference, "Backdrop must load as unlocked BitmapReference");
        var bgTyped = bgRef as Graphics.BitmapReference;
        Test.assertEqualMessage(454, bgTyped.getWidth(), "Backdrop width must be 454");
        Test.assertEqualMessage(454, bgTyped.getHeight(), "Backdrop height must be 454");
    }

    var iconRef = WatchUi.loadResource(Rez.Drawables.LauncherIcon);
    Test.assertMessage(iconRef instanceof Graphics.BitmapReference, "LauncherIcon must load as BitmapReference");
    var iconTyped = iconRef as Graphics.BitmapReference;
    Test.assertEqualMessage(65, iconTyped.getWidth(), "LauncherIcon width must be 65");
    Test.assertEqualMessage(65, iconTyped.getHeight(), "LauncherIcon height must be 65");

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
    Test.assertMessage(view.getDividerFlags().showBottomDialMask, "Populated bottom_dial masks the backdrop");
    Test.assertMessage(view.getDividerFlags().showCenterVertical, "Populated left+right show center vertical divider");

    // Rebinding all Slots to TILE_EMPTY drops all Data Feed demand cleanly.
    var slots = SlotLayout.createSlots();
    view.applyConfig(ConfigLoader.parse({
        "s0" => 0, "s1" => 0, "s2" => 0, "s3" => 0, "s4" => 0,
        "s5" => 0, "s6" => 0, "s7" => 0, "s8" => 0,
    } as Dictionary<String, Object?>, slots));
    Test.assertEqualMessage(DataFeeds.FEED_NONE, view.getActiveFeedMask(), "All-empty bindings demand zero Data Feeds");

    return true;
}
