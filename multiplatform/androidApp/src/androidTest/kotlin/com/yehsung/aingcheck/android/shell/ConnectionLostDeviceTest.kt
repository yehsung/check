// 〔판 14 · B44 · 대표 #d_xxaXcoQz8DFj〕 기기 스텁 서버(소켓 0 · 운영 호출 없음)에 조립 셸을 잇고, 망이 끊긴 동안 모든 화면 위에 '연결 끊김' 한 줄이
// 서는지 찍는다 — 지금 탭 · 게임 탭 · 나 탭 · 쌓인 화면(상점)(어디든 같은 자리) · 2초 전에는 없다 · 화면 내용을 가리지 않고 내린다 · 돌아오면 곧바로 사라진다.
// 망 상태는 어댑터(AndroidNetworkMonitor)가 넘기는 자리(PhoneConnectivity.networkDidChange)로 넣는다. 밝은 · 어두운 모드는 색만 다르다(#r_HxsSbcUerv2o).
package com.yehsung.aingcheck.android.shell

import android.graphics.Bitmap
import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.yehsung.aingcheck.android.app.AssembledStubApp
import com.yehsung.aingcheck.android.routing.AingRoute
import com.yehsung.aingcheck.android.routing.RouteRequest
import com.yehsung.aingcheck.android.screens.now.NowTags
import com.yehsung.aingcheck.ui.components.ConnectionLostTags
import com.yehsung.aingcheck.ui.games.minigame.hub.PhoneGamesHubTags
import com.yehsung.aingcheck.ui.screens.session.SessionTags
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenTicking
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.flow.receiveAsFlow
import org.junit.After
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

@RunWith(AndroidJUnit4::class)
class ConnectionLostDeviceTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()
    private var app: AssembledStubApp? = null

    @After
    fun tearDown() {
        instrumentation.runOnMainSync { app?.close() }
    }

    @Test
    fun lineOnEveryTabAndGoneWhenBackLight() {
        val a = signIn(dark = false)
        network(a, true)
        network(a, false)
        Thread.sleep(1_000)
        compose.waitForIdle()
        assertFalse("2초 전에는 아직", exists(ConnectionLostTags.LINE))
        compose.waitUntil(5_000) { exists(ConnectionLostTags.LINE) }
        settle()
        // 화면 내용을 가리지 않는다 — 지금 탭 화면이 한 줄 아래에서 시작한다.
        val line = compose.onNodeWithTag(ConnectionLostTags.LINE, useUnmergedTree = true).getUnclippedBoundsInRoot()
        val screen = compose.onNodeWithTag(NowTags.SCREEN, useUnmergedTree = true).getUnclippedBoundsInRoot()
        assertTrue("내용이 한 줄 아래에서 시작한다(${line.bottom} ≤ ${screen.top})", line.bottom <= screen.top)
        shot("b44-1-now-tab")
        open(AingRoute.Games)
        waitFor(PhoneGamesHubTags.tile("chess"))
        settle()
        assertTrue("게임 탭에도", exists(ConnectionLostTags.LINE))
        shot("b44-2-games-tab")
        open(AingRoute.Me)
        settle()
        assertTrue("나 탭에도", exists(ConnectionLostTags.LINE))
        // 탭 막대를 숨기고 쌓이는 화면(상점)에도 — 화면 꼭대기가 한 줄 아래에서 시작한다.
        open(AingRoute.Shop)
        compose.waitUntil(20_000) { exists("shop.screen") && !exists("tab-bar") }
        settle()
        assertTrue("쌓인 화면에도", exists(ConnectionLostTags.LINE))
        val shopLine = compose.onNodeWithTag(ConnectionLostTags.LINE, useUnmergedTree = true).getUnclippedBoundsInRoot()
        val shop = compose.onNodeWithTag("shop.screen", useUnmergedTree = true).getUnclippedBoundsInRoot()
        assertTrue("상점이 한 줄 아래에서 시작한다(${shopLine.bottom} ≤ ${shop.top})", shopLine.bottom <= shop.top)
        shot("b44-3-shop-pushed")
        // 돌아오면 곧바로 사라진다.
        network(a, true)
        compose.waitUntil(2_000) { !exists(ConnectionLostTags.LINE) }
        settle()
        shot("b44-4-back-online-shop")
    }

    @Test
    fun sameLayoutInDark() {
        val a = signIn(dark = true)
        network(a, false)
        compose.waitUntil(5_000) { exists(ConnectionLostTags.LINE) }
        settle()
        shot("b44-dark-1-now-tab")
    }

    // ---------------------------------------------------------------- 조립

    private fun network(a: AssembledStubApp, online: Boolean) {
        instrumentation.runOnMainSync { a.phone.connectivity.networkDidChange(online) }
    }

    private fun signIn(dark: Boolean): AssembledStubApp {
        val a = AssembledStubApp(instrumentation.targetContext.filesDir, duelsEnabled = true)
        app = a
        compose.setContent {
            AingTheme(dark = dark) {
                CompositionLocalProvider(LocalScreenTicking provides false) {
                    val phase by a.phone.session.phaseFlow.collectAsState()
                    val flow = remember { a.requests.receiveAsFlow() }
                    AingShell(ShellPhases.of(phase), flow, onVisibleRoute = {}, onAccept = {}, app = a.screens)
                }
            }
        }
        instrumentation.runOnMainSync { a.phone.start() }
        waitFor(SessionTags.LOGIN_SCREEN)
        compose.onNodeWithTag(SessionTags.EMAIL).performTextInput("me@stub.invalid")
        compose.onNodeWithTag(SessionTags.PASSWORD).performTextInput("pw-123456")
        compose.onNodeWithTag(SessionTags.SIGN_IN).performClick()
        waitFor("tab-bar")
        waitFor(NowTags.SCREEN)
        settle()
        return a
    }

    private fun open(route: AingRoute) {
        app!!.requests.trySend(RouteRequest(route, accept = false))
    }

    private fun settle() {
        compose.waitForIdle()
        Thread.sleep(600)
        compose.waitForIdle()
    }

    private fun exists(tag: String) = compose.onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()

    private fun waitFor(tag: String) = compose.waitUntil(20_000) { exists(tag) }

    private fun shot(name: String) {
        compose.waitForIdle()
        val bitmap = requireNotNull(instrumentation.uiAutomation.takeScreenshot()) { "화면을 찍지 못했다" }
        val dir = File(instrumentation.targetContext.getExternalFilesDir(null), "evidence").apply { mkdirs() }
        val file = File(dir, "$name.png")
        file.outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
        println("AINGCHECK-EVIDENCE ${file.path}")
        assertTrue(file.length() > 0)
    }
}
