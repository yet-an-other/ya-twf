import Toybox.Graphics;
import Toybox.WatchUi;

class FontBank {
    // Unlocked reference lets the OS evict and reload from the shared graphics pool.
    var clockHp as Graphics.FontReference?;

    function initialize() {
    }

    function load() as Void {
        clockHp = WatchUi.loadResource(Rez.Fonts.ClockHp) as Graphics.FontReference;
    }
}
