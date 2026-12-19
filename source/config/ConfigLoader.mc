import Toybox.Application.Properties;
import Toybox.Lang;

// Validated foreground watchface configuration parsed read-only from Application.Properties (ADR-0004).
class WatchfaceConfig {
    var wcKey as String;
    var wcUrl as String;
    var wcWp as Number;
    var wcWpName as String;
    var windUnit as Number;
    var wClkId as Number;
    var wClkLat as Float?;
    var wClkLon as Float?;
    var wClkCode as String;
    var fxBc as String;
    var fxTc as String;
    var fxValid as Boolean;
    var bindings as Array<TileId>;

    function initialize(
        wcKey as String,
        wcUrl as String,
        wcWp as Number,
        wcWpName as String,
        windUnit as Number,
        wClkId as Number,
        wClkLat as Float?,
        wClkLon as Float?,
        wClkCode as String,
        fxBc as String,
        fxTc as String,
        fxValid as Boolean,
        bindings as Array<TileId>
    ) {
        self.wcKey = wcKey;
        self.wcUrl = wcUrl;
        self.wcWp = wcWp;
        self.wcWpName = wcWpName;
        self.windUnit = windUnit;
        self.wClkId = wClkId;
        self.wClkLat = wClkLat;
        self.wClkLon = wClkLon;
        self.wClkCode = wClkCode;
        self.fxBc = fxBc;
        self.fxTc = fxTc;
        self.fxValid = fxValid;
        self.bindings = bindings;
    }

    function isWatchClusterConfigured() as Boolean {
        return wcKey.length() > 0 && wcUrl.length() > 0;
    }

    function computeEffectiveFeedMask(slots as Array<SlotDef>) as Number {
        var mask = TileRegistry.computeFeedMask(bindings, slots);
        if (!fxValid) {
            mask &= ~DataFeeds.FEED_WC_FX;
        }
        return mask;
    }
}

// Foreground-only, read-only configuration loader and validator (never calls Properties.setValue()).
module ConfigLoader {
    const DEFAULT_WC_URL = "https://ivan-b.com/watch-api/v2/YAFace";
    const WP_APPLE_DARK_SKY = 0;
    const WP_OPEN_WEATHER = 1;
    const WP_NAME_APPLE_DARK_SKY = "AppleDarkSky";
    const WP_NAME_OPEN_WEATHER = "OpenWeather";
    const WCLK_DEFAULT_ID = 0;
    const WCLK_UTC_ID = 1;
    const WCLK_MAX_ID = 65;

    function resolveWeatherProviderName(wp as Number) as String {
        return (wp == WP_OPEN_WEATHER) ? WP_NAME_OPEN_WEATHER : WP_NAME_APPLE_DARK_SKY;
    }

    // Foreground switch resolving append-only wClk preset IDs to [lat, lon, code] with zero persistent heap table.
    function resolveWorldClockCity(cityId as Number) as [Float?, Float?, String] {
        switch (cityId) {
            case 1:
                return [null, null, "UTC"];
            case 2:
                return [34.0522f, -118.2437f, "LAX"];
            case 3:
                return [37.7749f, -122.4194f, "SFO"];
            case 4:
                return [39.7392f, -104.9903f, "DEN"];
            case 5:
                return [41.8781f, -87.6298f, "CHI"];
            case 6:
                return [43.6532f, -79.3832f, "TOR"];
            case 7:
                return [19.4326f, -99.1332f, "MEX"];
            case 8:
                return [-23.5505f, -46.6333f, "SAO"];
            case 9:
                return [-34.6037f, -58.3816f, "BUE"];
            case 10:
                return [21.3069f, -157.8583f, "HNL"];
            case 11:
                return [61.2181f, -149.9003f, "ANC"];
            case 12:
                return [51.5074f, -0.1278f, "LON"];
            case 13:
                return [53.3498f, -6.2603f, "DUB"];
            case 14:
                return [38.7223f, -9.1393f, "LIS"];
            case 15:
                return [48.8566f, 2.3522f, "PAR"];
            case 16:
                return [52.5200f, 13.4050f, "BER"];
            case 17:
                return [48.2082f, 16.3738f, "VIE"];
            case 18:
                return [47.3769f, 8.5417f, "ZRH"];
            case 19:
                return [37.9838f, 23.7275f, "ATH"];
            case 20:
                return [41.0082f, 28.9784f, "IST"];
            case 21:
                return [30.0444f, 31.2357f, "CAI"];
            case 22:
                return [-26.2041f, 28.0473f, "JNB"];
            case 23:
                return [25.2048f, 55.2708f, "DXB"];
            case 24:
                return [28.6139f, 77.2090f, "DEL"];
            case 25:
                return [13.7563f, 100.5018f, "BKK"];
            case 26:
                return [1.3521f, 103.8198f, "SIN"];
            case 27:
                return [22.3193f, 114.1694f, "HKG"];
            case 28:
                return [35.6762f, 139.6503f, "TYO"];
            case 29:
                return [37.5665f, 126.9780f, "SEL"];
            case 30:
                return [-33.8688f, 151.2093f, "SYD"];
            case 31:
                return [-36.8485f, 174.7633f, "AKL"];
            case 32:
                return [-14.2756f, -170.7020f, "PPG"];
            case 33:
                return [-8.9100f, -140.1000f, "NHV"];
            case 34:
                return [33.4484f, -112.0740f, "PHX"];
            case 35:
                return [4.7110f, -74.0721f, "BOG"];
            case 36:
                return [23.1136f, -82.3666f, "HAV"];
            case 37:
                return [44.6488f, -63.5752f, "YHZ"];
            case 38:
                return [-33.4489f, -70.6693f, "SCL"];
            case 39:
                return [10.4806f, -66.9036f, "CCS"];
            case 40:
                return [47.5615f, -52.7126f, "YYT"];
            case 41:
                return [64.1814f, -51.6941f, "GOH"];
            case 42:
                return [-3.8549f, -32.4233f, "FEN"];
            case 43:
                return [37.7412f, -25.6756f, "PDL"];
            case 44:
                return [14.9330f, -23.5133f, "RAI"];
            case 45:
                return [64.1466f, -21.9426f, "REK"];
            case 46:
                return [6.5244f, 3.3792f, "LOS"];
            case 47:
                return [33.5731f, -7.5898f, "CAS"];
            case 48:
                return [31.7683f, 35.2137f, "JRS"];
            case 49:
                return [55.7558f, 37.6173f, "MOW"];
            case 50:
                return [35.6892f, 51.3890f, "THR"];
            case 51:
                return [34.5553f, 69.2075f, "KBL"];
            case 52:
                return [24.8607f, 67.0011f, "KHI"];
            case 53:
                return [27.7172f, 85.3240f, "KTM"];
            case 54:
                return [23.8103f, 90.4125f, "DAC"];
            case 55:
                return [16.8661f, 96.1951f, "RGN"];
            case 56:
                return [-31.6780f, 128.8890f, "EUC"];
            case 57:
                return [-34.9285f, 138.6007f, "ADL"];
            case 58:
                return [-12.4634f, 130.8456f, "DRW"];
            case 59:
                return [-27.4698f, 153.0251f, "BNE"];
            case 60:
                return [-31.5553f, 159.0821f, "LDH"];
            case 61:
                return [-22.2758f, 166.4580f, "NOU"];
            case 62:
                return [-18.1416f, 178.4419f, "SUV"];
            case 63:
                return [-43.9535f, -176.5597f, "CHT"];
            case 64:
                return [-13.8333f, -171.7667f, "APW"];
            case 65:
                return [1.8721f, -157.4278f, "CXI"];
            case 0:
            default:
                return [40.7128f, -74.0060f, "NYC"];
        }
    }

    function getDefaultSlotTile(slotIndex as Number) as TileId {
        switch (slotIndex) {
            case SlotLayout.SLOT_TOP_BANNER:
                return TILE_LOCATION;
            case SlotLayout.SLOT_SUB_CLOCK:
                return TILE_WORLD_CLOCK;
            case SlotLayout.SLOT_GAUGE_LEFT:
                return TILE_BODY_BATTERY;
            case SlotLayout.SLOT_GAUGE_RIGHT:
                return TILE_STRESS;
            case SlotLayout.SLOT_CARD_TOP:
                return TILE_WEATHER;
            case SlotLayout.SLOT_COMPACT_LEFT:
                return TILE_HEART_RATE;
            case SlotLayout.SLOT_COMPACT_RIGHT:
                return TILE_STEPS;
            case SlotLayout.SLOT_CARD_BOTTOM:
                return TILE_FX;
            case SlotLayout.SLOT_BOTTOM_DIAL:
                return TILE_SUN_EVENT;
            default:
                return TILE_EMPTY;
        }
    }

    function load(slots as Array<SlotDef>) as WatchfaceConfig {
        var raw = {} as Dictionary<String, Object?>;
        raw["wcKey"] = _readPropertySafe("wcKey");
        raw["wClk"] = _readPropertySafe("wClk");
        raw["fxBc"] = _readPropertySafe("fxBc");
        raw["fxTc"] = _readPropertySafe("fxTc");
        raw["s0"] = _readPropertySafe("s0");
        raw["s1"] = _readPropertySafe("s1");
        raw["s2"] = _readPropertySafe("s2");
        raw["s3"] = _readPropertySafe("s3");
        raw["s4"] = _readPropertySafe("s4");
        raw["s5"] = _readPropertySafe("s5");
        raw["s6"] = _readPropertySafe("s6");
        raw["s7"] = _readPropertySafe("s7");
        raw["s8"] = _readPropertySafe("s8");
        raw["wcWp"] = _readPropertySafe("wcWp");
        raw["wUnit"] = _readPropertySafe("wUnit");
        raw["wcUrl"] = _readPropertySafe("wcUrl");
        return parse(raw, slots);
    }

    function parse(raw as Dictionary<String, Object?>, slots as Array<SlotDef>) as WatchfaceConfig {
        var wcKey = _parseWcKey(raw.get("wcKey"));
        var wcUrl = _parseWcUrl(raw.get("wcUrl"));

        var fxBc = "";
        var fxTc = "";
        var parsedBc = _parseCurrencyCode(raw.get("fxBc"));
        var parsedTc = _parseCurrencyCode(raw.get("fxTc"));
        var fxValid = parsedBc.length() == 3 && parsedTc.length() == 3 && !parsedBc.equals(parsedTc);
        if (fxValid) {
            fxBc = parsedBc;
            fxTc = parsedTc;
        }

        var wcWp = WP_APPLE_DARK_SKY;
        var parsedWp = _parseIntStrict(raw.get("wcWp"));
        if (parsedWp == WP_OPEN_WEATHER) {
            wcWp = WP_OPEN_WEATHER;
        }
        var wcWpName = resolveWeatherProviderName(wcWp);

        var windUnit = UnitFormatter.WIND_UNIT_AUTO;
        var parsedWindUnit = _parseIntStrict(raw.get("wUnit"));
        if (parsedWindUnit != null &&
            parsedWindUnit >= UnitFormatter.WIND_UNIT_AUTO &&
            parsedWindUnit <= UnitFormatter.WIND_UNIT_KN) {
            windUnit = parsedWindUnit;
        }

        var wClkId = WCLK_DEFAULT_ID;
        var parsedCity = _parseIntStrict(raw.get("wClk"));
        if (parsedCity != null && parsedCity >= 0 && parsedCity <= WCLK_MAX_ID) {
            wClkId = parsedCity;
        }
        var city = resolveWorldClockCity(wClkId);

        var bindings = new Array<TileId>[SlotLayout.SLOT_COUNT];
        for (var i = 0; i < SlotLayout.SLOT_COUNT; i++) {
            var slotKey = "s" + i.format("%d");
            bindings[i] = _parseSlotBinding(raw.get(slotKey), i, slots[i].archetype);
        }

        return new WatchfaceConfig(
            wcKey,
            wcUrl,
            wcWp,
            wcWpName,
            windUnit,
            wClkId,
            city[0],
            city[1],
            city[2],
            fxBc,
            fxTc,
            fxValid,
            bindings
        );
    }

    function _readPropertySafe(key as String) as Object? {
        try {
            return Properties.getValue(key);
        } catch (ex) {
            return null;
        }
    }

    function _parseWcKey(raw as Object?) as String {
        if (!(raw instanceof String)) {
            return "";
        }
        return _trim(raw as String);
    }

    function _parseCurrencyCode(raw as Object?) as String {
        if (!(raw instanceof String)) {
            return "";
        }
        var upper = _trim(raw as String).toUpper();
        var chars = upper.toCharArray();
        if (chars.size() != 3) {
            return "";
        }
        for (var i = 0; i < 3; i++) {
            var code = chars[i].toNumber();
            if (code < 65 || code > 90) {
                return "";
            }
        }
        return upper;
    }

    // Fail-closed HTTPS validation: blank resolves to prod default, non-blank invalid resolves to "".
    function _parseWcUrl(raw as Object?) as String {
        if (raw == null) {
            return DEFAULT_WC_URL;
        }
        if (!(raw instanceof String)) {
            return "";
        }
        var trimmed = _trim(raw as String);
        if (trimmed.length() == 0) {
            return DEFAULT_WC_URL;
        }

        var chars = trimmed.toCharArray();
        var len = chars.size();
        if (len <= 8) {
            return "";
        }
        var prefix = trimmed.substring(0, 8);
        if (prefix == null || !prefix.equals("https://")) {
            return "";
        }
        for (var i = 0; i < len; i++) {
            if (_isWhitespace(chars[i])) {
                return "";
            }
        }

        var authEnd = len;
        for (var i = 8; i < len; i++) {
            var c = chars[i];
            if (c == '/' || c == '?' || c == '#') {
                authEnd = i;
                break;
            }
        }
        if (authEnd <= 8) {
            return "";
        }

        var hostStart = 8;
        for (var i = 8; i < authEnd; i++) {
            if (chars[i] == '@') {
                hostStart = i + 1;
            }
        }
        if (hostStart >= authEnd) {
            return "";
        }

        var hostEnd = authEnd;
        for (var i = hostStart; i < authEnd; i++) {
            if (chars[i] == ':') {
                hostEnd = i;
                break;
            }
        }
        if (hostEnd <= hostStart) {
            return "";
        }

        var hasHostChar = false;
        for (var i = hostStart; i < hostEnd; i++) {
            var code = chars[i].toNumber();
            if ((code >= 48 && code <= 57) || (code >= 65 && code <= 90) || (code >= 97 && code <= 122)) {
                hasHostChar = true;
                break;
            }
        }
        if (!hasHostChar) {
            return "";
        }

        return trimmed;
    }

    function _parseSlotBinding(raw as Object?, slotIndex as Number, archetype as Number) as TileId {
        var parsed = _parseIntStrict(raw);
        if (parsed == null) {
            return getDefaultSlotTile(slotIndex);
        }
        var tileId = TileRegistry.fromNumber(parsed);
        if (tileId == null) {
            return TILE_EMPTY;
        }
        if ((TileRegistry.getSupportedArchetypes(tileId) & archetype) == 0) {
            return TILE_EMPTY;
        }
        return tileId;
    }

    function _parseIntStrict(raw as Object?) as Number? {
        if (raw == null) {
            return null;
        }
        if (raw instanceof Number) {
            return raw as Number;
        }
        if (raw instanceof Long) {
            var l = raw as Long;
            if (l >= (-2147483647l - 1l) && l <= 2147483647l) {
                return l.toNumber();
            }
            // Out-of-range Long is still a valid unknown integer, not unparseable.
            return -1;
        }
        if (!(raw instanceof String)) {
            return null;
        }

        var trimmed = _trim(raw as String);
        var chars = trimmed.toCharArray();
        var len = chars.size();
        if (len == 0) {
            return null;
        }

        var start = 0;
        var hasPlus = false;
        if (chars[0] == '-') {
            start = 1;
        } else if (chars[0] == '+') {
            start = 1;
            hasPlus = true;
        }
        if (start >= len) {
            return null;
        }

        for (var i = start; i < len; i++) {
            var code = chars[i].toNumber();
            if (code < 48 || code > 57) {
                return null;
            }
        }

        var numStr = hasPlus ? trimmed.substring(1, len) : trimmed;
        if (numStr == null) {
            return null;
        }
        var parsed = numStr.toNumber();
        // All digits verified: null here means 32-bit overflow, which is a valid unknown integer.
        return parsed != null ? parsed : -1;
    }

    function _isWhitespace(c as Char) as Boolean {
        var code = c.toNumber();
        return code == 32 || (code >= 9 && code <= 13);
    }

    function _trim(value as String) as String {
        var chars = value.toCharArray();
        var len = chars.size();
        var start = 0;
        while (start < len && _isWhitespace(chars[start])) {
            start++;
        }
        var end = len;
        while (end > start && _isWhitespace(chars[end - 1])) {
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
}
