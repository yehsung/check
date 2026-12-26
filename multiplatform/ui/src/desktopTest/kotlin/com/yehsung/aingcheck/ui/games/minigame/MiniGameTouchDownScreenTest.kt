// 원본: Tests/CheckMobileKitTests/V1033SmoothGamesTests.swift — 순간에 맞춰 누르는 두 게임이 실제 화면에서 **닿는 손가락마다** 듣는가(누름 → 엔진).
package com.yehsung.aingcheck.ui.games.minigame

import com.yehsung.aingcheck.testkit.fixtures.RepoFiles
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.test.ComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.runComposeUiTest
import com.yehsung.aingcheck.core.rules.minigame.FlappyGame
import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.rules.minigame.TimingBarGame
import com.yehsung.aingcheck.core.stores.games.GamesPlayController
import com.yehsung.aingcheck.core.stores.games.GamesStore
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.awaitCancellation
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.test.TestScope
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertIs
import kotlin.test.assertTrue

@OptIn(ExperimentalTestApi::class)
class MiniGameTouchDownScreenTest {
    private fun screen(kind: MiniGameKind, body: ComposeUiTest.(GamesStore, GamesPlayController) -> Unit) = runComposeUiTest {
        var issued = 0
        val h = UiGamesHarness(TestScope()) { r -> UiFixtures.miniGameRoute(r) { ++issued } }
        runBlocking { h.signIn() }
        val store = GamesStore(h.context)
        store.miniGames.phonePauseRules = true
        store.miniGames.pauseSleep = { awaitCancellation() }
        store.miniGames.openScreen(kind)
        h.testScope.testScheduler.advanceUntilIdle()
        setContent { AingTheme(dark = true) { GamesMiniGameScreen(store, kind, 60, MiniGameArt.empty, null, Modifier.fillMaxSize(), isPhone = true) } }
        waitForIdle()
        mainClock.autoAdvance = false
        body(store, requireNotNull(store.miniGames.controller))
        h.close()
    }

    /** 앞 손가락을 떼기 전에 다음 손가락이 닿아도(두 엄지) 누를 때마다 뛴다. 쥐고만 있으면 다시 안 뛴다. */
    @Test
    fun everyFingerThatLandsIsAFlap() = screen(MiniGameKind.flappy) { _, c ->
        val board = onNodeWithTag(MiniGameScreenTags.CANVAS)
        board.performTouchInput { down(0, Offset(width * 0.25f, height * 0.6f)) }
        assertEquals(FlappyGame.Phase.Running, c.flappy.phase, "닿는 순간 시작하지 않았다")
        val start = c.flappy.flapCount
        repeat(6) { i ->
            mainClock.advanceTimeByFrame()
            board.performTouchInput { down((i + 1) % 2, Offset(width * (if (i % 2 == 0) 0.75f else 0.25f), height * 0.6f)) }
            assertEquals(start + i + 1, c.flappy.flapCount, "앞 손가락이 닿아 있는 동안의 ${i + 1}번째 누름이 사라졌다")
            board.performTouchInput { up(i % 2) }
        }
        val held = c.flappy.flapCount
        repeat(5) {
            mainClock.advanceTimeByFrame()
            board.performTouchInput { moveBy(0, Offset(3f, 3f)) }
        }
        assertEquals(held, c.flappy.flapCount, "쥐고 움직였을 뿐인데 뛰었다")
        board.performTouchInput { up(0) }
        assertEquals(held, c.flappy.flapCount, "떼는데 뛰었다")
    }

    /** 타이밍 바: 두 엄지로 같이 시작해도 둘째 손가락이 첫 라운드를 0초 자리에서 멈추지 않는다. 손을 다 뗀 다음 누름은 듣는다. */
    @Test
    fun startingWithBothThumbsDoesNotStopTheFirstRound() = screen(MiniGameKind.timingBar) { _, c ->
        val board = onNodeWithTag(MiniGameScreenTags.CANVAS)
        board.performTouchInput { down(0, Offset(width * 0.25f, height * 0.6f)); down(1, Offset(width * 0.75f, height * 0.6f)) }
        assertIs<TimingBarGame.Phase.Running>(c.timing.phase, "판을 켠 두 엄지의 둘째가 첫 라운드를 멈췄다")
        board.performTouchInput { up(0) }
        repeat(6) { mainClock.advanceTimeByFrame() }
        board.performTouchInput { down(0, Offset(width * 0.25f, height * 0.6f)) }
        assertEquals(0, c.timing.roundScores.size, "판을 켠 손이 아직 닿아 있는데 들었다")
        board.performTouchInput { up(0); up(1) }
        repeat(6) { mainClock.advanceTimeByFrame() }
        board.performTouchInput { down(0, Offset(width * 0.25f, height * 0.6f)); up(0) }
        assertEquals(1, c.timing.roundScores.size, "손을 다 뗀 다음 누름이 안 들렸다")
    }

    /** 타이밍 바: 화면의 손가락이 닿은 **때**가 판정까지 간다 — 장 뒤 늦게 닿을수록 마커가 더 가 있다. 정지 중에는 안 듣는다. */
    @Test
    fun theTouchTimeReachesTheTimingBar() = screen(MiniGameKind.timingBar) { store, c ->
        val board = onNodeWithTag(MiniGameScreenTags.CANVAS)
        board.performTouchInput { down(0, center); up(0) }
        assertIs<TimingBarGame.Phase.Running>(c.timing.phase, "닿는 순간 시작하지 않았다")
        repeat(12) { mainClock.advanceTimeByFrame() }
        store.miniGames.togglePause()
        board.performTouchInput { down(0, center); up(0) }
        assertIs<TimingBarGame.Phase.Running>(c.timing.phase, "정지 중 누름이 판으로 샜다")
        store.miniGames.togglePause()
        while (store.miniGames.advanceResumeCountdown()) Unit
        repeat(4) { mainClock.advanceTimeByFrame() }
        val drawn = c.timing.markerPosition
        // 장 사이 15ms 뒤에 닿았다 → 반 장(8.3ms)을 빼고도 그린 자리보다 앞이다.
        board.performTouchInput { advanceEventTime(15); down(0, center) }
        assertEquals(1, c.timing.roundScores.size, "누름이 엔진에 안 닿았다")
        assertTrue(c.timing.markerPosition > drawn, "판정이 누른 때가 아니라 그린 자리다($drawn → ${c.timing.markerPosition})")
        board.performTouchInput { up(0) }
        assertEquals(1, c.timing.roundScores.size, "한 번 누름이 두 번 들렸다")
    }

    /** 캔버스가 엔진의 판을 그리면 빠른 화면에서 두 장에 한 번만 움직인다 — 걸음 사이까지 민 그림용 판을 그려야 한다. */
    @Test
    fun theCanvasDrawsTheInBetweenFrames() {
        val screen = RepoFiles.readText("multiplatform/ui/src/commonMain/kotlin/com/yehsung/aingcheck/ui/games/minigame/GamesMiniGameScreen.kt")
        assertTrue("GamesFlappyCanvas(controller.flappyShown," in screen)
    }
}
