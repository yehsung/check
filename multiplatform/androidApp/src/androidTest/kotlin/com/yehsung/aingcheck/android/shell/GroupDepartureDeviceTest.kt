// 계약: server-contract.md §3-2 team_mine · §5-1 team 본문 · 인계 .claude/phone-1024/HANDOFF-B43-B49-core-to-mac-1206.md §2
// 〔판 14 · B43 · #d_oyD6razea9xz〕 기기 스텁 서버(소켓 0 · 운영 호출 없음)에 조립 셸을 잇고, 두 그룹(새벽반 · 주말 스터디)의 그룹원으로 들어가
// 게임 탭 · 나 탭에 있는 동안 '주말 스터디'에서 내보내지거나 그 그룹이 해산되면 탭 막대 위에 한 줄이 뜨는지 찍는다(4초 뒤 스스로 닫힘 · 눌러 닫힘).
// 실시간 본문은 전송자가 넘기는 자리(GroupsStore.noteTeamChange)로, 다시 읽기는 초인종 자리(handleTeamSignal)로 넣는다.
package com.yehsung.aingcheck.android.shell

import android.graphics.Bitmap
import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.yehsung.aingcheck.android.app.AssembledStubApp
import com.yehsung.aingcheck.android.routing.AingRoute
import com.yehsung.aingcheck.android.routing.RouteRequest
import com.yehsung.aingcheck.android.screens.messages.StubCall
import com.yehsung.aingcheck.android.screens.now.NowTags
import com.yehsung.aingcheck.core.net.realtime.TeamChangeSignal
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.ui.games.minigame.hub.PhoneGamesHubTags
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
class GroupDepartureDeviceTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()
    private var app: AssembledStubApp? = null

    @Volatile private var withWeekend = true

    @After
    fun tearDown() {
        instrumentation.runOnMainSync { app?.close() }
    }

    @Test
    fun kickedOnTheGamesTabAndDisbandedOnTheMeTabLight() {
        val a = signIn(dark = false)
        open(AingRoute.Games)
        waitFor(PhoneGamesHubTags.tile("chess"))
        settle()
        depart(a, TeamChangeSignal.kicked)
        compose.waitUntil(10_000) { hasText(KICKED) }
        settle()
        shot("b43-1-kicked-games-tab")
        // 4초 뒤 스스로 닫힌다.
        compose.waitUntil(8_000) { !hasText(KICKED) }

        // 다시 들었다가 해산 — 나 탭에서.
        rejoin(a)
        open(AingRoute.Me)
        settle()
        depart(a, TeamChangeSignal.disbanded)
        compose.waitUntil(10_000) { hasText(DISBANDED) }
        settle()
        shot("b43-2-disbanded-me-tab")
        // 누르면 바로 닫힌다.
        compose.onNodeWithTag(GroupDepartureNoticeMetrics.TAG).performClick()
        compose.waitUntil(3_000) { !hasText(DISBANDED) }
    }

    /** 대표 상시 규칙 #r_HxsSbcUerv2o — 어두운 모드도 같은 자리 · 같은 글(같은 검은 알약). */
    @Test
    fun sameLayoutInDark() {
        val a = signIn(dark = true)
        open(AingRoute.Games)
        waitFor(PhoneGamesHubTags.tile("chess"))
        settle()
        depart(a, TeamChangeSignal.kicked)
        compose.waitUntil(10_000) { hasText(KICKED) }
        settle()
        shot("b43-dark-1-kicked-games-tab")
    }

    /** 실시간 본문(내 일 · 해산)을 적고, 목록에서 '주말 스터디'를 뺀 뒤 초인종처럼 다시 읽힌다. */
    private fun depart(a: AssembledStubApp, change: String) {
        instrumentation.runOnMainSync {
            val me = if (change == TeamChangeSignal.disbanded) null else a.phone.session.userID
            a.phone.groups.noteTeamChange(TeamChangeSignal(WEEKEND, change, me))
            withWeekend = false
            a.phone.groups.handleTeamSignal()
        }
    }

    private fun rejoin(a: AssembledStubApp) {
        instrumentation.runOnMainSync {
            withWeekend = true
            a.phone.groups.handleTeamSignal()
        }
        compose.waitUntil(10_000) { a.phone.groups.groups.any { it.teamId == WEEKEND } }
    }

    // ---------------------------------------------------------------- 조립

    private val routes: (StubCall) -> Pair<Int, String>? = { call ->
        when (call.rpc) {
            ServerModeFixtures.TEAM_MINE -> 200 to teamMine(withWeekend)
            else -> null
        }
    }

    private fun signIn(dark: Boolean): AssembledStubApp {
        val a = AssembledStubApp(instrumentation.targetContext.filesDir, duelsEnabled = true, extra = routes)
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
        compose.waitUntil(10_000) { a.phone.groups.groups.size == 2 }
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

    private fun hasText(text: String) = compose.onAllNodesWithText(text, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()

    private fun waitFor(tag: String) = compose.waitUntil(20_000) { compose.onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty() }

    private fun shot(name: String) {
        compose.waitForIdle()
        val bitmap = requireNotNull(instrumentation.uiAutomation.takeScreenshot()) { "화면을 찍지 못했다" }
        val dir = File(instrumentation.targetContext.getExternalFilesDir(null), "evidence").apply { mkdirs() }
        val file = File(dir, "$name.png")
        file.outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
        println("AINGCHECK-EVIDENCE ${file.path}")
        assertTrue(file.length() > 0)
    }

    private companion object {
        const val DAWN = "team-1"
        const val WEEKEND = "d5555555-5555-4555-8555-555555555555"
        const val KICKED = "‘주말 스터디’ 그룹에서 나가게 됐어요"
        const val DISBANDED = "‘주말 스터디’ 그룹이 해산됐어요"

        private fun row(id: String, name: String) =
            """{"team_id":"$id","name":"$name","role":"member","visibility":"public","join_policy":"open",""" +
                """"admin_managed":false,"member_count":4,"member_cap":50,"weekly_goal_hours":40,"joined_at":"2026-09-01T03:00:00+00:00",""" +
                """"prefs":{"show_work":true,"notify_muted":false,"chat_muted":false,"celebrate":true},"invite":null,"pending_requests":0,"chat_unread":0,""" +
                """"invite_by_members":false}"""

        fun teamMine(withWeekend: Boolean): String {
            val rows = listOfNotNull(row(DAWN, "새벽반"), if (withWeekend) row(WEEKEND, "주말 스터디") else null)
            return """{"status":"ok","mode":"group","teams":[${rows.joinToString(",")}],"requests_out":[]}"""
        }
    }
}
