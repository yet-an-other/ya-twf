import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

// Unlocked BitmapReference store for Core icons and eager-on-bind Slot icons (ADR-0003, ADR-0006).
class IconBank {
    // Unlocked reference lets the OS evict and reload from the shared graphics pool.
    var bluetooth as Graphics.BitmapReference?;
    var bluetoothOff as Graphics.BitmapReference?; // rune with a gap for the slash
    var bluetoothSlash as Graphics.BitmapReference?;
    private var _slotIcons as Dictionary<Lang.ResourceId, Graphics.BitmapReference>;

    function initialize() {
        _slotIcons = {} as Dictionary<Lang.ResourceId, Graphics.BitmapReference>;
    }

    function loadCore() as Void {
        bluetooth = WatchUi.loadResource(Rez.Drawables.IcBluetooth) as Graphics.BitmapReference;
        bluetoothOff = WatchUi.loadResource(Rez.Drawables.IcBluetoothOff) as Graphics.BitmapReference;
        bluetoothSlash = WatchUi.loadResource(Rez.Drawables.IcBluetoothSlash) as Graphics.BitmapReference;
    }

    // Drop stale handles first so the 3 MiB graphics pool reclaims memory before loading new icons.
    function sync(activeIconIds as Array<Lang.ResourceId>) as Void {
        var existingKeys = _slotIcons.keys();
        for (var i = 0; i < existingKeys.size(); i++) {
            var key = existingKeys[i];
            if (activeIconIds.indexOf(key) == -1) {
                _slotIcons.remove(key);
            }
        }

        for (var i = 0; i < activeIconIds.size(); i++) {
            var resId = activeIconIds[i];
            if (!_slotIcons.hasKey(resId)) {
                _slotIcons[resId] = WatchUi.loadResource(resId) as Graphics.BitmapReference;
            }
        }
    }

    function get(resId as Lang.ResourceId?) as Graphics.BitmapReference? {
        if (resId == null) {
            return null;
        }
        return _slotIcons.get(resId) as Graphics.BitmapReference?;
    }

    function count() as Number {
        return _slotIcons.size();
    }
}
