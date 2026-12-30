package com.clstrydom.poapp

import android.app.Application
import com.clstrydom.poapp.ui.Fmt
import com.salesforce.androidsdk.app.SalesforceSDKManager

/** The Mobile SDK must be initialised before any screen appears. */
class POApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        Fmt.currencyCode = getString(R.string.po_currency)
        // Consumer key, callback and scopes come from values/bootconfig.xml, the
        // login host from xml/servers.xml.
        SalesforceSDKManager.initNative(applicationContext, MainActivity::class.java)
        // Plain OAuth refresh_token grant. Hybrid auth mints web-session cookies
        // (only needed for Salesforce-hosted web views) and asks for web scopes
        // that the External Client App doesn't grant.
        SalesforceSDKManager.getInstance().useHybridAuthentication = false
        // Debug builds would otherwise ask for notification permission at first launch,
        // for the SDK's developer menu.
        SalesforceSDKManager.getInstance().setIsDevSupportEnabled(false)
    }
}
