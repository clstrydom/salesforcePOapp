package com.clstrydom.poapp.data

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.KSerializer
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.ListSerializer

/** Who is signed in, as shown in the account card. */
data class Account(val name: String, val email: String?, val host: String)

/** Data every screen needs: who I am, the DOA table and the pick lists. */
@Serializable
data class ReferenceData(
    val me: CurrentUser,
    val doa: DoaTable,
    val suppliers: List<Supplier>,
    val products: List<Product>,
)

data class ReferenceState(
    val data: ReferenceData? = null,
    val fetchedAt: Long? = null,
    val error: String? = null,
)

/** A value for a screen. [cachedAt] is set when it's the saved copy, not a fresh one. */
data class Fetched<T>(val value: T, val cachedAt: Long? = null)

/**
 * Everything that belongs to one signed-in user. Reads are cached on the
 * device, so the app opens and a PO can be raised without a connection.
 */
class AppSession(
    val account: Account,
    val api: PurchasingApi,
    private val store: LocalStore,
    private val scope: CoroutineScope,
    connectivity: Flow<Boolean>,
    private val now: () -> Long = System::currentTimeMillis,
) {
    val sync = SyncEngine(store, api, scope, now, onSynced = ::ordersChanged)

    private val _reference = MutableStateFlow(
        store.load(REFS, Cached.serializer(ReferenceData.serializer()))
            ?.let { ReferenceState(it.value, it.fetchedAt) } ?: ReferenceState()
    )
    val reference: StateFlow<ReferenceState> = _reference.asStateFlow()

    /** Bumped after any change to a PO, so every list reloads. */
    private val _ordersVersion = MutableStateFlow(0)
    val ordersVersion: StateFlow<Int> = _ordersVersion.asStateFlow()

    init {
        scope.launch {
            connectivity.collect { online ->
                val cameBack = online && !sync.state.value.isOnline
                sync.setOnline(online)
                if (cameBack) {
                    ordersChanged()
                    reloadReference()
                }
            }
        }
        scope.launch { reloadReference() }
    }

    fun ordersChanged() = _ordersVersion.update { it + 1 }

    /** The app came to the foreground: send what's queued and refresh the lists. */
    fun resumed() {
        scope.launch { sync.syncNow() }
        ordersChanged()
    }

    suspend fun reloadReference() {
        try {
            val data = coroutineScope {
                val me = async { api.me() }
                val doa = async { api.doa() }
                val suppliers = async { api.suppliers() }
                val products = async { api.products() }
                ReferenceData(me.await(), doa.await(), suppliers.await(), products.await())
            }
            save(REFS, ReferenceData.serializer(), data)
            _reference.value = ReferenceState(data, now())
        } catch (e: OfflineException) {
            // With a saved copy there's nothing to report; the offline banner says why.
            _reference.update {
                it.copy(error = if (it.data != null) null else "${e.message} Connect once to download suppliers and products.")
            }
        } catch (e: ApiException) {
            _reference.update { it.copy(error = e.message) }
        } catch (e: SessionEndedException) {
            _reference.update { it.copy(error = e.message) }
        }
    }

    suspend fun orders(filter: OrderFilter): Fetched<List<PurchaseOrder>> =
        fetch("orders-${filter.key}", ORDERS) { api.orders(filter) }

    suspend fun ordersToApprove(): Fetched<List<PurchaseOrder>> =
        fetch("orders-toApprove", ORDERS) { api.ordersToApprove() }

    suspend fun order(id: String): Fetched<PurchaseOrder> =
        fetch("order-$id", PurchaseOrder.serializer()) { api.order(id) }

    /** Forgets the user's downloaded data. POs waiting to sync stay for their next sign-in. */
    fun signedOut() = store.clearCache()

    /** Fetches and caches; when Salesforce can't be reached, returns the saved copy. */
    private suspend fun <T> fetch(key: String, type: KSerializer<T>, call: suspend () -> T): Fetched<T> {
        // Known offline: use the saved copy at once instead of waiting for a timeout.
        if (!sync.state.value.isOnline) cached(key, type)?.let { return it }
        return try {
            Fetched(call().also { save(key, type, it) })
        } catch (e: OfflineException) {
            cached(key, type) ?: throw e
        }
    }

    private suspend fun <T> cached(key: String, type: KSerializer<T>): Fetched<T>? = withContext(Dispatchers.IO) {
        store.load(key, Cached.serializer(type))?.let { Fetched(it.value, it.fetchedAt) }
    }

    private suspend fun <T> save(key: String, type: KSerializer<T>, value: T) {
        withContext(Dispatchers.IO) {
            // A full disk costs the offline copy, not the screen.
            runCatching { store.save(key, Cached.serializer(type), Cached(value, now())) }
        }
    }

    private companion object {
        const val REFS = "refs"
        val ORDERS = ListSerializer(PurchaseOrder.serializer())
    }
}
