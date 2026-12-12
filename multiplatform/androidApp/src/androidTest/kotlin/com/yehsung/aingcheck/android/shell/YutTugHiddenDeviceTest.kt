// 원본: 없음 — 12-11 윷놀이 · 줄다리기 내림(대표 "이거 게임 빨리 내려 일단. 다시 개선해서 내야하니까." · 총괄 #iamceo_Py7110vHpr0aQ4J4p4ueQQ).
// 숨김 자리 목록: .claude/mobile-design-1207/handoff/android-yut-tug-hidden-1211.md
// 에뮬레이터 증거: 조립 셸(앱과 같은 구성 — AndroidAppConfig)에 기기 스텁 서버(소켓 0 · 운영 호출 없음)를 잇고, 서버가 두 게임을 아직 말하는 상태
// (일일 미션 두 줄 · 그룹이 두 게임을 막아 둠 · 초대 미리보기에 두 키)에서 화면을 돈다. 어디에도 '윷놀이' · '줄다리기' 가 없어야 한다.
//  ① 게임 탭 · '1:1 대결' 전체 목록(끝까지 훑음)  ② 미션  ③ 그룹 설정 '게임 잠그기'(그룹장)  ④ 초대 코드 미리보기 한 줄. 밝은 · 어두운 두 벌(구성 같음).
// 〔12-12 새 게임 셋 내림 · 대표 #d_gyqkKyZxfxXW〕 언덕 드라이브(혼자 · 1:1) · 박치기 축구 · 아잉 탱크도 같은 길에서 잰다 — 서버가 세 게임의 미션 줄 ·
// 막아 둔 값 · 미리보기 키를 말해도 칸 · 줄 · 이름이 없고, '혼자' 전체 목록도 끝까지 훑는다. 숨김 자리: .claude/games-fb-1212/phone-hide/HANDOFF-android-1212.md
package com.yehsung.aingcheck.android.shell

import android.graphics.Bitmap
import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.performTextInput
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.yehsung.aingcheck.android.app.AssembledStubApp
import com.yehsung.aingcheck.android.routing.AingRoute
import com.yehsung.aingcheck.android.routing.RouteRequest
import com.yehsung.aingcheck.android.screens.messages.StubCall
import com.yehsung.aingcheck.android.screens.now.NowTags
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.ui.games.minigame.hub.GamesHubGroup
import com.yehsung.aingcheck.ui.games.minigame.hub.PhoneGamesHubTags
import com.yehsung.aingcheck.ui.screens.groups.GroupGameBlockTags
import com.yehsung.aingcheck.ui.screens.groups.GroupManageTags
import com.yehsung.aingcheck.ui.screens.groups.GroupTags
import com.yehsung.aingcheck.ui.screens.session.SessionTags
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenTicking
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.flow.receiveAsFlow
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

@RunWith(AndroidJUnit4::class)
class YutTugHiddenDeviceTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()
    private var app: AssembledStubApp? = null

    @After
    fun tearDown() {
        instrumentation.runOnMainSync { app?.close() }
    }

    @Test fun hiddenEverywhereLight() = walk(dark = false)

    /** 대표 상시 규칙 #r_HxsSbcUerv2o — 어두운 모드도 같은 구성. */
    @Test fun hiddenEverywhereDark() = walk(dark = true)

    private fun walk(dark: Boolean) {
        val prefix = if (dark) "yt-dark" else "yt-light"
        val a = signIn(dark)
        assertTrue("앱 구성에 윷놀이 스토어가 있다", a.phone.games.yut == null)
        assertTrue("앱 구성에 줄다리기 스토어가 있다", a.phone.games.tug == null)
        assertTrue("앱 구성에 1:1 언덕 스토어가 있다", a.phone.games.hillDuel == null)
        assertTrue("앱 구성에 박치기 축구 1:1 스토어가 있다", a.phone.games.bumpSoccer == null)

        // ① 게임 탭 — 칸이 없다. '1:1 대결' 전체 목록을 끝까지 훑어도 없다(기준선: 오목 · 마작 칸은 찾아진다).
        open(AingRoute.Games)
        waitFor(PhoneGamesHubTags.tile("chess"))
        settle()
        assertGone()
        shot("$prefix-1-games-tab")
        // 머리는 clearAndSetSemantics 로 누름을 접근성 동작으로 건다 — 그 동작(탭과 같은 onClick)을 부른다(합성 터치는 이 에뮬레이터에서 거부됨).
        compose.onNodeWithTag(PhoneGamesHubTags.group(GamesHubGroup.duel), useUnmergedTree = true).performSemanticsAction(SemanticsActions.OnClick)
        waitFor(PhoneGamesHubTags.GRID)
        settle()
        shot("$prefix-2-duel-list")
        val grid = compose.onNodeWithTag(PhoneGamesHubTags.GRID)
        grid.performScrollToNode(hasTestTag(PhoneGamesHubTags.tile("gomoku")))
        for (id in listOf("yut", "tug", "hill.duel", "bump_soccer")) {
            assertTrue("1:1 목록에 $id 칸이 있다", runCatching { grid.performScrollToNode(hasTestTag(PhoneGamesHubTags.tile(id))) }.isFailure)
        }
        assertGone()
        // '혼자' 전체 목록 — 언덕 드라이브 · 탱크 칸이 없다(기준선: 길건너 칸은 찾아진다).
        open(AingRoute.Games)
        waitFor(PhoneGamesHubTags.tile("chess"))
        settle()
        compose.onNodeWithTag(PhoneGamesHubTags.group(GamesHubGroup.solo), useUnmergedTree = true).performSemanticsAction(SemanticsActions.OnClick)
        waitFor(PhoneGamesHubTags.GRID)
        settle()
        shot("$prefix-2b-solo-list")
        val solo = compose.onNodeWithTag(PhoneGamesHubTags.GRID)
        solo.performScrollToNode(hasTestTag(PhoneGamesHubTags.tile("crossy")))
        for (id in listOf("hill", "tank")) {
            assertTrue("혼자 목록에 $id 칸이 있다", runCatching { solo.performScrollToNode(hasTestTag(PhoneGamesHubTags.tile(id))) }.isFailure)
        }
        assertGone()

        // ② 미션 — 서버가 윷 · 줄다리기 미션 줄을 보내도 줄이 없다.
        open(AingRoute.Me)
        compose.waitUntil(20_000) { hasText("미션") }
        settle()
        compose.onAllNodesWithText("미션", useUnmergedTree = true)[0].performClick()
        compose.waitUntil(20_000) { hasText("1:1 오목 한 판 두기") }
        compose.onAllNodesWithText("1:1 오목 한 판 두기", useUnmergedTree = true)[0].performScrollTo()
        settle()
        assertGone()
        shot("$prefix-3-missions")

        // ③ 그룹 설정 '게임 잠그기'(그룹장) — 두 줄이 없다(그룹이 이미 막아 둔 값은 서버에 그대로).
        open(AingRoute.Group(TEAM))
        waitFor(GroupManageTags.GEAR)
        settle()
        compose.onNodeWithTag(GroupManageTags.GEAR).performClick()
        waitFor(GroupGameBlockTags.CARD)
        compose.onNodeWithTag(GroupGameBlockTags.SAVE, useUnmergedTree = true).performScrollTo()
        settle()
        for (key in listOf("yut", "tug", "hill", "bump_soccer")) assertFalse("잠그기 목록에 $key 줄", exists(GroupGameBlockTags.row(key)))
        assertTrue("다른 게임 줄은 그대로(체스)", exists(GroupGameBlockTags.row("chess")))
        assertGone()
        shot("$prefix-4-settings")

        // ④ 초대 코드 미리보기 — 내린 게임들과 체스를 막은 그룹 = 체스만 말한다(GGL v2 글 "체스는 이 그룹 사람끼리 할 수 없어요").
        open(AingRoute.GroupInvite("ABCD1234"))
        waitFor(GroupTags.JOIN_GAME_BLOCKS)
        settle()
        assertTrue("미리보기 한 줄이 체스만 말한다", hasText("체스는 이 그룹 사람끼리 할 수 없어요"))
        assertGone()
        shot("$prefix-5-invite-preview")
        assertEquals("앱이 막아 둔 값을 고쳐 쓰지 않았다", 0, a.server.rpcCalls("team_update").size)
    }

    private fun assertGone() {
        for (word in listOf("윷놀이", "줄다리기", "언덕 드라이브", "박치기 축구", "아잉 탱크")) assertFalse("화면에 '$word'", hasText(word))
        for (id in listOf("yut", "tug", "hill", "hill.duel", "bump_soccer", "tank")) assertFalse("$id 칸", exists(PhoneGamesHubTags.tile(id)))
    }

    // ---------------------------------------------------------------- 조립

    private val routes: (StubCall) -> Pair<Int, String>? = { call ->
        when (call.rpc) {
            ServerModeFixtures.APP_BOOTSTRAP -> 200 to BOOT_ON
            ServerModeFixtures.TEAM_MINE -> 200 to TEAM_MINE
            "achievements_status" -> 200 to ACHIEVEMENTS
            "team_preview" -> 200 to PREVIEW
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

    private fun hasText(text: String) = compose.onAllNodesWithText(text, substring = true, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()

    private fun waitFor(tag: String) = compose.waitUntil(20_000) { compose.onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty() }

    private fun exists(tag: String) = compose.onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()

    private fun shot(name: String) {
        compose.waitForIdle()
        Thread.sleep(400)
        val bitmap = requireNotNull(instrumentation.uiAutomation.takeScreenshot()) { "화면을 찍지 못했다" }
        val dir = File(instrumentation.targetContext.getExternalFilesDir(null), "evidence").apply { mkdirs() }
        val file = File(dir, "$name.png")
        file.outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
        println("AINGCHECK-EVIDENCE ${file.path}")
        assertTrue(file.length() > 0)
    }

    private companion object {
        const val TEAM = "team-1"

        val BOOT_ON = ServerModeFixtures.appBootstrapGroup.replace("\"features\":{", "\"features\":{\"team_game_blocks\":true,")

        /** 그룹장 · 그룹이 윷놀이 · 줄다리기 · 체스를 막아 둠(내리기 전에 저장된 값). */
        val TEAM_MINE =
            """{"status":"ok","mode":"group","teams":[{"team_id":"$TEAM","name":"새벽반","role":"owner","visibility":"public","join_policy":"open",""" +
                """"admin_managed":false,"member_count":4,"member_cap":50,"weekly_goal_hours":40,"joined_at":"2026-09-01T03:00:00+00:00",""" +
                """"prefs":{"show_work":true,"notify_muted":false,"chat_muted":false,"celebrate":true},"invite":null,"pending_requests":0,"chat_unread":0,""" +
                """"invite_by_members":false,"game_blocks":["yut","tug","chess","hill","bump_soccer"]}],"requests_out":[],""" +
                """"blocked_games":[""" + listOf("yut", "tug", "chess", "hill", "bump_soccer").joinToString(",") { """{"key":"$it","team_ids":["$TEAM"],"team_names":["새벽반"]}""" } + "]}"

        private fun daily(key: String, game: String, title: String, sort: Int) =
            """{"key":"$key","game":"$game","title":"$title","detail":"","reward":5,"target":1,"progress":0,""" +
                """"achieved":false,"claimed":false,"claimed_at_ms":null,"sort":$sort,"blocked":false}"""

        /** 서버가 아직 윷 · 줄다리기 미션 줄을 보내는 낡은 응답. */
        val ACHIEVEMENTS =
            """{"launch_at_ms":1795380650480,"missions":[""" +
                """{"key":"phone_login","series":"phone_login","tier":1,"title":"폰 앱에서 로그인하기","detail":"","reward":50,"target":1,"progress":1,"achieved":true,"claimed":true,"sort":10}""" +
                """],"claimable_count":0,"claimable_ruby":0,"ruby_balance":30,"streak_days":0,"character_missions":[],"event_missions":[],""" +
                """"daily":{"kst_day":"2026-09-17","reset_at_ms":1789657200000,"claimable_count":0,"claimable_ruby":0,"missions":[""" + listOf(
                    daily("daily_timing_bar", "timing_bar", "타이밍 바 한 판 하기", 10),
                    daily("daily_gomoku", "gomoku", "1:1 오목 한 판 두기", 40),
                    daily("daily_yut", "yut", "아잉 윷놀이 한 판 하기", 200),
                    daily("daily_tug", "tug", "아잉 줄다리기 한 판 하기", 210),
                    daily("daily_hill", "hill", "언덕 드라이브 한 판 하기", 36),
                    daily("daily_tank", "tank", "아잉 탱크 한 판 하기", 38),
                    daily("daily_bump_soccer", "bump_soccer", "박치기 축구 한 판 하기", 39),
                ).joinToString(",") + "]}}"

        val PREVIEW =
            """{"status":"ok","team":{"name":"점심 산책","member_count":5,"weekly_goal_hours":20,"join_policy":"approval","visibility":"public","game_blocks":["yut","tug","chess","hill","bump_soccer"]}}"""
    }
}
