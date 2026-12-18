import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;

class WatchfaceView extends WatchUi.WatchFace {
    private var _bgRef as Graphics.BitmapReference?;
    private var _fonts as FontBank;
    private var _icons as IconBank;
    private var _unitFormatter as UnitFormatter;
    private var _data as DataLayer;
    private var _ctx as DrawContext;
    private var _slots as Array<SlotDef>;
    private var _bindings as Array<TileId>;
    private var _dividerFlags as DividerFlags;
    private var _layoutLoaded as Boolean = false;
    private var _isAwake as Boolean = true;
    private var _phoneConnected as Boolean = false;
    private var _displayMode as System.DisplayMode = System.DISPLAY_MODE_HIGH_POWER;

    function initialize() {
        WatchFace.initialize();
        _displayMode = System.getDisplayMode();
        _fonts = new FontBank();
        _icons = new IconBank();
        _unitFormatter = new UnitFormatter();
        _data = new DataLayer();
        _ctx = new DrawContext(_data, _unitFormatter, _fonts, _icons);
        _slots = SlotLayout.createSlots();
        _dividerFlags = new DividerFlags();
        _bindings = [
            TILE_EMPTY,
            TILE_EMPTY,
            TILE_BODY_BATTERY,
            TILE_STRESS,
            TILE_EMPTY,
            TILE_HEART_RATE,
            TILE_STEPS,
            TILE_EMPTY,
            TILE_EMPTY,
        ] as Array<TileId>;
        applyBindings(_bindings);
        _refreshPhoneConnected();
    }

    function onLayout(dc as Dc) as Void {
        _bgRef = WatchUi.loadResource(Rez.Drawables.BgBackdrop) as Graphics.BitmapReference;
        _fonts.load();
        _icons.loadCore();
        _layoutLoaded = true;
        _icons.sync(TileRegistry.collectActiveIconIds(_bindings, _slots));
    }

    function applyBindings(bindings as Array<TileId>) as Void {
        if (bindings.size() != SlotLayout.SLOT_COUNT) {
            return;
        }
        _bindings = bindings;
        _ctx.innerRingOccupied = _bindings[SlotLayout.SLOT_GAUGE_RIGHT] != TILE_EMPTY;
        SlotLayout.computeDividerFlags(_bindings, _dividerFlags);
        _data.setFeedMask(TileRegistry.computeFeedMask(_bindings, _slots));
        if (_layoutLoaded) {
            _icons.sync(TileRegistry.collectActiveIconIds(_bindings, _slots));
        }
    }

    function getDividerFlags() as DividerFlags {
        return _dividerFlags;
    }

    function getActiveFeedMask() as Number {
        return _data.getFeedMask();
    }

    function onUpdate(dc as Dc) as Void {
        if (System.getDisplayMode() == System.DISPLAY_MODE_OFF) {
            return;
        }

        var now = Time.now();
        _ctx.isAod = isAodMode();
        _data.refreshIfNeeded(now.value(), _ctx.isAod);

        if (_ctx.isAod) {
            dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
            dc.clear();
            return;
        }

        if (_bgRef != null) {
            dc.drawBitmap(0, 0, _bgRef);
        } else {
            dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
            dc.clear();
        }

        dc.setAntiAlias(true);
        dc.setPenWidth(1);
        CoreRenderer.drawConditionalDividers(dc, _dividerFlags);

        var clockTime = System.getClockTime();
        var dateInfo = Gregorian.info(now, Time.FORMAT_SHORT);
        var stats = System.getSystemStats();
        CoreRenderer.drawHighPower(
            dc,
            clockTime,
            dateInfo,
            stats.battery,
            _phoneConnected,
            _unitFormatter,
            _fonts,
            _icons
        );

        // Draw s0..s7 first, clipped per non-empty Slot; skip TILE_EMPTY completely.
        for (var i = 0; i < SlotLayout.SLOT_BOTTOM_DIAL; i++) {
            var tileId = _bindings[i];
            if (tileId == TILE_EMPTY) {
                continue;
            }
            var slot = _slots[i];
            dc.setClip(slot.x, slot.y, slot.w, slot.h);
            dc.setAntiAlias(true);
            dc.setPenWidth(1);
            TileRegistry.drawSlot(tileId, dc, slot, _ctx);
            dc.clearClip();
        }

        // Draw bottom_dial (s8) last over an opaque dark disc so overlap masks cleanly (ADR-0001).
        var dialTileId = _bindings[SlotLayout.SLOT_BOTTOM_DIAL];
        if (dialTileId != TILE_EMPTY) {
            var dialSlot = _slots[SlotLayout.SLOT_BOTTOM_DIAL];
            dc.setColor(SlotRenderers.COLOR_DIAL_DISC_HP, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(dialSlot.cx, dialSlot.cy, dialSlot.rOuter);
            dc.setClip(dialSlot.x, dialSlot.y, dialSlot.w, dialSlot.h);
            dc.setAntiAlias(true);
            dc.setPenWidth(1);
            TileRegistry.drawSlot(dialTileId, dc, dialSlot, _ctx);
            dc.clearClip();
        }
    }

    function onEnterSleep() as Void {
        _isAwake = false;
    }

    function onExitSleep() as Void {
        _isAwake = true;
        _refreshPhoneConnected();
        _data.requestImmediateRefresh();
    }

    function isAodMode() as Boolean {
        return !_isAwake || _displayMode == System.DISPLAY_MODE_LOW_POWER;
    }

    function is24Hour() as Boolean {
        return _unitFormatter.is24Hour();
    }

    function isPhoneConnected() as Boolean {
        return _phoneConnected;
    }

    function onSettingsChanged() as Void {
        _refreshPhoneConnected();
        _data.requestImmediateRefresh();
        WatchUi.requestUpdate();
    }

    function onDeviceSettingChanged(aSymbol as Symbol, aValue as Object) as Void {
        var changed = false;
        if (aSymbol == :phoneConnected && aValue instanceof Boolean) {
            _phoneConnected = aValue as Boolean;
            changed = true;
        } else if (_unitFormatter.onDeviceSettingChanged(aSymbol, aValue)) {
            changed = true;
        }
        if (changed) {
            WatchUi.requestUpdate();
        }
    }

    function onDisplayModeChanged() as Void {
        _displayMode = System.getDisplayMode();
        _refreshPhoneConnected();
        if (_displayMode == System.DISPLAY_MODE_HIGH_POWER) {
            _data.requestImmediateRefresh();
        }
        if (_displayMode != System.DISPLAY_MODE_OFF) {
            WatchUi.requestUpdate();
        }
    }

    private function _refreshPhoneConnected() as Void {
        _phoneConnected = System.getDeviceSettings().phoneConnected;
    }
}
