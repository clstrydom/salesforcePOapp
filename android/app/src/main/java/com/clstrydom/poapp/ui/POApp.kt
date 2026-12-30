package com.clstrydom.poapp.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ReceiptLong
import androidx.compose.material.icons.outlined.Verified
import androidx.compose.material3.Badge
import androidx.compose.material3.BadgedBox
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.lifecycle.ViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.navigation.NavType
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.rememberNavController
import androidx.navigation.navArgument
import com.clstrydom.poapp.data.AppSession

@Composable
fun POApp(session: AppSession?, onSignOut: () -> Unit) = Surface(Modifier.fillMaxSize()) {
    if (session == null) {
        // The Salesforce login screen covers this.
        Column(Modifier.fillMaxSize(), Arrangement.spacedBy(16.dp, Alignment.CenterVertically), Alignment.CenterHorizontally) {
            CircularProgressIndicator()
            Text("Signing in…")
        }
    } else {
        // A different user starts from a clean slate.
        key(session) { SignedInApp(session, onSignOut) }
    }
}

@Composable
private fun SignedInApp(session: AppSession, onSignOut: () -> Unit) {
    val nav = rememberNavController()
    NavHost(nav, startDestination = "home") {
        composable("home") {
            HomeScreen(
                session,
                onOpen = { nav.navigate("order/$it") },
                onNew = { nav.navigate("new") { launchSingleTop = true } },
                onSync = { nav.navigate("sync") { launchSingleTop = true } },
                onSignOut = onSignOut,
            )
        }
        composable("order/{id}", listOf(navArgument("id") { type = NavType.StringType })) { entry ->
            OrderDetailScreen(session, entry.arguments?.getString("id").orEmpty(), onBack = { nav.popBackStack() })
        }
        composable("new") {
            NewOrderScreen(session, onClose = { nav.popBackStack() }, onCreated = { id ->
                nav.popBackStack()
                nav.navigate("order/$id")
            })
        }
        composable("sync") { SyncScreen(session, onBack = { nav.popBackStack() }) }
    }
}

@Composable
private fun HomeScreen(
    session: AppSession,
    onOpen: (String) -> Unit,
    onNew: () -> Unit,
    onSync: () -> Unit,
    onSignOut: () -> Unit,
) {
    var tab by rememberSaveable { mutableIntStateOf(0) }
    val orders = model { OrdersViewModel(session) }
    val approvals = model { ApprovalsViewModel(session) }
    val waiting by approvals.loader.state.collectAsStateWithLifecycle()
    val count = waiting.value?.size ?: 0

    Scaffold(bottomBar = {
        NavigationBar {
            NavigationBarItem(
                selected = tab == 0,
                onClick = { tab = 0 },
                icon = { Icon(Icons.AutoMirrored.Outlined.ReceiptLong, null) },
                label = { Text("Orders") },
            )
            NavigationBarItem(
                selected = tab == 1,
                onClick = { tab = 1 },
                icon = {
                    BadgedBox(badge = { if (count > 0) Badge { Text("$count") } }) { Icon(Icons.Outlined.Verified, null) }
                },
                label = { Text("Approvals") },
            )
        }
    }) { padding ->
        // The inner screens draw their own top bar; only the bottom is taken here.
        val inner = Modifier.padding(bottom = padding.calculateBottomPadding())
        if (tab == 0) OrdersScreen(session, orders, onOpen, onNew, onSync, onSignOut, inner)
        else ApprovalsScreen(session, approvals, onOpen, onSync, onSignOut, inner)
    }
}

/** A view model tied to the current screen that survives rotation. */
@Composable
inline fun <reified T : ViewModel> model(crossinline create: () -> T): T = viewModel { create() }
