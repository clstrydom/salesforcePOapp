package com.clstrydom.poapp

import android.app.Application
import android.os.Bundle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.viewModels
import androidx.compose.runtime.getValue
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.clstrydom.poapp.data.Account
import com.clstrydom.poapp.data.AppSession
import com.clstrydom.poapp.data.LocalStore
import com.clstrydom.poapp.data.PurchasingApi
import com.clstrydom.poapp.data.SalesforceTransport
import com.clstrydom.poapp.data.connectivity
import com.clstrydom.poapp.ui.POApp
import com.clstrydom.poapp.ui.POTheme
import com.salesforce.androidsdk.app.SalesforceSDKManager
import com.salesforce.androidsdk.auth.OAuth2.LogoutReason
import com.salesforce.androidsdk.rest.RestClient
import com.salesforce.androidsdk.ui.SalesforceActivity
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import java.io.File

/**
 * The app's only screen host. [SalesforceActivity] opens the Salesforce login
 * whenever nobody is signed in, and calls [onResume] with a client once someone is.
 */
class MainActivity : SalesforceActivity() {
    private val model: SessionViewModel by viewModels()

    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        setContent {
            val session by model.session.collectAsStateWithLifecycle()
            POTheme { POApp(session, onSignOut = ::signOut) }
        }
    }

    override fun onResume(client: RestClient?) {
        if (client != null) model.signedIn(client)
    }

    override fun onLogoutComplete() = model.signedOut()

    private fun signOut() =
        SalesforceSDKManager.getInstance().logout(frontActivity = this, reason = LogoutReason.USER_LOGOUT)
}

/** Holds the signed-in user's session across rotation. */
class SessionViewModel(app: Application) : AndroidViewModel(app) {
    private val _session = MutableStateFlow<AppSession?>(null)
    val session: StateFlow<AppSession?> = _session

    private var userKey: String? = null
    private var scope: CoroutineScope? = null

    fun signedIn(client: RestClient) {
        val info = client.clientInfo
        val key = "${info.orgId}-${info.userId}"
        if (key == userKey) {
            _session.value?.resumed()
            return
        }
        close()
        val app = getApplication<Application>()
        val sessionScope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
        scope = sessionScope
        userKey = key
        _session.value = AppSession(
            account = Account(info.displayName ?: info.username.orEmpty(), info.email, info.instanceUrl.host),
            api = PurchasingApi(SalesforceTransport(client)),
            store = LocalStore(File(app.filesDir, "po/$key")),
            scope = sessionScope,
            connectivity = app.connectivity(),
        ).also { it.resumed() }
    }

    fun signedOut() {
        val ended = _session.value
        close()
        ended?.signedOut()
    }

    override fun onCleared() = close()

    private fun close() {
        scope?.cancel()
        scope = null
        userKey = null
        _session.value = null
    }
}
