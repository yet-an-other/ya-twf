import Toybox.Graphics;
import Toybox.WatchUi;

class FontBank {
    // Unlocked references let the OS evict and reload from the shared graphics pool.
    var clockHp as Graphics.FontReference?;
    var valMd as Graphics.FontReference?;
    var weekdayArc as Graphics.VectorFont?;

    function initialize() {
    }

    function load() as Void {
        clockHp = WatchUi.loadResource(Rez.Fonts.ClockHp) as Graphics.FontReference;
        valMd = WatchUi.loadResource(Rez.Fonts.ValMd) as Graphics.FontReference;
        weekdayArc = Graphics.getVectorFont({
            :face => ["RobotoCondensedBold", "RobotoRegular"],
            :size => 21,
        });
    }
}
