package com.clstrydom.poapp

import com.clstrydom.poapp.data.HttpAnswer
import com.clstrydom.poapp.data.LineItem
import com.clstrydom.poapp.data.LocalStore
import com.clstrydom.poapp.data.NewPurchaseOrder
import com.clstrydom.poapp.data.PendingOrder
import com.clstrydom.poapp.data.PendingOrder.State
import com.clstrydom.poapp.data.PurchasingApi
import com.clstrydom.poapp.data.SyncEngine
import com.clstrydom.poapp.data.Transport
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.builtins.ListSerializer
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.math.BigDecimal

@OptIn(kotlinx.coroutines.ExperimentalCoroutinesApi::class)
class SyncEngineTest {
    @get:Rule val folder = TemporaryFolder()

    private val org = FakeOrg()
    private var synced = 0

    private fun TestScope.engine(transport: Transport = org) =
        SyncEngine(LocalStore(folder.root), PurchasingApi(transport), this, onSynced = { synced++ })

    private fun po(id: String) = NewPurchaseOrder(
        externalId = id, supplierId = "S1", submitForApproval = true,
        lines = listOf(LineItem(description = "Bolts", quantity = BigDecimal.ONE, unitPrice = BigDecimal("9.50"))),
    )

    private fun SyncEngine.add(id: String) = enqueue(po(id), "Northwind", BigDecimal("9.50"))
    private val SyncEngine.states get() = state.value.pending.map { it.state }

    @Test fun `a PO raised offline survives a restart and is sent when the network returns`() = runTest {
        org.reachable = false
        engine().run { setOnline(false); add("a"); add("b") }
        advanceUntilIdle()

        val restarted = engine()
        assertEquals(listOf(State.Waiting, State.Waiting), restarted.states)
        restarted.setOnline(false)
        org.reachable = true
        restarted.setOnline(true)
        advanceUntilIdle()

        assertEquals(emptyList<State>(), restarted.states)
        assertEquals(listOf("a", "b"), org.created.map { it.externalId })
        assertEquals(2, synced)
        assertEquals(listOf("PO-000102", "PO-000101"), engine().state.value.recentlySynced.map { it.name })
    }

    @Test fun `a lost answer never creates the PO twice`() = runTest {
        org.dropNextAnswer = true
        val engine = engine()
        engine.add("a")
        advanceUntilIdle()
        assertEquals(listOf(State.Waiting), engine.states)
        assertTrue(engine.state.value.problem!!.contains("offline"))

        engine.syncNow()
        assertEquals(1, org.created.size)
        assertEquals(emptyList<State>(), engine.states)
        assertNull(engine.state.value.problem)
    }

    @Test fun `a refused PO keeps Salesforce's message, isn't resent on its own, and doesn't block others`() = runTest {
        org.createAnswer = HttpAnswer(400, """{"errorCode":"NO_APPROVER","message":"No active user holds DOA level 5."}""")
        val engine = engine()
        engine.add("a")
        advanceUntilIdle()
        assertEquals(listOf(State.Failed), engine.states)
        assertEquals("No active user holds DOA level 5.", engine.state.value.pending.single().lastError)

        org.createAnswer = null
        engine.add("b")
        advanceUntilIdle()
        assertEquals(listOf("b"), org.created.map { it.externalId })
        assertEquals(listOf(State.Failed), engine.states)

        engine.retry("a")
        advanceUntilIdle()
        assertEquals(listOf("b", "a"), org.created.map { it.externalId })
    }

    @Test fun `an unreadable answer is reported instead of crashing the app`() = runTest {
        org.createAnswer = HttpAnswer(200, "<html>maintenance</html>")
        val engine = engine()
        engine.add("a")
        advanceUntilIdle()
        assertEquals(listOf(State.Failed), engine.states)
    }

    @Test fun `an ended sign-in or a busy Salesforce leaves the PO waiting`() = runTest {
        for (status in listOf(401, 503)) {
            org.createAnswer = HttpAnswer(status, "")
            val engine = engine()
            engine.add("a")
            engine.syncNow()
            assertEquals(listOf(State.Waiting), engine.states)
        }
    }

    @Test fun `a PO queued while another is being sent goes out in the same run, and can't be discarded mid-send`() = runTest {
        val gate = CompletableDeferred<Unit>()
        val slow = object : Transport {
            override suspend fun send(method: String, path: String, body: String?): HttpAnswer {
                gate.await()
                return org.send(method, path, body)
            }
        }
        val engine = engine(slow)
        engine.add("a")
        advanceUntilIdle()
        engine.add("b")
        engine.discard("a")
        assertEquals(listOf(State.Sending, State.Waiting), engine.states)
        gate.complete(Unit)
        advanceUntilIdle()
        assertEquals(listOf("a", "b"), org.created.map { it.externalId })
    }

    @Test fun `a crash mid-send is picked up again as waiting`() = runTest {
        val saved = PendingOrder(po("a"), "Northwind", BigDecimal("9.50"), createdAt = 1, state = State.Sending)
        LocalStore(folder.root).save(LocalStore.OUTBOX, ListSerializer(PendingOrder.serializer()), listOf(saved))
        assertEquals(listOf(State.Waiting), engine().states)
    }

    @Test fun `signing out clears the cache but keeps queued POs`() = runTest {
        org.reachable = false
        engine().add("a")
        advanceUntilIdle()
        val store = LocalStore(folder.root)
        store.save("refs", ListSerializer(PendingOrder.serializer()), emptyList())
        store.clearCache()
        assertEquals(listOf("outbox.json"), folder.root.list()!!.toList())
        assertEquals(listOf(State.Waiting), engine().states)
    }
}
