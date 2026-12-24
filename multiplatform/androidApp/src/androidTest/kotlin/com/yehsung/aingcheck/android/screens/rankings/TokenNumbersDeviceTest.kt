// 〔판 20 · 대표 12-22 "숫자 전부 표시"〕 AI 토큰 전체 숫자 — 순위 토큰 판 · 내 화면 AI 카드를 조립 셸(앱과 같은 길 · 스텁 서버)에서 찍는다.
//  -e dark true|false · -e longest true(모든 값 999,999,999,999) · 기기 크기와 글씨 크기는 부르는 쪽이 adb 로 바꾼다.
// 판정: 줄인 숫자('억' · '만')가 화면에 없고, 큰 숫자가 그대로 서 있다. PNG 는 앱 외부 파일 폴더 evidence/ 에 둔다.
package com.yehsung.aingcheck.android.screens.rankings

import android.graphics.Bitmap
import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.test.hasScrollAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipeUp
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.yehsung.aingcheck.android.app.AssembledStubApp
import com.yehsung.aingcheck.android.routing.AingRoute
import com.yehsung.aingcheck.android.routing.RankingsBoard
import com.yehsung.aingcheck.android.routing.RouteRequest
import com.yehsung.aingcheck.android.screens.messages.StubCall
import com.yehsung.aingcheck.android.screens.messages.StubPeople
import com.yehsung.aingcheck.android.screens.now.NowTags
import com.yehsung.aingcheck.android.shell.AingShell
import com.yehsung.aingcheck.android.shell.ShellPhases
import com.yehsung.aingcheck.core.stores.me.MeAILimitsText
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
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
class TokenNumbersDeviceTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()
    private val args get() = InstrumentationRegistry.getArguments()
    private val dark get() = args.getString("dark") == "true"
    private val longest get() = args.getString("longest") == "true"
    private var app: AssembledStubApp? = null

    @After
    fun tearDown() {
        instrumentation.runOnMainSync { app?.close() }
    }

    @Test
    fun tokenNumbersAreShownInFull() {
        signIn()
        val label = "tokens-${if (longest) "longest" else "usual"}-${if (dark) "dark" else "light"}"
        open(AingRoute.Rankings(RankingsBoard.TOKENS))
        compose.waitUntil(20_000) { shows("한결") && shows("새벽") }
        settle()
        assertTrue("총합이 전체 숫자로 서지 않았다", shows(if (longest) "999,999,999,999" else "42,500,000,000"))
        shot("$label-rankings")
        assertTrue("줄인 숫자가 남았다", !shows("억"))
        app!!.requests.trySend(RouteRequest(AingRoute.Me, accept = false))
        compose.waitUntil(20_000) { compose.onAllNodes(hasScrollAction()).fetchSemanticsNodes().isNotEmpty() }
        settle()
        compose.onAllNodes(hasScrollAction())[0].performScrollToNode(hasText(MeAILimitsText.aiTokenRecentTitle, substring = true))
        settle()
        // 탭 막대에 가리지 않게 카드를 위로 올린다.
        compose.onAllNodes(hasScrollAction())[0].performTouchInput { swipeUp(startY = height * 0.7f, endY = height * 0.35f, durationMillis = 600) }
        settle()
        shot("$label-me")
        assertTrue("내 화면 숫자가 전체 숫자로 서지 않았다", shows(if (longest) "999,999,999,999 토큰" else "1,234,567,890 토큰"))
    }

    // ---------------------------------------------------------------- 조립

    private val routes: (StubCall) -> Pair<Int, String>? = { call ->
        when {
            call.rpc == ServerModeFixtures.APP_BOOTSTRAP -> 200 to ServerModeFixtures.appBootstrapGroup
            call.rpc == ServerModeFixtures.TEAM_MINE -> 200 to ServerModeFixtures.teamMineGroup
            call.rpc == "token_usage_board" -> 200 to listOf(
                tokenRow(StubPeople.HANGYEOL, "한결", 40_000_000_000, 2_500_000_000, 1_200_000_000, "seoul"),
                tokenRow(StubPeople.ME, "새벽", 20_000_000_000, 2_500_000, 60_000_000, "seoul"),
                tokenRow(StubPeople.SORA, "소라", 0, 1_300_000_000, 0, "busan"),
            ).joinToString(",", "[", "]")
            call.rpc == "app_user_characters" -> 200 to
                """[{"user_id":"${StubPeople.HANGYEOL}","character":"shiba"},{"user_id":"${StubPeople.SORA}","character":"jellyfish"},{"user_id":"${StubPeople.ME}","character":"fox"}]"""
            call.path.endsWith("/token_usage_device_daily") -> 200 to
                if (longest) "[${daily("2026-09-17", MAX)}]" else "[${daily("2026-09-17", 1_234_567_890)},${daily("2026-09-16", 980_000_000)},${daily("2026-09-10", 17_400_000_000)}]"
            call.path == "/rest/v1/profiles" -> 200 to PROFILE
            else -> demo(call)
        }
    }

    /**
     * 내 화면의 나머지 칸은 데모 자료로 채운다(-e fixtures <앱이 읽는 폴더> — 저장소 Sources/CheckMobileKit/Demo/Fixtures/me 의 파일을 부르는 쪽이 붓는다).
     * 없으면 표 읽기는 빈 목록(기록 0건)으로 답해 토큰 숫자만 선다.
     */
    private fun demo(call: StubCall): Pair<Int, String>? {
        if (call.method != "GET" && call.rpc == null) return null
        val name = call.rpc?.let { "rpc.$it.json" } ?: "rest.${call.path.substringAfterLast('/')}.get.json"
        val file = args.getString("fixtures")?.let { File(it, name) }?.takeIf { it.isFile }
        if (file != null) return 200 to file.readText()
        return if (call.path in setOf("/rest/v1/work_sessions", "/rest/v1/ai_limits", "/rest/v1/ai_limits_prefs", "/rest/v1/work_statuses")) 200 to "[]" else null
    }

    private fun daily(day: String, total: Long) = """{"day":"$day","device_id":"d-1","claude_total":$total,"codex_total":0}"""

    private fun tokenRow(id: String, name: String, claude: Long, codex: Long, today: Long, center: String): String {
        fun v(x: Long) = if (longest) MAX else x
        return """{"user_id":"$id","display_name":"$name","avatar_url":null,"claude_input":${v(claude)},"claude_output":0,"claude_cache_read":0,""" +
            """"claude_cache_creation":0,"codex_input":${v(codex)},"codex_output":0,"total":${v(claude + codex)},"today_total":${v(today)},""" +
            """"today_date":"2026-09-17","codex_cache_read":0,"codex_account_month":null,"codex_effective":${v(codex)},"center":"$center"}"""
    }

    private fun signIn(): AssembledStubApp {
        val a = AssembledStubApp(instrumentation.targetContext.filesDir, duelsEnabled = false, extra = routes)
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
        return a
    }

    private fun open(route: AingRoute) {
        app!!.requests.trySend(RouteRequest(route, accept = false))
    }

    private fun shows(text: String) = compose.onAllNodesWithText(text, substring = true, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()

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

    private companion object {
        const val MAX = 999_999_999_999L
        const val PROFILE = """[{"display_name":"새벽","avatar_url":null,"center":"seoul","character":"fox","status_message":null,"token_usage_collect":true,""" +
            """"token_usage_public":true,"minigame_public":true,"focus_mode":false,"display_name_changed_at":null}]"""
    }
}
