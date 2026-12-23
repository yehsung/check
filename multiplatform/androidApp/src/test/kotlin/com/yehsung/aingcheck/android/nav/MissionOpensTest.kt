// 〔판 16 · 12-18 기능 조사 17번〕 미션 줄이 여는 탭 · 셸 목적지 — 게임 탭 칸을 누른 것과 같은 목적지(GamesRoutes)다.
package com.yehsung.aingcheck.android.nav

import com.yehsung.aingcheck.android.routing.AingTab
import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.stores.games.GamesDestination
import com.yehsung.aingcheck.core.stores.me.MissionDestination
import org.junit.Assert.assertEquals
import org.junit.Test

class MissionOpensTest {
    @Test
    fun gamesStackOnTheGamesTabAndTodosGoToNow() {
        assertEquals(AingTab.GAMES to Dest.MiniGame("timing"), MissionOpens.plan(MissionDestination.Game(GamesDestination.MiniGame(MiniGameKind.timingBar))))
        assertEquals(AingTab.GAMES to Dest.MiniGame("flappy"), MissionOpens.plan(MissionDestination.Game(GamesDestination.MiniGame(MiniGameKind.flappy))))
        assertEquals(AingTab.GAMES to Dest.Gomoku("lobby"), MissionOpens.plan(MissionDestination.Game(GamesDestination.Gomoku)))
        assertEquals(AingTab.GAMES to Dest.Chess("lobby"), MissionOpens.plan(MissionDestination.Game(GamesDestination.Chess)))
        assertEquals(AingTab.GAMES to Dest.TetrisDuel, MissionOpens.plan(MissionDestination.Game(GamesDestination.TetrisDuel)))
        assertEquals(AingTab.GAMES to Dest.Alkkagi, MissionOpens.plan(MissionDestination.Game(GamesDestination.Alkkagi)))
        assertEquals(AingTab.GAMES to null, MissionOpens.plan(MissionDestination.GamesHome))
        assertEquals(AingTab.NOW to null, MissionOpens.plan(MissionDestination.Todos))
    }
}
