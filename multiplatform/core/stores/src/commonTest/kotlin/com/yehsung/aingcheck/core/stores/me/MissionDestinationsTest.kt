// 〔판 16 · 12-18 기능 조사 17번〕 미션 줄 → 가는 곳(맥 0.4.8 MissionDestination 표 — 폰은 콕 · 울트라 뺌).
package com.yehsung.aingcheck.core.stores.me

import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.stores.games.GamesDestination
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

class MissionDestinationsTest {
    private val all: (String) -> Boolean = { true }

    @Test
    fun dailyRowsOpenTheGameOrItsLobby() {
        assertEquals(MissionDestination.Game(GamesDestination.MiniGame(MiniGameKind.flappy)), MissionDestinations.daily("flappy", all))
        assertEquals(MissionDestination.Game(GamesDestination.MiniGame(MiniGameKind.timingBar)), MissionDestinations.daily("timing_bar", all), "서버 game 글자 = MiniGameKind.rawValue")
        assertEquals(MissionDestination.Game(GamesDestination.MiniGame(MiniGameKind.crossy)), MissionDestinations.daily("crossy", all))
        for ((game, to) in listOf(
            "gomoku" to GamesDestination.Gomoku, "chess" to GamesDestination.Chess, "tetris_duel" to GamesDestination.TetrisDuel,
            "rummy" to GamesDestination.Rummy, "reversi" to GamesDestination.Reversi, "mahjong" to GamesDestination.Mahjong,
            "crossy_duel" to GamesDestination.CrossyDuel, "alkkagi" to GamesDestination.Alkkagi,
        )) assertEquals(MissionDestination.Game(to), MissionDestinations.daily(game, all), game)
    }

    @Test
    fun closedSwitchedOffOrUnknownGamesHaveNoWay() {
        // 닫아 둔 게임(12-12 새 게임 셋 — 남은 것은 혼자 탱크)은 문이 열린다고 해도 가지 않는다.
        assertNull(MissionDestinations.daily("tank", all), "tank")
        // 〔판 18〕 다시 연 언덕(묘기 코스)은 스위치 hill_head 로 묻는다(12-25) — 앞 앱들 숨김용 hill · hill_stunt 줄이 꺼져 있어도 간다.
        assertEquals(MissionDestination.Game(GamesDestination.MiniGame(MiniGameKind.hill)), MissionDestinations.daily("hill") { it != "hill" && it != "hill_stunt" })
        assertNull(MissionDestinations.daily("hill") { it != "hill_head" }, "hill_head 가 꺼졌는데 언덕 미션 줄이 간다")
        // 〔12-18〕 다시 연 윷 · 줄(#d_uplcKyndgOiX)은 제 화면으로 간다 — 스위치가 끄면 가지 않는다.
        assertEquals(MissionDestination.Game(GamesDestination.Yut), MissionDestinations.daily("yut", all))
        assertEquals(MissionDestination.Game(GamesDestination.Tug), MissionDestinations.daily("tug", all))
        assertNull(MissionDestinations.daily("yut") { it != "yut" })
        // 서버가 끈 게임 — 스위치 키로 묻는다(타이밍은 timing_bar).
        assertNull(MissionDestinations.daily("gomoku") { it != "gomoku" })
        assertNull(MissionDestinations.daily("timing_bar") { it != "timing_bar" })
        assertEquals(MissionDestination.Game(GamesDestination.Chess), MissionDestinations.daily("chess") { it != "gomoku" }, "다른 게임이 꺼져도 그대로")
        assertNull(MissionDestinations.daily("poke", all))
        assertNull(MissionDestinations.daily("daily_new_game_2027", all), "모르는 게임은 누를 수 없다(서버가 미션을 더해도 안전)")
    }

    @Test
    fun achievementRowsFollowTheKeyPrefixWithoutPokeOrUltra() {
        assertEquals(MissionDestination.Todos, MissionDestinations.achievement("todo_10", all))
        assertEquals(MissionDestination.GamesHome, MissionDestinations.achievement("minigame_3kinds", all))
        assertEquals(MissionDestination.Game(GamesDestination.Gomoku), MissionDestinations.achievement("gomoku_win_5", all))
        assertEquals(MissionDestination.Game(GamesDestination.Chess), MissionDestinations.achievement("chess_play_10", all))
        assertEquals(MissionDestination.Game(GamesDestination.Alkkagi), MissionDestinations.achievement("alkkagi_win_3", all))
        assertNull(MissionDestinations.achievement("alkkagi_win_3") { it != "alkkagi" }, "꺼진 1:1")
        // 폰에서 못 하는 미션(콕 · 울트라 — F12 나중에)과 근무 · 연속 같은 줄은 없다.
        for (key in listOf("poke_10", "ultra_5", "work_100h", "streak_7", "weekly_x")) assertNull(MissionDestinations.achievement(key, all), key)
    }

    @Test
    fun aDuelWithoutADoorInThisBuildStaysPut() {
        val none = object : MeLinks {}
        assertEquals(false, MissionDestinations.hasDoor("reversi", none), "나 탭 연결의 '할 수 있다' 깃발이 꺼진 1:1")
        assertEquals(false, MissionDestinations.hasDoor("rummy", none))
        assertEquals(true, MissionDestinations.hasDoor("gomoku", none), "오목 · 체스 · 1:1 테트리스 · 미니게임은 늘 있다")
        assertEquals(true, MissionDestinations.hasDoor("tetris_duel", none))
        assertEquals(true, MissionDestinations.hasDoor("flappy", none))
        val reversi = object : MeLinks { override val reversiPlayable: Boolean get() = true }
        assertEquals(true, MissionDestinations.hasDoor("reversi", reversi))
    }
}
