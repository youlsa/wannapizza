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
         System.println("Hello Monkey C!");
         if(getProperty("nKindOfFood") == null)
         {
         	setProperty("nKindOfFood", 1);
         }
    }

    // onStop() is called when your application is exiting
    function onStop(state) {
    }

    //! Return the initial view of your application here
    function getInitialView() {
		var app = Application.getApp();
		var kind_of_food = app.getProperty("nKindOfFood");
		if(kind_of_food == null)
		{
			kind_of_food = 1;
		}
        mView = new wannapizzaView(kind_of_food);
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