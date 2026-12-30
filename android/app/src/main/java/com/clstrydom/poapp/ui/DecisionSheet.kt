package com.clstrydom.poapp.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.clstrydom.poapp.data.AppSession
import com.clstrydom.poapp.data.PurchaseOrder
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch

enum class Decision(val verb: String) { Approve("Approve"), Reject("Reject"), Submit("Submit") }

/** Confirms an approve, reject or submit, with comments. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun DecisionSheet(
    session: AppSession,
    po: PurchaseOrder,
    decision: Decision,
    onDismiss: () -> Unit,
    onDone: (PurchaseOrder) -> Unit,
) {
    val scope = rememberCoroutineScope()
    var comments by rememberSaveable { mutableStateOf("") }
    var working by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    val sheet = rememberModalBottomSheetState(skipPartiallyExpanded = true, confirmValueChange = { !working })

    fun run() {
        working = true
        error = null
        scope.launch {
            val note = comments.trim().ifEmpty { null }
            try {
                val updated = when (decision) {
                    Decision.Approve -> session.api.approve(po.id, note)
                    Decision.Reject -> session.api.reject(po.id, note)
                    Decision.Submit -> session.api.submit(po.id, note)
                }
                onDone(updated)
                onDismiss()
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                error = e.displayMessage
                working = false
            }
        }
    }

    ModalBottomSheet(onDismissRequest = { if (!working) onDismiss() }, sheetState = sheet) {
        Column(
            Modifier.verticalScroll(rememberScrollState()).padding(horizontal = 24.dp).padding(bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Text("${decision.verb} ${po.name}", style = MaterialTheme.typography.titleLarge)
            LabeledRow("Supplier", po.supplierName ?: "–")
            LabeledRow("Total", Fmt.money(po.totalAmount))
            po.doaTier?.let { LabeledRow("DOA tier", it) }
            if (decision == Decision.Submit) po.approverName?.let { LabeledRow("Approver", it) }
            OutlinedTextField(
                value = comments,
                onValueChange = { comments = it },
                label = { Text(if (decision == Decision.Reject) "Why is it rejected?" else "Comments (optional)") },
                minLines = 3,
                maxLines = 6,
                enabled = !working,
                modifier = Modifier.fillMaxWidth(),
            )
            error?.let { ErrorCard(it) }
            Row(
                Modifier.fillMaxWidth(),
                Arrangement.spacedBy(12.dp, Alignment.End),
            ) {
                TextButton(onDismiss, enabled = !working) { Text("Cancel") }
                Button(
                    ::run,
                    enabled = !working,
                    colors = if (decision == Decision.Reject) ButtonDefaults.buttonColors(
                        containerColor = MaterialTheme.colorScheme.error,
                        contentColor = MaterialTheme.colorScheme.onError,
                    ) else ButtonDefaults.buttonColors(),
                ) { Text(if (working) "Working…" else decision.verb) }
            }
        }
    }
}
