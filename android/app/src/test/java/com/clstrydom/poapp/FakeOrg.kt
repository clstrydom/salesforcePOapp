package com.clstrydom.poapp

import com.clstrydom.poapp.data.HttpAnswer
import com.clstrydom.poapp.data.NewPurchaseOrder
import com.clstrydom.poapp.data.OfflineException
import com.clstrydom.poapp.data.PoJson
import com.clstrydom.poapp.data.Transport

/** Stands in for Salesforce: same paths, JSON and idempotent create. */
class FakeOrg : Transport {
    var reachable = true
    /** When set, creates are answered with this instead of being accepted. */
    var createAnswer: HttpAnswer? = null
    /** Accept the next create, but lose the answer on the way back. */
    var dropNextAnswer = false
    val created = mutableListOf<NewPurchaseOrder>()
    val requests = mutableListOf<String>()

    override suspend fun send(method: String, path: String, body: String?): HttpAnswer {
        requests += "$method $path ${body.orEmpty()}".trim()
        if (!reachable) throw OfflineException()
        val route = path.removePrefix("/services/apexrest/v1/")
        return when {
            route == "purchasing/me" -> ok("""{"allowSelfApproval":true,"doaLevel":3,"name":"Dana Lee","id":"U1"}""")
            route == "purchasing/doa" -> ok(DOA)
            route == "purchasing/suppliers" -> ok(SUPPLIERS)
            route == "purchasing/products" -> ok(PRODUCTS)
            route.startsWith("purchase-orders?view=") -> ok(
                if ("toApprove" in route) "[$PO_10,$PO_9]" else "[$PO_12,$PO_10,$PO_9,$PO_7]"
            )
            method == "POST" && route == "purchase-orders" -> create(body!!)
            method == "POST" && route.endsWith("/approve") -> ok(DETAIL.replace("\"Submitted\"", "\"Approved\"").replace(PENDING, ""))
            route.startsWith("purchase-orders/") -> ok(DETAIL)
            else -> HttpAnswer(404, """{"errorCode":"NOT_FOUND","message":"Unknown resource."}""")
        }
    }

    private fun create(body: String): HttpAnswer {
        createAnswer?.let { return it }
        val po = PoJson.decodeFromString(NewPurchaseOrder.serializer(), body)
        val index = created.indexOfFirst { it.externalId == po.externalId }
        if (index < 0) created += po
        if (dropNextAnswer) {
            dropNextAnswer = false
            throw OfflineException()
        }
        val number = if (index < 0) created.size else index + 1
        return HttpAnswer(201, """{"id":"NEW$number","name":"PO-00010$number","status":"Draft","supplierName":"Northwind Industrial Supply"}""")
    }

    private fun ok(body: String) = HttpAnswer(200, body)

    companion object {
        private const val PENDING = """"pendingWorkItemId":"W1","canCurrentUserApprove":true,"""
        private const val DOA = """{"users":[{"managerName":null,"doaLevel":5,"title":null,"name":"Sam Ortiz","id":"U2"},
            {"managerName":"Sam Ortiz","doaLevel":3,"title":null,"name":"Dana Lee","id":"U1"}],
            "tiers":[{"maxAmount":4999.99,"minAmount":0.00,"label":"Level 1 - Under 5,000","level":1},
            {"maxAmount":24999.99,"minAmount":5000.00,"label":"Level 2 - 5,000 to 24,999","level":2},
            {"maxAmount":49999.99,"minAmount":25000.00,"label":"Level 3 - 25,000 to 49,999","level":3},
            {"maxAmount":100000.00,"minAmount":50000.00,"label":"Level 4 - 50,000 to 100,000","level":4},
            {"maxAmount":null,"minAmount":100000.01,"label":"Level 5 - Over 100,000","level":5}]}"""
        private val SUPPLIERS = """[{"id":"S1","name":"Northwind Industrial Supply","code":"SUP-001","contactName":"Ana Reyes",
            "email":"orders@northwind.example.com","phone":"+1 555 0101","city":"Denver","country":"USA","paymentTerms":"Net 30"},
            {"id":"S2","name":"Copperline Cables","code":"SUP-012","contactName":null,"email":null,"phone":null,"city":"Austin","country":"USA","paymentTerms":"Net 45"},""" +
            (3..12).joinToString(",") { """{"id":"S$it","name":"Sample Supplier $it","code":"SUP-9$it","city":"Leeds","country":"UK"}""" } + "]"
        private const val PRODUCTS = """[{"unitPrice":1200.50,"code":"GC1060","name":"GenWatt Diesel 200kW","id":"P1"},
            {"unitPrice":null,"code":"BL-CS8","name":"Brightline CleanSpin 8 Washer","id":"P2"}]"""

        private fun po(id: Int, supplier: String, status: String, total: String, tier: String, level: Int, extra: String = "") =
            """{"id":"A$id","name":"PO-0000${"%02d".format(id)}","supplierId":"S1","supplierName":"$supplier","status":"$status",
            "totalAmount":$total,"doaTier":"$tier","requiredDoaLevel":$level,"requestedById":"U9","requestedByName":"Lee Park",
            "approverId":"U1","approverName":"Dana Lee","orderDate":"2026-12-26","expectedDeliveryDate":"2027-01-30"$extra}"""

        val PO_12 = po(12, "Northwind Industrial Supply", "Approved", "50000.00", "Level 4 - 50,000 to 100,000", 4)
        val PO_10 = po(10, "Copperline Cables", "Submitted", "18700.00", "Level 2 - 5,000 to 24,999", 2)
        val PO_9 = po(9, "Rhine Precision Parts", "Submitted", "74980.00", "Level 4 - 50,000 to 100,000", 4)
        val PO_7 = po(7, "Lakeside IT Solutions", "Rejected", "4980.00", "Level 1 - Under 5,000", 1)
        val DETAIL = po(
            10, "Northwind Industrial Supply", "Submitted", "18700.00", "Level 2 - 5,000 to 24,999", 2,
            """,$PENDING"submittedDate":"2026-12-27T01:51:17.000Z","deliveryAddress":"12 Harbour Rd, Denver","notes":"Deliver to dock 4",
            "lines":[{"id":"L1","name":"L-1","productId":"P1","productName":"GenWatt Diesel 200kW","quantity":2.00,"unitOfMeasure":"Each","unitPrice":1200.50,"lineTotal":2401.00},
            {"id":"L2","name":"L-2","description":"Installation and commissioning","quantity":37.50,"unitOfMeasure":"Hour","unitPrice":434.64,"lineTotal":16299.00,"quantityReceived":4}]""",
        )
    }
}
