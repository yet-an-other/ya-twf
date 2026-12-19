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
    reading.dialArcStart = 0.25f;
    reading.dialArcEnd = 0.75f;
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
    Test.assertMessage(reading.dialArcStart == null, "reset clears dialArcStart");
    Test.assertMessage(reading.dialArcEnd == null, "reset clears dialArcEnd");
    Test.assertEqualMessage(0xFFFFFF, reading.accentColor, "reset restores default accentColor");
    Test.assertEqualMessage(ARC_PALETTE_SOLID, reading.arcPalette, "reset restores ARC_PALETTE_SOLID");

    return true;
}

(:test)
function testGpsFourStepFallbackChainAndLocationDriftStaleness(logger as Test.Logger) as Boolean {
    WcTestHelper.clearStorage();

    // 4-step precedence: Activity.Info -> Weather -> Position (when accuracy != NOT_AVAILABLE) -> stored wc_gps -> null.
    var s1 = OnDeviceReaders.selectGpsCandidate(48.2082d, 16.3738d, 47.0d, 15.0d, 46.0d, 14.0d, 4, 45.0d, 13.0d);
    Test.assertMessage(s1 != null, "Step 1 Activity.Info selected");
    Test.assertEqualMessage("48.208", (s1 as [Double, Double])[0].format("%.3f"), "Step 1 lat wins");

    var s2 = OnDeviceReaders.selectGpsCandidate(null, null, 47.3769d, 8.5417d, 46.0d, 14.0d, 4, 45.0d, 13.0d);
    Test.assertMessage(s2 != null, "Step 2 Weather selected");
    Test.assertEqualMessage("47.377", (s2 as [Double, Double])[0].format("%.3f"), "Step 2 lat wins");

    var s3 = OnDeviceReaders.selectGpsCandidate(null, null, null, null, 52.5200d, 13.4050d, 1, 45.0d, 13.0d);
    Test.assertMessage(s3 != null, "Step 3 Position with LAST_KNOWN selected");
    Test.assertEqualMessage("52.520", (s3 as [Double, Double])[0].format("%.3f"), "Step 3 lat wins");

    // Position with QUALITY_NOT_AVAILABLE (0) is skipped in favor of Step 4 stored wc_gps.
    var s4 = OnDeviceReaders.selectGpsCandidate(null, null, null, null, 0.0d, 0.0d, 0, 40.7128d, -74.0060d);
    Test.assertMessage(s4 != null, "Step 4 stored wc_gps selected when Position accuracy is NOT_AVAILABLE");
    Test.assertEqualMessage("40.713", (s4 as [Double, Double])[0].format("%.3f"), "Step 4 lat wins");

    // Cold start with zero fix returns null; out-of-range Garmin 180,180 sentinel is rejected.
    var sNone = OnDeviceReaders.selectGpsCandidate(180.0d, 180.0d, null, null, 95.0d, 0.0d, 4, null, null);
    Test.assertMessage(sNone == null, "Cold start with invalid/missing GPS returns null");

    // DataLayer.updateGpsInRam updates RAM & marks dirty without touching Storage (ADR-0006 onUpdate ban);
    // flushPendingGps persists wc_gps outside onUpdate(dc).
    var data = new DataLayer();
    Test.assertMessage(data.updateGpsInRam(48.2082d, 16.3738d, 1000), "RAM GPS update detects change");
    Test.assertMessage(data.hasPendingGpsWrite(), "RAM GPS update marks dirty");
    Test.assertMessage(WatchClusterStore.readGps() == null, "updateGpsInRam must NOT touch Application.Storage");
    Test.assertMessage(data.flushPendingGps(1000), "flushPendingGps persists wc_gps outside onUpdate");
    Test.assertMessage(!data.hasPendingGpsWrite(), "flushPendingGps clears dirty flag");

    Test.assertMessage(!data.updateGps(48.2084d, 16.3736d, 1100), "Sub-milli-deg jitter skips wc_gps write");
    var stored = WatchClusterStore.readGps() as Dictionary<String, Object?>;
    Test.assertEqualMessage(1000, stored["ts"], "Skipped write keeps original wc_gps timestamp");
    Test.assertMessage(data.updateGps(48.2090d, 16.3738d, 1200), "Changed rounded fix rewrites wc_gps");

    WcTestHelper.clearStorage();
    return true;
}
