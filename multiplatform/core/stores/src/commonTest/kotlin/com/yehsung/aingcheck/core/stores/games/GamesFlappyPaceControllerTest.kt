// 원본: Tests/CheckMobileKitTests/V1033SmoothGamesTests.swift `controllerDrivesThePace`
package com.yehsung.aingcheck.core.stores.games

import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.stores.minigame.MiniGamePauseState
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class GamesFlappyPaceControllerTest {
    /** 120장이면 엔진은 두 장에 한 번 가고 사이의 장은 그림만 간다 · 사이에 눌러도 정지해도 하나도 안 새거나 안 사라진다. */
    @Test
    fun theControllerDrivesThePace() {
        val c = GamesPlayController(MiniGameKind.flappy, 9u)
        var now = 1_000.0
        fun tick() = c.tick(SwiftDate.fromReferenceDate(now))
        fun frame() {
            now += 1.0 / 120
            tick()
        }
        c.tap()
        tick()
        frame()
        assertEquals(0.0, c.flappy.elapsed, "엔진이 1/120초를 갔다 — 충돌을 두 배 자주 본다")
        assertEquals(1.0 / 120, c.flappyShown.elapsed, 1e-6, "사이의 장에 그림이 안 갔다")
        frame()
        assertEquals(1.0 / 60, c.flappy.elapsed, 1e-6)
        assertEquals(c.flappy.elapsed, c.flappyShown.elapsed)

        frame()
        val heard = c.flappy.flapCount
        c.tap()
        assertEquals(heard + 1, c.flappy.flapCount, "걸음 사이의 누름이 바로 안 들렸다")
        frame()
        frame()
        assertEquals(heard + 1, c.flappy.flapCount, "걸음 사이의 누름이 사라졌거나 두 번 들렸다")

        val frozen = c.flappyShown.elapsed
        assertTrue(frozen > c.flappy.elapsed, "걸음 사이에 멈추는 경우를 안 잰다")
        c.applyPauseState(MiniGamePauseState.Paused)
        now += 3
        tick()
        c.applyPauseState(MiniGamePauseState.None)
        tick()
        assertEquals(frozen, c.flappyShown.elapsed, "멈춘 동안 판이 갔다")
    }
}
