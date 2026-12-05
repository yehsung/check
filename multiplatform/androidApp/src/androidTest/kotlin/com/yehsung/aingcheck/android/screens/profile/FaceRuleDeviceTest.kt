// 〔판 13 · 12-06 얼굴 규칙〕 대표 결재 #d_ZyQZSTg31DEm "목록·대화는 누구든 사진, 크게 보이는 무대는 캐릭터" — 기기 확인(에뮬레이터, 창 없이 띄운 것).
//  ① [순위] 토큰 판: 내 줄도 남의 줄과 같은 얼굴(사진 → 착용 캐릭터 → 이니셜) — 근무 링 · 표정 없음, '나' 표시 · 강조 칠은 그대로.
//  ② 체스 로봇 판: 내 카드도 착용 캐릭터(옛 판은 말 색 점), 로봇은 '상대 캐릭터'로 읽힌다.
//  ③ 프로필 고치기: 사진 · 캐릭터가 어디에 나오는지 새 문구(아이폰 인계와 같은 글자).
// 조립 셸(AingShell → NavGraph — 앱과 같은 길)을 기기 스텁 서버(소켓 0 · 운영 호출 없음)에 잇는다. 찍은 PNG 는 앱 외부 파일 폴더 evidence/ 에 둔다.
package com.yehsung.aingcheck.android.screens.profile

import android.graphics.Bitmap
import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasScrollAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.performTextInput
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
import com.yehsung.aingcheck.core.stores.me.MeText
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.ui.games.chess.ChessScreenTags
import com.yehsung.aingcheck.ui.screens.session.SessionTags
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenTicking
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.flow.receiveAsFlow
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

@RunWith(AndroidJUnit4::class)
class FaceRuleDeviceTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()
    private var app: AssembledStubApp? = null

    @After
    fun tearDown() {
        instrumentation.runOnMainSync { app?.close() }
    }

    @Test
    fun rankingsMyRowIsTheSameFaceAsEveryoneElse() {
        val a = signIn()
        open(AingRoute.Rankings(RankingsBoard.TOKENS))
        compose.waitUntil(20_000) { shows("한결") && shows("새벽") }
        settle()
        assertTrue("토큰 판을 물었다", a.server.rpcCalls("token_usage_board").isNotEmpty())
        shot("face-1-rankings-tokens")
    }

    @Test
    fun chessRobotCardsAreBothCharacters() {
        signIn()
        open(AingRoute.ChessLobby)
        waitFor(ChessScreenTags.robotEntry)
        settle()
        compose.onNodeWithTag(ChessScreenTags.robotEntry).performClick()
        waitFor("chess-robot-white")
        compose.onNodeWithTag("chess-robot-white").performClick()
        waitFor("chess-robot-board")
        settle()
        assertEquals("내 카드 하나 · 로봇 카드 하나(아래 로비는 빼고 센다)", 1 to 1, portraits("내 캐릭터") to portraits("상대 캐릭터"))
        shot("face-2-chess-robot")
    }

    @Test
    fun profileSaysWherePhotoAndCharacterAppear() {
        signIn()
        app!!.requests.trySend(RouteRequest(AingRoute.Me, accept = false))
        compose.waitUntil(20_000) { compose.onAllNodes(hasScrollAction()).fetchSemanticsNodes().isNotEmpty() }
        settle()
        compose.onAllNodes(hasScrollAction())[0].performScrollToNode(hasText("사진 · 별명", substring = true))
        compose.onNode(hasText("사진 · 별명", substring = true) and hasClickAction()).performClick()
        compose.waitUntil(20_000) { shows(MeText.avatarRoleNote) }
        settle()
        shot("face-3-profile-photo-note")
        compose.onAllNodes(hasScrollAction())[0].performScrollToNode(hasText(MeText.characterRoleTitle))
        settle()
        assertTrue(shows(MeText.characterRoleNote))
        shot("face-4-profile-character-card")
    }

    // ---------------------------------------------------------------- 조립

    /** 그룹 문이 열린 서버(운영과 같은 모드) · 토큰 판 셋(나 · 한결 · 소라 — 사진 없음) · 착용 표(한결 시바 · 소라 해파리 · 나 여우). */
    private val routes: (StubCall) -> Pair<Int, String>? = { call ->
        when (call.rpc) {
            ServerModeFixtures.APP_BOOTSTRAP -> 200 to ServerModeFixtures.appBootstrapGroup
            ServerModeFixtures.TEAM_MINE -> 200 to ServerModeFixtures.teamMineGroup
            "token_usage_board" -> 200 to listOf(
                tokenRow(StubPeople.HANGYEOL, "한결", 5_014_407_391, "seoul"),
                tokenRow(StubPeople.ME, "새벽", 2_376_382_712, "seoul"),
                tokenRow(StubPeople.SORA, "소라", 1_204_550_100, "busan"),
            ).joinToString(",", "[", "]")
            "app_user_characters" -> 200 to
                """[{"user_id":"${StubPeople.HANGYEOL}","character":"shiba"},{"user_id":"${StubPeople.SORA}","character":"jellyfish"},{"user_id":"${StubPeople.ME}","character":"fox"}]"""
            else -> null
        }
    }

    private fun tokenRow(id: String, name: String, total: Long, center: String) =
        """{"user_id":"$id","display_name":"$name","avatar_url":null,"claude_input":${total / 5},"claude_output":${total / 50},""" +
            """"claude_cache_read":${total / 2},"claude_cache_creation":${total / 20},"codex_input":0,"codex_output":0,"total":$total,""" +
            """"today_total":${total / 30},"today_date":"2026-09-17","codex_cache_read":0,"codex_account_month":null,"codex_effective":0,"center":"$center"}"""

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

    private fun portraits(who: String): Int = compose.onAllNodes(
        hasContentDescription(who, substring = true) and hasAnyAncestor(hasTestTag(ChessScreenTags.robotScreen)), useUnmergedTree = true,
    ).fetchSemanticsNodes().size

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
}
