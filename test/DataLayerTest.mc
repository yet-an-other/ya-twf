import Toybox.ActivityMonitor;
import Toybox.Lang;
import Toybox.Test;

(:test)
function testDataLayerSensorHistoryFreshnessAndStaleTtl(logger as Test.Logger) as Boolean {
    var data = new DataLayer();
    Test.assertEqualMessage(DATA_UNAVAILABLE, data.bodyBattery.state, "Body Battery starts UNAVAILABLE");
    Test.assertEqualMessage(DATA_UNAVAILABLE, data.stress.state, "Stress starts UNAVAILABLE");

    // Within 15-minute (900s) TTL stays FRESH.
    data.updateBodyBattery(85, 1000, 1000);
    Test.assertEqualMessage(DATA_FRESH, data.bodyBattery.state, "Fresh Body Battery at sample time");
    Test.assertEqualMessage(85, data.bodyBattery.value, "Body Battery value stored");
    Test.assertEqualMessage(1000, data.bodyBattery.updatedAt, "Body Battery timestamp stored");

    data.refreshFreshness(1900);
    Test.assertEqualMessage(DATA_FRESH, data.bodyBattery.state, "Body Battery at exact 900s boundary stays FRESH");

    data.refreshFreshness(1901);
    Test.assertEqualMessage(DATA_STALE, data.bodyBattery.state, "Body Battery past 900s transitions to STALE");
    Test.assertEqualMessage(85, data.bodyBattery.value, "Stale Body Battery preserves cached value");

    // Stress also uses 15-minute (900s) stale TTL and clamps/rejects negative sentinels.
    data.updateStress(24, 1000, 1901);
    Test.assertEqualMessage(DATA_STALE, data.stress.state, "Stress sample older than 900s is STALE");
    Test.assertEqualMessage(24, data.stress.value, "Stress value preserved when STALE");

    data.updateStress(24, 1500, 1900);
    Test.assertEqualMessage(DATA_FRESH, data.stress.state, "Stress sample within 900s is FRESH");

    data.updateStress(-1, 1900, 1900);
    Test.assertEqualMessage(DATA_UNAVAILABLE, data.stress.state, "Negative Stress sentinel is UNAVAILABLE");
    Test.assertMessage(data.stress.value == null, "Negative Stress sentinel clears value");

    data.updateBodyBattery(null, null, 2000);
    Test.assertEqualMessage(DATA_UNAVAILABLE, data.bodyBattery.state, "Null Body Battery is UNAVAILABLE");
    Test.assertMessage(data.bodyBattery.value == null, "Null Body Battery clears value");

    return true;
}

(:test)
function testDataLayerLiveHeartRateFallbackAndStepsSnapshots(logger as Test.Logger) as Boolean {
    var data = new DataLayer();

    // Live HR takes precedence; falls back to history when live is null/invalid; rejects INVALID_HR_SAMPLE (255) and <= 0.
    Test.assertEqualMessage(72, OnDeviceReaders.selectValidHeartRate(72, 65), "Live HR wins over history");
    Test.assertEqualMessage(65, OnDeviceReaders.selectValidHeartRate(null, 65), "Null live HR falls back to history");
    Test.assertEqualMessage(
        68,
        OnDeviceReaders.selectValidHeartRate(ActivityMonitor.INVALID_HR_SAMPLE, 68),
        "Invalid live HR sentinel falls back to history"
    );
    Test.assertEqualMessage(68, OnDeviceReaders.selectValidHeartRate(0, 68), "Zero live HR falls back to history");
    Test.assertMessage(
        OnDeviceReaders.selectValidHeartRate(null, ActivityMonitor.INVALID_HR_SAMPLE) == null,
        "Invalid history sentinel yields null"
    );
    Test.assertMessage(OnDeviceReaders.selectValidHeartRate(null, 0) == null, "Zero history HR yields null");

    data.updateHeartRate(72, 1000);
    Test.assertEqualMessage(DATA_FRESH, data.heartRate.state, "Valid HR is FRESH");
    Test.assertEqualMessage(72, data.heartRate.value, "HR value stored");

    data.updateHeartRate(ActivityMonitor.INVALID_HR_SAMPLE, 1001);
    Test.assertEqualMessage(DATA_UNAVAILABLE, data.heartRate.state, "INVALID_HR_SAMPLE becomes UNAVAILABLE");
    Test.assertMessage(data.heartRate.value == null, "INVALID_HR_SAMPLE clears value");

    data.updateSteps(10342, 10000, 1000);
    Test.assertEqualMessage(DATA_FRESH, data.steps.state, "Valid steps is FRESH");
    Test.assertEqualMessage(10342, data.steps.steps, "Steps count stored");
    Test.assertEqualMessage(10000, data.steps.stepGoal, "Step goal stored");

    data.updateSteps(null, 10000, 1001);
    Test.assertEqualMessage(DATA_UNAVAILABLE, data.steps.state, "Null steps becomes UNAVAILABLE");
    Test.assertMessage(data.steps.steps == null, "Null steps clears count");

    return true;
}

(:test)
function testDataLayerTieredRefreshCadenceHighPowerAndAod(logger as Test.Logger) as Boolean {
    var data = new DataLayer();
    data.setFeedMask(
        DataFeeds.FEED_BODY_BATTERY |
        DataFeeds.FEED_STRESS_HISTORY |
        DataFeeds.FEED_HEART_RATE |
        DataFeeds.FEED_ACTIVITY_METRICS
    );

    // First high-power tick runs both Tier 2 (minute) and Tier 3 (1 Hz).
    var ran0 = data.refreshIfNeeded(600, false);
    Test.assertEqualMessage(DataLayer.REFRESH_MINUTE | DataLayer.REFRESH_SECOND, ran0, "Initial HP tick runs both tiers");

    // Next second in same minute runs only 1 Hz tier.
    var ran1 = data.refreshIfNeeded(601, false);
    Test.assertEqualMessage(DataLayer.REFRESH_SECOND, ran1, "Same-minute HP tick runs only 1 Hz tier");

    // Same second does not duplicate work.
    var ranDup = data.refreshIfNeeded(601, false);
    Test.assertEqualMessage(DataLayer.REFRESH_NONE, ranDup, "Duplicate same-second HP tick is a no-op");

    // Crossing into next minute runs both tiers in HP.
    var ranMin = data.refreshIfNeeded(660, false);
    Test.assertEqualMessage(DataLayer.REFRESH_MINUTE | DataLayer.REFRESH_SECOND, ranMin, "New minute in HP runs both tiers");

    // In AOD, 1 Hz tier is suppressed; only minute boundary refreshes.
    var ranAodMid = data.refreshIfNeeded(661, true);
    Test.assertEqualMessage(DataLayer.REFRESH_NONE, ranAodMid, "Mid-minute AOD tick skips 1 Hz refresh");

    var ranAodMin = data.refreshIfNeeded(720, true);
    Test.assertEqualMessage(DataLayer.REFRESH_MINUTE, ranAodMin, "AOD minute boundary runs minute tier only");

    // onExitSleep() / requestImmediateRefresh() forces immediate refresh on next tick.
    data.requestImmediateRefresh();
    var ranWake = data.refreshIfNeeded(721, false);
    Test.assertEqualMessage(DataLayer.REFRESH_MINUTE | DataLayer.REFRESH_SECOND, ranWake, "Wake forces immediate refresh");

    // Adding a newly demanded feed triggers an immediate minute refresh; Empty (FEED_NONE) skips sensor work.
    data.setFeedMask(DataFeeds.FEED_NONE);
    var ranEmpty = data.refreshIfNeeded(722, false);
    Test.assertEqualMessage(DataLayer.REFRESH_NONE, ranEmpty, "FEED_NONE skips all sensor polling");

    return true;
}

(:test)
function testTileReadingResetClearsAllScratchFields(logger as Test.Logger) as Boolean {
    var reading = new TileReading();
    reading.state = DATA_FRESH;
    reading.value = "85";
    reading.label = "BB";
    reading.subValue = "BODY BAT";
    reading.iconId = Rez.Drawables.IcBodyBattery;
    reading.iconTint = 0xDCE5EE;
    reading.progress = 0.85f;
    reading.accentColor = 0x36C4DC;
    reading.arcPalette = ARC_PALETTE_BODY_BATTERY;

    reading.reset();

    Test.assertEqualMessage(DATA_UNAVAILABLE, reading.state, "reset restores DATA_UNAVAILABLE");
    Test.assertMessage(reading.value == null, "reset clears value");
    Test.assertMessage(reading.label == null, "reset clears label");
    Test.assertMessage(reading.subValue == null, "reset clears subValue");
    Test.assertMessage(reading.iconId == null, "reset clears iconId");
    Test.assertMessage(reading.iconTint == null, "reset clears iconTint");
    Test.assertMessage(reading.progress == null, "reset clears progress");
    Test.assertEqualMessage(0xFFFFFF, reading.accentColor, "reset restores default accentColor");
    Test.assertEqualMessage(ARC_PALETTE_SOLID, reading.arcPalette, "reset restores ARC_PALETTE_SOLID");

    return true;
}
