// 계약: .claude/group-game-limit-1207/CONTRACT-GGL.md §3 · §4 · §6 · §7 · 인계 §4(기기 몫)
// 〔판 14 · 그룹 게임 잠그기〕 스위치(features.team_game_blocks)를 켠 기기 스텁 서버(소켓 0 · 운영 호출 없음)에 조립 셸(앱과 같은 길)을 잇고
// 그룹장이 체스 · 테트리스 · 플래피를 막은 그룹 '새벽반'의 그룹장으로 화면을 돈다. 찍은 PNG 는 앱 외부 파일 폴더 evidence/.
//  ① 게임 탭(새 게임 고르기): 체스 · 1:1 테트리스 · 플래피 칸 = 잠김 딱지 · 누르면 까닭 토스트(들어가지 않음)   ② 오목 로비: 그 게임을 못 하는 사람 = 흐리게 '이 게임 못 함'
//  ③ 미션: 막힌 일일 미션 = 자물쇠 + 까닭 · [받기] 없음   ④ 그룹 설정 '막은 게임'(그룹장)   ⑤ 들기 전 한 줄: 보낸 요청 · 공개 그룹 찾기 · 초대 코드 미리보기
package com.yehsung.aingcheck.android.shell

import android.graphics.Bitmap
import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.yehsung.aingcheck.android.app.AssembledStubApp
import com.yehsung.aingcheck.android.routing.AingRoute
import com.yehsung.aingcheck.android.routing.RouteRequest
import com.yehsung.aingcheck.android.screens.messages.StubCall
import com.yehsung.aingcheck.android.screens.now.NowTags
import com.yehsung.aingcheck.core.rules.groupgames.GameBlockText
import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.ui.games.minigame.hub.GamesHubText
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
class GroupGameBlocksDeviceTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()
    private var app: AssembledStubApp? = null

    @After
    fun tearDown() {
        instrumentation.runOnMainSync { app?.close() }
    }

    @Test
    fun leaderOfABlockingGroupSeesLocksEverywhereLight() = walk(dark = false, prefix = "ggl")

    /** 대표 상시 규칙 #r_HxsSbcUerv2o — 어두운 모드도 같은 구성(색 · 질감만 다름). 게임 탭 · 설정 칸만 찍는다. */
    @Test
    fun sameLayoutInDark() {
        signIn(dark = true)
        open(AingRoute.Games)
        waitFor(PhoneGamesHubTags.tile("chess"))
        settle()
        shot("ggl-dark-1-games-tab")
        openSettingsCard()
        shot("ggl-dark-2-settings")
    }

    private fun walk(dark: Boolean, prefix: String) {
        val a = signIn(dark)

        // ① 게임 탭(새 디자인 게임 고르기) — 막은 칸(체스 · 1:1 테트리스 · 플래피) = 잠김 딱지 · 흐림, 누르면 들어가지 않고 아래 토스트에 까닭 한 줄.
        open(AingRoute.Games)
        val chess = PhoneGamesHubTags.tile("chess")
        waitFor(chess)
        settle()
        assertEquals("체스 칸: 잠김", GamesHubText.locked, state(chess))
        assertEquals("1:1 테트리스 칸: 잠김", GamesHubText.locked, state(PhoneGamesHubTags.tile("tetris.duel")))
        assertEquals("플래피 칸: 잠김", GamesHubText.locked, state(PhoneGamesHubTags.tile(MiniGameKind.flappy.rawValue)))
        assertEquals("오목은 그대로", null, state(PhoneGamesHubTags.tile("gomoku")))
        shot("$prefix-1-games-tab")
        assertFalse("누르기 전부터 까닭 토스트", hasText(REASON))
        compose.onNodeWithTag(chess).performClick()
        compose.waitUntil(10_000) { hasText(REASON) }
        assertTrue("막힌 체스 칸이 게임 고르기를 떠났다", exists(chess))
        shot("$prefix-2-games-tab-refused")

        // ② 오목 로비 — 오목을 못 하는 사람은 흐리게 '이 게임 못 함'(목록에서 빼지 않는다 · 맨 뒤).
        open(AingRoute.GomokuLobby)
        compose.waitUntil(20_000) { hasText(GameBlockText.lobbyUserBlocked) }
        settle()
        shot("$prefix-4-gomoku-lobby")

        // ③ 미션 — 막힌 일일 미션(체스 · 테트리스) = 자물쇠 + 까닭, [받기] 없음.
        open(AingRoute.Me)
        compose.waitUntil(20_000) { hasText("미션") }
        settle()
        compose.onAllNodesWithText("미션", useUnmergedTree = true)[0].performClick()
        compose.waitUntil(20_000) { hasText(REASON) }
        settle()
        compose.onAllNodesWithText(REASON, useUnmergedTree = true)[0].performScrollTo()
        settle()
        shot("$prefix-5-missions")

        // ④ 그룹 설정 '막은 게임' — 그룹장이 고른 셋이 켜져 있다.
        openSettingsCard()
        shot("$prefix-6-settings")

        // ⑤ 들기 전 한 줄 — 보낸 요청 · 공개 그룹 찾기 · 초대 코드 미리보기.
        open(AingRoute.Groups)
        waitFor(GroupTags.gameBlocks(PENDING_TEAM))
        compose.onNodeWithTag(GroupTags.gameBlocks(PENDING_TEAM)).performScrollTo()
        settle()
        shot("$prefix-7-groups-pending")
        compose.onNodeWithTag(GroupTags.FIND).performScrollTo().performClick()
        waitFor(GroupTags.gameBlocks(PUBLIC_TEAM))
        settle()
        shot("$prefix-8-discover")
        open(AingRoute.GroupInvite("ABCD1234"))
        waitFor(GroupTags.JOIN_GAME_BLOCKS)
        settle()
        shot("$prefix-9-invite-preview")
        assertTrue("미리보기를 물었다", a.server.rpcCalls("team_preview").isNotEmpty())
        assertEquals("앱이 막힌 셋을 고쳐 쓰지 않았다(설정은 보기만)", 0, a.server.rpcCalls("team_update").size)
    }

    private fun openSettingsCard() {
        open(AingRoute.Group(TEAM))
        waitFor(GroupManageTags.GEAR)
        settle()
        compose.onNodeWithTag(GroupManageTags.GEAR).performClick()
        waitFor(GroupManageTags.SETTINGS)
        waitFor(GroupGameBlockTags.CARD)
        compose.onNodeWithTag(GroupGameBlockTags.row("chess"), useUnmergedTree = true).performScrollTo()
        settle()
    }

    // ---------------------------------------------------------------- 조립

    private val routes: (StubCall) -> Pair<Int, String>? = { call ->
        when (call.rpc) {
            ServerModeFixtures.APP_BOOTSTRAP -> 200 to BOOT_ON
            ServerModeFixtures.TEAM_MINE -> 200 to TEAM_MINE
            "achievements_status" -> 200 to ACHIEVEMENTS
            "gomoku_lobby" -> 200 to GOMOKU_LOBBY
            "gomoku_inbox" -> 200 to """{"status":"ok","incoming":[],"outgoing":null,"active_match_id":null,"ruby_balance":100,"server_now_ms":1789547570667}"""
            "team_public_list" -> 200 to PUBLIC_LIST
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

    /** 칸의 상태 글(잠김) — 없으면 null. */
    private fun state(tag: String): String? = compose.onNodeWithTag(tag, useUnmergedTree = true).fetchSemanticsNode().config.getOrNull(SemanticsProperties.StateDescription)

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
        const val PENDING_TEAM = "d9999999-9999-4999-8999-999999999999"
        const val PUBLIC_TEAM = "d8888888-8888-4888-8888-888888888888"
        const val REASON = "새벽반 그룹이 막아 둔 게임이에요"

        val BOOT_ON = ServerModeFixtures.appBootstrapGroup.replace("\"features\":{", "\"features\":{\"team_game_blocks\":true,")

        val TEAM_MINE =
            """{"status":"ok","mode":"group","teams":[{"team_id":"$TEAM","name":"새벽반","role":"owner","visibility":"public","join_policy":"open",""" +
                """"admin_managed":false,"member_count":4,"member_cap":50,"weekly_goal_hours":40,"joined_at":"2026-09-01T03:00:00+00:00",""" +
                """"prefs":{"show_work":true,"notify_muted":false,"chat_muted":false,"celebrate":true},"invite":null,"pending_requests":0,"chat_unread":0,""" +
                """"invite_by_members":false,"game_blocks":["flappy","tetris","chess"]}],""" +
                """"requests_out":[{"request_id":"r-1","team_id":"$PENDING_TEAM","name":"점심 산책","created_at":"2026-09-16T01:00:00+00:00","game_blocks":["gomoku","mahjong"]}],""" +
                """"blocked_games":[""" + listOf("flappy", "tetris", "chess").joinToString(",") { """{"key":"$it","team_ids":["$TEAM"],"team_names":["새벽반"]}""" } + "]}"

        private fun daily(key: String, game: String, title: String, sort: Int, achieved: Boolean, claimed: Boolean, blocked: Boolean) =
            """{"key":"$key","game":"$game","title":"$title","detail":"","reward":5,"target":1,"progress":${if (achieved) 1 else 0},""" +
                """"achieved":$achieved,"claimed":$claimed,"claimed_at_ms":null,"sort":$sort,"blocked":$blocked}"""

        val ACHIEVEMENTS =
            """{"launch_at_ms":1795380650480,"missions":[""" +
                """{"key":"phone_login","series":"phone_login","tier":1,"title":"폰 앱에서 로그인하기","detail":"","reward":50,"target":1,"progress":1,"achieved":true,"claimed":true,"sort":10}""" +
                """],"claimable_count":0,"claimable_ruby":0,"ruby_balance":30,"streak_days":0,"character_missions":[],"event_missions":[],""" +
                """"daily":{"kst_day":"2026-09-17","reset_at_ms":1789657200000,"claimable_count":1,"claimable_ruby":5,"missions":[""" + listOf(
                    daily("daily_timing_bar", "timing_bar", "타이밍 바 한 판 하기", 10, achieved = true, claimed = false, blocked = false),
                    daily("daily_flappy", "flappy", "플래피 아잉 한 판 하기", 20, achieved = true, claimed = false, blocked = true),
                    daily("daily_tetris", "tetris", "테트리스 한 판 하기", 30, achieved = false, claimed = false, blocked = true),
                    daily("daily_gomoku", "gomoku", "1:1 오목 한 판 두기", 40, achieved = false, claimed = false, blocked = false),
                    daily("daily_chess", "chess", "1:1 체스 한 판 두기", 50, achieved = false, claimed = false, blocked = true),
                ).joinToString(",") + "]}}"

        private fun user(id: String, name: String, character: String, blocked: Boolean) =
            """{"user_id":"$id","display_name":"$name","avatar_url":null,"character":"$character","is_working":true,"capable":true,"in_match":false,"game_blocked":$blocked}"""

        val GOMOKU_LOBBY =
            """{"status":"ok","me":{"wins":2,"draws":0,"losses":1,"ruby_balance":100,"active_match_id":null,"outgoing_match_id":null},"users":[""" + listOf(
                user("a1111111-1111-4111-8111-111111111111", "새벽코더", "aing", blocked = true),
                user("a2222222-2222-4222-8222-222222222222", "새싹", "fox", blocked = false),
                user("a3333333-3333-4333-8333-333333333333", "점심러", "jellyfish", blocked = false),
            ).joinToString(",") + """],"stakes":[3,5,10],"matches":[],"ruby_balance":100,"turn_seconds":30,"server_now_ms":1789547570667,""" +
                """"invite_ttl_seconds":60,"turn_grace_seconds":2,"auto_abandon_streak":3}"""

        val PUBLIC_LIST =
            """{"status":"ok","items":[""" +
                """{"team_id":"$PUBLIC_TEAM","name":"주말 개발 모임","member_count":12,"join_policy":"open","weekly_goal_hours":20,"created_at":"2026-09-01T00:00:00+00:00","game_blocks":["tetris","gomoku","chess","rummy"]},""" +
                """{"team_id":"d7777777-7777-4777-8777-777777777777","name":"코딩 스터디","member_count":5,"join_policy":"approval","weekly_goal_hours":30,"created_at":"2026-09-02T00:00:00+00:00"}""" +
                """],"next":null}"""

        val PREVIEW =
            """{"status":"ok","team":{"name":"점심 산책","member_count":5,"weekly_goal_hours":20,"join_policy":"approval","visibility":"public","game_blocks":["all"]}}"""
    }
}
