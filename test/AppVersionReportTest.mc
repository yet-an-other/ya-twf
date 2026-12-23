import Toybox.Application.Properties;
import Toybox.Lang;
import Toybox.Test;
import Toybox.WatchUi;

(:test)
function testAppVersionReportWritesOnlyWhenTheSavedVersionDiffers(logger as Test.Logger) as Boolean {
    var previous = Properties.getValue("appVersion");
    try {
        Properties.setValue("appVersion", "0.21.30");
        Test.assertMessage(AppVersionReport.publish("0.23.40"), "Replace the version an older build saved");
        Test.assertEqualMessage("0.23.40", Properties.getValue("appVersion"), "Save this build's version");
        Test.assertMessage(!AppVersionReport.publish("0.23.40"), "Skip the write when the saved version matches");
    } finally {
        Properties.setValue("appVersion", previous);
    }
    return true;
}

(:test)
function testWatchfaceViewReportsItsVersionAtStartupAndAfterPhoneSaves(logger as Test.Logger) as Boolean {
    var build = WatchUi.loadResource(Rez.Strings.AppVersion) as String;
    var previous = Properties.getValue("appVersion");
    try {
        // Blank is what a fresh install, or a build from before the report, leaves in the row.
        Properties.setValue("appVersion", "");
        var view = new WatchfaceView();
        Test.assertEqualMessage(build, Properties.getValue("appVersion"), "Startup saves the version this watch runs");

        // A phone that loaded settings before an update sends the old version back with every save.
        Properties.setValue("appVersion", "0.21.30");
        view.onSettingsChanged();
        Test.assertEqualMessage(build, Properties.getValue("appVersion"), "A phone save cannot leave another version in the row");
    } finally {
        Properties.setValue("appVersion", previous);
    }
    return true;
}
