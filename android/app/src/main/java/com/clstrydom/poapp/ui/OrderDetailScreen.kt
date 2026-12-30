package com.clstrydom.poapp.ui

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.widget.Toast
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.outlined.Call
import androidx.compose.material.icons.outlined.CloudOff
import androidx.compose.material.icons.outlined.HourglassEmpty
import androidx.compose.material.icons.outlined.Lock
import androidx.compose.material.icons.outlined.Mail
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.lifecycle.ViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewModelScope
import com.clstrydom.poapp.data.AppSession
import com.clstrydom.poapp.data.CurrentUser
import com.clstrydom.poapp.data.LineItem
import com.clstrydom.poapp.data.PoStatus
import com.clstrydom.poapp.data.PurchaseOrder
import com.clstrydom.poapp.data.Supplier
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.launch

class OrderDetailViewModel(private val session: AppSession, private val id: String) : ViewModel() {
    val loader = Loader<PurchaseOrder>()
    var working by mutableStateOf(false)
        private set

    init {
        viewModelScope.launch { session.ordersVersion.collectLatest { load() } }
    }

    fun refresh() { viewModelScope.launch { load() } }

    /** Shows the PO an action returned and refreshes the lists behind it. */
    fun updated(po: PurchaseOrder) {
        loader.set(po)
        session.ordersChanged()
    }

    fun move(status: PoStatus) {
        if (working) return
        working = true
        viewModelScope.launch {
            try {
                updated(session.api.setStatus(id, status))
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                loader.fail(e.displayMessage)
            } finally {
                working = false
            }
        }
    }

    private suspend fun load() = loader.load { session.order(id) }
}

/** One PO with its supplier, line items, DOA routing and the actions its status allows. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun OrderDetailScreen(session: AppSession, id: String, onBack: () -> Unit) {
    val model = model { OrderDetailViewModel(session, id) }
    val state by model.loader.state.collectAsStateWithLifecycle()
    val reference by session.reference.collectAsStateWithLifecycle()
    val sync by session.sync.state.collectAsStateWithLifecycle()
    var decision by remember { mutableStateOf<Decision?>(null) }
    var confirmCancel by remember { mutableStateOf(false) }
    val po = state.value

    Scaffold(topBar = {
        TopAppBar(
            title = { Text(po?.name ?: "Purchase Order") },
            navigationIcon = { IconButton(onBack) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Back") } },
        )
    }) { padding ->
        PullToRefreshBox(state.loading, model::refresh, Modifier.padding(padding).fillMaxSize()) {
            Column(
                Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(20.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                state.error?.let { ErrorCard(it, onRetry = model::refresh) }
                if (po != null) {
                    SectionCard {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Column(Modifier.weight(1f)) {
                                Text(Fmt.money(po.totalAmount), style = MaterialTheme.typography.headlineSmall)
                                po.doaTier?.let { Muted(it) }
                            }
                            StatusBadge(po.status)
                        }
                        state.cachedAt?.let { CachedNote(it) }
                        Actions(
                            po, reference.data?.me, sync.isOnline, enabled = sync.isOnline && !model.working,
                            onDecide = { decision = it }, onMove = model::move, onCancel = { confirmCancel = true },
                        )
                    }
                    SectionCard("Supplier") {
                        val supplier = reference.data?.suppliers?.firstOrNull { it.id == po.supplierId }
                        if (supplier != null) SupplierSummary(supplier) else Text(po.supplierName ?: "–")
                    }
                    SectionCard("Line items") {
                        if (po.lines.isEmpty()) Muted("No line items")
                        po.lines.forEachIndexed { index, line ->
                            if (index > 0) HorizontalDivider()
                            LineRow(line)
                        }
                    }
                    SectionCard("Approval") {
                        LabeledRow("Required DOA level", po.requiredDoaLevel?.toString() ?: "–")
                        LabeledRow("Approver", po.approverName ?: "Not assigned")
                        LabeledRow("Requested by", po.requestedByName ?: "–")
                        Fmt.dateTime(po.submittedDate)?.let { LabeledRow("Submitted", it) }
                        Fmt.dateTime(po.approvedDate)?.let { LabeledRow("Approved", it) }
                    }
                    SectionCard("Details") {
                        Fmt.day(po.orderDate)?.let { LabeledRow("Order date", it) }
                        Fmt.day(po.expectedDeliveryDate)?.let { LabeledRow("Expected delivery", it) }
                        po.deliveryAddress?.ifBlank { null }?.let { LongText("Delivery address", it) }
                        po.notes?.ifBlank { null }?.let { LongText("Notes", it) }
                    }
                }
            }
        }
    }

    if (po != null) {
        decision?.let {
            DecisionSheet(session, po, it, onDismiss = { decision = null }, onDone = model::updated)
        }
        if (confirmCancel) AlertDialog(
            onDismissRequest = { confirmCancel = false },
            title = { Text("Cancel ${po.name}?") },
            text = { Text("The purchase order will be marked Cancelled in Salesforce.") },
            confirmButton = {
                TextButton({ confirmCancel = false; model.move(PoStatus.Cancelled) }) {
                    Text("Cancel PO", color = MaterialTheme.colorScheme.error)
                }
            },
            dismissButton = { TextButton({ confirmCancel = false }) { Text("Keep PO") } },
        )
    }
}

@Composable
private fun ColumnScope.Actions(
    po: PurchaseOrder,
    me: CurrentUser?,
    online: Boolean,
    enabled: Boolean,
    onDecide: (Decision) -> Unit,
    onMove: (PoStatus) -> Unit,
    onCancel: () -> Unit,
) {
    val full = Modifier.fillMaxWidth()
    if (!online) IconNote(Icons.Outlined.CloudOff, "You're offline. Approvals and status changes need a connection.")
    if (po.pendingWorkItemId != null) when {
        po.canCurrentUserApprove -> Row(full, Arrangement.spacedBy(12.dp)) {
            OutlinedButton({ onDecide(Decision.Reject) }, Modifier.weight(1f), enabled) { Text("Reject") }
            Button({ onDecide(Decision.Approve) }, Modifier.weight(1f), enabled) { Text("Approve") }
        }
        me != null && po.approverId == me.id -> IconNote(Icons.Outlined.Lock, me.whyNot(po))
        else -> IconNote(Icons.Outlined.HourglassEmpty, "Waiting for ${po.approverName ?: "the approver"}")
    }
    when (po.statusValue) {
        PoStatus.Draft ->
            Button({ onDecide(Decision.Submit) }, full, enabled && po.lines.isNotEmpty()) { Text("Submit for approval") }
        PoStatus.Rejected -> {
            Button({ onDecide(Decision.Submit) }, full, enabled && po.lines.isNotEmpty()) { Text("Submit for approval") }
            OutlinedButton({ onMove(PoStatus.Draft) }, full, enabled) { Text("Back to draft") }
        }
        PoStatus.Approved -> Button({ onMove(PoStatus.Ordered) }, full, enabled) { Text("Mark as ordered") }
        PoStatus.Ordered, PoStatus.PartiallyReceived ->
            Button({ onMove(PoStatus.Received) }, full, enabled) { Text("Mark as received") }
        else -> Unit
    }
    if (po.statusValue !in listOf(null, PoStatus.Submitted, PoStatus.Received, PoStatus.Cancelled)) {
        TextButton(onCancel, full, enabled) {
            Text("Cancel PO", color = if (enabled) MaterialTheme.colorScheme.error else MaterialTheme.colorScheme.outline)
        }
    }
}

@Composable
private fun LineRow(line: LineItem) = Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
    Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Text(line.title, Modifier.weight(1f), style = MaterialTheme.typography.bodyLarge)
        Text(Fmt.money(line.lineTotal), style = MaterialTheme.typography.bodyLarge)
    }
    if (line.productName != null) line.description?.ifBlank { null }?.let { Muted(it) }
    Muted("${Fmt.number(line.quantity)} ${line.unitOfMeasure.orEmpty()} × ${Fmt.money(line.unitPrice)}")
    line.quantityReceived?.takeIf { it.signum() > 0 }?.let {
        Text("Received ${Fmt.number(it)}", color = Tone.Teal.color, style = MaterialTheme.typography.bodySmall)
    }
}

@Composable
private fun SupplierSummary(supplier: Supplier) {
    val context = LocalContext.current
    Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Text(supplier.name, style = MaterialTheme.typography.titleMedium)
        listOfNotNull(supplier.code, supplier.contactName, supplier.location, supplier.paymentTerms).forEach { Muted(it) }
    }
    if (supplier.phone != null || supplier.email != null) Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        supplier.phone?.let { phone ->
            OutlinedButton({ context.open(Intent.ACTION_DIAL, Uri.fromParts("tel", phone, null)) }) {
                Icon(Icons.Outlined.Call, null, Modifier.padding(end = 8.dp))
                Text("Call")
            }
        }
        supplier.email?.let { email ->
            OutlinedButton({ context.open(Intent.ACTION_SENDTO, Uri.fromParts("mailto", email, null)) }) {
                Icon(Icons.Outlined.Mail, null, Modifier.padding(end = 8.dp))
                Text("Email")
            }
        }
    }
}

private fun Context.open(action: String, uri: Uri) = try {
    startActivity(Intent(action, uri))
} catch (_: ActivityNotFoundException) {
    Toast.makeText(this, "No app on this device can open that.", Toast.LENGTH_SHORT).show()
}

@Composable
private fun LongText(label: String, text: String) = Column {
    Muted(label)
    Text(text, style = MaterialTheme.typography.bodyMedium)
}

@Composable
private fun Muted(text: String) =
    Text(text, color = MaterialTheme.colorScheme.onSurfaceVariant, style = MaterialTheme.typography.bodySmall)
