// 〔판 13 · B04〕 주요 탭 다섯(지금 · 메시지 · 순위 · 나 · 그룹 목록)을 아래로 당기면 그 탭이 서버에서 다시 읽는다 — 기기 확인(에뮬레이터, 창 없이).
// 아이폰 NowTab · MessagesTab · RankingsTab · MeTab `.refreshable` 의 짝. 조립 셸(AingShell → NavGraph — 앱과 같은 길)을 그룹 문이 열린
// 기기 스텁 서버(소켓 0 · 운영 호출 없음)에 잇는다. 지금 · 메시지는 답을 늦춰 회전자가 도는 모습을 찍는다(PNG 는 앱 외부 파일 폴더 evidence/).
package com.yehsung.aingcheck.android.shell

import android.graphics.Bitmap
import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipeDown
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.yehsung.aingcheck.android.app.AssembledStubApp
import com.yehsung.aingcheck.android.routing.AingRoute
import com.yehsung.aingcheck.android.routing.RankingsBoard
import com.yehsung.aingcheck.android.routing.RouteRequest
import com.yehsung.aingcheck.android.screens.messages.StubCall
import com.yehsung.aingcheck.android.screens.now.NowTags
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.ui.components.AingPullRefreshTags
import com.yehsung.aingcheck.ui.screens.groups.GroupTags
import com.yehsung.aingcheck.ui.screens.messages.MessagesTags
import com.yehsung.aingcheck.ui.screens.session.SessionTags
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenTicking
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.flow.receiveAsFlow
import org.junit.After
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

@RunWith(AndroidJUnit4::class)
class PullRefreshTabsDeviceTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()
    private var app: AssembledStubApp? = null

    /** 이 RPC 의 답을 늦춘다(회전자가 도는 모습을 찍으려고) — null 이면 바로 답한다. */
    @Volatile private var slow: String? = null

    @After
    fun tearDown() {
        instrumentation.runOnMainSync { app?.close() }
    }

    @Test
    fun everyMainTabRereadsOnPull() {
        val a = signIn()
        // 지금 탭(로그인 직후 서 있는 탭): 근무 현황(app_user_directory)을 다시 읽는다 — 답을 늦춰 회전자를 찍는다.
        pullAndExpect(a, "app_user_directory", shot = "b04-1-now-refreshing")

        open(AingRoute.Messages)
        waitFor(MessagesTags.LIST_SCREEN)
        pullAndExpect(a, "message_history_with_pokes", shot = "b04-2-messages-refreshing")

        open(AingRoute.Rankings(RankingsBoard.TOKENS))
        compose.waitUntil(20_000) { a.server.rpcCalls("token_usage_board").isNotEmpty() }
        pullAndExpect(a, "token_usage_board")

        open(AingRoute.Me)
        compose.waitUntil(20_000) { a.server.rpcCalls("weekly_work_status").isNotEmpty() }
        pullAndExpect(a, "weekly_work_status")

        open(AingRoute.Groups)
        waitFor(GroupTags.LIST)
        pullAndExpect(a, ServerModeFixtures.TEAM_MINE)
    }

    /** 지금 선 탭의 당김 틀을 아래로 끌어 놓고, [rpc] 를 한 번 더 부를 때까지 기다린다. [shot] 이 있으면 그 답을 늦추고 도는 동안 찍는다. */
    private fun pullAndExpect(a: AssembledStubApp, rpc: String, shot: String? = null) {
        waitFor(AingPullRefreshTags.BOX)
        settle()
        val before = a.server.rpcCalls(rpc).size
        if (shot != null) shot("$shot-before")
        slow = if (shot != null) rpc else null
        compose.onAllNodesWithTag(AingPullRefreshTags.BOX)[0].performTouchInput {
            swipeDown(startY = top + 40f, endY = top + (bottom - top) * 0.6f, durationMillis = 500)
        }
        if (shot != null) {
            compose.waitForIdle()
            Thread.sleep(400)
            shot(shot)
        }
        compose.waitUntil(20_000) { a.server.rpcCalls(rpc).size > before }
        slow = null
        settle()
        assertTrue("$rpc 를 다시 읽었다", a.server.rpcCalls(rpc).size > before)
    }

    // ---------------------------------------------------------------- 조립

    private val routes: (StubCall) -> Pair<Int, String>? = { call ->
        if (call.rpc != null && call.rpc == slow) Thread.sleep(2_500)
        when (call.rpc) {
            ServerModeFixtures.APP_BOOTSTRAP -> 200 to ServerModeFixtures.appBootstrapGroup
            ServerModeFixtures.TEAM_MINE -> 200 to ServerModeFixtures.teamMineGroup
            else -> null
        }
    }

    private fun signIn(): AssembledStubApp {
        val a = AssembledStubApp(instrumentation.targetContext.filesDir, duelsEnabled = false, extra = routes)
        app = a
        compose.setContent {
            AingTheme(dark = false) {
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
        return a
    }

    private fun open(route: AingRoute) {
        app!!.requests.trySend(RouteRequest(route, accept = false))
    }

    private fun settle() {
        compose.waitForIdle()
        Thread.sleep(900)
        compose.waitForIdle()
    }

    private fun waitFor(tag: String) = compose.waitUntil(20_000) { compose.onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty() }

    private fun shot(name: String) {
        val bitmap = requireNotNull(instrumentation.uiAutomation.takeScreenshot()) { "화면을 찍지 못했다" }
        val dir = File(instrumentation.targetContext.getExternalFilesDir(null), "evidence").apply { mkdirs() }
        val file = File(dir, "$name.png")
        file.outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
        println("AINGCHECK-EVIDENCE ${file.path}")
        assertTrue(file.length() > 0)
    }
}
