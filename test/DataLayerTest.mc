import Toybox.ActivityMonitor;
import Toybox.Lang;
import Toybox.Position;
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
    Test.assertEqualMessage(601, data.steps.updatedAt, "Refresh steps every second while awake");

    // Same second does not duplicate work.
    var ranDup = data.refreshIfNeeded(601, false);
    Test.assertEqualMessage(DataLayer.REFRESH_NONE, ranDup, "Duplicate same-second HP tick is a no-op");

    // Crossing into next minute runs both tiers in HP.
    var ranMin = data.refreshIfNeeded(660, false);
    Test.assertEqualMessage(DataLayer.REFRESH_MINUTE | DataLayer.REFRESH_SECOND, ranMin, "New minute in HP runs both tiers");

    // Seed both readings so a skipped poll cannot look like an unavailable sensor.
    data.updateSteps(500, 8000, 660);
    data.updateHeartRate(78, 660);
    var ranAodMid = data.refreshIfNeeded(661, true);
    Test.assertEqualMessage(DataLayer.REFRESH_NONE, ranAodMid, "No mid-minute AOD refresh");
    Test.assertEqualMessage(660, data.steps.updatedAt, "AOD leaves steps alone mid-minute");
    Test.assertEqualMessage(660, data.heartRate.updatedAt, "AOD leaves heart rate alone mid-minute");

    var ranAodMin = data.refreshIfNeeded(720, true);
    Test.assertEqualMessage(DataLayer.REFRESH_MINUTE, ranAodMin, "AOD runs only the minute tier");
    Test.assertEqualMessage(720, data.steps.updatedAt, "AOD polls steps at the minute boundary");
    Test.assertMessage(data.heartRate.updatedAt == 720 || data.heartRate.state == DATA_UNAVAILABLE,
        "AOD replaces the old heart rate with a new sample or unavailable");

    // onExitSleep() / requestImmediateRefresh() forces immediate refresh on next tick.
    data.requestImmediateRefresh();
    var ranWake = data.refreshIfNeeded(721, false);
    Test.assertEqualMessage(DataLayer.REFRESH_MINUTE | DataLayer.REFRESH_SECOND, ranWake, "Wake forces immediate refresh");
    Test.assertEqualMessage(721, data.steps.updatedAt, "Wake refreshes steps immediately");

    // Empty bindings skip sensor work.
    data.setFeedMask(DataFeeds.FEED_NONE);
    var ranEmpty = data.refreshIfNeeded(722, false);
    Test.assertEqualMessage(DataLayer.REFRESH_NONE, ranEmpty, "FEED_NONE skips all sensor polling");
    Test.assertEqualMessage(721, data.steps.updatedAt, "Unbound steps are not polled");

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
    reading.isTime = true;
    reading.useUnicodeFont = true;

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
    Test.assertMessage(!reading.isTime && !reading.useUnicodeFont, "The next Tile must not inherit special fonts");

    return true;
}

(:test)
function testGpsSelectionPrefersNewestTimestampedFix(logger as Test.Logger) as Boolean {
    // Argument order: act lat/lon, weather lat/lon/epoch, position lat/lon/accuracy/epoch, stored lat/lon.
    // Vienna -> Bratislava: a newer weather position must replace an older GPS fix.
    var drive = OnDeviceReaders.selectGpsCandidate(
        null, null, 48.1486d, 17.1077d, 5000, 48.2082d, 16.3738d, Position.QUALITY_LAST_KNOWN, 1000, 45.0d, 13.0d);
    Test.assertMessage(drive != null && drive[0] == 48.1486d && drive[1] == 17.1077d, "Newer weather beats older GPS fix");

    var fix = OnDeviceReaders.selectGpsCandidate(
        null, null, 48.1486d, 17.1077d, 1000, 48.2082d, 16.3738d, Position.QUALITY_GOOD, 5000, 45.0d, 13.0d);
    Test.assertMessage(fix != null && fix[0] == 48.2082d && fix[1] == 16.3738d, "Newer GPS fix beats older weather");

    var tie = OnDeviceReaders.selectGpsCandidate(
        null, null, 48.1486d, 17.1077d, 3000, 48.2082d, 16.3738d, Position.QUALITY_USABLE, 3000, 45.0d, 13.0d);
    Test.assertMessage(tie != null && tie[0] == 48.2082d, "Equal timestamps prefer the GPS fix");

    // Activity.Info has no timestamp, so it must not shadow a timestamped position.
    var shadow = OnDeviceReaders.selectGpsCandidate(
        48.2082d, 16.3738d, 48.1486d, 17.1077d, 5000, null, null, Position.QUALITY_NOT_AVAILABLE, null, 45.0d, 13.0d);
    Test.assertMessage(shadow != null && shadow[0] == 48.1486d, "Timestamped weather beats untimed Activity.Info");

    // QUALITY_NOT_AVAILABLE disqualifies a position even when its timestamp is newer.
    var unavailable = OnDeviceReaders.selectGpsCandidate(
        null, null, 48.1486d, 17.1077d, 1000, 48.2082d, 16.3738d, Position.QUALITY_NOT_AVAILABLE, 9000, 45.0d, 13.0d);
    Test.assertMessage(unavailable != null && unavailable[0] == 48.1486d, "Unavailable Position never wins on timestamp");
    return true;
}

(:test)
function testGpsFallbackChainAndDeferredStorage(logger as Test.Logger) as Boolean {
    WcTestHelper.clearStorage();

    // Without timestamps the original order holds: Activity.Info -> Weather -> Position -> stored wc_gps -> null.
    var s1 = OnDeviceReaders.selectGpsCandidate(48.2082d, 16.3738d, 47.0d, 15.0d, null, 46.0d, 14.0d, 4, null, 45.0d, 13.0d);
    Test.assertMessage(s1 != null && s1[0] == 48.2082d && s1[1] == 16.3738d, "Untimed Activity.Info wins");

    var s2 = OnDeviceReaders.selectGpsCandidate(null, null, 47.3769d, 8.5417d, null, 46.0d, 14.0d, 4, null, 45.0d, 13.0d);
    Test.assertMessage(s2 != null && s2[0] == 47.3769d && s2[1] == 8.5417d, "Untimed Weather wins without Activity.Info");

    var s3 = OnDeviceReaders.selectGpsCandidate(null, null, null, null, null, 52.5200d, 13.4050d, 1, null, 45.0d, 13.0d);
    Test.assertMessage(s3 != null && s3[0] == 52.52d && s3[1] == 13.405d, "Use last known Position before stored GPS");

    // Position with QUALITY_NOT_AVAILABLE (0) is skipped in favor of stored wc_gps.
    var s4 = OnDeviceReaders.selectGpsCandidate(null, null, null, null, null, 0.0d, 0.0d, 0, 2000, 40.7128d, -74.0060d);
    Test.assertMessage(s4 != null && s4[0] == 40.7128d && s4[1] == -74.006d, "Unavailable Position falls back to stored GPS");

    // Some firmware reports a missing fix as exactly 0,0; no source may supply it.
    var s5 = OnDeviceReaders.selectGpsCandidate(0.0d, 0.0d, 0.0d, 0.0d, 3000, 0.0d, 0.0d, 4, 3000, 40.7128d, -74.0060d);
    Test.assertMessage(s5 != null && s5[0] == 40.7128d, "0,0 from live sources falls back to stored GPS");
    var s6 = OnDeviceReaders.selectGpsCandidate(null, null, null, null, null, null, null, 0, null, 0.0d, 0.0d);
    Test.assertMessage(s6 == null, "Stored 0,0 is not a location");

    // Cold start with zero fix returns null; out-of-range Garmin 180,180 sentinel is rejected.
    var sNone = OnDeviceReaders.selectGpsCandidate(180.0d, 180.0d, null, null, null, 95.0d, 0.0d, 4, 5000, null, null);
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
