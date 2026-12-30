package com.clstrydom.poapp

import com.clstrydom.poapp.data.ApiException
import com.clstrydom.poapp.data.CurrentUser
import com.clstrydom.poapp.data.HttpAnswer
import com.clstrydom.poapp.data.LineItem
import com.clstrydom.poapp.data.NewPurchaseOrder
import com.clstrydom.poapp.data.PurchasingApi
import com.clstrydom.poapp.data.Transport
import com.clstrydom.poapp.ui.DraftLine
import com.clstrydom.poapp.ui.Fmt
import com.clstrydom.poapp.ui.searchItems
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import java.math.BigDecimal
import java.util.Locale

class PurchasingApiTest {
    private val org = FakeOrg()
    private val api = PurchasingApi(org)

    @Test fun `reads POs with exact amounts`() = runBlocking {
        val po = api.order("A10")
        assertEquals(BigDecimal("18700.00"), po.totalAmount)
        assertEquals(BigDecimal("434.64"), po.lines[1].unitPrice)
        assertEquals("GenWatt Diesel 200kW", po.lines[0].title)
        assertTrue(po.canCurrentUserApprove)
        assertFalse(api.ordersToApprove().first().canCurrentUserApprove)
    }

    @Test fun `sends amounts as plain numbers and leaves out what's empty`() = runBlocking {
        val line = LineItem(description = "Bolts", quantity = BigDecimal("1E+2"), unitPrice = BigDecimal("0.10"))
        api.create(NewPurchaseOrder("x", "S1", lines = listOf(line), submitForApproval = false))
        api.approve("A10", null)
        assertEquals(
            listOf(
                """POST /services/apexrest/v1/purchase-orders {"externalId":"x","supplierId":"S1",""" +
                    """"lines":[{"description":"Bolts","quantity":100,"unitPrice":0.10}],"submitForApproval":false}""",
                "POST /services/apexrest/v1/purchase-orders/A10/approve {}",
            ),
            org.requests,
        )
    }

    @Test fun `surfaces the server's own error message`() {
        fun messageFor(status: Int, body: String) = assertThrows(ApiException::class.java) {
            runBlocking {
                PurchasingApi(object : Transport {
                    override suspend fun send(method: String, path: String, body: String?) = HttpAnswer(status, body0)
                    val body0 = body
                }).me()
            }
        }.message
        assertEquals("Not allowed.", messageFor(400, """{"errorCode":"X","message":"Not allowed."}"""))
        assertEquals("No access.", messageFor(403, """[{"errorCode":"FORBIDDEN","message":"No access."}]"""))
        assertEquals("Salesforce returned an error (HTTP 500).", messageFor(500, "<html>oops</html>"))
    }

    @Test fun `picks the DOA tier at the edges of each band`() = runBlocking {
        val doa = api.doa()
        fun level(amount: String) = doa.tierFor(BigDecimal(amount))?.level
        assertEquals(listOf(1, 1, 2, 4, 5), listOf("0", "4999.99", "5000", "100000.00", "100000.01").map(::level))
        assertEquals("Dana Lee", doa.likelyApprover(2)?.name)
        assertEquals("Sam Ortiz", doa.likelyApprover(4)?.name)
        assertNull(doa.likelyApprover(6))
    }

    @Test fun `offers approval only within the user's DOA level and self-approval rule`() = runBlocking {
        val (level2, level4) = api.ordersToApprove()
        val me = CurrentUser("U1", "Dana Lee", doaLevel = 3, allowSelfApproval = false)
        assertTrue(me.canApprove(level2))
        assertFalse(me.canApprove(level4))
        assertFalse(me.copy(id = "U9").canApprove(level2))
        assertTrue(me.copy(id = "U9", allowSelfApproval = true).canApprove(level2))
    }

    @Test fun `type-ahead matches every word in any order`() = runBlocking {
        val hits = searchItems(api.suppliers(), " industrial NORTH ") { "${it.name} ${it.code}" }
        assertEquals(listOf("S1"), hits.map { it.id })
    }

    @Test fun `number boxes follow the user's decimal separator`() {
        fun us(text: String) = Fmt.cleanNumberInput(text, Locale.US)
        fun de(text: String) = Fmt.cleanNumberInput(text, Locale.GERMANY)
        assertEquals(listOf("1000", "1.25", ".5", "12"), listOf("1,000", "1.259", ".5", "-1x2").map(::us))
        assertEquals(listOf("1,25", "1,2"), listOf("1,25", "1.2").map(::de))
        assertEquals(BigDecimal("1.25"), Fmt.parseNumber("1,25"))
        assertEquals("1200,50", Fmt.numberInput(BigDecimal("1200.50"), Locale.GERMANY))
        assertNull(Fmt.parseNumber("."))
        assertNull(Fmt.parseNumber(""))
    }

    @Test fun `says what a line is missing`() {
        assertTrue(DraftLine().isBlank)
        assertEquals("needs a unit price", DraftLine(description = "Bolts").problem)
        assertEquals("needs a quantity", DraftLine(description = "Bolts", quantity = "0", price = "1").problem)
        assertEquals("needs a product or a description", DraftLine(price = "1").problem)
        val line = DraftLine(description = "Bolts", quantity = "3", price = "0.335")
        assertNull(line.problem)
        assertEquals(BigDecimal("1.01"), line.total)
    }
}
