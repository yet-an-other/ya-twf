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

    var bgRef = WatchUi.loadResource(Rez.Drawables.BgBackdrop);
    Test.assertMessage(bgRef instanceof Graphics.BitmapReference, "BgBackdrop must load as unlocked BitmapReference");
    var bgTyped = bgRef as Graphics.BitmapReference;
    Test.assertEqualMessage(454, bgTyped.getWidth(), "BgBackdrop width must be 454");
    Test.assertEqualMessage(454, bgTyped.getHeight(), "BgBackdrop height must be 454");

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

    // Default #17 bindings populate Body Battery, Stress, Heart Rate, and Steps only.
    var expectedDefaultFeeds =
        DataFeeds.FEED_BODY_BATTERY |
        DataFeeds.FEED_STRESS_HISTORY |
        DataFeeds.FEED_HEART_RATE |
        DataFeeds.FEED_ACTIVITY_METRICS;
    Test.assertEqualMessage(expectedDefaultFeeds, view.getActiveFeedMask(), "Default #17 feed mask");
    Test.assertMessage(view.getDividerFlags().showBottomBridge, "Empty bottom_dial enables bottom bridge");
    Test.assertMessage(!view.getDividerFlags().showRightDashed, "Empty right cards hide right dashed divider");
    Test.assertMessage(!view.getDividerFlags().showCenterVertical, "Empty right cards hide center vertical divider");

    // Rebinding all Slots to TILE_EMPTY drops all Data Feed demand cleanly.
    view.applyBindings([
        TILE_EMPTY, TILE_EMPTY, TILE_EMPTY, TILE_EMPTY, TILE_EMPTY,
        TILE_EMPTY, TILE_EMPTY, TILE_EMPTY, TILE_EMPTY,
    ] as Array<TileId>);
    Test.assertEqualMessage(DataFeeds.FEED_NONE, view.getActiveFeedMask(), "All-empty bindings demand zero Data Feeds");

    return true;
}
