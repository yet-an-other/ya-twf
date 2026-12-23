import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

class FontBank {
    // Offset the 23px digits in the 28px mixed label/value atlas.
    static const VAL_MD_VCENTER_OFFSET = 2;

    // Unlocked references let the OS evict and reload from the shared graphics pool.
    var clockHp as Graphics.FontReference?;
    var valMd as Graphics.FontReference?;
    var valTight as Graphics.FontReference?;
    var timeDial as Graphics.FontReference?;
    var uiSm as Graphics.FontReference?;
    var weekdayArc as Graphics.VectorFont?;
    var bannerUnicode as Graphics.VectorFont?;
    var cityCompact as Graphics.VectorFont?;

    function initialize() {
    }

    function load() as Void {
        clockHp = WatchUi.loadResource(Rez.Fonts.ClockHp) as Graphics.FontReference;
        valMd = WatchUi.loadResource(Rez.Fonts.ValMd) as Graphics.FontReference;
        valTight = WatchUi.loadResource(Rez.Fonts.ValTight) as Graphics.FontReference;
        timeDial = WatchUi.loadResource(Rez.Fonts.TimeDial) as Graphics.FontReference;
        uiSm = WatchUi.loadResource(Rez.Fonts.UiSm) as Graphics.FontReference;
        weekdayArc = Graphics.getVectorFont({
            :face => ["RobotoCondensedBold", "RobotoRegular"],
            :size => 21,
        });
        bannerUnicode = Graphics.getVectorFont({
            :face => ["RobotoCondensedRegular", "RobotoRegular"],
            :size => 32,
        });
        cityCompact = Graphics.getVectorFont({
            :face => ["RobotoCondensedRegular", "RobotoRegular"],
            :size => 26,
        });
    }

    function bannerFont() as Graphics.FontType? {
        return (bannerUnicode != null) ? bannerUnicode : uiSm;
    }

    // Long city names on the WideCards.
    function cityCompactFont() as Graphics.FontType? {
        return (cityCompact != null) ? cityCompact : bannerFont();
    }

    function vCenterOffset(font as Graphics.FontType?) as Number {
        return (font != null && font == valMd) ? VAL_MD_VCENTER_OFFSET : 0;
    }
}
