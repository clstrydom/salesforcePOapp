package com.clstrydom.poapp

import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import com.clstrydom.poapp.data.Account
import com.clstrydom.poapp.data.AppSession
import com.clstrydom.poapp.data.HttpAnswer
import com.clstrydom.poapp.data.LocalStore
import com.clstrydom.poapp.data.PurchasingApi
import com.clstrydom.poapp.ui.POApp
import com.clstrydom.poapp.ui.POTheme
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.MutableStateFlow
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File
import java.math.BigDecimal

/** Drives the whole UI against [FakeOrg] and saves a picture of each screen to build/screenshots. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], application = android.app.Application::class, qualifiers = "w411dp-h891dp-420dpi")
class ScreensTest {
    @get:Rule val folder = TemporaryFolder()
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    private val org = FakeOrg()
    private val online = MutableStateFlow(true)
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private var signedOut = false

    @Before fun open() {
        val session = AppSession(
            Account("Dana Lee", "dana@example.com", "example.my.salesforce.com"),
            PurchasingApi(org), LocalStore(folder.root), scope, online,
        )
        compose.setContent { POTheme { POApp(session, onSignOut = { signedOut = true }) } }
        waitFor("PO-000012")
    }

    @After fun close() = scope.cancel()

    private fun waitFor(text: String) =
        compose.waitUntil(10_000) { compose.onAllNodesWithText(text, substring = true).fetchSemanticsNodes().isNotEmpty() }

    private fun tap(text: String) = compose.onAllNodesWithText(text).onFirst().performClick()
    private fun type(label: String, text: String) =
        compose.onNode(hasSetTextAction() and hasText(label)).performScrollTo().performTextInput(text)

    private fun shot(name: String) {
        compose.waitForIdle()
        val view = compose.activity.window.decorView
        val image = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
        compose.runOnUiThread { view.draw(Canvas(image)) }
        val file = File(System.getProperty("po.screenshots")!!, "$name.png")
        file.parentFile!!.mkdirs()
        file.outputStream().use { image.compress(Bitmap.CompressFormat.PNG, 100, it) }
    }

    @Test fun `search narrows the list`() {
        shot("orders")
        type("PO number, supplier or status", "copper")
        compose.waitForIdle()
        compose.onNodeWithText("PO-000010").assertIsDisplayed()
        assertEquals(0, compose.onAllNodesWithText("PO-000012").fetchSemanticsNodes().size)
    }

    @Test @Config(qualifiers = "+night") fun `dark orders`() = shot("orders-dark")

    @Test fun `approve from the approvals tab`() {
        tap("Approvals")
        waitFor("You can approve POs up to $49,999.99.")
        waitFor("This PO needs DOA level 4. Yours is 3")
        shot("approvals")
        compose.onNodeWithText("Approve").performClick() // only the level 2 PO offers it
        waitFor("Approve PO-000010")
        type("Comments (optional)", "Looks good")
        compose.onAllNodesWithText("Approve")[1].performClick()
        compose.waitUntil(5_000) { org.requests.any { it.endsWith("""A10/approve {"comments":"Looks good"}""") } }
    }

    @Test fun `PO detail`() {
        tap("PO-000010")
        waitFor("Installation and commissioning")
        shot("detail")
        compose.onNodeWithText("Approve").assertIsDisplayed()
        compose.onNodeWithText("Deliver to dock 4").performScrollTo().assertIsDisplayed()
    }

    @Test fun `raise a PO with type-ahead pickers`() {
        fillNewPo()
        shot("new-po")
        compose.onNodeWithText("Submit").performScrollTo().performClick()
        compose.waitUntil(5_000) { org.created.isNotEmpty() }
        val po = org.created.single()
        assertEquals("S1", po.supplierId)
        assertEquals("P1", po.lines.single().productId)
        assertEquals(0, BigDecimal("1200.50").compareTo(po.lines.single().unitPrice))
        assertTrue(po.submitForApproval)
        waitFor("Installation and commissioning") // lands on the PO
    }

    @Test fun `an incomplete line is reported, not dropped`() {
        fillNewPo()
        compose.onNodeWithText("Add line").performScrollTo().performClick()
        compose.onAllNodes(hasSetTextAction() and hasText("Description")).onFirst().performScrollTo().performTextInput("Freight")
        compose.onNodeWithText("Submit").performScrollTo().performClick()
        waitFor("Line 2 needs a unit price.")
        assertTrue(org.created.isEmpty())
    }

    @Test fun `raise a PO offline, then sync`() {
        org.reachable = false
        online.value = false
        waitFor("Offline. Showing saved data.")
        fillNewPo()
        compose.onNodeWithText("Save offline").performScrollTo().performClick()
        waitFor("Offline. 1 PO waiting to sync.")
        shot("orders-offline")

        org.createAnswer = HttpAnswer(400, """{"errorCode":"NO_APPROVER","message":"No active user holds DOA level 1."}""")
        org.reachable = true
        online.value = true
        waitFor("1 PO failed to sync")
        tap("1 PO failed to sync")
        waitFor("No active user holds DOA level 1.")
        shot("sync-failed")

        org.createAnswer = null
        tap("Retry")
        waitFor("Recently synced")
        assertEquals(1, org.created.size)
    }

    @Test fun `status changes are off while offline`() {
        tap("PO-000010")
        waitFor("Installation and commissioning")
        online.value = false
        waitFor("You're offline.")
        compose.onNodeWithText("Approve").assertIsNotEnabled()
    }

    @Test fun `sign out from the account card`() {
        compose.onNodeWithContentDescription("Account").performClick()
        waitFor("DOA level 3")
        tap("Sign out")
        compose.waitForIdle()
        assertTrue(signedOut)
    }

    private fun fillNewPo() {
        compose.onNodeWithContentDescription("New purchase order").performClick()
        waitFor("New Purchase Order")
        type("Search suppliers", "sample")
        shot("typeahead")
        compose.onNodeWithText("3 more. Keep typing to narrow down.").assertIsDisplayed()
        tap("Sample Supplier 3")
        compose.onNodeWithContentDescription("Clear Sample Supplier 3").performClick()
        type("Search suppliers", "north")
        tap("Northwind Industrial Supply")
        type("Search products (or leave blank)", "genwatt")
        compose.onNodeWithText("GenWatt Diesel 200kW").performClick()
        waitFor("$1,200.50")
    }
}
