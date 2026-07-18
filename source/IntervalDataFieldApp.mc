using Toybox.Application;
using Toybox.WatchUi;

// App entry point. A data field app just hands WatchUi its DataField view.
class IntervalDataFieldApp extends Application.AppBase {

    hidden var mView;

    function initialize() {
        AppBase.initialize();
    }

    function onStart(state) {
    }

    function onStop(state) {
    }

    function getInitialView() {
        mView = new IntervalDataFieldView();
        return [ mView ];
    }

    // Fired when the user changes the run/walk seconds from the phone.
    function onSettingsChanged() {
        if (mView != null) {
            mView.loadSettings();
        }
        WatchUi.requestUpdate();
    }
}
