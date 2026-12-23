import Toybox.ActivityMonitor;
import Toybox.Background;
import Toybox.Lang;
import Toybox.Time;
import Toybox.Time.Gregorian;

enum ScheduleActionKind {
    SCHED_NONE = 0,
    SCHED_DELETE = 1,
    SCHED_PERIODIC_DURATION = 2,
    SCHED_ONE_SHOT_MOMENT = 3,
}

enum ScheduleTrigger {
    SCHED_TRIGGER_STARTUP = 0,
    SCHED_TRIGGER_SETTINGS = 1,
    SCHED_TRIGGER_BG_DATA = 2,
    SCHED_TRIGGER_POST_DND = 3,
}

class ScheduleAction {
    var kind as ScheduleActionKind;
    var valueSec as Number;

    function initialize(kind as ScheduleActionKind, valueSec as Number) {
        self.kind = kind;
        self.valueSec = valueSec;
    }
}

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

class LocationSnapshot {
    var state as DataState = DATA_UNAVAILABLE;
    var cityName as String? = null;
    var countryCode as String? = null;
    var updatedAt as Number? = null;
    var locLat as Double? = null;
    var locLon as Double? = null;
    var lastError as Number? = null;

    function initialize() {
    }
}

class WorldClockSnapshot {
    var state as DataState = DATA_UNAVAILABLE;
    var hour as Number? = null;
    var minute as Number? = null;
    var code as String = "NYC";
    var updatedAt as Number? = null;

    function initialize() {
    }
}

enum WeatherSource {
    WEATHER_SOURCE_NONE = 0,
    WEATHER_SOURCE_WATCHCLUSTER = 1,
    WEATHER_SOURCE_GARMIN = 2,
}

class WeatherSnapshot {
    var state as DataState = DATA_UNAVAILABLE;
    var source as WeatherSource = WEATHER_SOURCE_NONE;
    var weatherProvider as String? = null;
    var icon as String? = null;
    var temperatureC as Float? = null;
    var lowTempC as Float? = null;
    var highTempC as Float? = null;
    var windSpeedMps as Float? = null;
    var humidity as Float? = null;
    var precipProbability as Float? = null;
    var pressureHpa as Float? = null;
    var updatedAt as Number? = null;
    var lastError as Number? = null;

    function initialize() {
    }

    function clear() as Void {
        source = WEATHER_SOURCE_NONE;
        weatherProvider = null;
        icon = null;
        temperatureC = null;
        lowTempC = null;
        highTempC = null;
        windSpeedMps = null;
        humidity = null;
        precipProbability = null;
        pressureHpa = null;
        updatedAt = null;
        lastError = null;
    }

    function copyFrom(other as WeatherSnapshot, newState as DataState, newSource as WeatherSource) as Void {
        state = newState;
        source = newSource;
        weatherProvider = other.weatherProvider;
        icon = other.icon;
        temperatureC = other.temperatureC;
        lowTempC = other.lowTempC;
        highTempC = other.highTempC;
        windSpeedMps = other.windSpeedMps;
        humidity = other.humidity;
        precipProbability = other.precipProbability;
        pressureHpa = other.pressureHpa;
        updatedAt = other.updatedAt;
        lastError = other.lastError;
    }
}

class SunEventSnapshot {
    var state as DataState = DATA_UNAVAILABLE;
    var nextEventEpoch as Number? = null;
    var nextHour as Number? = null;
    var nextMinute as Number? = null;
    var isNextSunrise as Boolean = true;
    var progress as Float? = null;
    var dayStartFrac as Float? = null;
    var dayEndFrac as Float? = null;
    var updatedAt as Number? = null;

    function initialize() {
    }
}

class FxSnapshot {
    var state as DataState = DATA_UNAVAILABLE;
    var pair as String = "";
    var validPair as Boolean = false;
    var rate as Float? = null;
    var historyRates as Array<Float>;
    var deltaPercent as Float? = null;
    var updatedAt as Number? = null;
    var lastError as Number? = null;

    function initialize() {
        historyRates = [] as Array<Float>;
    }

    function fallbackLabel() as String {
        return (validPair && pair.length() > 0) ? pair : "FX";
    }

    function clearData() as Void {
        rate = null;
        historyRates = [] as Array<Float>;
        deltaPercent = null;
        updatedAt = null;
    }
}

// Foreground RAM snapshot store, tiered refresh coordinator, and WatchCluster temporal scheduler.
class DataLayer {
    static const SENSOR_HISTORY_STALE_TTL_SEC = 900; // 15 minutes
    static const WC_WEATHER_STALE_TTL_SEC = 3600; // 60 minutes
    static const WC_FX_STALE_TTL_SEC = 10800; // 3 hours
    static const WC_LOCATION_STALE_TTL_SEC = 86400; // 24 hours
    static const DAILY_WEATHER_RANGE_TTL_SEC = 86400; // 24 hours
    static const MIN_TEMPORAL_INTERVAL_SEC = 300; // 5 minutes
    static const FORBIDDEN_RETRY_SEC = 3600; // 60 minutes

    static const GPS_FEEDS as Number =
        DataFeeds.FEED_WC_LOCATION |
        DataFeeds.FEED_WC_WEATHER |
        DataFeeds.FEED_SUN_EVENTS;

    static const REFRESH_NONE = 0;
    static const REFRESH_MINUTE = 1 << 0;
    static const REFRESH_SECOND = 1 << 1;

    var bodyBattery as ScalarSnapshot;
    var stress as ScalarSnapshot;
    var heartRate as ScalarSnapshot;
    var steps as StepsSnapshot;
    var location as LocationSnapshot;
    var weather as WeatherSnapshot;
    var fx as FxSnapshot;
    var worldClock as WorldClockSnapshot;
    var sunEvent as SunEventSnapshot;

    var worldClockLat as Float? = 40.7128f;
    var worldClockLon as Float? = -74.0060f;
    var worldClockCode as String = "NYC";

    var gpsLat as Double? = null;
    var gpsLon as Double? = null;

    private var _feedMask as Number = DataFeeds.FEED_NONE;
    private var _lastMinuteBucket as Number = -1;
    private var _lastSecondEpoch as Number = -1;
    private var _forceMinuteRefresh as Boolean = true;

    private var _storedGpsMilliLat as Number? = null;
    private var _storedGpsMilliLon as Number? = null;
    private var _gpsDirty as Boolean = false;

    private var _wcConfigured as Boolean = false;
    private var _wcWeather as WeatherSnapshot;
    private var _gwWeather as WeatherSnapshot;
    private var _gwRangeUpdatedAt as Number? = null;
    private var _wcFxRate as Float? = null;
    private var _wcFxUpdatedAt as Number? = null;
    private var _wcFxStoredPair as String? = null;
    private var _wcFxErr as Number? = null;
    private var _wcFxHistPair as String? = null;
    private var _wcFxHistRates as Array<Float>;
    private var _wcLocErr as Number? = null;
    private var _wcLastHttp as Number? = null;
    private var _wcErrStreak as Number = 0;
    private var _wcRefIntervalMin as Number = WatchClusterStore.DEFAULT_REF_INTERVAL_MIN;
    private var _wcPrevCfg as Dictionary<String, Object?>? = null;
    private var _wcLoadedFromStorage as Boolean = false;
    private var _awaitingOneShot as Boolean = false;

    function initialize() {
        bodyBattery = new ScalarSnapshot();
        stress = new ScalarSnapshot();
        heartRate = new ScalarSnapshot();
        steps = new StepsSnapshot();
        location = new LocationSnapshot();
        weather = new WeatherSnapshot();
        fx = new FxSnapshot();
        _wcWeather = new WeatherSnapshot();
        _gwWeather = new WeatherSnapshot();
        _wcFxHistRates = [] as Array<Float>;
        worldClock = new WorldClockSnapshot();
        sunEvent = new SunEventSnapshot();
    }

    static function computeBackoffMinutes(errStreak as Number) as Number {
        if (errStreak <= 1) {
            return 15;
        }
        if (errStreak == 2) {
            return 30;
        }
        return 60;
    }

    static function computeScheduleAction(
        wcConfigured as Boolean,
        wcFeedMask as Number,
        lastHttp as Number?,
        errStreak as Number,
        refIntervalMin as Number,
        isDnd as Boolean,
        phoneConnected as Boolean,
        awaitingOneShot as Boolean,
        trigger as ScheduleTrigger,
        configChanged as Boolean,
        hasMissingOrStale as Boolean,
        nowEpoch as Number,
        lastEventEpoch as Number?
    ) as ScheduleAction {
        if (!wcConfigured || (wcFeedMask & DataFeeds.FEED_WC_ANY) == 0) {
            return new ScheduleAction(SCHED_DELETE, 0);
        }

        // After a 403, retry hourly. Skip catch-ups, so reconnects and DND changes don't add requests.
        if (lastHttp == 403) {
            if (trigger == SCHED_TRIGGER_POST_DND || (trigger == SCHED_TRIGGER_SETTINGS && !configChanged)) {
                return new ScheduleAction(SCHED_NONE, 0);
            }
            return new ScheduleAction(SCHED_PERIODIC_DURATION, FORBIDDEN_RETRY_SEC);
        }

        var canCatchUpNow = !isDnd && phoneConnected;
        var periodicSec = _clampedIntervalSec(refIntervalMin);

        if (trigger == SCHED_TRIGGER_BG_DATA) {
            if (errStreak > 0) {
                return new ScheduleAction(SCHED_PERIODIC_DURATION, computeBackoffMinutes(errStreak) * 60);
            }
            return new ScheduleAction(SCHED_PERIODIC_DURATION, periodicSec);
        }

        if (trigger == SCHED_TRIGGER_SETTINGS) {
            if (!configChanged) {
                return new ScheduleAction(SCHED_NONE, 0);
            }
            if (canCatchUpNow) {
                return new ScheduleAction(SCHED_ONE_SHOT_MOMENT, _clampCatchUpEpoch(nowEpoch, lastEventEpoch));
            }
            // Keep periodic cadence alive when settings change during DND or disconnect so polling cannot stall.
            return new ScheduleAction(SCHED_PERIODIC_DURATION, periodicSec);
        }

        if (trigger == SCHED_TRIGGER_POST_DND) {
            if (canCatchUpNow && hasMissingOrStale) {
                return new ScheduleAction(SCHED_ONE_SHOT_MOMENT, _clampCatchUpEpoch(nowEpoch, lastEventEpoch));
            }
            if (canCatchUpNow && awaitingOneShot) {
                return new ScheduleAction(SCHED_PERIODIC_DURATION, periodicSec);
            }
            return new ScheduleAction(SCHED_NONE, 0);
        }

        // Startup trigger: honor active backoff, else catch up if config changed or data missing/stale, else periodic.
        if (errStreak > 0) {
            return new ScheduleAction(SCHED_PERIODIC_DURATION, computeBackoffMinutes(errStreak) * 60);
        }
        if (canCatchUpNow && (configChanged || hasMissingOrStale)) {
            return new ScheduleAction(SCHED_ONE_SHOT_MOMENT, _clampCatchUpEpoch(nowEpoch, lastEventEpoch));
        }
        return new ScheduleAction(SCHED_PERIODIC_DURATION, periodicSec);
    }

    static function applyScheduleAction(action as ScheduleAction) as Boolean {
        if (action.kind == SCHED_NONE) {
            return true;
        }
        try {
            if (action.kind == SCHED_DELETE) {
                Background.deleteTemporalEvent();
            } else if (action.kind == SCHED_PERIODIC_DURATION) {
                var sec = (action.valueSec < MIN_TEMPORAL_INTERVAL_SEC) ? MIN_TEMPORAL_INTERVAL_SEC : action.valueSec;
                Background.registerForTemporalEvent(new Time.Duration(sec));
            } else if (action.kind == SCHED_ONE_SHOT_MOMENT) {
                Background.registerForTemporalEvent(new Time.Moment(action.valueSec));
            }
            return true;
        } catch (ex) {
            return false;
        }
    }

    static function getLastTemporalEventEpoch() as Number? {
        try {
            var last = Background.getLastTemporalEventTime();
            return (last != null) ? last.value() : null;
        } catch (ex) {
            return null;
        }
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

    function setWorldClock(lat as Float?, lon as Float?, code as String) as Boolean {
        var changed = worldClockLat != lat || worldClockLon != lon || !worldClockCode.equals(code);
        worldClockLat = lat;
        worldClockLon = lon;
        worldClockCode = code;
        worldClock.code = code;
        if (changed) {
            requestImmediateRefresh();
        }
        return changed;
    }

    function getFeedMask() as Number {
        return _feedMask;
    }

    function requestImmediateRefresh() as Void {
        _forceMinuteRefresh = true;
        _lastSecondEpoch = -1;
    }

    // Loads persisted WatchCluster cache, schedule, config mirror, and last GPS strictly at startup.
    function loadWatchClusterFromStorage(nowEpoch as Number) as Void {
        _wcPrevCfg = WatchClusterStore.readConfig();

        var storedGps = WatchClusterStore.readGps();
        if (storedGps != null) {
            var lat = WatchClusterStore.extractDouble(storedGps["lat"]);
            var lon = WatchClusterStore.extractDouble(storedGps["lon"]);
            if (lat != null && lon != null) {
                var latMilli = WatchClusterStore.toMilliDeg(lat);
                var lonMilli = WatchClusterStore.toMilliDeg(lon);
                gpsLat = latMilli.toDouble() / 1000.0d;
                gpsLon = lonMilli.toDouble() / 1000.0d;
                _storedGpsMilliLat = latMilli;
                _storedGpsMilliLon = lonMilli;
            }
        }

        _reloadWatchClusterCache(nowEpoch);
        _wcLoadedFromStorage = true;
    }

    function lastWatchClusterSyncSucceeded() as Boolean? {
        return _wcLastHttp == null ? null : _wcLastHttp == 200;
    }

    function isWatchClusterUnauthorized() as Boolean {
        return _wcConfigured && _wcLastHttp == 403;
    }

    function hasPendingGpsWrite() as Boolean {
        return _gpsDirty;
    }

    // Updates rounded GPS strictly in RAM (safe inside onUpdate) and marks dirty for out-of-frame wc_gps flush.
    function updateGpsInRam(latDeg as Double, lonDeg as Double, nowEpoch as Number) as Boolean {
        var latMilli = WatchClusterStore.toMilliDeg(latDeg);
        var lonMilli = WatchClusterStore.toMilliDeg(lonDeg);
        var roundedLat = latMilli.toDouble() / 1000.0d;
        var roundedLon = lonMilli.toDouble() / 1000.0d;
        var ramChanged = gpsLat == null ||
            gpsLon == null ||
            WatchClusterStore.toMilliDeg(gpsLat as Double) != latMilli ||
            WatchClusterStore.toMilliDeg(gpsLon as Double) != lonMilli;
        gpsLat = roundedLat;
        gpsLon = roundedLon;

        var differsFromStored = _storedGpsMilliLat == null ||
            _storedGpsMilliLon == null ||
            (_storedGpsMilliLat as Number) != latMilli ||
            (_storedGpsMilliLon as Number) != lonMilli;
        if (differsFromStored) {
            _gpsDirty = true;
        }
        if (ramChanged || differsFromStored) {
            _recomputeLocationState(nowEpoch);
        }
        return differsFromStored;
    }

    // Persists any pending RAM GPS change to wc_gps strictly outside onUpdate(dc) (ADR-0006).
    function flushPendingGps(nowEpoch as Number) as Boolean {
        if (!_gpsDirty || gpsLat == null || gpsLon == null) {
            return false;
        }
        var lat = gpsLat as Double;
        var lon = gpsLon as Double;
        var wrote = WatchClusterStore.writeGps(lat, lon, nowEpoch);
        _storedGpsMilliLat = WatchClusterStore.toMilliDeg(lat);
        _storedGpsMilliLon = WatchClusterStore.toMilliDeg(lon);
        _gpsDirty = false;
        return wrote;
    }

    // Rounds to 3 decimals and writes wc_gps only when rounded coordinates change (zero Storage I/O when unchanged).
    function updateGps(latDeg as Double, lonDeg as Double, nowEpoch as Number) as Boolean {
        if (!updateGpsInRam(latDeg, lonDeg, nowEpoch)) {
            return false;
        }
        return flushPendingGps(nowEpoch);
    }

    function syncWatchClusterConfig(
        config as WatchfaceConfig,
        appVersion as String,
        deviceName as String,
        nowEpoch as Number,
        isDnd as Boolean,
        phoneConnected as Boolean,
        isStartup as Boolean,
        lastEventEpoch as Number?
    ) as ScheduleAction {
        if (!_wcLoadedFromStorage) {
            _wcPrevCfg = WatchClusterStore.readConfig();
            _wcLoadedFromStorage = true;
        }

        var prevCfg = _wcPrevCfg;
        var newBc = config.fxValid ? config.fxBc : "";
        var newTc = config.fxValid ? config.fxTc : "";
        fx.validPair = config.fxValid;
        fx.pair = (newBc.length() > 0 && newTc.length() > 0) ? (newBc + "/" + newTc) : "";
        var wcMask = _effectiveWcMask();

        if (prevCfg != null) {
            // Builds up to 0.26 stored an API key in "t". Drop their last result once, as it may be a 403 for a bad key.
            if (prevCfg.hasKey("t") || !WatchClusterStore.endpointMatches(prevCfg, config.wcUrl)) {
                WatchClusterStore.clearSchedule();
                _wcLastHttp = null;
                _wcErrStreak = 0;
                _wcRefIntervalMin = WatchClusterStore.DEFAULT_REF_INTERVAL_MIN;
            }

            var prevBc = _dictStr(prevCfg, "bc");
            var prevTc = _dictStr(prevCfg, "tc");
            if (!prevBc.equals(newBc) || !prevTc.equals(newTc)) {
                WatchClusterStore.clearFxHistory();
                _clearFxCache();
            }
        }

        var configChanged = !WatchClusterStore.configMatches(
            prevCfg,
            config.wcUrl,
            wcMask,
            config.wcWpName,
            newBc,
            newTc,
            appVersion,
            deviceName
        );
        if (configChanged) {
            _wcPrevCfg = WatchClusterStore.writeConfig(
                config.wcUrl,
                wcMask,
                config.wcWpName,
                newBc,
                newTc,
                appVersion,
                deviceName
            );
        }

        _wcConfigured = config.isWatchClusterConfigured();
        _recomputeLocationState(nowEpoch);
        _recomputeWeatherState(nowEpoch);
        _recomputeFxState(nowEpoch);

        var action = computeScheduleAction(
            _wcConfigured,
            wcMask,
            _wcLastHttp,
            _wcErrStreak,
            _wcRefIntervalMin,
            isDnd,
            phoneConnected,
            _awaitingOneShot,
            isStartup ? SCHED_TRIGGER_STARTUP : SCHED_TRIGGER_SETTINGS,
            configChanged,
            hasMissingOrStaleWatchClusterData(nowEpoch),
            nowEpoch,
            lastEventEpoch
        );
        _trackScheduleAction(action);
        return action;
    }

    // Strictly invoked from foreground onBackgroundData(exitCode) to reload wc_data/wc_sched and reconcile cadence.
    function onBackgroundData(
        exitCode as Object?,
        nowEpoch as Number,
        isDnd as Boolean,
        phoneConnected as Boolean,
        lastEventEpoch as Number?
    ) as ScheduleAction {
        if (exitCode == null) {
            return new ScheduleAction(SCHED_NONE, 0);
        }
        _awaitingOneShot = false;
        _reloadWatchClusterCache(nowEpoch);
        var action = computeScheduleAction(
            _wcConfigured,
            _effectiveWcMask(),
            _wcLastHttp,
            _wcErrStreak,
            _wcRefIntervalMin,
            isDnd,
            phoneConnected,
            false,
            SCHED_TRIGGER_BG_DATA,
            false,
            hasMissingOrStaleWatchClusterData(nowEpoch),
            nowEpoch,
            lastEventEpoch
        );
        _trackScheduleAction(action);
        return action;
    }

    function onWakeEligibilityRestored(
        nowEpoch as Number,
        isDnd as Boolean,
        phoneConnected as Boolean,
        lastEventEpoch as Number?
    ) as ScheduleAction {
        _recomputeLocationState(nowEpoch);
        _recomputeWeatherState(nowEpoch);
        _recomputeFxState(nowEpoch);
        var action = computeScheduleAction(
            _wcConfigured,
            _effectiveWcMask(),
            _wcLastHttp,
            _wcErrStreak,
            _wcRefIntervalMin,
            isDnd,
            phoneConnected,
            _awaitingOneShot,
            SCHED_TRIGGER_POST_DND,
            false,
            hasMissingOrStaleWatchClusterData(nowEpoch),
            nowEpoch,
            lastEventEpoch
        );
        _trackScheduleAction(action);
        return action;
    }

    function onDoNotDisturbEnded(nowEpoch as Number, lastEventEpoch as Number?) as ScheduleAction {
        return onWakeEligibilityRestored(nowEpoch, false, true, lastEventEpoch);
    }

    function hasMissingOrStaleWatchClusterData(nowEpoch as Number) as Boolean {
        if ((_feedMask & DataFeeds.FEED_WC_LOCATION) != 0) {
            if (location.cityName == null ||
                location.updatedAt == null ||
                location.state != DATA_FRESH) {
                return true;
            }
        }
        if ((_feedMask & DataFeeds.FEED_WC_WEATHER) != 0) {
            if (_wcWeather.temperatureC == null ||
                _wcWeather.updatedAt == null ||
                (nowEpoch - (_wcWeather.updatedAt as Number)) > WC_WEATHER_STALE_TTL_SEC) {
                return true;
            }
        }
        if ((_feedMask & DataFeeds.FEED_WC_FX) != 0 && fx.validPair) {
            if (_wcFxRate == null ||
                _wcFxUpdatedAt == null ||
                _wcFxStoredPair == null ||
                !(_wcFxStoredPair as String).equals(fx.pair) ||
                (nowEpoch - (_wcFxUpdatedAt as Number)) > WC_FX_STALE_TTL_SEC) {
                return true;
            }
        }
        return false;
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

    function updateWorldClock(hour as Number?, minute as Number?, code as String, nowEpoch as Number) as Void {
        worldClock.code = code;
        if (hour == null || minute == null) {
            worldClock.state = DATA_UNAVAILABLE;
            worldClock.hour = null;
            worldClock.minute = null;
            worldClock.updatedAt = null;
            return;
        }
        worldClock.state = DATA_FRESH;
        worldClock.hour = hour;
        worldClock.minute = minute;
        worldClock.updatedAt = nowEpoch;
    }

    function updateSunEvent(
        nextEventEpoch as Number?,
        nextHour as Number?,
        nextMinute as Number?,
        isNextSunrise as Boolean,
        progress as Float?,
        dayStartFrac as Float?,
        dayEndFrac as Float?,
        nowEpoch as Number
    ) as Void {
        if (nextEventEpoch == null || nextHour == null || nextMinute == null) {
            sunEvent.state = DATA_UNAVAILABLE;
            sunEvent.nextEventEpoch = null;
            sunEvent.nextHour = null;
            sunEvent.nextMinute = null;
            sunEvent.isNextSunrise = true;
            sunEvent.progress = null;
            sunEvent.dayStartFrac = null;
            sunEvent.dayEndFrac = null;
            sunEvent.updatedAt = null;
            return;
        }
        sunEvent.state = DATA_FRESH;
        sunEvent.nextEventEpoch = nextEventEpoch;
        sunEvent.nextHour = nextHour;
        sunEvent.nextMinute = nextMinute;
        sunEvent.isNextSunrise = isNextSunrise;
        sunEvent.progress = progress;
        sunEvent.dayStartFrac = dayStartFrac;
        sunEvent.dayEndFrac = dayEndFrac;
        sunEvent.updatedAt = nowEpoch;
    }

    function updateDeviceWeather(
        icon as String?,
        tempC as Float?,
        windMps as Float?,
        humidity as Float?,
        precipProb as Float?,
        pressureHpa as Float?,
        obsEpoch as Number?,
        nowEpoch as Number
    ) as Void {
        _gwWeather.weatherProvider = null;
        _gwWeather.icon = icon;
        _gwWeather.temperatureC = tempC;
        _gwWeather.lowTempC = null;
        _gwWeather.highTempC = null;
        _gwRangeUpdatedAt = null;
        _gwWeather.windSpeedMps = windMps;
        _gwWeather.humidity = humidity;
        _gwWeather.precipProbability = precipProb;
        _gwWeather.pressureHpa = pressureHpa;
        _gwWeather.updatedAt = obsEpoch;
        _gwWeather.lastError = null;
        _recomputeWeatherState(nowEpoch);
    }

    function updateDeviceWeatherRange(lowTempC as Float?, highTempC as Float?, nowEpoch as Number) as Void {
        if (lowTempC == null || highTempC == null || !((highTempC as Float) >= (lowTempC as Float))) {
            _gwWeather.lowTempC = null;
            _gwWeather.highTempC = null;
            _gwRangeUpdatedAt = null;
        } else {
            _gwWeather.lowTempC = lowTempC;
            _gwWeather.highTempC = highTempC;
            _gwRangeUpdatedAt = (_gwWeather.updatedAt != null) ? _gwWeather.updatedAt : nowEpoch;
        }
        _recomputeWeatherState(nowEpoch);
    }

    function refreshFreshness(nowEpoch as Number) as Void {
        _recomputeSensorHistoryFreshness(bodyBattery, nowEpoch);
        _recomputeSensorHistoryFreshness(stress, nowEpoch);
        _recomputeLocationState(nowEpoch);
        _recomputeWeatherState(nowEpoch);
        _recomputeFxState(nowEpoch);
    }

    function refreshIfNeeded(nowEpoch as Number, isAod as Boolean) as Number {
        var ran = REFRESH_NONE;
        var hasMinuteFeeds =
            (_feedMask & (DataFeeds.FEED_BODY_BATTERY | DataFeeds.FEED_STRESS_HISTORY | DataFeeds.FEED_WORLD_CLOCK | DataFeeds.FEED_DEVICE_WEATHER | DataFeeds.FEED_WC_FX | GPS_FEEDS)) != 0;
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
            if ((_feedMask & DataFeeds.FEED_WORLD_CLOCK) != 0) {
                OnDeviceReaders.readWorldClock(self, nowEpoch);
            }
            if ((_feedMask & GPS_FEEDS) != 0) {
                // RAM-only update inside onUpdate(dc); wc_gps flushes on lifecycle hooks (ADR-0006).
                OnDeviceReaders.readGps(self, nowEpoch, false);
            }
            if ((_feedMask & DataFeeds.FEED_SUN_EVENTS) != 0) {
                OnDeviceReaders.readSunEvent(self, nowEpoch);
            }
            if ((_feedMask & DataFeeds.FEED_DEVICE_WEATHER) != 0) {
                OnDeviceReaders.readDeviceWeather(self, nowEpoch);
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

    private static function _clampedIntervalSec(refIntervalMin as Number) as Number {
        var mins = (refIntervalMin < WatchClusterStore.MIN_REF_INTERVAL_MIN)
            ? WatchClusterStore.MIN_REF_INTERVAL_MIN
            : refIntervalMin;
        return mins * 60;
    }

    private static function _clampCatchUpEpoch(nowEpoch as Number, lastEventEpoch as Number?) as Number {
        if (lastEventEpoch == null) {
            return nowEpoch;
        }
        var minAllowed = (lastEventEpoch as Number) + MIN_TEMPORAL_INTERVAL_SEC;
        return (minAllowed > nowEpoch) ? minAllowed : nowEpoch;
    }

    private function _trackScheduleAction(action as ScheduleAction) as Void {
        if (action.kind == SCHED_ONE_SHOT_MOMENT) {
            _awaitingOneShot = true;
        } else if (action.kind == SCHED_PERIODIC_DURATION || action.kind == SCHED_DELETE) {
            _awaitingOneShot = false;
        }
    }

    private function _reloadWatchClusterCache(nowEpoch as Number) as Void {
        var sched = WatchClusterStore.readSchedule();
        if (sched != null) {
            var refInt = WatchClusterStore.extractNumber(sched["refInt"]);
            _wcRefIntervalMin = (refInt != null && refInt >= WatchClusterStore.MIN_REF_INTERVAL_MIN)
                ? refInt
                : WatchClusterStore.DEFAULT_REF_INTERVAL_MIN;
            var streak = WatchClusterStore.extractNumber(sched["errStreak"]);
            _wcErrStreak = (streak != null && streak >= 0) ? streak : 0;
            _wcLastHttp = WatchClusterStore.extractNumber(sched["lastHttp"]);
        } else {
            _wcRefIntervalMin = WatchClusterStore.DEFAULT_REF_INTERVAL_MIN;
            _wcErrStreak = 0;
            _wcLastHttp = null;
        }

        var cached = WatchClusterStore.readData();
        if (cached != null) {
            var city = WatchClusterStore.extractString(cached["locCity"]);
            // Old responses and pre-upgrade caches store "locality, country".
            if (city != null && !cached.hasKey("locCountry")) {
                var comma = city.find(",");
                if (comma != null) {
                    city = city.substring(0, comma);
                }
            }
            location.cityName = city;
            location.countryCode = WatchClusterStore.extractString(cached["locCountry"]);
            location.updatedAt = WatchClusterStore.extractNumber(cached["locTs"]);
            location.locLat = WatchClusterStore.extractDouble(cached["locLat"]);
            location.locLon = WatchClusterStore.extractDouble(cached["locLon"]);
            _wcLocErr = WatchClusterStore.extractNumber(cached["locErr"]);
            _wcWeather.weatherProvider = WatchClusterStore.extractString(cached["wxProv"]);
            _wcWeather.icon = WatchClusterStore.extractString(cached["wxIcon"]);
            _wcWeather.temperatureC = WatchClusterStore.extractFloat(cached["wxTemp"]);
            _wcWeather.lowTempC = WatchClusterStore.extractFloat(cached["wxLow"]);
            _wcWeather.highTempC = WatchClusterStore.extractFloat(cached["wxHigh"]);
            _wcWeather.windSpeedMps = WatchClusterStore.extractFloat(cached["wxWind"]);
            _wcWeather.humidity = WatchClusterStore.extractFloat(cached["wxHum"]);
            _wcWeather.precipProbability = WatchClusterStore.extractFloat(cached["wxPrecip"]);
            _wcWeather.pressureHpa = WatchClusterStore.extractFloat(cached["wxPres"]);
            _wcWeather.updatedAt = WatchClusterStore.extractNumber(cached["wxTs"]);
            _wcWeather.lastError = WatchClusterStore.extractNumber(cached["wxErr"]);
            _wcFxRate = WatchClusterStore.extractFloat(cached["fxRate"]);
            _wcFxUpdatedAt = WatchClusterStore.extractNumber(cached["fxTs"]);
            _wcFxStoredPair = WatchClusterStore.extractString(cached["fxPair"]);
            _wcFxErr = WatchClusterStore.extractNumber(cached["fxErr"]);
        } else {
            location.cityName = null;
            location.countryCode = null;
            location.updatedAt = null;
            location.locLat = null;
            location.locLon = null;
            _wcLocErr = null;
            _wcWeather.clear();
            _wcFxRate = null;
            _wcFxUpdatedAt = null;
            _wcFxStoredPair = null;
            _wcFxErr = null;
        }

        var hist = WatchClusterStore.readFxHistory();
        _wcFxHistPair = (hist != null) ? WatchClusterStore.extractString(hist["pair"]) : null;
        _wcFxHistRates = (_wcFxHistPair != null)
            ? WatchClusterStore.extractFxHistoryRates(hist, _wcFxHistPair as String)
            : ([] as Array<Float>);

        _recomputeLocationState(nowEpoch);
        _recomputeWeatherState(nowEpoch);
        _recomputeFxState(nowEpoch);
    }

    private function _effectiveWcMask() as Number {
        var mask = _feedMask & DataFeeds.FEED_WC_ANY;
        if (!fx.validPair) {
            mask &= ~DataFeeds.FEED_WC_FX;
        }
        return mask;
    }

    private function _clearFxCache() as Void {
        _wcFxRate = null;
        _wcFxUpdatedAt = null;
        _wcFxStoredPair = null;
        _wcFxErr = null;
        _wcFxHistPair = null;
        _wcFxHistRates = [] as Array<Float>;
    }

    private function _recomputeFxState(nowEpoch as Number) as Void {
        if (!fx.validPair || !_wcConfigured) {
            fx.clearData();
            fx.state = DATA_UNCONFIGURED;
            fx.lastError = null;
            return;
        }
        if (_wcLastHttp == 403) {
            fx.clearData();
            fx.state = DATA_UNAUTHORIZED;
            fx.lastError = 403;
            return;
        }

        var pairMatches = _wcFxStoredPair != null && (_wcFxStoredPair as String).equals(fx.pair);
        if (pairMatches && _wcFxRate != null && (_wcFxRate as Float) > 0.0f && _wcFxUpdatedAt != null) {
            fx.rate = _wcFxRate;
            fx.updatedAt = _wcFxUpdatedAt;
            fx.lastError = _wcFxErr;
            if (_wcFxHistPair != null && (_wcFxHistPair as String).equals(fx.pair)) {
                fx.historyRates = _wcFxHistRates;
                fx.deltaPercent = WatchClusterStore.computeFxPercentDelta(_wcFxHistRates);
            } else {
                fx.historyRates = [] as Array<Float>;
                fx.deltaPercent = null;
            }
            var age = nowEpoch - (_wcFxUpdatedAt as Number);
            fx.state = (age > WC_FX_STALE_TTL_SEC) ? DATA_STALE : DATA_FRESH;
            return;
        }

        fx.clearData();
        if (_wcFxErr != null) {
            fx.state = DATA_ERROR;
            fx.lastError = _wcFxErr;
            return;
        }
        if (_wcLastHttp != null && (_wcLastHttp as Number) != 200) {
            fx.state = DATA_ERROR;
            fx.lastError = _wcLastHttp;
            return;
        }

        fx.state = DATA_UNAVAILABLE;
        fx.lastError = null;
    }

    private function _recomputeWeatherState(nowEpoch as Number) as Void {
        var wcAllowed = _wcConfigured && _wcLastHttp != 403;
        var wcTs = _wcWeather.updatedAt;
        var hasWc = wcAllowed && _wcWeather.temperatureC != null && wcTs != null;
        var wcFresh = hasWc && (nowEpoch - (wcTs as Number)) <= WC_WEATHER_STALE_TTL_SEC;
        var hasGw = _gwWeather.temperatureC != null;
        var gwTs = _gwWeather.updatedAt;
        var gwFresh = hasGw && gwTs != null && (nowEpoch - gwTs) <= WC_WEATHER_STALE_TTL_SEC;

        if (hasWc && (wcFresh || !gwFresh)) {
            weather.copyFrom(_wcWeather, wcFresh ? DATA_FRESH : DATA_STALE, WEATHER_SOURCE_WATCHCLUSTER);
            // The forecast expires at local midnight even if the current conditions are still fresh.
            if (weather.lowTempC != null && !_sameLocalDay(wcTs as Number, nowEpoch)) {
                weather.lowTempC = null;
                weather.highTempC = null;
            }
            return;
        }

        if (hasGw) {
            var gwState = (gwTs != null && !gwFresh) ? DATA_STALE : DATA_FRESH;
            weather.copyFrom(_gwWeather, gwState, WEATHER_SOURCE_GARMIN);
            if (!_isGarminRangeFresh(nowEpoch)) {
                weather.lowTempC = null;
                weather.highTempC = null;
            }
            return;
        }

        weather.clear();
        if (!_wcConfigured) {
            // Weather works offline via Garmin Weather, so unconfigured WatchCluster resolves to UNAVAILABLE.
            weather.state = DATA_UNAVAILABLE;
            return;
        }
        if (_wcLastHttp == 403) {
            weather.state = DATA_UNAUTHORIZED;
            weather.lastError = 403;
            return;
        }
        if (_wcWeather.lastError != null) {
            weather.state = DATA_ERROR;
            weather.lastError = _wcWeather.lastError;
            return;
        }
        if (_wcLastHttp != null && (_wcLastHttp as Number) != 200) {
            weather.state = DATA_ERROR;
            weather.lastError = _wcLastHttp;
            return;
        }
        weather.state = DATA_UNAVAILABLE;
    }

    private function _sameLocalDay(timestamp as Number, nowEpoch as Number) as Boolean {
        var observed = Gregorian.info(new Time.Moment(timestamp), Time.FORMAT_SHORT);
        var now = Gregorian.info(new Time.Moment(nowEpoch), Time.FORMAT_SHORT);
        return observed.year == now.year && observed.month == now.month && observed.day == now.day;
    }

    private function _isGarminRangeFresh(nowEpoch as Number) as Boolean {
        if (_gwWeather.lowTempC == null || _gwWeather.highTempC == null || _gwRangeUpdatedAt == null) {
            return false;
        }
        return (nowEpoch - (_gwRangeUpdatedAt as Number)) <= DAILY_WEATHER_RANGE_TTL_SEC;
    }

    private function _recomputeLocationState(nowEpoch as Number) as Void {
        if (!_wcConfigured) {
            location.state = DATA_UNCONFIGURED;
            location.lastError = null;
            return;
        }
        if (_wcLastHttp == 403) {
            location.state = DATA_UNAUTHORIZED;
            location.lastError = 403;
            return;
        }

        var city = location.cityName;
        var ts = location.updatedAt;
        if (city != null && city.length() > 0 && ts != null) {
            location.lastError = _wcLocErr;
            var age = nowEpoch - (ts as Number);
            var drifted = WatchClusterStore.isLocationDrifted(location.locLat, location.locLon, gpsLat, gpsLon);
            location.state = (age > WC_LOCATION_STALE_TTL_SEC || drifted) ? DATA_STALE : DATA_FRESH;
            return;
        }

        if (_wcLocErr != null) {
            location.state = DATA_ERROR;
            location.lastError = _wcLocErr;
            return;
        }
        if (_wcLastHttp != null && (_wcLastHttp as Number) != 200) {
            location.state = DATA_ERROR;
            location.lastError = _wcLastHttp;
            return;
        }

        location.state = DATA_UNAVAILABLE;
        location.lastError = null;
    }

    private function _dictStr(dict as Dictionary<String, Object?>, key as String) as String {
        var s = WatchClusterStore.extractString(dict[key]);
        return s != null ? s : "";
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
