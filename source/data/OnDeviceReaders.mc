import Toybox.Activity;
import Toybox.ActivityMonitor;
import Toybox.Lang;
import Toybox.Math;
import Toybox.SensorHistory;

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
