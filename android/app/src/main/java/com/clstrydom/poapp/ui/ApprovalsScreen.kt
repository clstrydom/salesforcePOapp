package com.clstrydom.poapp.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.CloudOff
import androidx.compose.material.icons.outlined.Lock
import androidx.compose.material.icons.outlined.Verified
import androidx.compose.material3.Button
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.lifecycle.ViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewModelScope
import com.clstrydom.poapp.data.AppSession
import com.clstrydom.poapp.data.CurrentUser
import com.clstrydom.poapp.data.DoaTable
import com.clstrydom.poapp.data.PurchaseOrder
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.launch

class ApprovalsViewModel(private val session: AppSession) : ViewModel() {
    val loader = Loader<List<PurchaseOrder>>()

    init {
        viewModelScope.launch { session.ordersVersion.collectLatest { load() } }
    }

    fun refresh() { viewModelScope.launch { load() } }

    private suspend fun load() = loader.load { session.ordersToApprove() }
}

/**
 * POs waiting on the current user. Salesforce enforces DOA; the app only hides
 * Approve when the user's level is clearly too low.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ApprovalsScreen(
    session: AppSession,
    model: ApprovalsViewModel,
    onOpen: (String) -> Unit,
    onSync: () -> Unit,
    onSignOut: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val list by model.loader.state.collectAsStateWithLifecycle()
    val reference by session.reference.collectAsStateWithLifecycle()
    val sync by session.sync.state.collectAsStateWithLifecycle()
    var decision by remember { mutableStateOf<Pair<PurchaseOrder, Decision>?>(null) }
    val me = reference.data?.me
    val orders = list.value.orEmpty()

    Scaffold(
        modifier = modifier,
        contentWindowInsets = WindowInsets(0),
        topBar = { HomeTopBar("Approvals", session, onSync, onSignOut) },
    ) { padding ->
        Column(Modifier.padding(padding)) {
            SyncBanner(sync, onSync)
            PullToRefreshBox(list.loading, model::refresh, Modifier.fillMaxSize()) {
                LazyColumn(
                    Modifier.fillMaxSize(),
                    contentPadding = PaddingValues(16.dp, 8.dp, 16.dp, 24.dp),
                    verticalArrangement = Arrangement.spacedBy(10.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                ) {
                    if (me != null) item { DoaCard(me, reference.data?.doa) }
                    list.error?.let { item { ErrorCard(it, onRetry = model::refresh) } }
                    list.cachedAt?.let { item { CachedNote(it, Modifier.contentWidth()) } }
                    if (orders.isNotEmpty()) {
                        item { SectionTitle("Waiting for you", Modifier.contentWidth()) }
                        if (!sync.isOnline) item {
                            IconNote(
                                Icons.Outlined.CloudOff, "Approving and rejecting need a connection.",
                                modifier = Modifier.contentWidth(),
                            )
                        }
                    }
                    items(orders, key = { it.id }) { po ->
                        OrderCard(po, onClick = { onOpen(po.id) }) {
                            po.requestedByName?.let { LabeledRow("Requested by", it) }
                            val allowed = me == null || me.canApprove(po)
                            if (!allowed) IconNote(Icons.Outlined.Lock, me.whyNot(po))
                            Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(12.dp)) {
                                OutlinedButton(
                                    { decision = po to Decision.Reject }, Modifier.weight(1f), enabled = sync.isOnline,
                                ) { Text("Reject") }
                                if (allowed) Button(
                                    { decision = po to Decision.Approve }, Modifier.weight(1f), enabled = sync.isOnline,
                                ) { Text("Approve") }
                            }
                        }
                    }
                    if (list.value != null && orders.isEmpty()) item {
                        EmptyState(Icons.Outlined.Verified, "Nothing to approve", "POs routed to you for approval show here.")
                    }
                }
            }
        }
    }

    decision?.let { (po, kind) ->
        DecisionSheet(session, po, kind, onDismiss = { decision = null }, onDone = { session.ordersChanged() })
    }
}

fun CurrentUser.whyNot(po: PurchaseOrder): String {
    val needed = po.requiredDoaLevel ?: 0
    return if (doaLevel < needed) "This PO needs DOA level $needed. Yours is $doaLevel, so you can't approve it."
    else "You raised this PO, so someone else has to approve it."
}

@Composable
private fun DoaCard(me: CurrentUser, doa: DoaTable?) = SectionCard {
    LabeledRow("Your DOA level", "${me.doaLevel}")
    val tier = doa?.tiers?.firstOrNull { it.level == me.doaLevel }
    val limit = when {
        me.doaLevel == 0 -> "You don't have authority to approve POs yet. An admin can set your DOA level."
        tier == null -> return@SectionCard
        tier.maxAmount == null -> "You can approve POs of any amount."
        else -> "You can approve POs up to ${Fmt.money(tier.maxAmount)}."
    }
    Text(limit, color = MaterialTheme.colorScheme.onSurfaceVariant, style = MaterialTheme.typography.bodySmall)
}
