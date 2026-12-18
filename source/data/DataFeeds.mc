import Toybox.Lang;

// 32-bit Data Feed demand bitmasks (zero heap allocation).
module DataFeeds {
    const FEED_NONE = 0;
    const FEED_WC_LOCATION = 1 << 0;
    const FEED_WC_WEATHER = 1 << 1;
    const FEED_WC_FX = 1 << 2;
    const FEED_HEART_RATE = 1 << 3;
    const FEED_ACTIVITY_METRICS = 1 << 4;
    const FEED_BODY_BATTERY = 1 << 5;
    const FEED_STRESS_HISTORY = 1 << 6;
    const FEED_HR_HISTORY = 1 << 7;
    const FEED_DEVICE_WEATHER = 1 << 8;
    const FEED_SUN_EVENTS = 1 << 9;
    const FEED_ALTITUDE_PRESSURE = 1 << 10;
    const FEED_DEVICE_STATUS = 1 << 11;
    const FEED_WORLD_CLOCK = 1 << 12;
    const FEED_WC_ANY = FEED_WC_LOCATION | FEED_WC_WEATHER | FEED_WC_FX;
}
