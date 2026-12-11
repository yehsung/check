// 계약: .claude/group-game-limit-1207/CHANGE-1211-같은-그룹끼리만.md §5 · §6(v2)
// 〔판 14 · GGL v2〕 폰 조립의 사슬: app_bootstrap 스위치 → team_mine.teams[].game_blocks → 그룹 소속 스토어 → 게임 스토어 막힘 문(거절 글의 그룹 이름).
// 입구(게임 탭 · 컴퓨터 상대 · 연습 · 받은 신청)는 미리 잠그지 않는다 — 막힘은 상대와의 쌍 판정이라 서버만 안다.
package com.yehsung.aingcheck.feature.phone.app

import com.yehsung.aingcheck.core.rules.groupgames.GameBlockText
import com.yehsung.aingcheck.core.rules.renju.GomokuColor
import com.yehsung.aingcheck.core.stores.games.resolveNotice
import com.yehsung.aingcheck.core.stores.gomoku.isAIMatch
import com.yehsung.aingcheck.core.stores.gomoku.startAIMatch
import com.yehsung.aingcheck.feature.phone.PhoneHarness
import com.yehsung.aingcheck.feature.phone.Reply
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class PhoneGameBlocksWiringTest {
    /** v1 칸(blocked_games)도 함께 실어 — v2 앱이 그 칸을 읽지 않는지까지 본다. */
    private fun teamMine(keys: List<String>): String {
        val blocks = keys.joinToString(",") { "\"$it\"" }
        val rows = keys.joinToString(",") { """{"key":"$it","team_ids":["g-1"],"team_names":["막기 시험 하나"]}""" }
        return """{"status":"ok","mode":"group","teams":[{"team_id":"g-1","name":"막기 시험 하나","role":"member","game_blocks":[$blocks],"invite":null,"pending_requests":0,"chat_unread":0}],""" +
            """"requests_out":[],"blocked_games":[$rows]}"""
    }

    private fun route(switchOn: Boolean, keys: List<String> = listOf("gomoku")): (RecordedRequest) -> Reply? = { r ->
        when {
            r.rpcName == ServerModeFixtures.APP_BOOTSTRAP ->
                Reply.Json(ServerModeFixtures.appBootstrapGroup.replace("\"features\":{", "\"features\":{\"team_game_blocks\":$switchOn,"))
            r.rpcName == ServerModeFixtures.TEAM_MINE -> Reply.Json(teamMine(keys))
            r.rpcName == ServerModeFixtures.CLIENT_RELEASE -> null
            r.rpcName == "register_device_fcm" || r.rpcName == "unregister_device" -> null
            r.rpcName != null -> Reply.missingFunction
            r.method == "GET" && r.path == "/rest/v1/memberships" -> null
            r.method == "GET" -> Reply.Json("[]")
            else -> null
        }
    }

    private val named = "막기 시험 하나 그룹 사람끼리는 할 수 없는 게임이에요"

    // 없으면: 서버 거절 글에 그룹 이름이 안 붙거나(조립의 한 줄 — 막힘 문이 빠짐) · 거절 뒤 그룹 목록을 다시 읽지 않아 그사이 막은 그룹을 모른다.
    @Test
    fun switchOnNamesTheGroupInTheRefusalAndRereadsGroups() = runTest {
        val h = PhoneHarness(this, route = route(switchOn = true))
        h.serverMode = TestServerMode.group
        h.signIn()
        val hook = h.app.gomoku.gameBlockHook
        assertEquals(named, hook?.reason("gomoku"))
        assertNull(hook?.reason("chess"), "막지 않은 게임 = 이름 없음")
        val before = h.server.requests.count { it.rpcName == ServerModeFixtures.TEAM_MINE }
        assertEquals(named, hook.resolveNotice("gomoku", GameBlockText.blockedFallback))
        advanceUntilIdle()
        assertTrue(h.server.requests.count { it.rpcName == ServerModeFixtures.TEAM_MINE } > before, "거절 뒤 그룹 목록을 다시 읽는다")
        assertEquals(GameBlockText.blockedFallback, hook.resolveNotice("chess", GameBlockText.blockedFallback), "모르는 그룹 = 이름 없는 글")
    }

    // 없으면(v1 이 남으면): 그룹장이 고른 게임의 컴퓨터 상대 · 연습판이 열리지 않는다 — v2 는 혼자 · 컴퓨터 상대를 막지 않는다.
    @Test
    fun computerOpponentsAndPracticeStayOpen() = runTest {
        val h = PhoneHarness(this, route = route(switchOn = true, keys = listOf("all")))
        h.serverMode = TestServerMode.group
        h.signIn()
        h.app.gomoku.startAIMatch(GomokuColor.black)
        assertTrue(h.app.gomoku.isAIMatch, "모두 막은 그룹이어도 오목 컴퓨터 판은 선다")
    }

    // 없으면(v1 이 남으면): 언덕 · 축구 받은 신청 카드가 내 그룹 막힘만으로 [거절]만 남아 다른 그룹 사람의 신청도 못 받는다.
    @Test
    fun receivedChallengesLockOnlyAfterTheServerRefuses() = runTest {
        val h = PhoneHarness(this, route = route(switchOn = true, keys = listOf("hill", "bump_soccer")))
        h.serverMode = TestServerMode.group
        h.signIn()
        val id = "eeeeeeee-0000-4000-8000-000000000001"
        assertNull(h.app.hillDuel?.inviteBlockReason(id), "언덕 — 서버가 거절하기 전에는 [수락]")
        assertNull(h.app.bumpSoccer?.inviteBlockReason(id), "축구 — 서버가 거절하기 전에는 [수락]")
    }

    // 없으면: 켜는 날 전(스위치 꺼짐)에 서버가 혹시 막힘 칸을 실어도 안드로이드만 그룹 이름을 붙인다.
    @Test
    fun switchOffNamesNothing() = runTest {
        val h = PhoneHarness(this, route = route(switchOn = false, keys = listOf("gomoku", "hill")))
        h.serverMode = TestServerMode.group
        h.signIn()
        assertNull(h.app.gomoku.gameBlockHook?.reason("gomoku"))
        assertNull(h.app.hillDuel?.gameBlockHook?.reason("hill"))
    }
}
