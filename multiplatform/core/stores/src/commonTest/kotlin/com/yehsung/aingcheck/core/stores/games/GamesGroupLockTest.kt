// 계약: .claude/group-game-limit-1207/CHANGE-1211-같은-그룹끼리만.md §5 '지운다' · 대표 #d_HrSigZXx2cNw
// 〔판 14 · GGL v2〕 게임 탭 입구(카드 · 타일 · 링크)는 그룹 막힘으로 잠그지 않는다 — 막힘은 상대와의 쌍 판정이라 서버가 신청 · 수락 · 방에서만 거절한다.
// 게임 탭을 열 때 그룹 목록을 다시 읽지도 않는다(아이폰 e84266fb2 와 같다 — 거절을 받을 때만 고리가 다시 읽는다).
package com.yehsung.aingcheck.core.stores.games

import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.session.app.AppConfig
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals

@OptIn(ExperimentalCoroutinesApi::class)
class GamesGroupLockTest {
    private fun route(r: RecordedRequest): Reply? = when (r.rpcName) {
        "minigame_board", "minigame_yesterday_winner" -> Reply.Json("[]")
        "minigame_start_round" -> Reply.Json("""{"status":"ok","token":"t1"}""")
        "tetris_lobby" -> Reply.Json("""{"status":"ok","users":[],"me":{}}""")
        else -> if (r.path == "/rest/v1/profiles") Reply.Json("""[{"minigame_public":true}]""") else null
    }

    private suspend fun TestScope.games(): Pair<StoreHarness, GamesStore> {
        val h = StoreHarness(this, AppConfig(duelsEnabled = true), route = ::route)
        h.signIn()
        return h to GamesStore(h.context)
    }

    // 없으면(v1 이 남으면): 그룹장이 고른 게임은 푸시 · 위젯 링크가 첫 화면에 멈춰 혼자 판 · 컴퓨터 상대 · 다른 그룹 사람과의 판까지 못 연다.
    @Test
    fun linksOpenTheGameWhateverTheGroupBlocks() = runTest {
        val (_, games) = games()
        assertEquals(GamesRouteStep.Push(GamesDestination.MiniGame(MiniGameKind.flappy)), games.routeStep(GamesRouteRequest.MiniGame(MiniGameKind.flappy)))
        assertEquals(GamesRouteStep.Push(GamesDestination.Gomoku), games.routeStep(GamesRouteRequest.GomokuLobby))
        assertEquals(GamesRouteStep.Push(GamesDestination.Gomoku), games.routeStep(GamesRouteRequest.GomokuInvite("gi-1")))
        assertEquals(GamesRouteStep.Push(GamesDestination.TetrisDuel), games.routeStep(GamesRouteRequest.DuelInvite(GamesRouteRequest.DuelGame.tetris, "ti-1")))
    }

    // 없으면(v1 이 남으면): 게임 탭을 열 때마다 team_mine 을 다시 읽는다 — v2 는 서버 거절을 받을 때만 다시 읽는다.
    @Test
    fun openingTheHubDoesNotAskForGroupBlocks() = runTest {
        val (h, games) = games()
        games.hubDidAppear()
        assertEquals(emptyList(), h.blockRefreshes)
    }
}
