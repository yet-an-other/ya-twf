import Toybox.Application.Storage;
import Toybox.Lang;
import Toybox.Math;

// Background-safe WatchCluster Application.Storage mirror, payload normalizer, and FX ring buffer (ADR-0002).
(:background)
module WatchClusterStore {
    const KEY_CFG = "wc_cfg";
    const KEY_GPS = "wc_gps";
    const KEY_DATA = "wc_data";
    const KEY_FX_HIST = "wc_fx_hist";
    const KEY_SCHED = "wc_sched";

    // Mirror bits 0..2 of DataFeeds so WatchClusterStore/WatchClusterService stay isolated in (:background).
    const MASK_LOCATION = 1 << 0;
    const MASK_WEATHER = 1 << 1;
    const MASK_FX = 1 << 2;
    const MASK_ANY = MASK_LOCATION | MASK_WEATHER | MASK_FX;

    const DEFAULT_REF_INTERVAL_MIN = 15;
    const MIN_REF_INTERVAL_MIN = 5;
    const MAX_CITY_NAME_LEN = 64;
    const MAX_FX_HISTORY = 24;
    const FX_BUCKET_SEC = 3600;
    const LOC_DRIFT_THRESHOLD_MILLI = 50; // 0.05 deg in milli-degrees
    const INVALID_BODY_CODE = -400;

    function toMilliDeg(deg as Double) as Number {
        return Math.round(deg * 1000.0d).toNumber();
    }

    function roundCoord3(deg as Double) as Double {
        return toMilliDeg(deg).toDouble() / 1000.0d;
    }

    function isLocationDrifted(
        locLat as Double?,
        locLon as Double?,
        gpsLat as Double?,
        gpsLon as Double?
    ) as Boolean {
        if (locLat == null || locLon == null || gpsLat == null || gpsLon == null) {
            return false;
        }
        var dLat = toMilliDeg(gpsLat as Double) - toMilliDeg(locLat as Double);
        if (dLat < 0) {
            dLat = -dLat;
        }
        var dLon = toMilliDeg(gpsLon as Double) - toMilliDeg(locLon as Double);
        if (dLon < 0) {
            dLon = -dLon;
        }
        if (dLon > 180000) {
            dLon = 360000 - dLon;
        }
        if (dLat > LOC_DRIFT_THRESHOLD_MILLI || dLon > LOC_DRIFT_THRESHOLD_MILLI) {
            return true;
        }
        return (dLat * dLat) + (dLon * dLon) > (LOC_DRIFT_THRESHOLD_MILLI * LOC_DRIFT_THRESHOLD_MILLI);
    }

    function readConfig() as Dictionary<String, Object?>? {
        return _readDict(KEY_CFG);
    }

    function writeConfig(
        url as String,
        wcMask as Number,
        wp as String,
        bc as String,
        tc as String,
        appVersion as String,
        deviceName as String
    ) as Dictionary<String, Object?> {
        var cfg = {
            "u" => url,
            "m" => wcMask & MASK_ANY,
            "wp" => wp,
            "bc" => bc,
            "tc" => tc,
            "av" => appVersion,
            "dn" => deviceName,
        } as Dictionary<String, Object?>;
        Storage.setValue(KEY_CFG, cfg as Dictionary<Storage.KeyType, Storage.ValueType>);
        return cfg;
    }

    function endpointMatches(cfg as Dictionary<String, Object?>, url as String) as Boolean {
        return _strFieldEq(cfg, "u", url);
    }

    function configMatches(
        prev as Dictionary<String, Object?>?,
        url as String,
        wcMask as Number,
        wp as String,
        bc as String,
        tc as String,
        appVersion as String,
        deviceName as String
    ) as Boolean {
        if (prev == null) {
            return false;
        }
        var mask = wcMask & MASK_ANY;
        return endpointMatches(prev, url) &&
            _numFieldEq(prev, "m", mask) &&
            _strFieldEq(prev, "wp", wp) &&
            _strFieldEq(prev, "bc", bc) &&
            _strFieldEq(prev, "tc", tc) &&
            _strFieldEq(prev, "av", appVersion) &&
            _strFieldEq(prev, "dn", deviceName);
    }

    function readGps() as Dictionary<String, Object?>? {
        return _readDict(KEY_GPS);
    }

    // Rounds coordinates to 3 decimals and writes wc_gps only when rounded coordinates change.
    function writeGps(latDeg as Double, lonDeg as Double, nowEpoch as Number) as Boolean {
        var latMilli = toMilliDeg(latDeg);
        var lonMilli = toMilliDeg(lonDeg);
        var prev = readGps();
        if (prev != null) {
            var prevLat = extractDouble(prev["lat"]);
            var prevLon = extractDouble(prev["lon"]);
            if (prevLat != null && prevLon != null &&
                toMilliDeg(prevLat as Double) == latMilli &&
                toMilliDeg(prevLon as Double) == lonMilli) {
                return false;
            }
        }
        Storage.setValue(KEY_GPS, {
            "lat" => latMilli.toDouble() / 1000.0d,
            "lon" => lonMilli.toDouble() / 1000.0d,
            "ts" => nowEpoch,
        } as Dictionary<Storage.KeyType, Storage.ValueType>);
        return true;
    }

    function readData() as Dictionary<String, Object?>? {
        return _readDict(KEY_DATA);
    }

    function readFxHistory() as Dictionary<String, Object?>? {
        return _readDict(KEY_FX_HIST);
    }

    function clearFxHistory() as Void {
        Storage.deleteValue(KEY_FX_HIST);
    }

    function extractFxHistoryRates(
        hist as Dictionary<String, Object?>?,
        expectedPair as String
    ) as Array<Float> {
        var pts = _readFxHistoryPoints(hist, expectedPair);
        var rates = new Array<Float>[pts.size()];
        for (var i = 0; i < pts.size(); i++) {
            rates[i] = pts[i][1].toFloat();
        }
        return rates;
    }

    function computeFxPercentDelta(rates as Array<Float>?) as Float? {
        if (rates == null || rates.size() < 2) {
            return null;
        }
        var oldest = rates[0];
        var newest = rates[rates.size() - 1];
        if (!(oldest > 0.0f) || !(newest > 0.0f)) {
            return null;
        }
        return ((newest - oldest) / oldest) * 100.0f;
    }

    function readSchedule() as Dictionary<String, Object?>? {
        return _readDict(KEY_SCHED);
    }

    function clearSchedule() as Void {
        Storage.deleteValue(KEY_SCHED);
    }

    // Classifies HTTP responseCode before inspecting data, normalizes wc_data/wc_fx_hist/wc_sched, and returns exitCode.
    function handleResponse(
        responseCode as Number,
        data as Object?,
        nowSec as Number,
        reqLat as Double?,
        reqLon as Double?,
        reqPair as String?
    ) as Number {
        var prevSched = readSchedule();
        var prevRefInt = _parseRefInterval(prevSched != null ? prevSched["refInt"] : null);
        var prevErrStreak = _extractNonNegInt(prevSched != null ? prevSched["errStreak"] : null, 0);

        if (responseCode == 403) {
            _writeSchedule(prevRefInt, prevErrStreak, 403, nowSec);
            return 403;
        }

        if (responseCode != 200) {
            _writeSchedule(prevRefInt, prevErrStreak + 1, responseCode, nowSec);
            return responseCode;
        }

        if (!(data instanceof Dictionary)) {
            _writeSchedule(prevRefInt, prevErrStreak + 1, INVALID_BODY_CODE, nowSec);
            return INVALID_BODY_CODE;
        }

        var body = data as Dictionary<Object, Object?>;
        var refInt = _parseRefInterval(body["ref-interval"]);

        var existing = readData();
        var store = _copyKnownDataFields(existing);
        var dataChanged = false;

        // Evaluate location, weather, and exchange status.statusCode independently (1=Ok, -1=Error, 0=Unrequested).
        var locObj = body["location"];
        if (locObj instanceof Dictionary) {
            var locDict = locObj as Dictionary<Object, Object?>;
            var locCode = _extractStatusCode(locDict);
            if (locCode == 1) {
                if (locDict.hasKey("localityName")) {
                    store["locCity"] = _normalizeCityName(locDict["localityName"]);
                    var code = extractString(locDict["countryCode"]);
                    store["locCountry"] = (code != null && code.length() == 3) ? code.toUpper() : null;
                } else {
                    store["locCity"] = _normalizeCityName(locDict["cityName"]);
                    store.remove("locCountry");
                }
                store["locTs"] = nowSec;
                store["locLat"] = reqLat;
                store["locLon"] = reqLon;
                store["locErr"] = null;
                dataChanged = true;
            } else if (locCode == -1) {
                store["locErr"] = _extractStatusErrorCode(locDict);
                dataChanged = true;
            }
        }

        var wxObj = body["weather"];
        if (wxObj instanceof Dictionary) {
            var wxDict = wxObj as Dictionary<Object, Object?>;
            var wxCode = _extractStatusCode(wxDict);
            if (wxCode == 1) {
                store["wxProv"] = extractString(wxDict["weatherProvider"]);
                store["wxIcon"] = _normalizeWeatherIcon(wxDict["icon"]);
                store["wxTemp"] = extractFloat(wxDict["temperature"]);
                var low = extractFloat(wxDict["temperatureLow"]);
                var high = extractFloat(wxDict["temperatureHigh"]);
                var hasRange = low != null && high != null && high >= low;
                store["wxLow"] = hasRange ? low : null;
                store["wxHigh"] = hasRange ? high : null;
                store["wxWind"] = extractFloat(wxDict["windSpeed"]);
                store["wxHum"] = extractFloat(wxDict["humidity"]);
                store["wxPrecip"] = extractFloat(wxDict["precipProbability"]);
                store["wxPres"] = extractFloat(wxDict["pressure"]);
                store["wxTs"] = nowSec;
                store["wxErr"] = null;
                dataChanged = true;
            } else if (wxCode == -1) {
                store["wxErr"] = _extractStatusErrorCode(wxDict);
                dataChanged = true;
            }
        }

        var fxObj = body["exchange"];
        if (fxObj instanceof Dictionary) {
            var fxDict = fxObj as Dictionary<Object, Object?>;
            var fxCode = _extractStatusCode(fxDict);
            if (fxCode == 1) {
                var rate = extractFloat(fxDict["exchangeRate"]);
                if (rate != null && rate > 0.0f && reqPair != null && reqPair.length() > 0) {
                    store["fxRate"] = rate;
                    store["fxPair"] = reqPair;
                    store["fxTs"] = nowSec;
                    store["fxErr"] = null;
                    _updateFxHistory(reqPair, nowSec, rate);
                    dataChanged = true;
                } else {
                    store["fxErr"] = -1;
                    dataChanged = true;
                }
            } else if (fxCode == -1) {
                store["fxErr"] = _extractStatusErrorCode(fxDict);
                dataChanged = true;
            }
        }

        if (dataChanged) {
            Storage.setValue(KEY_DATA, store as Dictionary<Storage.KeyType, Storage.ValueType>);
        }
        _writeSchedule(refInt, 0, 200, nowSec);
        return 200;
    }

    function _writeSchedule(refInt as Number, errStreak as Number, lastHttp as Number, lastAttemptTs as Number) as Void {
        Storage.setValue(KEY_SCHED, {
            "refInt" => refInt,
            "errStreak" => errStreak,
            "lastHttp" => lastHttp,
            "lastAttemptTs" => lastAttemptTs,
        } as Dictionary<Storage.KeyType, Storage.ValueType>);
    }

    function _copyKnownDataFields(existing as Dictionary<String, Object?>?) as Dictionary<String, Object?> {
        var out = {} as Dictionary<String, Object?>;
        if (existing == null) {
            return out;
        }
        var keys = [
            "locCity", "locCountry", "locTs", "locLat", "locLon", "locErr",
            "wxProv", "wxIcon", "wxTemp", "wxLow", "wxHigh", "wxWind", "wxHum", "wxPrecip", "wxPres", "wxTs", "wxErr",
            "fxRate", "fxPair", "fxTs", "fxErr",
        ] as Array<String>;
        for (var i = 0; i < keys.size(); i++) {
            var k = keys[i];
            if (existing.hasKey(k)) {
                out[k] = existing[k];
            }
        }
        return out;
    }

    function _readFxHistoryPoints(
        hist as Dictionary<String, Object?>?,
        expectedPair as String
    ) as Array<Array<Numeric>> {
        var pts = [] as Array<Array<Numeric>>;
        if (hist == null || expectedPair.length() == 0 || !_strFieldEq(hist, "pair", expectedPair)) {
            return pts;
        }
        var rawPts = hist["pts"];
        if (!(rawPts instanceof Array)) {
            return pts;
        }
        var arr = rawPts as Array<Object?>;
        for (var i = 0; i < arr.size(); i++) {
            var entry = arr[i];
            if (entry instanceof Array) {
                var pairArr = entry as Array<Object?>;
                if (pairArr.size() >= 2) {
                    var ts = extractNumber(pairArr[0]);
                    var r = extractFloat(pairArr[1]);
                    if (ts != null && r != null && (r as Float) > 0.0f) {
                        pts.add([ts, r] as Array<Numeric>);
                    }
                }
            }
        }
        return pts;
    }

    function _updateFxHistory(pair as String, nowSec as Number, rate as Float) as Void {
        var pts = _readFxHistoryPoints(readFxHistory(), pair);

        var count = pts.size();
        if (count > 0) {
            var tail = pts[count - 1];
            var tailTs = tail[0].toNumber();
            if ((nowSec - tailTs) < FX_BUCKET_SEC) {
                // Keep the opening bucket timestamp fixed so sub-hour polls still roll over after 3600s.
                pts[count - 1] = [tailTs, rate] as Array<Numeric>;
            } else {
                pts.add([nowSec, rate] as Array<Numeric>);
            }
        } else {
            pts.add([nowSec, rate] as Array<Numeric>);
        }

        if (pts.size() > MAX_FX_HISTORY) {
            pts = pts.slice(pts.size() - MAX_FX_HISTORY, null) as Array<Array<Numeric>>;
        }

        Storage.setValue(KEY_FX_HIST, {
            "pair" => pair,
            "pts" => pts,
        } as Dictionary<Storage.KeyType, Storage.ValueType>);
    }

    function _parseRefInterval(raw as Object?) as Number {
        var parsed = extractNumber(raw);
        if (parsed == null) {
            return DEFAULT_REF_INTERVAL_MIN;
        }
        return (parsed < MIN_REF_INTERVAL_MIN) ? MIN_REF_INTERVAL_MIN : parsed;
    }

    function _extractNonNegInt(raw as Object?, fallback as Number) as Number {
        var parsed = extractNumber(raw);
        if (parsed == null || parsed < 0) {
            return fallback;
        }
        return parsed;
    }

    function _extractStatusCode(domainDict as Dictionary<Object, Object?>) as Number {
        var status = domainDict["status"];
        if (status instanceof Dictionary) {
            var code = extractNumber((status as Dictionary<Object, Object?>)["statusCode"]);
            if (code != null) {
                return code;
            }
        }
        return 0;
    }

    function _extractStatusErrorCode(domainDict as Dictionary<Object, Object?>) as Number {
        var status = domainDict["status"];
        if (status instanceof Dictionary) {
            var code = extractNumber((status as Dictionary<Object, Object?>)["errorCode"]);
            if (code != null && code != 0) {
                return code;
            }
        }
        return -1;
    }

    function _normalizeCityName(raw as Object?) as String? {
        if (!(raw instanceof String)) {
            return null;
        }
        var trimmed = _trim(raw as String);
        if (trimmed.length() == 0) {
            return null;
        }
        if (trimmed.length() <= MAX_CITY_NAME_LEN) {
            return trimmed;
        }
        var cut = trimmed.substring(0, MAX_CITY_NAME_LEN);
        return (cut != null && cut.length() > 0) ? cut : null;
    }

    function _normalizeWeatherIcon(raw as Object?) as String? {
        if (!(raw instanceof String)) {
            return null;
        }
        var s = raw as String;
        if (s.equals("clear-day") || s.equals("clear-night") ||
            s.equals("cloudy") || s.equals("fog") ||
            s.equals("partly-cloudy-day") || s.equals("partly-cloudy-night") ||
            s.equals("rain") || s.equals("snow") ||
            s.equals("sleet") || s.equals("wind")) {
            return s;
        }
        return null;
    }

    function _trim(value as String) as String {
        var chars = value.toCharArray();
        var len = chars.size();
        var start = 0;
        while (start < len && isSpace(chars[start])) {
            start++;
        }
        var end = len;
        while (end > start && isSpace(chars[end - 1])) {
            end--;
        }
        if (start >= end) {
            return "";
        }
        if (start == 0 && end == len) {
            return value;
        }
        var sliced = value.substring(start, end);
        return sliced != null ? sliced : "";
    }

    function isSpace(c as Char) as Boolean {
        var code = c.toNumber();
        return code == 32 || (code >= 9 && code <= 13);
    }

    function extractDouble(raw as Object?) as Double? {
        if (raw instanceof Double) {
            return raw as Double;
        }
        if (raw instanceof Float) {
            return (raw as Float).toDouble();
        }
        if (raw instanceof Number) {
            return (raw as Number).toDouble();
        }
        if (raw instanceof Long) {
            return (raw as Long).toDouble();
        }
        return null;
    }

    function extractFloat(raw as Object?) as Float? {
        if (raw instanceof Float) {
            return raw as Float;
        }
        if (raw instanceof Double) {
            return (raw as Double).toFloat();
        }
        if (raw instanceof Number) {
            return (raw as Number).toFloat();
        }
        if (raw instanceof Long) {
            return (raw as Long).toFloat();
        }
        return null;
    }

    function extractNumber(raw as Object?) as Number? {
        if (raw instanceof Number) {
            return raw as Number;
        }
        if (raw instanceof Long) {
            return (raw as Long).toNumber();
        }
        if (raw instanceof Float) {
            return (raw as Float).toNumber();
        }
        if (raw instanceof Double) {
            return (raw as Double).toNumber();
        }
        return null;
    }

    function extractString(raw as Object?) as String? {
        if (raw instanceof String) {
            return raw as String;
        }
        return null;
    }

    function _readDict(key as String) as Dictionary<String, Object?>? {
        var raw = Storage.getValue(key);
        if (raw instanceof Dictionary) {
            return raw as Dictionary<String, Object?>;
        }
        return null;
    }

    function _strFieldEq(dict as Dictionary<String, Object?>, key as String, expected as String) as Boolean {
        var val = dict[key];
        return (val instanceof String) && (val as String).equals(expected);
    }

    function _numFieldEq(dict as Dictionary<String, Object?>, key as String, expected as Number) as Boolean {
        var val = dict[key];
        return (val instanceof Number) && (val as Number) == expected;
    }
}
