package com.clstrydom.poapp.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.outlined.ArrowDropDown
import androidx.compose.material.icons.outlined.Close
import androidx.compose.material.icons.outlined.CloudOff
import androidx.compose.material.icons.outlined.Delete
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.DatePicker
import androidx.compose.material3.DatePickerDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SelectableDates
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.rememberDatePickerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.lifecycle.ViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewModelScope
import com.clstrydom.poapp.data.AppSession
import com.clstrydom.poapp.data.DoaTable
import com.clstrydom.poapp.data.LineItem
import com.clstrydom.poapp.data.NewPurchaseOrder
import com.clstrydom.poapp.data.OfflineException
import com.clstrydom.poapp.data.Product
import com.clstrydom.poapp.data.Supplier
import com.clstrydom.poapp.data.joined
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import java.math.BigDecimal
import java.math.RoundingMode
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneOffset
import java.util.UUID

val UNITS = listOf("Each", "Box", "Hour", "Day", "Kg", "Litre", "Metre")

/** A line being edited in the new-PO form. Numbers stay as typed. */
data class DraftLine(
    val id: String = UUID.randomUUID().toString(),
    val product: Product? = null,
    val description: String = "",
    val quantity: String = "1",
    val unit: String = UNITS.first(),
    val price: String = "",
) {
    private val quantityValue get() = Fmt.parseNumber(quantity)
    private val priceValue get() = Fmt.parseNumber(price)

    /** Nothing entered yet: ignored when saving. */
    val isBlank get() = product == null && description.isBlank() && price.isBlank()

    /** What's still missing, or null when the line can be saved. */
    val problem: String?
        get() = when {
            product == null && description.isBlank() -> "needs a product or a description"
            (quantityValue ?: BigDecimal.ZERO).signum() <= 0 -> "needs a quantity"
            priceValue == null -> "needs a unit price"
            else -> null
        }

    val total: BigDecimal
        get() = ((quantityValue ?: BigDecimal.ZERO) * (priceValue ?: BigDecimal.ZERO)).setScale(2, RoundingMode.HALF_UP)

    fun choose(next: Product?) =
        copy(product = next, price = next?.unitPrice?.let { Fmt.numberInput(it) } ?: price)

    fun toLineItem(poExternalId: String) = LineItem(
        externalId = "$poExternalId-${id.take(8)}",
        productId = product?.id,
        description = description.trim().ifEmpty { null },
        quantity = quantityValue,
        unitOfMeasure = unit,
        unitPrice = priceValue,
    )
}

class NewOrderViewModel(private val session: AppSession) : ViewModel() {
    // One id per form, so a retried save never creates a second PO.
    private val externalId = UUID.randomUUID().toString()

    var supplier by mutableStateOf<Supplier?>(null)
    val lines = mutableStateListOf(DraftLine())
    var deliveryDate by mutableStateOf<LocalDate?>(LocalDate.now().plusDays(14))
    var deliveryAddress by mutableStateOf("")
    var notes by mutableStateOf("")
    var submitNow by mutableStateOf(true)
    var saving by mutableStateOf(false)
        private set
    var error by mutableStateOf<String?>(null)
        private set

    val total: BigDecimal get() = lines.fold(BigDecimal.ZERO) { sum, line -> sum + line.total }
    val isDirty get() = supplier != null || lines.any { !it.isBlank } || deliveryAddress.isNotBlank() || notes.isNotBlank()

    fun edit(line: DraftLine) {
        val index = lines.indexOfFirst { it.id == line.id }
        if (index >= 0) lines[index] = line
    }

    /** Saves the PO. Calls [onSaved] with its id, or null when it was queued to sync later. */
    fun save(onSaved: (String?) -> Unit) {
        if (saving) return
        val chosen = supplier
        val filled = lines.withIndex().filterNot { it.value.isBlank }
        val incomplete = filled.firstOrNull { it.value.problem != null }
        error = when {
            chosen == null -> "Choose a supplier."
            filled.isEmpty() -> "Add at least one line item."
            incomplete != null -> "Line ${incomplete.index + 1} ${incomplete.value.problem}."
            else -> null
        }
        if (error != null || chosen == null) return

        val request = NewPurchaseOrder(
            externalId = externalId,
            supplierId = chosen.id,
            expectedDeliveryDate = deliveryDate?.toString(),
            deliveryAddress = deliveryAddress.trim().ifEmpty { null },
            notes = notes.trim().ifEmpty { null },
            lines = filled.map { it.value.toLineItem(externalId) },
            submitForApproval = submitNow,
        )
        saving = true
        viewModelScope.launch {
            try {
                if (!session.sync.state.value.isOnline) throw OfflineException()
                val created = session.api.create(request)
                session.ordersChanged()
                onSaved(created.id)
            } catch (e: CancellationException) {
                throw e
            } catch (e: OfflineException) {
                // Offline, or the connection dropped while saving: keep it for later. Same
                // externalId, so it can't be created twice if the first call landed.
                runCatching { session.sync.enqueue(request, chosen.name, total) }
                    .onSuccess { onSaved(null) }
                    .onFailure { error = "The PO couldn't be saved on this device: ${it.displayMessage}" }
            } catch (e: Exception) {
                error = e.displayMessage
            } finally {
                saving = false
            }
        }
    }
}

/**
 * Raises a PO: pick a supplier, add lines (catalogue product or free text), see
 * the total and which DOA tier it lands in, then save as draft or submit.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun NewOrderScreen(session: AppSession, onClose: () -> Unit, onCreated: (String) -> Unit) {
    val model = model { NewOrderViewModel(session) }
    val reference by session.reference.collectAsStateWithLifecycle()
    val sync by session.sync.state.collectAsStateWithLifecycle()
    var confirmDiscard by remember { mutableStateOf(false) }
    val data = reference.data

    fun close() { if (model.isDirty) confirmDiscard = true else onClose() }
    BackHandler(enabled = model.isDirty || model.saving) { if (!model.saving) close() }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text("New Purchase Order") },
                navigationIcon = { IconButton(::close, enabled = !model.saving) { Icon(Icons.Outlined.Close, "Close") } },
            )
        },
    ) { padding ->
        Column(
            Modifier.fillMaxSize().padding(padding).consumeWindowInsets(padding).imePadding()
                .verticalScroll(rememberScrollState()).padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(20.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            if (data == null) reference.error?.let { ErrorCard(it) }

            SectionCard("Supplier") {
                TypeaheadField(
                    label = "Search suppliers",
                    items = data?.suppliers.orEmpty(),
                    selected = model.supplier,
                    onSelect = { model.supplier = it },
                    searchText = { joined(" ", it.name, it.code, it.city, it.country).orEmpty() },
                    title = { it.name },
                    subtitle = { joined(" · ", it.code, it.location, it.paymentTerms) },
                )
            }

            SectionCard("Line items") {
                model.lines.forEachIndexed { index, line ->
                    key(line.id) {
                        if (index > 0) HorizontalDivider()
                        LineEditor(
                            line, index + 1, data?.products.orEmpty(), model::edit,
                            onRemove = if (model.lines.size > 1) ({ model.lines.removeAll { it.id == line.id } }) else null,
                        )
                    }
                }
                OutlinedButton({ model.lines.add(DraftLine()) }, Modifier.fillMaxWidth()) {
                    Icon(Icons.Default.Add, null, Modifier.padding(end = 8.dp))
                    Text("Add line")
                }
            }

            SectionCard("Total") { TotalRows(model.total, data?.doa) }

            SectionCard("Delivery") {
                DeliveryDate(model.deliveryDate) { model.deliveryDate = it }
                OutlinedTextField(
                    model.deliveryAddress, { model.deliveryAddress = it }, Modifier.fillMaxWidth(),
                    label = { Text("Delivery address") }, minLines = 2, maxLines = 4,
                    keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Words),
                )
                OutlinedTextField(
                    model.notes, { model.notes = it }, Modifier.fillMaxWidth(),
                    label = { Text("Notes") }, minLines = 2, maxLines = 6,
                    keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences),
                )
            }

            SectionCard {
                SwitchRow("Submit for approval now", model.submitNow) { model.submitNow = it }
                Text(
                    if (model.submitNow) "The PO goes straight to the approver for its DOA tier."
                    else "The PO is saved as a draft. You can edit it in Salesforce and submit it later.",
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    style = MaterialTheme.typography.bodySmall,
                )
                if (!sync.isOnline) IconNote(
                    Icons.Outlined.CloudOff,
                    "You're offline. The PO will be saved on this device and sent to Salesforce when you're back online.",
                )
                model.error?.let { ErrorCard(it) }
                Button(
                    onClick = { model.save { id -> if (id != null) onCreated(id) else onClose() } },
                    enabled = !model.saving && data != null,
                    modifier = Modifier.fillMaxWidth(),
                ) {
                    Text(
                        when {
                            model.saving -> "Saving…"
                            !sync.isOnline -> "Save offline"
                            model.submitNow -> "Submit"
                            else -> "Save draft"
                        }
                    )
                }
            }
        }
    }

    if (confirmDiscard) AlertDialog(
        onDismissRequest = { confirmDiscard = false },
        title = { Text("Discard this PO?") },
        text = { Text("What you've entered will be lost.") },
        confirmButton = { TextButton(onClose) { Text("Discard", color = MaterialTheme.colorScheme.error) } },
        dismissButton = { TextButton({ confirmDiscard = false }) { Text("Keep editing") } },
    )
}

@Composable
private fun TotalRows(total: BigDecimal, doa: DoaTable?) {
    TitleAmountRow("PO total", Fmt.money(total))
    val tier = doa?.tierFor(total)
    if (tier == null || total.signum() == 0) return
    LabeledRow("DOA tier", tier.label)
    val approver = doa.likelyApprover(tier.level)
    Text(
        if (approver != null) "Needs an approver with DOA level ${tier.level} or higher, e.g. ${approver.name}."
        else "Nobody holds DOA level ${tier.level} yet, so this PO can't be submitted.",
        color = if (approver != null) MaterialTheme.colorScheme.onSurfaceVariant else Tone.Warning.color,
        style = MaterialTheme.typography.bodySmall,
    )
}

@Composable
private fun LineEditor(
    line: DraftLine,
    number: Int,
    products: List<Product>,
    onChange: (DraftLine) -> Unit,
    onRemove: (() -> Unit)?,
) = Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text("Line $number", Modifier.weight(1f), style = MaterialTheme.typography.titleSmall)
        if (onRemove != null) IconButton(onRemove) { Icon(Icons.Outlined.Delete, "Remove line $number") }
    }
    TypeaheadField(
        label = "Search products (or leave blank)",
        items = products,
        selected = line.product,
        onSelect = { onChange(line.choose(it)) },
        searchText = { joined(" ", it.name, it.code).orEmpty() },
        title = { it.name },
        subtitle = { p -> joined(" · ", p.code, p.unitPrice?.let(Fmt::money)) },
    )
    OutlinedTextField(
        line.description, { onChange(line.copy(description = it.take(255))) }, Modifier.fillMaxWidth(),
        label = { Text(if (line.product == null) "Description" else "Description (optional)") },
        singleLine = true,
        keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences),
    )
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        NumberField("Qty", line.quantity, Modifier.weight(0.8f)) { onChange(line.copy(quantity = it)) }
        UnitField(line.unit, Modifier.weight(1f)) { onChange(line.copy(unit = it)) }
        NumberField("Unit price", line.price, Modifier.weight(1.2f)) { onChange(line.copy(price = it)) }
    }
    LabeledRow("Line total", Fmt.money(line.total))
}

@Composable
private fun NumberField(label: String, value: String, modifier: Modifier, onChange: (String) -> Unit) = OutlinedTextField(
    value, { onChange(Fmt.cleanNumberInput(it)) }, modifier,
    label = { Text(label) },
    singleLine = true,
    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
)

/** A read-only box that opens something when tapped. */
@Composable
private fun PickerBox(label: String, value: String, modifier: Modifier = Modifier, onClick: () -> Unit) = Box(modifier) {
    OutlinedTextField(
        value, {}, Modifier.fillMaxWidth(),
        label = { Text(label) },
        readOnly = true,
        singleLine = true,
        trailingIcon = { Icon(Icons.Outlined.ArrowDropDown, null) },
    )
    Box(Modifier.matchParentSize().clickable(onClickLabel = "Change $label", role = Role.DropdownList, onClick = onClick))
}

@Composable
private fun UnitField(unit: String, modifier: Modifier, onChange: (String) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Box(modifier) {
        PickerBox("Unit", unit) { open = true }
        DropdownMenu(open, { open = false }) {
            UNITS.forEach { DropdownMenuItem({ Text(it) }, { onChange(it); open = false }) }
        }
    }
}

@Composable
private fun SwitchRow(label: String, checked: Boolean, onChange: (Boolean) -> Unit) = Row(
    Modifier.fillMaxWidth(),
    verticalAlignment = Alignment.CenterVertically,
) {
    Text(label, Modifier.weight(1f))
    Switch(checked, onChange)
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun DeliveryDate(date: LocalDate?, onChange: (LocalDate?) -> Unit) {
    var picking by remember { mutableStateOf(false) }
    SwitchRow("Expected delivery date", date != null) { onChange(if (it) LocalDate.now().plusDays(14) else null) }
    if (date == null) return
    PickerBox("Date", Fmt.day(date)) { picking = true }
    if (!picking) return

    // The picker works in UTC midnights.
    val today = LocalDate.now()
    val state = rememberDatePickerState(
        initialSelectedDateMillis = date.atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli(),
        selectableDates = object : SelectableDates {
            override fun isSelectableDate(utcTimeMillis: Long) = !utcDay(utcTimeMillis).isBefore(today)
            override fun isSelectableYear(year: Int) = year >= today.year
        },
    )
    DatePickerDialog(
        onDismissRequest = { picking = false },
        confirmButton = {
            TextButton({ state.selectedDateMillis?.let { onChange(utcDay(it)) }; picking = false }) { Text("OK") }
        },
        dismissButton = { TextButton({ picking = false }) { Text("Cancel") } },
    ) { DatePicker(state) }
}

private fun utcDay(millis: Long): LocalDate = Instant.ofEpochMilli(millis).atZone(ZoneOffset.UTC).toLocalDate()
