// 〔판 15 · 게임 끄고 켜기 — 계약 .claude/game-switch-1212/devices/TODO-android.md §5〕 쉬는 중인 혼자 게임은 판 밖 입력이 새 판을 켜지 않는다.
package com.yehsung.aingcheck.core.stores.games

import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.rules.minigame.crossy.CrossyGame
import kotlin.test.Test
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class GamesPlayControllerNewRoundsTest {
    // 없으면: 서버가 끈 게임도 시작 카드를 톡 하면 판이 열리고 끝난 뒤 점수가 game_off 로 버려진다(아이폰 구동기 newRoundsAllowed 와 어긋남).
    @Test
    fun offGameDoesNotStartFromTapPedalOrHop() {
        for (kind in listOf(MiniGameKind.timingBar, MiniGameKind.flappy, MiniGameKind.tetris, MiniGameKind.crossy)) {
            val c = GamesPlayController(kind, 7u)
            c.newRoundsAllowed = false
            c.tap()
            assertFalse(c.isPlaying, "$kind 톡이 새 판을 켰다")
            c.newRoundsAllowed = true
            c.tap()
            assertTrue(c.isPlaying, "$kind 켜진 게임은 톡으로 시작(기준선)")
        }
        val hill = GamesPlayController(MiniGameKind.hill, 20_261_206u)
        hill.newRoundsAllowed = false
        hill.setHillPedals(gas = true, brake = false)
        hill.tap()
        assertFalse(hill.isPlaying, "언덕 시작 페달 · 카드 톡이 새 판을 켰다")
        val crossy = GamesPlayController(MiniGameKind.crossy, 3u)
        crossy.newRoundsAllowed = false
        crossy.hop(CrossyGame.Direction.forward)
        assertFalse(crossy.isPlaying, "길건너 첫 뛰기가 새 판을 켰다")
    }

    // 없으면: 판 도중에 꺼져도 돌던 판의 조작(테트리스 회전 = 톡)이 먹지 않는다.
    @Test
    fun runningRoundKeepsItsControlsAfterSwitchOff() {
        val c = GamesPlayController(MiniGameKind.tetris, 9u)
        c.tap()
        assertTrue(c.isPlaying)
        c.newRoundsAllowed = false
        c.tap()
        assertTrue(c.isPlaying, "돌던 판은 끝까지")
    }
}
