package com.clstrydom.poapp.data

import kotlinx.serialization.DeserializationStrategy
import kotlinx.serialization.SerializationException
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull

/** Carries a request to Salesforce. Throws [OfflineException] when there is no HTTP answer. */
interface Transport {
    suspend fun send(method: String, path: String, body: String? = null): HttpAnswer
}

data class HttpAnswer(val status: Int, val body: String)

/**
 * The org's Apex REST endpoints:
 *   /services/apexrest/v1/purchase-orders/...   (PurchaseOrderApi)
 *   /services/apexrest/v1/purchasing/...        (PurchasingApi)
 */
class PurchasingApi(private val transport: Transport) {

    // Reference data

    suspend fun me(): CurrentUser = get(CurrentUser.serializer(), "purchasing/me")
    suspend fun doa(): DoaTable = get(DoaTable.serializer(), "purchasing/doa")
    suspend fun suppliers(): List<Supplier> = get(ListSerializer(Supplier.serializer()), "purchasing/suppliers")
    suspend fun products(): List<Product> = get(ListSerializer(Product.serializer()), "purchasing/products")

    // Purchase orders

    suspend fun orders(filter: OrderFilter): List<PurchaseOrder> = list(filter.key)

    /** POs waiting on the current user's approval. */
    suspend fun ordersToApprove(): List<PurchaseOrder> = list("toApprove")

    suspend fun order(id: String): PurchaseOrder = get(PurchaseOrder.serializer(), "purchase-orders/$id")

    /**
     * Creates a PO with its lines in one call. Idempotent by externalId, so a
     * retry after a dropped connection returns the PO created the first time.
     */
    suspend fun create(po: NewPurchaseOrder): PurchaseOrder =
        send(PurchaseOrder.serializer(), "POST", "purchase-orders", PoJson.encodeToString(po))

    suspend fun submit(id: String, comments: String?) = action(id, "submit", "comments", comments)
    suspend fun approve(id: String, comments: String?) = action(id, "approve", "comments", comments)
    suspend fun reject(id: String, comments: String?) = action(id, "reject", "comments", comments)

    /** Manual lifecycle move: Ordered, Received, Cancelled, or Draft (from Rejected). */
    suspend fun setStatus(id: String, status: PoStatus) = action(id, "status", "status", status.label)

    private suspend fun list(view: String): List<PurchaseOrder> =
        get(ListSerializer(PurchaseOrder.serializer()), "purchase-orders?view=$view")

    private suspend fun action(id: String, verb: String, key: String, value: String?): PurchaseOrder {
        val body = JsonObject(if (value == null) emptyMap() else mapOf(key to JsonPrimitive(value)))
        return send(PurchaseOrder.serializer(), "POST", "purchase-orders/$id/$verb", body.toString())
    }

    private suspend fun <T> get(type: DeserializationStrategy<T>, path: String): T = send(type, "GET", path, null)

    private suspend fun <T> send(type: DeserializationStrategy<T>, method: String, path: String, body: String?): T {
        val answer = transport.send(method, "/services/apexrest/v1/$path", body)
        return when (answer.status) {
            in 200..299 -> try {
                PoJson.decodeFromString(type, answer.body)
            } catch (_: SerializationException) {
                throw ApiException("Salesforce sent an answer this version of the app can't read.", answer.status)
            }
            401 -> throw SessionEndedException()
            // Salesforce is busy or down for maintenance: not a verdict on the request.
            429, 502, 503, 504 -> throw OfflineException("Salesforce is unavailable right now. Try again in a few minutes.")
            else -> throw ApiException(errorMessage(answer), answer.status)
        }
    }

    /**
     * The server's own message where there is one: {"errorCode","message"} from
     * the Apex classes, or the platform's [{"errorCode","message"}] array.
     */
    private fun errorMessage(answer: HttpAnswer): String {
        val json = runCatching { PoJson.parseToJsonElement(answer.body) }.getOrNull()
        val error = (json as? JsonArray)?.firstOrNull() ?: json
        val message = ((error as? JsonObject)?.get("message") as? JsonPrimitive)?.contentOrNull
        return message?.ifBlank { null } ?: "Salesforce returned an error (HTTP ${answer.status})."
    }
}
