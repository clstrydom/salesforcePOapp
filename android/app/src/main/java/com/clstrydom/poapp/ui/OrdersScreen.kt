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
import androidx.compose.material.icons.automirrored.outlined.ReceiptLong
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.outlined.Close
import androidx.compose.material.icons.outlined.ErrorOutline
import androidx.compose.material.icons.outlined.Schedule
import androidx.compose.material.icons.outlined.Search
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ExtendedFloatingActionButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Text
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.lifecycle.ViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewModelScope
import com.clstrydom.poapp.data.AppSession
import com.clstrydom.poapp.data.OrderFilter
import com.clstrydom.poapp.data.PendingOrder
import com.clstrydom.poapp.data.PurchaseOrder
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.launch

class OrdersViewModel(private val session: AppSession) : ViewModel() {
    val filter = MutableStateFlow(OrderFilter.Mine)
    var query by mutableStateOf("")
    val loader = Loader<List<PurchaseOrder>>()

    init {
        viewModelScope.launch {
            combine(filter, session.ordersVersion) { f, _ -> f }.collectLatest { load(it) }
        }
    }

    fun show(next: OrderFilter) {
        if (next == filter.value) return
        loader.clear()
        filter.value = next
    }

    fun refresh() { viewModelScope.launch { load(filter.value) } }

    private suspend fun load(filter: OrderFilter) = loader.load { session.orders(filter) }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun OrdersScreen(
    session: AppSession,
    model: OrdersViewModel,
    onOpen: (String) -> Unit,
    onNew: () -> Unit,
    onSync: () -> Unit,
    onSignOut: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val list by model.loader.state.collectAsStateWithLifecycle()
    val filter by model.filter.collectAsStateWithLifecycle()
    val sync by session.sync.state.collectAsStateWithLifecycle()
    val orders = list.value.orEmpty()
    val shown = orders.filter { it.matches(model.query) }

    Scaffold(
        modifier = modifier,
        contentWindowInsets = WindowInsets(0),
        topBar = { HomeTopBar("Purchase Orders", session, onSync, onSignOut) },
        floatingActionButton = {
            ExtendedFloatingActionButton(text = { Text("New PO") }, icon = { Icon(Icons.Default.Add, "New purchase order") }, onClick = onNew)
        },
    ) { padding ->
        Column(Modifier.padding(padding)) {
            SyncBanner(sync, onSync)
            PullToRefreshBox(list.loading, model::refresh, Modifier.fillMaxSize()) {
                LazyColumn(
                    Modifier.fillMaxSize(),
                    contentPadding = PaddingValues(16.dp, 8.dp, 16.dp, 96.dp),
                    verticalArrangement = Arrangement.spacedBy(10.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                ) {
                    item { FilterRow(filter, model::show) }
                    item { SearchBox(model.query) { model.query = it } }
                    list.error?.let { item { ErrorCard(it, onRetry = model::refresh) } }
                    if (sync.pending.isNotEmpty()) {
                        item { SectionTitle("Raised on this device, waiting to sync", Modifier.contentWidth()) }
                        items(sync.pending, key = { it.id }) { PendingOrderCard(it, onSync) }
                    }
                    list.cachedAt?.let { item { CachedNote(it, Modifier.contentWidth()) } }
                    items(shown, key = { it.id }) { po -> OrderCard(po, onClick = { onOpen(po.id) }) }
                    when {
                        list.value == null -> Unit
                        orders.isEmpty() && sync.pending.isEmpty() -> item {
                            EmptyState(
                                Icons.AutoMirrored.Outlined.ReceiptLong, "No purchase orders",
                                if (filter == OrderFilter.Mine) "POs you raise will show here." else "No POs in the org yet.",
                            )
                        }
                        shown.isEmpty() && orders.isNotEmpty() -> item {
                            EmptyState(Icons.Outlined.Search, "No matches", "No PO matches \"${model.query.trim()}\".")
                        }
                    }
                }
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun FilterRow(filter: OrderFilter, onSelect: (OrderFilter) -> Unit) =
    SingleChoiceSegmentedButtonRow(Modifier.contentWidth()) {
        OrderFilter.entries.forEachIndexed { index, option ->
            SegmentedButton(
                selected = filter == option,
                onClick = { onSelect(option) },
                shape = SegmentedButtonDefaults.itemShape(index, OrderFilter.entries.size),
            ) { Text(option.label) }
        }
    }

@Composable
private fun SearchBox(query: String, onChange: (String) -> Unit) = OutlinedTextField(
    value = query,
    onValueChange = onChange,
    placeholder = { Text("PO number, supplier or status") },
    leadingIcon = { Icon(Icons.Outlined.Search, null) },
    trailingIcon = {
        if (query.isNotEmpty()) IconButton({ onChange("") }) { Icon(Icons.Outlined.Close, "Clear search") }
    },
    singleLine = true,
    modifier = Modifier.contentWidth(),
)

/** A PO in the outbox, shown in the Orders list until it reaches Salesforce. */
@Composable
private fun PendingOrderCard(item: PendingOrder, onClick: () -> Unit) = Card(
    onClick = onClick,
    colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surfaceContainerLowest),
    modifier = Modifier.contentWidth(),
) {
    Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        TitleAmountRow("New PO", Fmt.money(item.total))
        Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
            Text(
                item.supplierName, Modifier.weight(1f), maxLines = 1, overflow = TextOverflow.Ellipsis,
                color = MaterialTheme.colorScheme.onSurfaceVariant, style = MaterialTheme.typography.bodyMedium,
            )
            PendingStateLabel(item.state)
        }
        item.lastError?.let {
            Text(it, color = Tone.Bad.color, maxLines = 2, overflow = TextOverflow.Ellipsis, style = MaterialTheme.typography.bodySmall)
        }
    }
}

@Composable
fun PendingStateLabel(state: PendingOrder.State) = when (state) {
    PendingOrder.State.Waiting -> IconNote(Icons.Outlined.Schedule, "Waiting to sync", Tone.Warning)
    PendingOrder.State.Sending -> IconNote(Icons.Outlined.Schedule, "Sending", Tone.Info)
    PendingOrder.State.Failed -> IconNote(Icons.Outlined.ErrorOutline, "Sync failed", Tone.Bad)
}
