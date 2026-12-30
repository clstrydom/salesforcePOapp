package com.clstrydom.poapp.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.CloudDone
import androidx.compose.material.icons.outlined.CloudOff
import androidx.compose.material.icons.outlined.CloudSync
import androidx.compose.material.icons.outlined.CloudUpload
import androidx.compose.material.icons.outlined.SyncProblem
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.clstrydom.poapp.BuildConfig
import com.clstrydom.poapp.data.AppSession
import com.clstrydom.poapp.data.SyncState

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun HomeTopBar(title: String, session: AppSession, onSync: () -> Unit, onSignOut: () -> Unit) {
    val sync by session.sync.state.collectAsStateWithLifecycle()
    var showAccount by rememberSaveable { mutableStateOf(false) }

    TopAppBar(
        title = { Text(title) },
        actions = {
            SyncStatusButton(sync, onSync)
            IconButton({ showAccount = true }) { Avatar(session.account.name) }
        },
    )
    if (showAccount) AccountDialog(session, sync, onDismiss = { showAccount = false }) {
        showAccount = false
        onSignOut()
    }
}

@Composable
private fun SyncStatusButton(sync: SyncState, onClick: () -> Unit) {
    val (icon, tone) = when {
        sync.failedCount > 0 -> Icons.Outlined.SyncProblem to Tone.Bad
        !sync.isOnline -> Icons.Outlined.CloudOff to Tone.Neutral
        sync.isSyncing && sync.waitingCount > 0 -> Icons.Outlined.CloudSync to Tone.Info
        sync.waitingCount > 0 -> Icons.Outlined.CloudUpload to Tone.Warning
        else -> Icons.Outlined.CloudDone to Tone.Good
    }
    IconButton(onClick) { Icon(icon, "Sync status", tint = tone.color) }
}

@Composable
private fun Avatar(name: String) {
    val initials = name.split(" ").mapNotNull { it.firstOrNull() }.take(2).joinToString("").uppercase()
    Box(
        Modifier.size(32.dp).background(MaterialTheme.colorScheme.primary, CircleShape)
            .clearAndSetSemantics { contentDescription = "Account" },
        Alignment.Center,
    ) {
        Text(
            initials.ifEmpty { "?" }, color = MaterialTheme.colorScheme.onPrimary,
            style = MaterialTheme.typography.labelMedium, fontWeight = FontWeight.Bold,
        )
    }
}

@Composable
private fun AccountDialog(session: AppSession, sync: SyncState, onDismiss: () -> Unit, onSignOut: () -> Unit) {
    val reference by session.reference.collectAsStateWithLifecycle()
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(session.account.name) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                session.account.email?.let { Text(it) }
                reference.data?.let { Text("DOA level ${it.me.doaLevel}") }
                Text(session.account.host, style = MaterialTheme.typography.bodySmall)
                Text("Version ${BuildConfig.VERSION_NAME} (${BuildConfig.VERSION_CODE})", style = MaterialTheme.typography.bodySmall)
                if (sync.pending.isNotEmpty()) Text(
                    "${plural(sync.pending.size, "PO")} on this device not in Salesforce yet. If you sign out, " +
                        "nothing is sent until you sign in here again.",
                    color = Tone.Warning.color,
                )
            }
        },
        confirmButton = { TextButton(onDismiss) { Text("Close") } },
        dismissButton = { TextButton(onSignOut) { Text("Sign out", color = MaterialTheme.colorScheme.error) } },
    )
}

fun plural(count: Int, noun: String) = if (count == 1) "1 $noun" else "$count ${noun}s"
