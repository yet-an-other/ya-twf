import Toybox.Activity;
import Toybox.ActivityMonitor;
import Toybox.Lang;
import Toybox.Math;
import Toybox.Position;
import Toybox.SensorHistory;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.Weather;

// Direct foreground Toybox sensor readers (API 6.0+ floor; Complications seam deferred post-v1).
module OnDeviceReaders {
    const SECONDS_PER_DAY = 86400;

    function resolveWorldClockTime(lat as Float?, lon as Float?, nowEpoch as Number) as [Number, Number]? {
        var moment = new Time.Moment(nowEpoch);
        if (lat == null || lon == null) {
            var utc = Gregorian.utcInfo(moment, Time.FORMAT_SHORT);
            return [utc.hour, utc.min];
        }
        var loc = new Position.Location({
            :latitude => (lat as Float).toDouble(),
            :longitude => (lon as Float).toDouble(),
            :format => :degrees,
        });
        var local = Gregorian.localMoment(loc, moment);
        if (local == null) {
            return null;
        }
        var info = Gregorian.info(local, Time.FORMAT_SHORT);
        return [info.hour, info.min];
    }

    function readWorldClock(data as DataLayer, nowEpoch as Number) as Void {
        var hm = resolveWorldClockTime(data.worldClockLat, data.worldClockLon, nowEpoch);
        if (hm == null) {
            data.updateWorldClock(null, null, data.worldClockCode, nowEpoch);
            return;
        }
        data.updateWorldClock(hm[0], hm[1], data.worldClockCode, nowEpoch);
    }

    // Pure sunrise/sunset selector returning [nextEventEpoch, isNextSunrise, progress] or null when unavailable.
    function computeSunEvent(
        nowEpoch as Number,
        todaySunrise as Number?,
        todaySunset as Number?,
        yesterdaySunset as Number?,
        tomorrowSunrise as Number?
    ) as [Number, Boolean, Float]? {
        if (todaySunrise != null && nowEpoch < (todaySunrise as Number)) {
            var nextRise = todaySunrise as Number;
            return [nextRise, true, _computeCycleProgress(nowEpoch, yesterdaySunset, nextRise)];
        }
        if (todaySunset != null && nowEpoch < (todaySunset as Number)) {
            var nextSet = todaySunset as Number;
            return [nextSet, false, _computeCycleProgress(nowEpoch, todaySunrise, nextSet)];
        }
        if (tomorrowSunrise != null && nowEpoch < (tomorrowSunrise as Number)) {
            var nextTomorrowRise = tomorrowSunrise as Number;
            return [nextTomorrowRise, true, _computeCycleProgress(nowEpoch, todaySunset, nextTomorrowRise)];
        }
        return null;
    }

    function readSunEvent(data as DataLayer, nowEpoch as Number) as Void {
        if (!_isValidCoord(data.gpsLat, data.gpsLon)) {
            data.updateSunEvent(null, null, null, true, null, null, null, nowEpoch);
            return;
        }
        var loc = new Position.Location({
            :latitude => data.gpsLat as Double,
            :longitude => data.gpsLon as Double,
            :format => :degrees,
        });
        var now = new Time.Moment(nowEpoch);
        var todayRiseM = Weather.getSunrise(loc, now);
        var todaySetM = Weather.getSunset(loc, now);
        var todayRise = (todayRiseM != null) ? todayRiseM.value() : null;
        var todaySet = (todaySetM != null) ? todaySetM.value() : null;

        var yesterdaySet = null as Number?;
        var tomorrowRise = null as Number?;
        if (todayRise != null && nowEpoch < (todayRise as Number)) {
            var ySetM = Weather.getSunset(loc, new Time.Moment(nowEpoch - SECONDS_PER_DAY));
            yesterdaySet = (ySetM != null) ? ySetM.value() : null;
        } else if (todaySet == null || nowEpoch >= (todaySet as Number)) {
            var tRiseM = Weather.getSunrise(loc, new Time.Moment(nowEpoch + SECONDS_PER_DAY));
            tomorrowRise = (tRiseM != null) ? tRiseM.value() : null;
        }

        var result = computeSunEvent(nowEpoch, todayRise, todaySet, yesterdaySet, tomorrowRise);
        if (result == null) {
            data.updateSunEvent(null, null, null, true, null, null, null, nowEpoch);
            return;
        }
        var dayStartFrac = null as Float?;
        var dayEndFrac = null as Float?;
        if (todayRise != null && todaySet != null) {
            var riseInfo = Gregorian.info(new Time.Moment(todayRise as Number), Time.FORMAT_SHORT);
            var setInfo = Gregorian.info(new Time.Moment(todaySet as Number), Time.FORMAT_SHORT);
            dayStartFrac = (riseInfo.hour * 60 + riseInfo.min).toFloat() / 1440.0f;
            dayEndFrac = (setInfo.hour * 60 + setInfo.min).toFloat() / 1440.0f;
        }
        var nextEpoch = result[0];
        var info = Gregorian.info(new Time.Moment(nextEpoch), Time.FORMAT_SHORT);
        data.updateSunEvent(nextEpoch, info.hour, info.min, result[1], result[2], dayStartFrac, dayEndFrac, nowEpoch);
    }

    function mapGarminConditionToIcon(condition as Weather.Condition or Number or Null, isNight as Boolean) as String? {
        if (condition == null) {
            return null;
        }
        switch (condition) {
            case Weather.CONDITION_CLEAR:
            case Weather.CONDITION_MOSTLY_CLEAR:
            case Weather.CONDITION_FAIR:
                return isNight ? "clear-night" : "clear-day";
            case Weather.CONDITION_PARTLY_CLOUDY:
            case Weather.CONDITION_PARTLY_CLEAR:
            case Weather.CONDITION_THIN_CLOUDS:
                return isNight ? "partly-cloudy-night" : "partly-cloudy-day";
            case Weather.CONDITION_MOSTLY_CLOUDY:
            case Weather.CONDITION_CLOUDY:
                return "cloudy";
            case Weather.CONDITION_FOG:
            case Weather.CONDITION_HAZY:
            case Weather.CONDITION_MIST:
            case Weather.CONDITION_DUST:
            case Weather.CONDITION_SMOKE:
            case Weather.CONDITION_SAND:
            case Weather.CONDITION_VOLCANIC_ASH:
            case Weather.CONDITION_HAZE:
                return "fog";
            case Weather.CONDITION_RAIN:
            case Weather.CONDITION_THUNDERSTORMS:
            case Weather.CONDITION_SCATTERED_SHOWERS:
            case Weather.CONDITION_SCATTERED_THUNDERSTORMS:
            case Weather.CONDITION_UNKNOWN_PRECIPITATION:
            case Weather.CONDITION_LIGHT_RAIN:
            case Weather.CONDITION_HEAVY_RAIN:
            case Weather.CONDITION_LIGHT_SHOWERS:
            case Weather.CONDITION_SHOWERS:
            case Weather.CONDITION_HEAVY_SHOWERS:
            case Weather.CONDITION_CHANCE_OF_SHOWERS:
            case Weather.CONDITION_CHANCE_OF_THUNDERSTORMS:
            case Weather.CONDITION_DRIZZLE:
            case Weather.CONDITION_CLOUDY_CHANCE_OF_RAIN:
                return "rain";
            case Weather.CONDITION_SNOW:
            case Weather.CONDITION_LIGHT_SNOW:
            case Weather.CONDITION_HEAVY_SNOW:
            case Weather.CONDITION_CHANCE_OF_SNOW:
            case Weather.CONDITION_CLOUDY_CHANCE_OF_SNOW:
            case Weather.CONDITION_FLURRIES:
                return "snow";
            case Weather.CONDITION_WINTRY_MIX:
            case Weather.CONDITION_HAIL:
            case Weather.CONDITION_LIGHT_RAIN_SNOW:
            case Weather.CONDITION_HEAVY_RAIN_SNOW:
            case Weather.CONDITION_RAIN_SNOW:
            case Weather.CONDITION_ICE:
            case Weather.CONDITION_CHANCE_OF_RAIN_SNOW:
            case Weather.CONDITION_CLOUDY_CHANCE_OF_RAIN_SNOW:
            case Weather.CONDITION_FREEZING_RAIN:
            case Weather.CONDITION_SLEET:
            case Weather.CONDITION_ICE_SNOW:
                return "sleet";
            case Weather.CONDITION_WINDY:
            case Weather.CONDITION_TORNADO:
            case Weather.CONDITION_SQUALL:
            case Weather.CONDITION_SANDSTORM:
            case Weather.CONDITION_HURRICANE:
            case Weather.CONDITION_TROPICAL_STORM:
                return "wind";
            case Weather.CONDITION_UNKNOWN:
            default:
                return null;
        }
    }

    function convertGarminPercent(pct as Number?) as Float? {
        if (pct == null) {
            return null;
        }
        var raw = pct as Number;
        if (raw <= 0) {
            return 0.0f;
        }
        if (raw >= 100) {
            return 1.0f;
        }
        return raw.toFloat() / 100.0f;
    }

    function convertPascalsToHpa(pascals as Numeric?) as Float? {
        if (pascals == null) {
            return null;
        }
        var pa = (pascals as Numeric).toFloat();
        if (pa < 0.0f) {
            return null;
        }
        return pa / 100.0f;
    }

    function readDeviceWeather(data as DataLayer, nowEpoch as Number) as Void {
        var cond = Weather.getCurrentConditions();
        if (cond == null) {
            data.updateDeviceWeather(null, null, null, null, null, null, null, nowEpoch);
            return;
        }
        var tempC = (cond.temperature != null) ? (cond.temperature as Numeric).toFloat() : null;
        var lowC = (cond.lowTemperature != null) ? (cond.lowTemperature as Numeric).toFloat() : null;
        var highC = (cond.highTemperature != null) ? (cond.highTemperature as Numeric).toFloat() : null;
        var windMps = (cond.windSpeed != null) ? (cond.windSpeed as Float) : null;
        var humidity = convertGarminPercent(cond.relativeHumidity);
        var precip = convertGarminPercent(cond.precipitationChance);
        var pressureHpa = convertPascalsToHpa(cond.pressure);
        var obsEpoch = (cond.observationTime != null) ? (cond.observationTime as Time.Moment).value() : null;
        var icon = mapGarminConditionToIcon(cond.condition, _isNightTime(data, nowEpoch));
        data.updateDeviceWeather(icon, tempC, windMps, humidity, precip, pressureHpa, obsEpoch, nowEpoch);
        if (lowC != null && highC != null) {
            data.updateDeviceWeatherRange(lowC, highC, nowEpoch);
        }
    }

    function _isNightTime(data as DataLayer, nowEpoch as Number) as Boolean {
        var nowInfo = Gregorian.info(new Time.Moment(nowEpoch), Time.FORMAT_SHORT);
        var sun = data.sunEvent;
        if (sun.dayStartFrac != null && sun.dayEndFrac != null) {
            var nowFrac = (nowInfo.hour * 60 + nowInfo.min).toFloat() / 1440.0f;
            return nowFrac < (sun.dayStartFrac as Float) || nowFrac >= (sun.dayEndFrac as Float);
        }
        if (_isValidCoord(data.gpsLat, data.gpsLon)) {
            var loc = new Position.Location({
                :latitude => data.gpsLat as Double,
                :longitude => data.gpsLon as Double,
                :format => :degrees,
            });
            var now = new Time.Moment(nowEpoch);
            var rise = Weather.getSunrise(loc, now);
            var set = Weather.getSunset(loc, now);
            if (rise != null && set != null) {
                return nowEpoch < rise.value() || nowEpoch >= set.value();
            }
        }
        return nowInfo.hour < 6 || nowInfo.hour >= 18;
    }

    function selectValidHeartRate(liveHr as Number?, historyHr as Number?) as Number? {
        if (liveHr != null && liveHr > 0 && liveHr != ActivityMonitor.INVALID_HR_SAMPLE) {
            return liveHr;
        }
        if (historyHr != null && historyHr > 0 && historyHr != ActivityMonitor.INVALID_HR_SAMPLE) {
            return historyHr;
        }
        return null;
    }

    // Picks the freshest location a watch face can read (it cannot start GPS itself).
    // A fixed priority let an untimed or old fix hide a newer one, so timestamped sources go first, newest wins:
    //   1. Position fix (accuracy != NOT_AVAILABLE) or Weather position, by Position.Info.when vs observationTime;
    //      a tie keeps the GPS fix, which is more precise than a weather observation point.
    //   2. Untimed sources in the original order: Activity.Info -> Weather -> Position.
    //   3. Stored wc_gps, then null.
    function selectGpsCandidate(
        actLat as Double?,
        actLon as Double?,
        weatherLat as Double?,
        weatherLon as Double?,
        weatherEpoch as Number?,
        posLat as Double?,
        posLon as Double?,
        posAccuracy as Number?,
        posEpoch as Number?,
        storedLat as Double?,
        storedLon as Double?
    ) as [Double, Double]? {
        var posOk = posAccuracy != null &&
            posAccuracy != Position.QUALITY_NOT_AVAILABLE &&
            _isValidCoord(posLat, posLon);
        var weatherOk = _isValidCoord(weatherLat, weatherLon);
        var posTimed = posOk && posEpoch != null;
        var weatherTimed = weatherOk && weatherEpoch != null;

        if (posTimed && (!weatherTimed || (posEpoch as Number) >= (weatherEpoch as Number))) {
            return [posLat as Double, posLon as Double];
        }
        if (weatherTimed) {
            return [weatherLat as Double, weatherLon as Double];
        }
        if (_isValidCoord(actLat, actLon)) {
            return [actLat as Double, actLon as Double];
        }
        if (weatherOk) {
            return [weatherLat as Double, weatherLon as Double];
        }
        if (posOk) {
            return [posLat as Double, posLon as Double];
        }
        if (_isValidCoord(storedLat, storedLon)) {
            return [storedLat as Double, storedLon as Double];
        }
        return null;
    }

    // Reads every source each time: freshness can only be judged by comparing them.
    function readGps(data as DataLayer, nowEpoch as Number, persistToStorage as Boolean) as Boolean {
        var actLat = null as Double?;
        var actLon = null as Double?;
        var actInfo = Activity.getActivityInfo();
        if (actInfo != null && actInfo.currentLocation != null) {
            var deg = (actInfo.currentLocation as Position.Location).toDegrees();
            actLat = deg[0];
            actLon = deg[1];
        }

        var wxLat = null as Double?;
        var wxLon = null as Double?;
        var wxEpoch = null as Number?;
        var cond = Weather.getCurrentConditions();
        if (cond != null && cond.observationLocationPosition != null) {
            var deg = (cond.observationLocationPosition as Position.Location).toDegrees();
            wxLat = deg[0];
            wxLon = deg[1];
            if (cond.observationTime != null) {
                wxEpoch = (cond.observationTime as Time.Moment).value();
            }
        }

        var posLat = null as Double?;
        var posLon = null as Double?;
        var posAcc = null as Number?;
        var posEpoch = null as Number?;
        var posInfo = Position.getInfo();
        if (posInfo != null) {
            posAcc = posInfo.accuracy;
            if (posInfo.position != null) {
                var deg = (posInfo.position as Position.Location).toDegrees();
                posLat = deg[0];
                posLon = deg[1];
            }
            if (posInfo.when != null) {
                posEpoch = (posInfo.when as Time.Moment).value();
            }
        }

        var selected = selectGpsCandidate(
            actLat,
            actLon,
            wxLat,
            wxLon,
            wxEpoch,
            posLat,
            posLon,
            posAcc,
            posEpoch,
            data.gpsLat,
            data.gpsLon
        );
        if (selected == null) {
            return false;
        }
        return persistToStorage
            ? data.updateGps(selected[0], selected[1], nowEpoch)
            : data.updateGpsInRam(selected[0], selected[1], nowEpoch);
    }

    function readBodyBattery(data as DataLayer, nowEpoch as Number) as Void {
        // Scan newest-first without a short count cap so gaps (e.g. workouts) still preserve STALE scores.
        var iter = SensorHistory.getBodyBatteryHistory({
            :order => SensorHistory.ORDER_NEWEST_FIRST,
        });
        _applyLatestSensorSample(iter, data, true, nowEpoch);
    }

    function readStress(data as DataLayer, nowEpoch as Number) as Void {
        var iter = SensorHistory.getStressHistory({
            :order => SensorHistory.ORDER_NEWEST_FIRST,
        });
        _applyLatestSensorSample(iter, data, false, nowEpoch);
    }

    function readHeartRate(data as DataLayer, nowEpoch as Number) as Void {
        var liveHr = null as Number?;
        var actInfo = Activity.getActivityInfo();
        if (actInfo != null) {
            liveHr = actInfo.currentHeartRate;
        }

        var resolved = selectValidHeartRate(liveHr, null);
        if (resolved == null) {
            var histIter = ActivityMonitor.getHeartRateHistory(1, true);
            var sample = histIter.next();
            var histHr = (sample != null) ? sample.heartRate : null;
            resolved = selectValidHeartRate(null, histHr);
        }
        data.updateHeartRate(resolved, nowEpoch);
    }

    function readSteps(data as DataLayer, nowEpoch as Number) as Void {
        var info = ActivityMonitor.getInfo();
        data.updateSteps(info.steps, info.stepGoal, nowEpoch);
    }

    function _computeCycleProgress(nowEpoch as Number, prevEpoch as Number?, nextEpoch as Number) as Float {
        if (prevEpoch == null) {
            return 0.0f;
        }
        var prev = prevEpoch as Number;
        var span = nextEpoch - prev;
        if (span <= 0) {
            return 0.0f;
        }
        var elapsed = nowEpoch - prev;
        if (elapsed <= 0) {
            return 0.0f;
        }
        if (elapsed >= span) {
            return 1.0f;
        }
        return elapsed.toFloat() / span.toFloat();
    }

    // Exactly 0,0 is rejected: some firmware reports a missing fix that way instead of null.
    function _isValidCoord(lat as Double?, lon as Double?) as Boolean {
        if (lat == null || lon == null) {
            return false;
        }
        var la = lat as Double;
        var lo = lon as Double;
        if (la == 0.0d && lo == 0.0d) {
            return false;
        }
        return la >= -90.0d && la <= 90.0d && lo >= -180.0d && lo <= 180.0d;
    }

    function _applyLatestSensorSample(
        iter as SensorHistory.SensorHistoryIterator,
        data as DataLayer,
        isBodyBattery as Boolean,
        nowEpoch as Number
    ) as Void {
        var sample = iter.next();
        while (sample != null) {
            var raw = sample.data;
            if (raw != null) {
                var val = Math.round(raw.toFloat()).toNumber();
                if (val >= 0) {
                    var sampleEpoch = sample.when.value();
                    if (isBodyBattery) {
                        data.updateBodyBattery(val, sampleEpoch, nowEpoch);
                    } else {
                        data.updateStress(val, sampleEpoch, nowEpoch);
                    }
                    return;
                }
            }
            sample = iter.next();
        }
        if (isBodyBattery) {
            data.updateBodyBattery(null, null, nowEpoch);
        } else {
            data.updateStress(null, null, nowEpoch);
        }
    }
}
