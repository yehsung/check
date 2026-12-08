// 계약: .claude/group-game-limit-1207/CONTRACT-GGL.md §4-3 · §5 · 인계 §4 '게임 목록 · 입구'
// 〔판 14 · 그룹 게임 잠그기〕 게임 탭 입구(카드 · 타일 · 링크)가 읽는 한 판정 — GamesStore.groupLock · miniGameGroupLock.
package com.yehsung.aingcheck.core.stores.games

import com.yehsung.aingcheck.core.rules.groupgames.GameBlocks
import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.session.app.AppConfig
import com.yehsung.aingcheck.core.wire.models.GroupBlockedGame
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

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

    private val reason = "막기 시험 하나 그룹이 막아 둔 게임이에요"

    private fun blocks(vararg keys: String) =
        GameBlocks.of(true, keys.map { GroupBlockedGame(it, listOf("t1"), listOf("막기 시험 하나")) })

    // 없으면: 그룹이 막은 게임 카드 · 타일이 그대로 열려 컴퓨터 상대(서버가 못 막는 판)를 두거나 · 막지 않은 게임까지 잠긴다.
    @Test
    fun blockedGamesLockAndOthersStayOpen() = runTest {
        val (h, games) = games()
        assertNull(games.groupLock(GamesBusyGame.gomoku), "막힘 없음 = 판 13 그대로")
        assertNull(games.miniGameGroupLock(MiniGameKind.flappy))

        h.gameBlocks = blocks("gomoku", "tetris", "flappy", "crossy")
        assertEquals(reason, games.groupLock(GamesBusyGame.gomoku))
        assertEquals(reason, games.groupLock(GamesBusyGame.tetris), "1:1 테트리스는 혼자 테트리스와 한 키")
        assertEquals(reason, games.groupLock(GamesBusyGame.crossyDuel), "1:1 길건너도 crossy 한 키")
        assertEquals(reason, games.miniGameGroupLock(MiniGameKind.tetris))
        assertEquals(reason, games.miniGameGroupLock(MiniGameKind.flappy))
        assertNull(games.groupLock(GamesBusyGame.chess))
        assertNull(games.groupLock(GamesBusyGame.mahjong))
        assertNull(games.miniGameGroupLock(MiniGameKind.timingBar))
    }

    // 〔판 14 · 윷놀이 · 줄다리기 합침〕 없으면: 그룹이 두 게임을 막아도 카드가 열리거나(키 빠짐), 한 게임만 막았는데 다른 게임까지 잠긴다.
    @Test
    fun yutAndTugLockByTheirOwnKeys() = runTest {
        val (h, games) = games()
        h.gameBlocks = blocks("tug")
        assertEquals(reason, games.groupLock(GamesBusyGame.tug))
        assertNull(games.groupLock(GamesBusyGame.yut), "줄다리기만 막았으면 윷놀이는 열린다")
        h.gameBlocks = blocks("yut")
        assertEquals(reason, games.groupLock(GamesBusyGame.yut))
        assertNull(games.groupLock(GamesBusyGame.tug))
        // 모두 막기(`all`)는 서버가 키마다 펼쳐서 싣는다(§3-3) — 두 키가 함께 오면 둘 다 잠긴다.
        h.gameBlocks = blocks("yut", "tug")
        assertEquals(reason, games.groupLock(GamesBusyGame.yut))
        assertEquals(reason, games.groupLock(GamesBusyGame.tug))
    }

    // 〔판 14 · 언덕 합침 — 대표 #d_kYCWMB54nmSW〕 없으면: 그룹이 언덕을 막아도 1:1 카드 · 혼자 타일 · games/hill 링크 중 하나가 열려 있거나(키 빠짐 ·
    //   1:1 만 다른 키), 언덕만 막았는데 다른 게임이 잠기거나, 일일 미션 daily_hill 줄이 까닭을 못 찾는다. 스위치가 꺼지면 같은 값이어도 판 13 그대로.
    @Test
    fun hillLocksDuelCardSoloTileAndLinkByOneKey() = runTest {
        val (h, games) = games()
        h.gameBlocks = blocks("hill")
        assertEquals(reason, games.groupLock(GamesBusyGame.hillDuel), "1:1 언덕은 혼자 언덕과 한 키(hill)")
        assertEquals(reason, games.miniGameGroupLock(MiniGameKind.hill))
        assertEquals(GamesRouteStep.PopToRoot, games.routeStep(GamesRouteRequest.MiniGame(MiniGameKind.hill)), "games/hill 링크도 첫 화면에 선다")
        assertEquals(reason, h.gameBlocks.reason("daily_hill"), "일일 미션 daily_hill 줄도 같은 까닭")
        assertEquals(reason, h.gameBlocks.reason("hill_duel"), "대기방 hill_duel 도 같은 키")
        assertNull(games.groupLock(GamesBusyGame.tug))
        assertNull(games.groupLock(GamesBusyGame.crossyDuel))
        assertNull(games.miniGameGroupLock(MiniGameKind.crossy))

        h.gameBlocks = blocks("crossy")
        assertNull(games.groupLock(GamesBusyGame.hillDuel), "다른 게임만 막았으면 언덕은 열린다")
        assertNull(games.miniGameGroupLock(MiniGameKind.hill))

        h.gameBlocks = GameBlocks.of(false, listOf(GroupBlockedGame("hill", listOf("t1"), listOf("막기 시험 하나"))))
        assertNull(games.groupLock(GamesBusyGame.hillDuel), "스위치 꺼짐 = 판 13 그대로")
        assertNull(games.miniGameGroupLock(MiniGameKind.hill))
        assertEquals(GamesRouteStep.Push(GamesDestination.MiniGame(MiniGameKind.hill)), games.routeStep(GamesRouteRequest.MiniGame(MiniGameKind.hill)))
    }

    // 없으면: 판 중에 그룹이 막으면 하던 판으로 돌아갈 입구가 닫혀 판돈 걸린 판을 시간패한다(§4-3 하던 판은 끝까지).
    @Test
    fun anOngoingMatchKeepsItsEntranceOpen() = runTest {
        val (h, games) = games()
        h.gameBlocks = blocks("gomoku", "chess")
        h.gomoku.holdMatch()
        assertNull(games.groupLock(GamesBusyGame.gomoku), "사람 판")
        h.gomoku.holdMatch(ai = true)
        assertNull(games.groupLock(GamesBusyGame.gomoku), "컴퓨터 판도 끝까지")
        h.gomoku.holdMatch(finished = true)
        assertEquals(reason, games.groupLock(GamesBusyGame.gomoku), "끝난 판 = 자물쇠")
        h.chess.activeMatchID = "cm-1"
        assertNull(games.groupLock(GamesBusyGame.chess), "서버가 말한 진행 판 id 만 알아도 연다")
    }

    // 없으면: 푸시 · 위젯 링크가 막힌 게임 화면을 바로 쌓는다(카드만 막고 옆문이 열린다).
    @Test
    fun linksToBlockedGamesStopAtTheHub() = runTest {
        val (h, games) = games()
        h.gameBlocks = blocks("gomoku", "tetris", "flappy")
        assertEquals(GamesRouteStep.PopToRoot, games.routeStep(GamesRouteRequest.MiniGame(MiniGameKind.flappy)))
        assertEquals(GamesRouteStep.PopToRoot, games.routeStep(GamesRouteRequest.GomokuLobby))
        assertEquals(GamesRouteStep.PopToRoot, games.routeStep(GamesRouteRequest.GomokuInvite("gi-1")))
        assertEquals(GamesRouteStep.PopToRoot, games.routeStep(GamesRouteRequest.DuelInvite(GamesRouteRequest.DuelGame.tetris, "ti-1")))
        assertEquals(GamesRouteStep.Push(GamesDestination.MiniGame(MiniGameKind.timingBar)), games.routeStep(GamesRouteRequest.MiniGame(MiniGameKind.timingBar)))
        h.gameBlocks = GameBlocks.none
        assertEquals(GamesRouteStep.Push(GamesDestination.Gomoku), games.routeStep(GamesRouteRequest.GomokuLobby))
    }

    // 없으면: 그룹장이 막거나 푼 뒤 게임 탭을 열어도 옛 자물쇠가 남는다(§5 — 게임 탭을 열 때 team_mine).
    @Test
    fun openingTheHubAsksForFreshBlocks() = runTest {
        val (h, games) = games()
        games.hubDidAppear()
        assertEquals(listOf(false), h.blockRefreshes, "게임 탭 열기 = 스로틀 있는 다시 읽기")
    }

    // 〔판 14 · 축구 · 탱크 합침 — 대표 #d_ln8ChyZNC6hy〕 없으면: 그룹이 축구를 막아도 1:1 카드 · 대기방 · 연습 중 하나가 다른 키로 열려 있거나,
    //   탱크만 막았는데 축구가 잠기거나(또는 그 반대), 일일 미션 daily_tank 줄이 까닭을 못 찾는다. 스위치가 꺼지면 같은 값이어도 판 13 그대로.
    @Test
    fun soccerAndTankLockByTheirOwnKeys() = runTest {
        val (h, games) = games()
        h.gameBlocks = blocks("bump_soccer")
        assertEquals(reason, games.groupLock(GamesBusyGame.bumpSoccer), "1:1 축구 카드 · 문")
        assertEquals(reason, games.groupLockReason("bump_soccer"), "혼자 연습도 같은 키")
        assertEquals(reason, h.gameBlocks.reason("bump_soccer_duel"), "대기방 · 1:1 도 같은 키")
        assertNull(games.groupLockReason("tank"), "축구만 막았으면 탱크는 열린다")
        assertNull(games.groupLock(GamesBusyGame.hillDuel))

        h.gameBlocks = blocks("tank")
        assertEquals(reason, games.groupLockReason("tank"))
        assertEquals(reason, h.gameBlocks.reason("daily_tank"), "일일 미션 daily_tank 줄도 같은 까닭")
        assertNull(games.groupLock(GamesBusyGame.bumpSoccer))
        assertNull(games.groupLockReason("bump_soccer"))

        // '모두 막기'(all)는 서버가 team_mine.blocked_games 에 키마다 펼쳐 싣는다(CONTRACT-GGL §3-3) — 앱은 따로 풀지 않는다.

        h.gameBlocks = GameBlocks.of(false, listOf(GroupBlockedGame("bump_soccer", listOf("t1"), listOf("막기 시험 하나")), GroupBlockedGame("tank", listOf("t1"), listOf("막기 시험 하나"))))
        assertNull(games.groupLock(GamesBusyGame.bumpSoccer), "스위치 꺼짐 = 판 13 그대로")
        assertNull(games.groupLockReason("bump_soccer"))
        assertNull(games.groupLockReason("tank"))
    }
}
