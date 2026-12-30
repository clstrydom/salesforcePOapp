package com.clstrydom.poapp.data

import kotlinx.serialization.ExperimentalSerializationApi
import kotlinx.serialization.KSerializer
import kotlinx.serialization.Serializable
import kotlinx.serialization.descriptors.PrimitiveKind
import kotlinx.serialization.descriptors.PrimitiveSerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonDecoder
import kotlinx.serialization.json.JsonEncoder
import kotlinx.serialization.json.JsonUnquotedLiteral
import kotlinx.serialization.json.jsonPrimitive
import java.math.BigDecimal

// Mirrors the DTOs of the Apex REST classes PurchaseOrderApi and PurchasingApi.
// The server leaves out null fields, so every field that can be null has a
// default here.

val PoJson = Json {
    ignoreUnknownKeys = true
    explicitNulls = false
    coerceInputValues = true // an explicit null falls back to the default
}

/** Money and quantities as exact decimals, read from and written as JSON numbers. */
typealias Decimal = @Serializable(DecimalSerializer::class) BigDecimal

object DecimalSerializer : KSerializer<BigDecimal> {
    override val descriptor = PrimitiveSerialDescriptor("Decimal", PrimitiveKind.STRING)

    override fun deserialize(decoder: Decoder): BigDecimal =
        BigDecimal((decoder as JsonDecoder).decodeJsonElement().jsonPrimitive.content)

    @OptIn(ExperimentalSerializationApi::class)
    override fun serialize(encoder: Encoder, value: BigDecimal) =
        (encoder as JsonEncoder).encodeJsonElement(JsonUnquotedLiteral(value.toPlainString()))
}

@Serializable
data class CurrentUser(
    val id: String,
    val name: String,
    val doaLevel: Int = 0,
    val allowSelfApproval: Boolean = false,
) {
    /** What the app can tell from a PO summary. Salesforce has the final say. */
    fun canApprove(po: PurchaseOrder): Boolean =
        doaLevel >= (po.requiredDoaLevel ?: 0) && (allowSelfApproval || po.requestedById != id)
}

@Serializable
data class DoaTier(
    val level: Int,
    val label: String,
    val minAmount: Decimal? = null,
    val maxAmount: Decimal? = null,
) {
    operator fun contains(amount: BigDecimal): Boolean =
        (minAmount == null || amount >= minAmount) && (maxAmount == null || amount <= maxAmount)
}

@Serializable
data class DoaUser(
    val id: String,
    val name: String,
    val title: String? = null,
    val doaLevel: Int = 0,
    val managerName: String? = null,
)

@Serializable
data class DoaTable(val tiers: List<DoaTier> = emptyList(), val users: List<DoaUser> = emptyList()) {
    /** The tier a PO total falls into, using the same bands as DoaService. */
    fun tierFor(amount: BigDecimal): DoaTier? = tiers.sortedBy { it.level }.firstOrNull { amount in it }

    /** The lowest-level user who can approve at this level. */
    fun likelyApprover(level: Int): DoaUser? = users.filter { it.doaLevel >= level }.minByOrNull { it.doaLevel }
}

@Serializable
data class Supplier(
    val id: String,
    val name: String,
    val code: String? = null,
    val contactName: String? = null,
    val email: String? = null,
    val phone: String? = null,
    val city: String? = null,
    val country: String? = null,
    val paymentTerms: String? = null,
) {
    val location: String? get() = joined(", ", city, country)
}

@Serializable
data class Product(
    val id: String,
    val name: String,
    val code: String? = null,
    val unitPrice: Decimal? = null,
)

@Serializable
data class LineItem(
    val id: String? = null,
    val name: String? = null,
    val externalId: String? = null,
    val productId: String? = null,
    val productName: String? = null,
    val description: String? = null,
    val quantity: Decimal? = null,
    val unitOfMeasure: String? = null,
    val unitPrice: Decimal? = null,
    val lineTotal: Decimal? = null,
    val quantityReceived: Decimal? = null,
) {
    val title: String get() = productName ?: description ?: name ?: "Line"
}

enum class PoStatus(val label: String) {
    Draft("Draft"),
    Submitted("Submitted"),
    Approved("Approved"),
    Rejected("Rejected"),
    Ordered("Ordered"),
    PartiallyReceived("Partially Received"),
    Received("Received"),
    Cancelled("Cancelled");

    companion object {
        fun of(label: String): PoStatus? = entries.firstOrNull { it.label == label }
    }
}

@Serializable
data class PurchaseOrder(
    val id: String,
    val name: String,
    val externalId: String? = null,
    val supplierId: String? = null,
    val supplierName: String? = null,
    val status: String,
    val orderDate: String? = null,
    val expectedDeliveryDate: String? = null,
    val deliveryAddress: String? = null,
    val notes: String? = null,
    val totalAmount: Decimal? = null,
    val doaTier: String? = null,
    val requiredDoaLevel: Int? = null,
    val approverId: String? = null,
    val approverName: String? = null,
    val requestedById: String? = null,
    val requestedByName: String? = null,
    val submittedDate: String? = null,
    val approvedDate: String? = null,
    val pendingWorkItemId: String? = null,
    val canCurrentUserApprove: Boolean = false,
    val lines: List<LineItem> = emptyList(),
) {
    val statusValue: PoStatus? get() = PoStatus.of(status)

    fun matches(query: String): Boolean {
        val term = query.trim()
        return listOfNotNull(name, supplierName, status).any { it.contains(term, ignoreCase = true) }
    }
}

/** Body for POST /v1/purchase-orders. Null fields are left out of the JSON. */
@Serializable
data class NewPurchaseOrder(
    val externalId: String,
    val supplierId: String,
    val expectedDeliveryDate: String? = null,
    val deliveryAddress: String? = null,
    val notes: String? = null,
    val lines: List<LineItem>,
    val submitForApproval: Boolean,
)

enum class OrderFilter(val key: String, val label: String) { Mine("mine", "Mine"), All("all", "All") }

/** Salesforce couldn't be reached, or couldn't answer right now. Safe to retry later. */
class OfflineException(
    message: String = "You're offline. Salesforce couldn't be reached.",
    cause: Throwable? = null,
) : Exception(message, cause)

/** The sign-in is no longer valid. Nothing was refused; it works again after signing in. */
class SessionEndedException : Exception("Your Salesforce session has ended. Sign in again.")

/** Salesforce answered and refused the request; [message] is its own explanation. */
class ApiException(message: String, val status: Int) : Exception(message)

fun joined(separator: String, vararg parts: String?): String? =
    parts.filterNot { it.isNullOrBlank() }.joinToString(separator).ifEmpty { null }
