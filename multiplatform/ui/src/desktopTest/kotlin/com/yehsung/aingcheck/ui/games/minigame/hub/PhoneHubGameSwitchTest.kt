// 계약: .claude/game-switch-1212/CONTRACT-game-switch.md §2 · §5 · devices/TODO-android.md §2 · §4 · §6 ⑥ ⑦
// 〔판 15 · 게임 끄고 켜기 — 상시 규칙 #r_YBPkONiO6CrC〕 꺼진 게임 칸 숨김 · 링크 첫 화면 + 안내 한 줄 · 받은 신청 배지.
package com.yehsung.aingcheck.ui.games.minigame.hub

import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.session.app.AppConfig
import com.yehsung.aingcheck.core.stores.chess.ChessRecord
import com.yehsung.aingcheck.core.stores.games.GameSwitchStore
import com.yehsung.aingcheck.core.stores.games.GamesContext
import com.yehsung.aingcheck.core.stores.games.GamesRouteRequest
import com.yehsung.aingcheck.core.stores.games.GamesRouteStep
import com.yehsung.aingcheck.core.stores.games.GamesStore
import com.yehsung.aingcheck.core.stores.gomoku.GomokuRecord
import com.yehsung.aingcheck.core.stores.minigame.MiniGameExposure
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.gameswitch.GameSwitchKeys
import com.yehsung.aingcheck.core.wire.gameswitch.GameSwitchText
import com.yehsung.aingcheck.core.wire.gameswitch.GameSwitchesResponse
import com.yehsung.aingcheck.ui.games.minigame.UiGamesHarness
import kotlinx.coroutines.test.TestScope
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

class PhoneHubGameSwitchTest {
    private val facts = GamesHubBoardFactsSnapshot(gomokuRecord = GomokuRecord(12, 9, 1), chessRecord = ChessRecord(3, 2, 0))
    private val now = SwiftDate(1_789_621_500.0)

    private fun ids(off: Set<String>): List<String> =
        phoneHubTiles(phoneLikeHubStore { now }, facts, GamesHubBumpSoccer(), GamesHubTank(), hidden = emptySet(), hiddenSolo = emptySet(), switchedOff = off).map { it.entry.id }

    // 없으면: 칸 하나가 계약 키와 어긋나 서버가 꺼도 그 칸이 남거나 · 다른 칸이 사라진다(1:1 테트리스 · 길건너 · 언덕은 혼자 하기와 따로 끈다).
    @Test
    fun everyTileHasItsOwnContractKey() {
        assertEquals(19, GamesHubCatalog.entries.size)
        assertEquals("tank_duel", GamesHubCatalog.entry("tank.duel")!!.switchKey)
        // 〔12-25〕 혼자 언덕 칸은 hill_head(머리가 닿을 때만 끝나는 판) — 키 hill · hill_stunt 는 앞 앱들 숨김용이라 칸이 없다.
        // 〔12-21〕 santa_boss(21번째)는 허브 칸이 아니다 — 입구는 미션 화면 '크리스마스 이벤트' 의 산타 줄 하나.
        assertEquals(22, GameSwitchKeys.all.size)
        assertEquals("hill_head", GameSwitchKeys.all.last())
        assertEquals(GameSwitchKeys.all.toSet() - GameSwitchKeys.hill - GameSwitchKeys.hillStunt - GameSwitchKeys.santaBoss, GamesHubCatalog.entries.map { it.switchKey }.toSet())
        assertEquals("hill_head", GamesHubCatalog.entry("hill")!!.switchKey)
        assertEquals("hill_head", GameSwitchKeys.forMiniGame("hill"))
        assertEquals("timing_bar", GameSwitchKeys.forMiniGame("timing_bar"))
        assertEquals("tetris_duel", GamesHubCatalog.entry("tetris.duel")!!.switchKey)
        assertEquals("hill_duel", GamesHubCatalog.entry("hill.duel")!!.switchKey)
        assertEquals("crossy_duel", GamesHubCatalog.entry("crossy.duel")!!.switchKey)
    }

    // 없으면: 꺼진 게임 칸이 남거나 · 1:1 만 껐는데 혼자 하기 칸까지 사라지거나 · 박치기 축구 연습 칸이 남는다.
    @Test
    fun anOffGameLosesOnlyItsOwnTile() {
        val all = ids(emptySet())
        assertTrue("tetris.duel" in all && "gomoku" in all && "bump_soccer" in all, "시험 조립: 칸이 서야 한다 $all")
        assertEquals(all - "tetris.duel", ids(setOf("tetris_duel")), "1:1 테트리스만 빠지고 혼자 테트리스는 남는다")
        assertEquals(all - "gomoku", ids(setOf("gomoku")))
        assertFalse("bump_soccer" in ids(setOf("bump_soccer")), "축구는 연습 칸까지 숨는다")
        assertEquals(all - "flappy", ids(setOf("flappy", "space_race")), "모르는 키는 아무 칸도 건드리지 않는다")
    }

    private fun storeWithSwitches(off: List<String>): GamesStore {
        val h = UiGamesHarness(TestScope(), AppConfig(duelsEnabled = true)) { null }
        val scope = TestScope()
        val switches = GameSwitchStore(scope, null, fetch = { GameSwitchesResponse(off = off) })
        switches.refresh()
        scope.testScheduler.advanceUntilIdle()
        val ctx = object : GamesContext by h.context { override val gameSwitches = switches }
        return GamesStore(ctx).also { it.miniGames.visibleKinds = MiniGameExposure.phoneVisible }
    }

    // 없으면: 꺼진 게임의 푸시 · 위젯 링크가 그 게임 화면을 쌓거나 · 말없이 첫 화면에 서서 사람이 왜 안 열리는지 모른다.
    @Test
    fun linksToAnOffGameStopAtTheFirstScreenWithOneLine() {
        val store = storeWithSwitches(listOf("gomoku", "tetris_duel", "flappy"))
        assertTrue(store.isSwitchedOff("gomoku") && !store.isSwitchedOff("tetris"))
        for (request in listOf(
            GamesRouteRequest.GomokuLobby,
            GamesRouteRequest.GomokuInvite("i-1"),
            GamesRouteRequest.DuelInvite(GamesRouteRequest.DuelGame.tetris, "i-2"),
            GamesRouteRequest.MiniGame(MiniGameKind.flappy),
        )) {
            assertEquals(GamesRouteStep.PopToRoot, store.routeStep(request), "$request")
            assertEquals(GameSwitchText.off, store.switchedOffNotice, "$request 안내 한 줄")
            store.consumeSwitchedOffNotice()
        }
        // 켜진 게임(혼자 테트리스 — 1:1 만 꺼짐)은 안내 없이 평소대로.
        store.routeStep(GamesRouteRequest.MiniGame(MiniGameKind.tetris))
        assertNull(store.switchedOffNotice, "켜진 혼자 테트리스 링크에 꺼짐 안내")
    }
}
