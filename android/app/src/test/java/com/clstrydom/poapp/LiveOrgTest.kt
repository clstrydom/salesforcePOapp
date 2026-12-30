package com.clstrydom.poapp

import com.clstrydom.poapp.data.ApiException
import com.clstrydom.poapp.data.HttpAnswer
import com.clstrydom.poapp.data.LineItem
import com.clstrydom.poapp.data.NewPurchaseOrder
import com.clstrydom.poapp.data.OrderFilter
import com.clstrydom.poapp.data.PoStatus
import com.clstrydom.poapp.data.PurchasingApi
import com.clstrydom.poapp.data.Transport
import kotlinx.coroutines.runBlocking
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test
import java.math.BigDecimal
import java.time.LocalDate
import java.util.UUID

/**
 * Runs the app's API code against a real org. Skipped unless PO_LIVE_URL and
 * PO_LIVE_TOKEN are set. Creates one PO (notes "Android live test") and walks it
 * through its lifecycle, ending as Cancelled.
 */
class LiveOrgTest {
    private val url = System.getenv("PO_LIVE_URL").orEmpty()
    private val token = System.getenv("PO_LIVE_TOKEN").orEmpty()
    private val http = OkHttpClient()

    private val api = PurchasingApi(object : Transport {
        override suspend fun send(method: String, path: String, body: String?): HttpAnswer {
            val request = Request.Builder().url(url + path).header("Authorization", "Bearer $token")
                .method(method, body?.toRequestBody("application/json".toMediaType())).build()
            return http.newCall(request).execute().use { HttpAnswer(it.code, it.body.string()) }
        }
    })

    @Test fun `reference data and lists`() = runBlocking {
        assumeTrue(token.isNotEmpty())
        assertTrue(api.me().id.startsWith("005"))
        assertEquals(5, api.doa().tiers.size)
        assertTrue(api.suppliers().size > 7)
        assertTrue(api.products().isNotEmpty())
        val all = api.orders(OrderFilter.All)
        assertTrue(all.isNotEmpty() && all.all { it.statusValue != null })
        api.orders(OrderFilter.Mine)
        api.ordersToApprove()
        assertNotNull(api.order(all.first().id).totalAmount)
    }

    @Test fun `PO lifecycle`() = runBlocking {
        assumeTrue(token.isNotEmpty())
        val id = UUID.randomUUID().toString()
        val delivery = LocalDate.now().plusDays(14).toString()
        val request = NewPurchaseOrder(
            externalId = id,
            supplierId = api.suppliers().first().id,
            expectedDeliveryDate = delivery,
            notes = "Android live test",
            lines = listOf(
                LineItem(
                    externalId = "$id-1", productId = api.products().first().id, quantity = BigDecimal("2.50"),
                    unitOfMeasure = "Box", unitPrice = BigDecimal("2000.10"),
                ),
                LineItem(externalId = "$id-2", description = "Freight", quantity = BigDecimal.ONE, unitPrice = BigDecimal("0.25")),
            ),
            submitForApproval = false,
        )
        val draft = api.create(request)
        assertEquals(PoStatus.Draft, draft.statusValue)
        assertEquals(0, BigDecimal("5000.50").compareTo(draft.totalAmount))
        assertEquals(2, draft.requiredDoaLevel)
        assertEquals(delivery, draft.expectedDeliveryDate)
        assertEquals("the same externalId returns the same PO", draft.id, api.create(request).id)

        val submitted = api.submit(draft.id, "live test")
        assertEquals(PoStatus.Submitted, submitted.statusValue)
        assertNotNull(submitted.pendingWorkItemId)
        assertTrue(api.ordersToApprove().any { it.id == draft.id })

        assertEquals(PoStatus.Rejected, api.reject(draft.id, "live test").statusValue)
        assertEquals(PoStatus.Draft, api.setStatus(draft.id, PoStatus.Draft).statusValue)
        api.submit(draft.id, null)
        val approved = api.approve(draft.id, null)
        assertEquals(PoStatus.Approved, approved.statusValue)
        assertFalse(approved.canCurrentUserApprove)
        assertNotNull(approved.approvedDate)
        assertEquals(PoStatus.Ordered, api.setStatus(draft.id, PoStatus.Ordered).statusValue)

        val refused = assertThrows(ApiException::class.java) { runBlocking { api.submit(draft.id, null) } }
        assertEquals("Only Draft or Rejected purchase orders can be submitted.", refused.message)
        assertEquals(PoStatus.Cancelled, api.setStatus(draft.id, PoStatus.Cancelled).statusValue)
    }
}
