import Toybox.Background;
import Toybox.Communications;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;

(:background)
class WatchClusterRequest {
    var url as String;
    var params as Dictionary<Object, Object>;
    var reqLat as Double?;
    var reqLon as Double?;
    var reqPair as String?;

    function initialize(
        url as String,
        params as Dictionary<Object, Object>,
        reqLat as Double?,
        reqLon as Double?,
        reqPair as String?
    ) {
        self.url = url;
        self.params = params;
        self.reqLat = reqLat;
        self.reqLon = reqLon;
        self.reqPair = reqPair;
    }

    function recordResponse(responseCode as Number, data as Object?, nowSec as Number) as Number? {
        // A late reply must not replace the result for a new server or API key.
        var cfg = WatchClusterStore.readConfig();
        if (cfg == null || !WatchClusterStore.endpointMatches(cfg, url, params["apiToken"] as String)) {
            return null;
        }
        return WatchClusterStore.handleResponse(responseCode, data, nowSec, reqLat, reqLon, reqPair);
    }
}

// Isolated (:background) ServiceDelegate performing at most one WatchCluster HTTPS GET per wake (ADR-0002).
(:background)
class WatchClusterService extends System.ServiceDelegate {
    private var _request as WatchClusterRequest? = null;

    function initialize() {
        ServiceDelegate.initialize();
    }

    static function shouldSkipWake(phoneConnected as Boolean, doNotDisturb as Boolean) as Boolean {
        return !phoneConnected || doNotDisturb;
    }

    static function buildTelemetry(
        uniqueId as String?,
        partNumber as String?,
        fwVersion as Array<Number>?,
        monkeyVersion as Array<Number>?
    ) as Dictionary<String, String> {
        var did = (uniqueId != null && uniqueId.length() > 0) ? uniqueId : "unknown";
        var dn = (partNumber != null && partNumber.length() > 0) ? partNumber : "unknown";
        var fw = _joinVersion(fwVersion, "0.0");
        var ciqv = _joinVersion(monkeyVersion, "0.0.0");
        return {
            "did" => did,
            "dn" => dn,
            "fw" => fw,
            "ciqv" => ciqv,
        } as Dictionary<String, String>;
    }

    static function planRequest(
        cfg as Dictionary<String, Object?>?,
        gps as Dictionary<String, Object?>?,
        telemetry as Dictionary<String, String>
    ) as WatchClusterRequest? {
        if (cfg == null) {
            return null;
        }
        var url = WatchClusterStore.extractString(cfg["u"]);
        var token = WatchClusterStore.extractString(cfg["t"]);
        var maskRaw = WatchClusterStore.extractNumber(cfg["m"]);
        if (url == null || token == null || token.length() == 0 || maskRaw == null) {
            return null;
        }
        if (!_isValidHttpsUrl(url)) {
            return null;
        }
        var mask = maskRaw & WatchClusterStore.MASK_ANY;
        if (mask == 0) {
            return null;
        }

        var av = WatchClusterStore.extractString(cfg["av"]);
        var params = {
            "apiToken" => token,
            "did" => _telemetryOr(telemetry, "did", "unknown"),
            "dn" => _telemetryOr(telemetry, "dn", "unknown"),
            "av" => (av != null && av.length() > 0) ? av : "0.0.0",
            "fw" => _telemetryOr(telemetry, "fw", "0.0"),
            "ciqv" => _telemetryOr(telemetry, "ciqv", "0.0.0"),
        } as Dictionary<Object, Object>;

        var reqLat = null as Double?;
        var reqLon = null as Double?;
        if ((mask & (WatchClusterStore.MASK_LOCATION | WatchClusterStore.MASK_WEATHER)) != 0 && gps != null) {
            var lat = WatchClusterStore.extractDouble(gps["lat"]);
            var lon = WatchClusterStore.extractDouble(gps["lon"]);
            if (lat != null && lon != null && lat >= -90.0d && lat <= 90.0d && lon >= -180.0d && lon <= 180.0d) {
                var rLat = WatchClusterStore.roundCoord3(lat);
                var rLon = WatchClusterStore.roundCoord3(lon);
                params["lat"] = rLat.format("%.3f");
                params["lon"] = rLon.format("%.3f");
                reqLat = rLat;
                reqLon = rLon;

                if ((mask & WatchClusterStore.MASK_WEATHER) != 0) {
                    var wp = WatchClusterStore.extractString(cfg["wp"]);
                    if (wp != null && wp.length() > 0) {
                        params["wp"] = wp;
                    }
                }
            }
        }

        var reqPair = null as String?;
        if ((mask & WatchClusterStore.MASK_FX) != 0) {
            var bc = WatchClusterStore.extractString(cfg["bc"]);
            var tc = WatchClusterStore.extractString(cfg["tc"]);
            if (bc != null && bc.length() > 0 && tc != null && tc.length() > 0) {
                params["bc"] = bc;
                params["tc"] = tc;
                reqPair = bc + "/" + tc;
            }
        }

        return new WatchClusterRequest(url, params, reqLat, reqLon, reqPair);
    }

    function onTemporalEvent() as Void {
        var settings = System.getDeviceSettings();
        var isDnd = (settings has :doNotDisturb) ? settings.doNotDisturb : false;
        if (shouldSkipWake(settings.phoneConnected, isDnd)) {
            Background.exit(null);
            return;
        }

        var cfg = WatchClusterStore.readConfig();
        var gps = WatchClusterStore.readGps();
        var telemetry = buildTelemetry(
            settings.uniqueIdentifier,
            settings.partNumber,
            settings.firmwareVersion,
            settings.monkeyVersion
        );

        var req = planRequest(cfg, gps, telemetry);
        if (req == null) {
            Background.exit(null);
            return;
        }

        _request = req;

        var options = {
            :method => Communications.HTTP_REQUEST_METHOD_GET,
            :headers => {
                "Accept" => "application/json",
            },
            :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON,
        };

        try {
            Communications.makeWebRequest(req.url, req.params, options, method(:onReceive));
        } catch (ex) {
            onReceive(-1, null);
        }
    }

    function onReceive(responseCode as Number, data as Communications.ContentType or Null) as Void {
        var req = _request;
        Background.exit(req != null ? req.recordResponse(responseCode, data, Time.now().value()) : null);
    }

    private static function _joinVersion(parts as Array<Number>?, fallback as String) as String {
        if (parts == null || parts.size() == 0) {
            return fallback;
        }
        var out = "";
        for (var i = 0; i < parts.size(); i++) {
            if (i > 0) {
                out += ".";
            }
            out += parts[i].format("%d");
        }
        return out;
    }

    private static function _telemetryOr(tel as Dictionary<String, String>, key as String, fallback as String) as String {
        var val = tel[key];
        return (val != null && val.length() > 0) ? val : fallback;
    }

    private static function _isValidHttpsUrl(url as String) as Boolean {
        var chars = url.toCharArray();
        var len = chars.size();
        if (len <= 8) {
            return false;
        }
        var prefix = url.substring(0, 8);
        if (prefix == null || !prefix.equals("https://")) {
            return false;
        }
        for (var i = 0; i < len; i++) {
            if (WatchClusterStore.isSpace(chars[i])) {
                return false;
            }
        }
        var c = chars[8];
        return c != '/' && c != '?' && c != '#' && c != ':' && c != '@';
    }
}
