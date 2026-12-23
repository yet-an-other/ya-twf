import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;

class WatchfaceView extends WatchUi.WatchFace {
    private var _bgRef as Graphics.BitmapReference?;
    private var _aodDimRef as Graphics.BitmapReference?;
    private var _fonts as FontBank;
    private var _icons as IconBank;
    private var _unitFormatter as UnitFormatter;
    private var _data as DataLayer;
    private var _ctx as DrawContext;
    private var _slots as Array<SlotDef>;
    private var _scratchSlot as SlotDef;
    private var _config as WatchfaceConfig? = null;
    private var _bindings as Array<TileId>;
    private var _dividerFlags as DividerFlags;
    private var _appVersion as String;
    private var _deviceName as String;
    private var _layoutLoaded as Boolean = false;
    private var _isAwake as Boolean = true;
    private var _phoneConnected as Boolean = false;
    private var _doNotDisturb as Boolean = false;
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
        _scratchSlot = SlotLayout.createScratchSlot();
        _dividerFlags = new DividerFlags();
        _bindings = new Array<TileId>[SlotLayout.SLOT_COUNT];
        for (var i = 0; i < SlotLayout.SLOT_COUNT; i++) {
            _bindings[i] = TILE_EMPTY;
        }
        _appVersion = WatchUi.loadResource(Rez.Strings.AppVersion) as String;
        AppVersionReport.publish(_appVersion);
        _deviceName = WatchUi.loadResource(Rez.Strings.DeviceName) as String;
        var settings = System.getDeviceSettings();
        _phoneConnected = settings.phoneConnected;
        _doNotDisturb = (settings has :doNotDisturb) ? settings.doNotDisturb : false;
        _data.loadWatchClusterFromStorage(Time.now().value());
        _applyConfig(ConfigLoader.load(_slots), false);
    }

    private function _loadBackdrop() as Void {
        var id = _dividerFlags.showCenterVertical ? Rez.Drawables.BgBackdrop : Rez.Drawables.BgBackdropSingle;
        _bgRef = WatchUi.loadResource(id) as Graphics.BitmapReference;
    }

    function onLayout(dc as Dc) as Void {
        _loadBackdrop();
        _aodDimRef = WatchUi.loadResource(Rez.Drawables.AodDim) as Graphics.BitmapReference;
        _fonts.load();
        _icons.loadCore();
        _layoutLoaded = true;
        TileRegistry.syncIcons(_bindings, _slots, _ctx, true);
    }

    function applyConfig(config as WatchfaceConfig) as Void {
        _applyConfig(config, true);
    }

    function getConfig() as WatchfaceConfig? {
        return _config;
    }

    function getIconCount() as Number {
        return _icons.count();
    }

    function getDataLayer() as DataLayer {
        return _data;
    }

    function getUnitFormatter() as UnitFormatter {
        return _unitFormatter;
    }

    function getDividerFlags() as DividerFlags {
        return _dividerFlags;
    }

    function getActiveFeedMask() as Number {
        return _data.getFeedMask();
    }

    static function computeIsAod(isAwake as Boolean, displayMode as System.DisplayMode) as Boolean {
        return !isAwake || displayMode == System.DISPLAY_MODE_LOW_POWER;
    }

    function onUpdate(dc as Dc) as Void {
        renderForDisplayMode(dc, System.getDisplayMode());
    }

    function renderForDisplayMode(dc as Dc, displayMode as System.DisplayMode) as Void {
        _displayMode = displayMode;
        if (displayMode == System.DISPLAY_MODE_OFF) {
            return;
        }

        var now = Time.now();
        var isAod = computeIsAod(_isAwake, displayMode);
        _ctx.isAod = isAod;
        _data.refreshIfNeeded(now.value(), isAod);

        var clockTime = System.getClockTime();
        var dateInfo = Gregorian.info(now, Time.FORMAT_SHORT);
        var stats = System.getSystemStats();

        if (isAod) {
            dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
            dc.clear();
            dc.setAntiAlias(true);
            dc.setPenWidth(1);
            var dx = SlotLayout.aodShiftX(clockTime.min);
            var dy = SlotLayout.aodShiftY(clockTime.min);
            CoreRenderer.drawAod(dc, clockTime, dateInfo, stats.battery, _phoneConnected, _ctx, dx, dy);
            _drawSlots(dc, dx, dy, Graphics.COLOR_BLACK);
            if (_aodDimRef != null) {
                // Uniform translucent black veil keeps normal layout/colors inside the 10% AOD luminance cap without sticky Dc.setFill().
                dc.drawScaledBitmap(0, 0, dc.getWidth(), dc.getHeight(), _aodDimRef);
            }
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
        CoreRenderer.drawHighPower(
            dc,
            clockTime,
            dateInfo,
            stats.battery,
            _phoneConnected,
            _ctx
        );
        _drawSlots(dc, 0, 0, SlotRenderers.COLOR_DIAL_DISC_HP);
    }

    private function _drawSlots(dc as Dc, dx as Number, dy as Number, dialDiscColor as Number) as Void {
        var shifted = (dx != 0 || dy != 0);
        // Draw s0..s7 first, clipped per non-empty Slot; skip TILE_EMPTY completely.
        for (var i = 0; i < SlotLayout.SLOT_BOTTOM_DIAL; i++) {
            var tileId = _bindings[i];
            if (tileId == TILE_EMPTY) {
                continue;
            }
            var slot = _slots[i];
            if (shifted) {
                SlotLayout.copyShifted(slot, dx, dy, _scratchSlot);
                slot = _scratchSlot;
            }
            dc.setClip(slot.x, slot.y, slot.w, slot.h);
            dc.setAntiAlias(true);
            dc.setPenWidth(1);
            TileRegistry.drawSlot(tileId, dc, slot, _ctx);
            dc.clearClip();
        }

        // Draw bottom_dial (s8) last over an opaque disc so overlap masks cleanly (ADR-0001, ADR-0005).
        var dialTileId = _bindings[SlotLayout.SLOT_BOTTOM_DIAL];
        if (_dividerFlags.showBottomDialMask && dialTileId != TILE_EMPTY) {
            var dialSlot = _slots[SlotLayout.SLOT_BOTTOM_DIAL];
            if (shifted) {
                SlotLayout.copyShifted(dialSlot, dx, dy, _scratchSlot);
                dialSlot = _scratchSlot;
            }
            dc.setAntiAlias(true);
            dc.setPenWidth(1);
            dc.setColor(dialDiscColor, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(dialSlot.cx, dialSlot.cy, dialSlot.rOuter);
            dc.setClip(dialSlot.x, dialSlot.y, dialSlot.w, dialSlot.h);
            TileRegistry.drawSlot(dialTileId, dc, dialSlot, _ctx);
            dc.clearClip();
        }
    }

    function onEnterSleep() as Void {
        _isAwake = false;
        _data.flushPendingGps(Time.now().value());
    }

    function onExitSleep() as Void {
        _isAwake = true;
        var nowEpoch = Time.now().value();
        _syncForegroundGps(nowEpoch);
        _refreshDeviceFlags(nowEpoch);
        _data.requestImmediateRefresh();
    }

    function isAodMode() as Boolean {
        return computeIsAod(_isAwake, _displayMode);
    }

    function is24Hour() as Boolean {
        return _unitFormatter.is24Hour();
    }

    function isPhoneConnected() as Boolean {
        return _phoneConnected;
    }

    function onSettingsChanged() as Void {
        // A save from the phone sends back every row, including a version it loaded before an update.
        AppVersionReport.publish(_appVersion);
        var nowEpoch = Time.now().value();
        _refreshDeviceFlags(nowEpoch);
        _applyConfig(ConfigLoader.load(_slots), true);
    }

    function onBackgroundData(data as Application.PersistableType) as Void {
        if (data == null) {
            return;
        }
        var nowEpoch = Time.now().value();
        _syncForegroundGps(nowEpoch);
        var action = _data.onBackgroundData(
            data,
            nowEpoch,
            _doNotDisturb,
            _phoneConnected,
            DataLayer.getLastTemporalEventEpoch()
        );
        DataLayer.applyScheduleAction(action);
        if (_layoutLoaded) {
            TileRegistry.syncIcons(_bindings, _slots, _ctx, false);
        }
        WatchUi.requestUpdate();
    }

    function onDeviceSettingChanged(aSymbol as Symbol, aValue as Object) as Void {
        var changed = false;
        var nowEpoch = Time.now().value();
        if (aSymbol == :phoneConnected && aValue instanceof Boolean) {
            _updateDeviceConnectivity(aValue as Boolean, _doNotDisturb, nowEpoch);
            changed = true;
        } else if (aSymbol == :doNotDisturb && aValue instanceof Boolean) {
            _updateDeviceConnectivity(_phoneConnected, aValue as Boolean, nowEpoch);
        } else if (_unitFormatter.onDeviceSettingChanged(aSymbol, aValue)) {
            changed = true;
        }
        if (changed) {
            WatchUi.requestUpdate();
        }
    }

    function onDisplayModeChanged() as Void {
        _displayMode = System.getDisplayMode();
        var nowEpoch = Time.now().value();
        _syncForegroundGps(nowEpoch);
        _refreshDeviceFlags(nowEpoch);
        if (_displayMode == System.DISPLAY_MODE_HIGH_POWER) {
            _data.requestImmediateRefresh();
        }
        if (_displayMode != System.DISPLAY_MODE_OFF) {
            WatchUi.requestUpdate();
        }
    }

    private function _applyConfig(config as WatchfaceConfig, requestRedraw as Boolean) as Void {
        if (config.bindings.size() != SlotLayout.SLOT_COUNT) {
            return;
        }
        var isStartup = (_config == null);
        var bindingsChanged = isStartup || _bindingsDiffer(_bindings, config.bindings);
        if (bindingsChanged) {
            var banner = SlotLayout.SLOT_TOP_BANNER;
            if (_bindings[banner] != config.bindings[banner]) {
                _slots[banner] = SlotLayout.createTopBanner(config.bindings[banner]);
            }
            var top = SlotLayout.SLOT_CARD_TOP;
            if (_bindings[top] != config.bindings[top]) {
                _slots[top] = SlotLayout.createTopCard(config.bindings[top]);
            }
            var compact = SlotLayout.SLOT_COMPACT_RIGHT;
            if (_bindings[compact] != config.bindings[compact]) {
                _slots[compact] = SlotLayout.createCompactRight(config.bindings[compact]);
            }
            var bottom = SlotLayout.SLOT_CARD_BOTTOM;
            if (_bindings[bottom] != config.bindings[bottom]) {
                _slots[bottom] = SlotLayout.createBottomCard(config.bindings[bottom]);
            }
            _bindings = config.bindings;
            _ctx.innerRingOccupied = _bindings[SlotLayout.SLOT_GAUGE_RIGHT] != TILE_EMPTY;
            var wasSplit = _dividerFlags.showCenterVertical;
            SlotLayout.computeDividerFlags(_bindings, _dividerFlags);
            if (_layoutLoaded && wasSplit != _dividerFlags.showCenterVertical) {
                _loadBackdrop();
            }
        }

        var nowEpoch = Time.now().value();
        var feedMask = config.computeEffectiveFeedMask(_slots);
        var addedOnDevice = _data.setFeedMask(feedMask);
        var worldClockChanged = _data.setWorldClock(config.wClkLat, config.wClkLon, config.wClkCode);
        _unitFormatter.setWindUnit(config.windUnit);
        _config = config;

        _syncForegroundGps(nowEpoch);
        var action = _data.syncWatchClusterConfig(
            config,
            _appVersion,
            _deviceName,
            nowEpoch,
            _doNotDisturb,
            _phoneConnected,
            isStartup,
            DataLayer.getLastTemporalEventEpoch()
        );
        DataLayer.applyScheduleAction(action);
        if (_layoutLoaded) {
            TileRegistry.syncIcons(_bindings, _slots, _ctx, bindingsChanged);
        }

        if (addedOnDevice || worldClockChanged) {
            _data.refreshIfNeeded(nowEpoch, isAodMode());
        }

        if (requestRedraw) {
            WatchUi.requestUpdate();
        }
    }

    private function _bindingsDiffer(a as Array<TileId>, b as Array<TileId>) as Boolean {
        if (a.size() != b.size()) {
            return true;
        }
        for (var i = 0; i < a.size(); i++) {
            if (a[i] != b[i]) {
                return true;
            }
        }
        return false;
    }

    private function _syncForegroundGps(nowEpoch as Number) as Void {
        _data.flushPendingGps(nowEpoch);
        if ((_data.getFeedMask() & DataLayer.GPS_FEEDS) != 0) {
            OnDeviceReaders.readGps(_data, nowEpoch, true);
        }
    }

    private function _refreshDeviceFlags(nowEpoch as Number) as Void {
        var settings = System.getDeviceSettings();
        var isDnd = (settings has :doNotDisturb) ? settings.doNotDisturb : false;
        _updateDeviceConnectivity(settings.phoneConnected, isDnd, nowEpoch);
    }

    private function _updateDeviceConnectivity(newConnected as Boolean, newDnd as Boolean, nowEpoch as Number) as Void {
        var wasEligible = _phoneConnected && !_doNotDisturb;
        _phoneConnected = newConnected;
        _doNotDisturb = newDnd;
        var nowEligible = _phoneConnected && !_doNotDisturb;
        if (!wasEligible && nowEligible) {
            // Refresh GPS before checking staleness so >0.05 deg drift during DND/disconnect triggers catch-up.
            _syncForegroundGps(nowEpoch);
            var action = _data.onWakeEligibilityRestored(
                nowEpoch,
                _doNotDisturb,
                _phoneConnected,
                DataLayer.getLastTemporalEventEpoch()
            );
            DataLayer.applyScheduleAction(action);
        }
    }
}
