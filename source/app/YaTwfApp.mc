import Toybox.Application;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

(:background)
enum ForegroundEvent {
    EVENT_SETTINGS_CHANGED,
    EVENT_DISPLAY_MODE_CHANGED,
}

(:background)
class YaTwfApp extends Application.AppBase {
    private var _view as WatchfaceView?;

    function initialize() {
        AppBase.initialize();
    }

    (:typecheck(disableBackgroundCheck))
    function getInitialView() as [Views] or [Views, InputDelegates] {
        var view = new WatchfaceView();
        _view = view;
        return [view];
    }

    function getServiceDelegate() as [System.ServiceDelegate] {
        return [new WatchClusterService()];
    }

    function onBackgroundData(data as Application.PersistableType) as Void {
        if (_view != null) {
            _forwardBackgroundData(data);
        }
    }

    // WatchCluster cache reloads run strictly at startup and inside onBackgroundData(exitCode) (ADR-0002).
    function onStorageChanged() as Void {
    }

    function onSettingsChanged() as Void {
        if (_view != null) {
            _forwardToView(EVENT_SETTINGS_CHANGED);
        }
    }

    function onDisplayModeChanged() as Void {
        if (_view != null) {
            _forwardToView(EVENT_DISPLAY_MODE_CHANGED);
        }
    }

    function onDeviceSettingChanged(aSymbol as Symbol, aValue as Object) as Void {
        if (_view != null) {
            _forwardDeviceSettingChanged(aSymbol, aValue);
        }
    }

    (:typecheck(disableBackgroundCheck))
    private function _forwardToView(event as ForegroundEvent) as Void {
        var view = _view;
        if (view == null) {
            return;
        }
        if (event == EVENT_SETTINGS_CHANGED) {
            view.onSettingsChanged();
        } else if (event == EVENT_DISPLAY_MODE_CHANGED) {
            view.onDisplayModeChanged();
        }
    }

    (:typecheck(disableBackgroundCheck))
    private function _forwardDeviceSettingChanged(aSymbol as Symbol, aValue as Object) as Void {
        var view = _view;
        if (view != null) {
            view.onDeviceSettingChanged(aSymbol, aValue);
        }
    }

    (:typecheck(disableBackgroundCheck))
    private function _forwardBackgroundData(data as Application.PersistableType) as Void {
        var view = _view;
        if (view != null) {
            view.onBackgroundData(data);
        }
    }
}
