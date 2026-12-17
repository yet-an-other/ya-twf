import Toybox.Graphics;
import Toybox.WatchUi;

class IconBank {
    // Unlocked reference lets the OS evict and reload from the shared graphics pool.
    var bluetooth as Graphics.BitmapReference?;

    function initialize() {
    }

    function loadCore() as Void {
        bluetooth = WatchUi.loadResource(Rez.Drawables.IcBluetooth) as Graphics.BitmapReference;
    }
}
