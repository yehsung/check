// 계약: .claude/group-game-limit-1207/CONTRACT-GGL.md §1 · §3-3 · §5
// 〔판 14 · 그룹 게임 잠그기〕 폰 조립의 사슬: app_bootstrap 스위치 → team_mine.blocked_games → 그룹 소속 스토어 → 게임 탭 잠금 · 게임 스토어 막힘 문.
package com.yehsung.aingcheck.feature.phone.app

import com.yehsung.aingcheck.core.rules.renju.GomokuColor
import com.yehsung.aingcheck.core.stores.games.GamesBusyGame
import com.yehsung.aingcheck.core.stores.gomoku.isAIMatch
import com.yehsung.aingcheck.core.stores.gomoku.startAIMatch
import com.yehsung.aingcheck.feature.phone.PhoneHarness
import com.yehsung.aingcheck.feature.phone.Reply
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class PhoneGameBlocksWiringTest {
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

    // 없으면: 서버가 막힘을 실어 보내도 게임 탭 · 컴퓨터 상대가 그대로 열린다(조립의 한 줄 — 링크 · 문이 빠짐).
    @Test
    fun switchOnBlocksReachTheGamesTabAndTheComputerOpponent() = runTest {
        val h = PhoneHarness(this, route = route(switchOn = true))
        h.serverMode = TestServerMode.group
        h.signIn()
        val reason = "막기 시험 하나 그룹이 막아 둔 게임이에요"
        assertEquals(reason, h.app.games.groupLock(GamesBusyGame.gomoku))
        assertNull(h.app.games.groupLock(GamesBusyGame.chess))
        h.app.gomoku.startAIMatch(GomokuColor.black)
        assertFalse(h.app.gomoku.isAIMatch, "막힌 오목의 컴퓨터 판이 열렸다(막힘 문이 게임 스토어에 안 닿았다)")
        assertEquals(reason, h.app.gomoku.notice)
    }

    // 〔판 14 · 윷놀이 · 줄다리기 합침〕 없으면: 그룹이 두 게임을 막아도 컴퓨터 연습판이 선다(조립이 두 스토어에 막힘 문을 안 줌 — 서버가 못 막는 판).
    @Test
    fun yutAndTugPracticeStopAtTheBlock() = runTest {
        val h = PhoneHarness(this, route = route(switchOn = true, keys = listOf("tug", "yut")))
        h.serverMode = TestServerMode.group
        h.signIn()
        val reason = "막기 시험 하나 그룹이 막아 둔 게임이에요"
        val tug = h.app.tug!!
        val yut = h.app.yut!!
        assertEquals(reason, h.app.games.groupLock(GamesBusyGame.tug))
        assertEquals(reason, h.app.games.groupLock(GamesBusyGame.yut))
        tug.startPractice()
        assertNull(tug.match, "막힌 줄다리기의 연습판이 섰다(막힘 문이 줄다리기 스토어에 안 닿았다)")
        assertEquals(reason, tug.notice)
        yut.startPractice()
        assertNull(yut.practice, "막힌 윷놀이의 연습판이 섰다(막힘 문이 윷놀이 스토어에 안 닿았다)")
        assertEquals(reason, yut.notice)
        h.app.gomoku.startAIMatch(GomokuColor.black)
        assertTrue(h.app.gomoku.isAIMatch, "막지 않은 오목은 그대로")
    }

    // 〔판 14 · 언덕 합침 — 대표 #d_kYCWMB54nmSW〕 없으면: 조립이 언덕 1:1 스토어에 막힘 문을 안 줘 받은 신청 카드에 [수락]이 남고(서버 거절만 받는다) ·
    //   거절 한 줄에 그룹 이름이 없다. 1:1 카드 · 혼자 타일도 같은 한 값으로 잠긴다.
    @Test
    fun hillDuelGetsTheSameBlockDoor() = runTest {
        val h = PhoneHarness(this, route = route(switchOn = true, keys = listOf("hill")))
        h.serverMode = TestServerMode.group
        h.signIn()
        val reason = "막기 시험 하나 그룹이 막아 둔 게임이에요"
        val hill = h.app.hillDuel!!
        assertEquals(reason, h.app.games.groupLock(GamesBusyGame.hillDuel))
        assertEquals(reason, h.app.games.miniGameGroupLock(com.yehsung.aingcheck.core.rules.minigame.MiniGameKind.hill))
        assertEquals(reason, hill.inviteBlockReason("eeeeeeee-0000-4000-8000-000000000001"), "막힘 문이 언덕 스토어에 안 닿았다")
        assertNull(h.app.games.groupLock(GamesBusyGame.gomoku), "막지 않은 오목은 그대로")
    }

    // 〔판 14 · 축구 · 탱크 합침 — 대표 #d_ln8ChyZNC6hy〕 없으면: 조립이 축구 1:1 스토어에 막힘 문을 안 줘 받은 신청 카드에 [수락]이 남고(서버 거절만 받는다) ·
    //   거절 한 줄에 그룹 이름이 없다. 연습 · 탱크 판(서버가 모르는 판)은 같은 게임 탭 값 하나로 막힌다.
    @Test
    fun soccerDuelAndTankGetTheSameBlockDoor() = runTest {
        val h = PhoneHarness(this, route = route(switchOn = true, keys = listOf("bump_soccer", "tank")))
        h.serverMode = TestServerMode.group
        h.signIn()
        val reason = "막기 시험 하나 그룹이 막아 둔 게임이에요"
        val soccer = h.app.bumpSoccer!!
        assertEquals(reason, h.app.games.groupLock(GamesBusyGame.bumpSoccer))
        assertEquals(reason, soccer.inviteBlockReason("eeeeeeee-0000-4000-8000-000000000001"), "막힘 문이 축구 스토어에 안 닿았다")
        assertEquals(reason, h.app.games.groupLockReason("bump_soccer"))
        assertEquals(reason, h.app.games.groupLockReason("tank"))
        assertNull(h.app.games.groupLock(GamesBusyGame.hillDuel), "막지 않은 언덕은 그대로")
    }

    // 없으면: 켜는 날 전(스위치 꺼짐)에 서버가 혹시 막힘 칸을 실어도 안드로이드만 잠근다.
    @Test
    fun switchOffKeepsEverythingOpen() = runTest {
        val h = PhoneHarness(this, route = route(switchOn = false, keys = listOf("gomoku", "hill")))
        h.serverMode = TestServerMode.group
        h.signIn()
        assertNull(h.app.games.groupLock(GamesBusyGame.gomoku))
        assertNull(h.app.gomoku.gameBlockHook?.reason("gomoku"))
        // 〔언덕 합침〕 언덕도 꺼짐이면 판 13 그대로 — 카드 · 타일 · 받은 신청 카드 모두 열림.
        assertNull(h.app.games.groupLock(GamesBusyGame.hillDuel))
        assertNull(h.app.games.miniGameGroupLock(com.yehsung.aingcheck.core.rules.minigame.MiniGameKind.hill))
        assertNull(h.app.hillDuel?.inviteBlockReason("eeeeeeee-0000-4000-8000-000000000001"))
    }

    // 〔축구 · 탱크 합침〕 꺼짐이면 축구 1:1 카드 · 받은 신청 카드 · 연습 · 탱크 모두 판 13 그대로(같은 칸이 실려 와도).
    @Test
    fun switchOffKeepsSoccerAndTankOpen() = runTest {
        val h = PhoneHarness(this, route = route(switchOn = false, keys = listOf("bump_soccer", "tank")))
        h.serverMode = TestServerMode.group
        h.signIn()
        assertNull(h.app.games.groupLock(GamesBusyGame.bumpSoccer))
        assertNull(h.app.bumpSoccer?.inviteBlockReason("eeeeeeee-0000-4000-8000-000000000001"))
        assertNull(h.app.games.groupLockReason("bump_soccer"))
        assertNull(h.app.games.groupLockReason("tank"))
    }
}
