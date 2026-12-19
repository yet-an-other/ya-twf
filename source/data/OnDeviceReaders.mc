import Toybox.Activity;
import Toybox.ActivityMonitor;
import Toybox.Lang;
import Toybox.Math;
import Toybox.Position;
import Toybox.SensorHistory;
import Toybox.Weather;

// Direct foreground Toybox sensor readers (API 6.0+ floor; Complications seam deferred post-v1).
module OnDeviceReaders {
    function selectValidHeartRate(liveHr as Number?, historyHr as Number?) as Number? {
        if (liveHr != null && liveHr > 0 && liveHr != ActivityMonitor.INVALID_HR_SAMPLE) {
            return liveHr;
        }
        if (historyHr != null && historyHr > 0 && historyHr != ActivityMonitor.INVALID_HR_SAMPLE) {
            return historyHr;
        }
        return null;
    }

    // 4-step GPS fallback chain: Activity.Info -> Weather -> Position (accuracy != NOT_AVAILABLE) -> wc_gps -> null.
    function selectGpsCandidate(
        actLat as Double?,
        actLon as Double?,
        weatherLat as Double?,
        weatherLon as Double?,
        posLat as Double?,
        posLon as Double?,
        posAccuracy as Number?,
        storedLat as Double?,
        storedLon as Double?
    ) as [Double, Double]? {
        if (_isValidCoord(actLat, actLon)) {
            return [actLat as Double, actLon as Double];
        }
        if (_isValidCoord(weatherLat, weatherLon)) {
            return [weatherLat as Double, weatherLon as Double];
        }
        if (posAccuracy != null &&
            posAccuracy != Position.QUALITY_NOT_AVAILABLE &&
            _isValidCoord(posLat, posLon)) {
            return [posLat as Double, posLon as Double];
        }
        if (_isValidCoord(storedLat, storedLon)) {
            return [storedLat as Double, storedLon as Double];
        }
        return null;
    }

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
        if (!_isValidCoord(actLat, actLon)) {
            var cond = Weather.getCurrentConditions();
            if (cond != null && cond.observationLocationPosition != null) {
                var deg = (cond.observationLocationPosition as Position.Location).toDegrees();
                wxLat = deg[0];
                wxLon = deg[1];
            }
        }

        var posLat = null as Double?;
        var posLon = null as Double?;
        var posAcc = null as Number?;
        if (!_isValidCoord(actLat, actLon) && !_isValidCoord(wxLat, wxLon)) {
            var posInfo = Position.getInfo();
            if (posInfo != null) {
                posAcc = posInfo.accuracy;
                if (posInfo.position != null) {
                    var deg = (posInfo.position as Position.Location).toDegrees();
                    posLat = deg[0];
                    posLon = deg[1];
                }
            }
        }

        var selected = selectGpsCandidate(
            actLat,
            actLon,
            wxLat,
            wxLon,
            posLat,
            posLon,
            posAcc,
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

    function _isValidCoord(lat as Double?, lon as Double?) as Boolean {
        if (lat == null || lon == null) {
            return false;
        }
        var la = lat as Double;
        var lo = lon as Double;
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
