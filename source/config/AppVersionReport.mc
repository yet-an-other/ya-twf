import Toybox.Application.Properties;
import Toybox.Lang;

// The watch writes its own build version into the read-only settings row (ADR-0004).
// Garmin Connect shows the values saved on the watch, so the row names the build the watch runs, not the one in the store.
module AppVersionReport {
    const PROPERTY_KEY = "appVersion";

    // Writes only when the saved value differs, so startup does not rewrite Properties every time. Returns true when it wrote.
    function publish(version as String) as Boolean {
        try {
            if (version.equals(Properties.getValue(PROPERTY_KEY))) {
                return false;
            }
            Properties.setValue(PROPERTY_KEY, version);
            return true;
        } catch (ex) {
            return false;
        }
    }
}
