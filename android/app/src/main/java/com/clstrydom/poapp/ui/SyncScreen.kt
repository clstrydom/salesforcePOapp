package com.clstrydom.poapp.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.outlined.KeyboardArrowRight
import androidx.compose.material.icons.outlined.CloudOff
import androidx.compose.material.icons.outlined.CloudSync
import androidx.compose.material.icons.outlined.Schedule
import androidx.compose.material.icons.outlined.WarningAmber
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.clstrydom.poapp.data.AppSession
import com.clstrydom.poapp.data.PendingOrder
import com.clstrydom.poapp.data.SyncState
import kotlinx.coroutines.launch

/**
 * Strip under the top bar saying whether the app is offline and whether
 * anything is waiting to sync or failed. Hidden when there's nothing to say.
 */
@Composable
fun SyncBanner(sync: SyncState, onClick: () -> Unit) {
    val waiting = sync.waitingCount
    val (icon: ImageVector, text: String, color: Color) = when {
        sync.failedCount > 0 -> Triple(Icons.Outlined.WarningAmber, "${plural(sync.failedCount, "PO")} failed to sync", Color(0xFFB3261E))
        !sync.isOnline -> Triple(
            Icons.Outlined.CloudOff,
            if (waiting == 0) "Offline. Showing saved data." else "Offline. ${plural(waiting, "PO")} waiting to sync.",
            Color(0xFF55606A),
        )
        waiting > 0 && sync.isSyncing -> Triple(Icons.Outlined.CloudSync, "Syncing…", Color(0xFF1558B0))
        waiting > 0 -> Triple(Icons.Outlined.Schedule, "${plural(waiting, "PO")} waiting to sync", Color(0xFF8F4E00))
        else -> return
    }
    Row(
        Modifier.fillMaxWidth().background(color).clickable(onClickLabel = "Show sync status", onClick = onClick)
            .padding(horizontal = 16.dp, vertical = 12.dp),
        horizontalArrangement = Arrangement.spacedBy(10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(icon, null, tint = Color.White, modifier = Modifier.size(20.dp))
        Text(text, Modifier.weight(1f), color = Color.White, fontWeight = FontWeight.SemiBold, style = MaterialTheme.typography.bodyMedium)
        Icon(Icons.AutoMirrored.Outlined.KeyboardArrowRight, null, tint = Color.White)
    }
}

/** Connection, every queued PO with its state and any error, and what synced recently. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SyncScreen(session: AppSession, onBack: () -> Unit) {
    val sync by session.sync.state.collectAsStateWithLifecycle()
    val reference by session.reference.collectAsStateWithLifecycle()
    val scope = rememberCoroutineScope()
    var refreshing by remember { mutableStateOf(false) }
    var discarding by remember { mutableStateOf<PendingOrder?>(null) }

    Scaffold(topBar = {
        TopAppBar(
            title = { Text("Sync") },
            navigationIcon = { IconButton(onBack) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Back") } },
        )
    }) { padding ->
        Column(
            Modifier.fillMaxSize().padding(padding).verticalScroll(rememberScrollState()).padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(20.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            SectionCard {
                LabeledRow("Connection", if (sync.isOnline) "Online" else "Offline")
                LabeledRow("Last PO synced", sync.lastSyncAt?.let(Fmt::ago) ?: "Never")
                LabeledRow("Suppliers and products", reference.fetchedAt?.let { "Updated ${Fmt.ago(it)}" } ?: "Not downloaded")
                (sync.problem ?: reference.error)?.let { IconNote(Icons.Outlined.WarningAmber, it, Tone.Warning) }
                val busy = refreshing || sync.isSyncing
                Button(
                    onClick = {
                        refreshing = true
                        scope.launch {
                            try {
                                session.sync.syncNow()
                                session.reloadReference()
                                session.ordersChanged()
                            } finally {
                                refreshing = false
                            }
                        }
                    },
                    enabled = sync.isOnline && !busy,
                    modifier = Modifier.fillMaxWidth(),
                ) { Text(if (busy) "Syncing…" else "Sync now") }
            }

            SectionCard("Waiting to sync") {
                if (sync.pending.isEmpty()) Text(
                    "Nothing waiting. Every PO raised on this device is in Salesforce.",
                    style = MaterialTheme.typography.bodyMedium,
                )
                sync.pending.forEachIndexed { index, item ->
                    if (index > 0) HorizontalDivider()
                    PendingRow(item, onRetry = { session.sync.retry(item.id) }, onDiscard = { discarding = item })
                }
                if (sync.failedCount > 0) {
                    HorizontalDivider()
                    Text(
                        "Salesforce refused the failed POs, so they aren't retried automatically. Fix the cause " +
                            "(for example, ask an admin to set DOA levels), then retry, or discard the PO.",
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        style = MaterialTheme.typography.bodySmall,
                    )
                }
            }

            if (sync.recentlySynced.isNotEmpty()) SectionCard("Recently synced") {
                sync.recentlySynced.forEach { LabeledRow("${it.name}, ${it.supplierName}", Fmt.ago(it.syncedAt)) }
            }
        }
    }

    discarding?.let { item ->
        AlertDialog(
            onDismissRequest = { discarding = null },
            title = { Text("Discard this PO?") },
            text = { Text("The PO for ${item.supplierName} hasn't been confirmed by Salesforce and will be deleted from this device.") },
            confirmButton = {
                TextButton({ session.sync.discard(item.id); discarding = null }) {
                    Text("Discard", color = MaterialTheme.colorScheme.error)
                }
            },
            dismissButton = { TextButton({ discarding = null }) { Text("Keep") } },
        )
    }
}

@Composable
private fun PendingRow(item: PendingOrder, onRetry: () -> Unit, onDiscard: () -> Unit) = Column(
    verticalArrangement = Arrangement.spacedBy(4.dp),
) {
    TitleAmountRow(item.supplierName, Fmt.money(item.total))
    PendingStateLabel(item.state)
    val then = if (item.request.submitForApproval) "will be submitted for approval" else "will be saved as a draft"
    Text(
        "${plural(item.request.lines.size, "line")}, raised ${Fmt.dateTime(item.createdAt)}, $then",
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        style = MaterialTheme.typography.bodySmall,
    )
    item.lastError?.let {
        SelectionContainer { Text(it, color = Tone.Bad.color, style = MaterialTheme.typography.bodyMedium) }
    }
    Row(Modifier.fillMaxWidth(), Arrangement.End) {
        TextButton(onDiscard, enabled = item.state != PendingOrder.State.Sending) { Text("Discard") }
        if (item.state == PendingOrder.State.Failed) TextButton(onRetry) { Text("Retry") }
    }
}
