using Toybox.Application;
using Toybox.System;
using Toybox.WatchUi;


class wannapizzaApp extends Application.AppBase {

    hidden var mView = null;

    function initialize() {
        AppBase.initialize();
    }

    // onStart() is called on application start up
    function onStart(state) {
    }

    // onStop() is called when your application is exiting
    function onStop(state) {
    }

    //! Return the initial view of your application here
    function getInitialView() {
        mView = new wannapizzaView();
        return [ mView ];
    }

    // Settings were changed in Garmin Connect / Connect IQ while the field is running.
    function onSettingsChanged() {
        if (mView != null) {
            mView.onSettingsChanged();
        }
        WatchUi.requestUpdate();
    }

}