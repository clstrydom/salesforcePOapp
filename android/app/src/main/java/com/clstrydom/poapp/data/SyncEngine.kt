package com.clstrydom.poapp.data

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.ListSerializer
import java.math.BigDecimal

/** A PO raised on the device that hasn't reached Salesforce yet. */
@Serializable
data class PendingOrder(
    val request: NewPurchaseOrder,
    val supplierName: String,
    val total: Decimal,
    val createdAt: Long,
    val state: State = State.Waiting,
    val attempts: Int = 0,
    val lastAttemptAt: Long? = null,
    /** Message from Salesforce when it refused the PO (validation, DOA...). */
    val lastError: String? = null,
) {
    enum class State { Waiting, Sending, Failed }

    /** The same id on every retry, so Salesforce never creates the PO twice. */
    val id: String get() = request.externalId
}

/** A PO from the outbox that has since been created in Salesforce. */
@Serializable
data class SyncedOrder(val id: String, val name: String, val supplierName: String, val syncedAt: Long)

data class SyncState(
    val isOnline: Boolean = true,
    val isSyncing: Boolean = false,
    val pending: List<PendingOrder> = emptyList(),
    val recentlySynced: List<SyncedOrder> = emptyList(),
    /** Why the last attempt couldn't get through, if it couldn't. */
    val problem: String? = null,
) {
    val failedCount get() = pending.count { it.state == PendingOrder.State.Failed }
    val waitingCount get() = pending.size - failedCount
    val lastSyncAt get() = recentlySynced.firstOrNull()?.syncedAt
}

/**
 * Keeps the outbox of POs raised offline and sends them to Salesforce when the
 * device is back online.
 *
 * - When Salesforce can't be reached the PO stays waiting. It is retried when
 *   the network returns, when the app comes to the foreground, and on "Sync now".
 * - When Salesforce refuses the PO it is marked failed with the server's
 *   message, and waits for the user to retry or discard it.
 *
 * Call it from the main thread.
 */
class SyncEngine(
    private val store: LocalStore,
    private val api: PurchasingApi,
    private val scope: CoroutineScope,
    private val now: () -> Long = System::currentTimeMillis,
    /** A queued PO reached Salesforce. */
    private val onSynced: () -> Unit = {},
) {
    private val _state = MutableStateFlow(
        SyncState(
            // A crash mid-send leaves "Sending": treat it as waiting again.
            pending = store.load(LocalStore.OUTBOX, OUTBOX_TYPE).orEmpty().map {
                if (it.state == PendingOrder.State.Sending) it.copy(state = PendingOrder.State.Waiting) else it
            },
            recentlySynced = store.load(SYNCED, SYNCED_TYPE).orEmpty(),
        )
    )
    val state: StateFlow<SyncState> = _state.asStateFlow()

    fun setOnline(online: Boolean) {
        val cameBack = online && !_state.value.isOnline
        _state.update { it.copy(isOnline = online) }
        if (cameBack) scope.launch { syncNow() }
    }

    /** Saves the PO on the device before returning; throws if it can't be written. */
    fun enqueue(request: NewPurchaseOrder, supplierName: String, total: BigDecimal) {
        if (_state.value.pending.any { it.id == request.externalId }) return
        val pending = _state.value.pending + PendingOrder(request, supplierName, total, createdAt = now())
        store.save(LocalStore.OUTBOX, OUTBOX_TYPE, pending)
        _state.update { it.copy(pending = pending) }
        scope.launch { syncNow() }
    }

    fun retry(id: String) {
        edit(id) { it.copy(state = PendingOrder.State.Waiting, lastError = null) }
        scope.launch { syncNow() }
    }

    /** A PO that is being sent can't be discarded: it may already exist in Salesforce. */
    fun discard(id: String) {
        setPending(_state.value.pending.filterNot { it.id == id && it.state != PendingOrder.State.Sending })
    }

    /**
     * Sends every waiting PO, oldest first, including any queued meanwhile.
     * Stops when Salesforce can't be reached, as the rest would fail the same way.
     */
    suspend fun syncNow() {
        if (_state.value.isSyncing) return
        _state.update { it.copy(isSyncing = true, problem = null) }
        try {
            while (true) {
                val next = _state.value.pending.firstOrNull { it.state == PendingOrder.State.Waiting } ?: break
                edit(next.id) {
                    it.copy(state = PendingOrder.State.Sending, attempts = it.attempts + 1, lastAttemptAt = now())
                }
                try {
                    val created = api.create(next.request)
                    val synced = SyncedOrder(created.id, created.name, created.supplierName ?: next.supplierName, now())
                    setPending(_state.value.pending.filterNot { it.id == next.id })
                    _state.update { it.copy(recentlySynced = (listOf(synced) + it.recentlySynced).take(10)) }
                    runCatching { store.save(SYNCED, SYNCED_TYPE, _state.value.recentlySynced) }
                    onSynced()
                } catch (e: ApiException) {
                    edit(next.id) { it.copy(state = PendingOrder.State.Failed, lastError = e.message) }
                } catch (e: Exception) {
                    // Includes cancellation (sign-out, app closing): the PO keeps waiting.
                    edit(next.id) { it.copy(state = PendingOrder.State.Waiting) }
                    when (e) {
                        is OfflineException, is SessionEndedException ->
                            _state.update { it.copy(problem = "${e.message} The PO is safe on this device and will be retried.") }
                        else -> throw e
                    }
                    break
                }
            }
        } finally {
            _state.update { it.copy(isSyncing = false) }
        }
    }

    private fun edit(id: String, change: (PendingOrder) -> PendingOrder) =
        setPending(_state.value.pending.map { if (it.id == id) change(it) else it })

    private fun setPending(pending: List<PendingOrder>) {
        // If the disk is full the file keeps the previous state. At worst a sent PO
        // is sent again after a restart, which Salesforce answers with the same PO.
        runCatching { store.save(LocalStore.OUTBOX, OUTBOX_TYPE, pending) }
        _state.update { it.copy(pending = pending) }
    }

    private companion object {
        const val SYNCED = "synced"
        val OUTBOX_TYPE = ListSerializer(PendingOrder.serializer())
        val SYNCED_TYPE = ListSerializer(SyncedOrder.serializer())
    }
}
