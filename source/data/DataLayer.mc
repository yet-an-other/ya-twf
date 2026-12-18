import Toybox.ActivityMonitor;
import Toybox.Lang;

class ScalarSnapshot {
    var state as DataState = DATA_UNAVAILABLE;
    var value as Number? = null;
    var updatedAt as Number? = null;
    var lastError as Number? = null;

    function initialize() {
    }
}

class StepsSnapshot {
    var state as DataState = DATA_UNAVAILABLE;
    var steps as Number? = null;
    var stepGoal as Number? = null;
    var updatedAt as Number? = null;
    var lastError as Number? = null;

    function initialize() {
    }
}

// Foreground RAM snapshot store and tiered on-device refresh coordinator.
class DataLayer {
    static const SENSOR_HISTORY_STALE_TTL_SEC = 900; // 15 minutes
    static const REFRESH_NONE = 0;
    static const REFRESH_MINUTE = 1 << 0;
    static const REFRESH_SECOND = 1 << 1;

    var bodyBattery as ScalarSnapshot;
    var stress as ScalarSnapshot;
    var heartRate as ScalarSnapshot;
    var steps as StepsSnapshot;
    var worldClockLat as Float? = 40.7128f;
    var worldClockLon as Float? = -74.0060f;
    var worldClockCode as String = "NYC";

    private var _feedMask as Number = DataFeeds.FEED_NONE;
    private var _lastMinuteBucket as Number = -1;
    private var _lastSecondEpoch as Number = -1;
    private var _forceMinuteRefresh as Boolean = true;

    function initialize() {
        bodyBattery = new ScalarSnapshot();
        stress = new ScalarSnapshot();
        heartRate = new ScalarSnapshot();
        steps = new StepsSnapshot();
    }

    function setFeedMask(feedMask as Number) as Boolean {
        var addedFeeds = feedMask & ~_feedMask;
        _feedMask = feedMask;
        var addedOnDevice = (addedFeeds & ~DataFeeds.FEED_WC_ANY) != 0;
        if (addedOnDevice) {
            requestImmediateRefresh();
        }
        return addedOnDevice;
    }

    function setWorldClock(lat as Float?, lon as Float?, code as String) as Void {
        worldClockLat = lat;
        worldClockLon = lon;
        worldClockCode = code;
    }

    function getFeedMask() as Number {
        return _feedMask;
    }

    function requestImmediateRefresh() as Void {
        _forceMinuteRefresh = true;
        _lastSecondEpoch = -1;
    }

    function updateBodyBattery(value as Number?, sampleEpoch as Number?, nowEpoch as Number) as Void {
        _updateSensorHistorySnapshot(bodyBattery, value, sampleEpoch, nowEpoch);
    }

    function updateStress(value as Number?, sampleEpoch as Number?, nowEpoch as Number) as Void {
        _updateSensorHistorySnapshot(stress, value, sampleEpoch, nowEpoch);
    }

    function updateHeartRate(bpm as Number?, nowEpoch as Number) as Void {
        if (bpm == null || bpm <= 0 || bpm == ActivityMonitor.INVALID_HR_SAMPLE) {
            heartRate.state = DATA_UNAVAILABLE;
            heartRate.value = null;
            heartRate.updatedAt = null;
            return;
        }
        heartRate.state = DATA_FRESH;
        heartRate.value = bpm;
        heartRate.updatedAt = nowEpoch;
        heartRate.lastError = null;
    }

    function updateSteps(stepCount as Number?, stepGoal as Number?, nowEpoch as Number) as Void {
        if (stepCount == null) {
            steps.state = DATA_UNAVAILABLE;
            steps.steps = null;
            steps.stepGoal = stepGoal;
            steps.updatedAt = null;
            return;
        }
        steps.state = DATA_FRESH;
        steps.steps = stepCount;
        steps.stepGoal = stepGoal;
        steps.updatedAt = nowEpoch;
        steps.lastError = null;
    }

    function refreshFreshness(nowEpoch as Number) as Void {
        _recomputeSensorHistoryFreshness(bodyBattery, nowEpoch);
        _recomputeSensorHistoryFreshness(stress, nowEpoch);
    }

    function refreshIfNeeded(nowEpoch as Number, isAod as Boolean) as Number {
        var ran = REFRESH_NONE;
        var hasMinuteFeeds = (_feedMask & (DataFeeds.FEED_BODY_BATTERY | DataFeeds.FEED_STRESS_HISTORY)) != 0;
        var hasSecondFeeds = (_feedMask & (DataFeeds.FEED_HEART_RATE | DataFeeds.FEED_ACTIVITY_METRICS)) != 0;

        var minuteBucket = nowEpoch / 60;
        if ((_forceMinuteRefresh || minuteBucket != _lastMinuteBucket) && (hasMinuteFeeds || (isAod && hasSecondFeeds))) {
            _lastMinuteBucket = minuteBucket;
            _forceMinuteRefresh = false;
            if ((_feedMask & DataFeeds.FEED_BODY_BATTERY) != 0) {
                OnDeviceReaders.readBodyBattery(self, nowEpoch);
            }
            if ((_feedMask & DataFeeds.FEED_STRESS_HISTORY) != 0) {
                OnDeviceReaders.readStress(self, nowEpoch);
            }
            if (isAod && hasSecondFeeds) {
                _refreshHighFrequencyFeeds(nowEpoch);
            }
            refreshFreshness(nowEpoch);
            ran |= REFRESH_MINUTE;
        }

        if (!isAod && hasSecondFeeds && nowEpoch != _lastSecondEpoch) {
            _lastSecondEpoch = nowEpoch;
            _refreshHighFrequencyFeeds(nowEpoch);
            ran |= REFRESH_SECOND;
        }

        return ran;
    }

    private function _refreshHighFrequencyFeeds(nowEpoch as Number) as Void {
        if ((_feedMask & DataFeeds.FEED_HEART_RATE) != 0) {
            OnDeviceReaders.readHeartRate(self, nowEpoch);
        }
        if ((_feedMask & DataFeeds.FEED_ACTIVITY_METRICS) != 0) {
            OnDeviceReaders.readSteps(self, nowEpoch);
        }
    }

    private function _updateSensorHistorySnapshot(
        snap as ScalarSnapshot,
        value as Number?,
        sampleEpoch as Number?,
        nowEpoch as Number
    ) as Void {
        if (value == null || value < 0) {
            snap.state = DATA_UNAVAILABLE;
            snap.value = null;
            snap.updatedAt = null;
            return;
        }
        snap.value = value;
        snap.updatedAt = sampleEpoch != null ? sampleEpoch : nowEpoch;
        snap.lastError = null;
        _recomputeSensorHistoryFreshness(snap, nowEpoch);
    }

    private function _recomputeSensorHistoryFreshness(snap as ScalarSnapshot, nowEpoch as Number) as Void {
        if (snap.value == null || snap.updatedAt == null) {
            if (snap.state == DATA_FRESH || snap.state == DATA_STALE) {
                snap.state = DATA_UNAVAILABLE;
            }
            return;
        }
        var age = nowEpoch - (snap.updatedAt as Number);
        snap.state = (age > SENSOR_HISTORY_STALE_TTL_SEC) ? DATA_STALE : DATA_FRESH;
    }
}
