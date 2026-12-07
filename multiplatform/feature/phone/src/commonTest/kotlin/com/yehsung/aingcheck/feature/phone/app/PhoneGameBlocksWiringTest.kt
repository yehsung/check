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

@OptIn(ExperimentalCoroutinesApi::class)
class PhoneGameBlocksWiringTest {
    private val teamMine =
        """{"status":"ok","mode":"group","teams":[{"team_id":"g-1","name":"막기 시험 하나","role":"member","game_blocks":["gomoku"],"invite":null,"pending_requests":0,"chat_unread":0}],""" +
            """"requests_out":[],"blocked_games":[{"key":"gomoku","team_ids":["g-1"],"team_names":["막기 시험 하나"]}]}"""

    private fun route(switchOn: Boolean): (RecordedRequest) -> Reply? = { r ->
        when {
            r.rpcName == ServerModeFixtures.APP_BOOTSTRAP ->
                Reply.Json(ServerModeFixtures.appBootstrapGroup.replace("\"features\":{", "\"features\":{\"team_game_blocks\":$switchOn,"))
            r.rpcName == ServerModeFixtures.TEAM_MINE -> Reply.Json(teamMine)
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

    // 없으면: 켜는 날 전(스위치 꺼짐)에 서버가 혹시 막힘 칸을 실어도 안드로이드만 잠근다.
    @Test
    fun switchOffKeepsEverythingOpen() = runTest {
        val h = PhoneHarness(this, route = route(switchOn = false))
        h.serverMode = TestServerMode.group
        h.signIn()
        assertNull(h.app.games.groupLock(GamesBusyGame.gomoku))
        assertNull(h.app.gomoku.gameBlockHook?.reason("gomoku"))
    }
}
