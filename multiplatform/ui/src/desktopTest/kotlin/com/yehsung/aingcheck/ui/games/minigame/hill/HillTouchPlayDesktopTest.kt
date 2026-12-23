@file:OptIn(ExperimentalTestApi::class)
// 원본 없음 — 12-21 폰 조작 훑기(탱크 1:1 '안 움직임' 고장 #d_QTeHg0KMNYRG 뒤 · 대표 상시 규칙 #r_xIFgOU2arRYq).
// 언덕 묘기 코스 **혼자 판**을 진짜 폰 화면(GamesMiniGameScreen isPhone · 프레임 시계 켬)에 **손가락을 넣어** 둔다.
// 화면이 기억한 값이 아니라 엔진(HillGame)의 차 자리 · 판 단계를 잰다 — 탱크 고장은 '화면 값은 맞는데 엔진엔 안 들어감'이었다.
//  ① 가속 페달: 시작 전에 밟으면 출발하고, 밟고 있으면 차가 앞으로 가고, 떼면 엔진의 누름이 풀린다.
//  ② 브레이크 페달: 달리던 차를 늦추고(뒤로), 두 페달을 함께 밟으면 둘 다 엔진에 들어간다(중립). 떼면 둘 다 풀린다.
//  ③ 한 판 끝까지 — 손가락만으로: 시작 카드 누름 → 가속 쥠 · 가끔 브레이크 → 판이 끝나 결과 카드 → 결과에선 페달이 죽는다 →
//     캔버스 누름([다시]) → 가속을 밟으면 새 판이 선다.
package com.yehsung.aingcheck.ui.games.minigame.hill

import androidx.compose.foundation.layout.size
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.DesktopComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.click
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.runDesktopComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.rules.minigame.hill.HillGame
import com.yehsung.aingcheck.core.session.app.AppConfig
import com.yehsung.aingcheck.core.stores.games.GamesPlayController
import com.yehsung.aingcheck.core.stores.games.GamesStore
import com.yehsung.aingcheck.ui.games.minigame.GamesMiniGameScreen
import com.yehsung.aingcheck.ui.games.minigame.MiniGameArt
import com.yehsung.aingcheck.ui.games.minigame.MiniGameScreenTags
import com.yehsung.aingcheck.ui.games.minigame.UiFixtures
import com.yehsung.aingcheck.ui.games.minigame.UiGamesHarness
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.awaitCancellation
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.test.TestScope
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

/** 손가락 번호(두 페달을 함께 밟는다). */
private const val GAS_FINGER = 0
private const val BRAKE_FINGER = 1

class HillTouchPlayDesktopTest {
    private companion object {
        const val W = 390
        const val H = 844
        val SEED: ULong = 20_261_221u
    }

    private class Rig(val ui: DesktopComposeUiTest, val store: GamesStore, val scope: TestScope) {
        val controller: GamesPlayController get() = requireNotNull(store.miniGames.controller)
        val game: HillGame get() = controller.hill
        val gas: SemanticsNodeInteraction get() = ui.onNodeWithTag(HillPedalTags.GAS)
        val brake: SemanticsNodeInteraction get() = ui.onNodeWithTag(HillPedalTags.BRAKE)
        val canvas: SemanticsNodeInteraction get() = ui.onNodeWithTag(MiniGameScreenTags.CANVAS)

        /** 한 장: 화면 시계 한 장(프레임 루프 → controller.tick) → 허브 일(토큰 · 제출). */
        fun frame() {
            ui.mainClock.advanceTimeByFrame()
            scope.testScheduler.runCurrent()
        }

        fun frames(n: Int) = repeat(n) { frame() }
    }

    private fun DesktopComposeUiTest.rig(): Rig {
        val scope = TestScope()
        val h = UiGamesHarness(scope, AppConfig()) { r -> UiFixtures.miniGameRoute(r) { 1 } }
        runBlocking { h.signIn() }
        val store = GamesStore(h.context)
        store.miniGames.phonePauseRules = true
        store.miniGames.pauseSleep = { awaitCancellation() }
        store.miniGames.openScreen(MiniGameKind.hill)
        scope.testScheduler.advanceUntilIdle()
        requireNotNull(store.miniGames.controller).hillCourseSeed = { SEED }
        scope.testScheduler.runCurrent()
        val r = Rig(this, store, scope)
        mainClock.autoAdvance = false
        setContent {
            AingTheme(dark = true) {
                GamesMiniGameScreen(store, MiniGameKind.hill, 60, MiniGameArt.empty, null, Modifier.size(W.dp, H.dp), isPhone = true)
            }
        }
        r.frames(2)
        assertEquals(HillGame.Phase.Ready, r.game.phase, "시작 전 화면이 아니다")
        assertEquals(HillGame.Course.stunt, r.game.course, "오늘 앱 코스가 묘기 코스가 아니다")
        return r
    }

    // MARK: ① 가속 페달

    @Test
    fun gasPedalStartsTheRunDrivesTheCarAndLetsGo() = runDesktopComposeUiTest(W, H) {
        val r = rig()
        val startX = r.game.car.cx
        r.gas.performTouchInput { down(GAS_FINGER, center) }
        r.frames(2)
        assertEquals(HillGame.Phase.Running, r.game.phase, "시작 전 가속을 밟았는데 출발하지 않았다")
        assertTrue(r.game.gasHeld, "밟은 가속이 엔진에 안 들어갔다")
        r.frames(120)
        assertTrue(r.game.car.cx > startX, "가속을 2초 밟았는데 차가 앞으로 안 갔다: $startX → ${r.game.car.cx}")
        assertTrue(r.game.distanceMeters >= 1, "가속 2초 — 간 거리 ${r.game.distanceMeters} m")
        assertTrue(r.game.tick >= 200, "판 시계가 안 돌았다: ${r.game.tick}걸음")
        r.gas.performTouchInput { up(GAS_FINGER) }
        r.frames(2)
        assertFalse(r.game.gasHeld, "손가락을 뗐는데 엔진에 가속이 남았다")
        println("HILL-SOLO gas: 2s → ${r.game.distanceMeters} m · tick ${r.game.tick}")
    }

    // MARK: ② 브레이크 페달 · 두 페달

    @Test
    fun brakePedalSlowsTheCarAndBothPedalsTogetherAreNeutral() = runDesktopComposeUiTest(W, H) {
        val r = rig()
        r.gas.performTouchInput { down(GAS_FINGER, center) }
        r.frames(150)
        val a = r.game.car.cx
        r.frames(10)
        val coasting = r.game.car.cx - a
        assertTrue(coasting > 0, "가속 중인데 차가 서 있다")
        r.gas.performTouchInput { up(GAS_FINGER) }
        r.brake.performTouchInput { down(BRAKE_FINGER, center) }
        r.frames(2)
        assertTrue(r.game.brakeHeld && !r.game.gasHeld, "브레이크 누름이 엔진에 안 들어갔다(가속 ${r.game.gasHeld} · 브레이크 ${r.game.brakeHeld})")
        r.frames(90)
        val b = r.game.car.cx
        r.frames(10)
        val braking = r.game.car.cx - b
        assertTrue(braking < coasting, "브레이크를 1.5초 밟았는데 차가 늦춰지지 않았다: 10장 이동 $coasting → $braking")
        assertEquals(HillGame.Phase.Running, r.game.phase, "브레이크 시험 중 판이 끝났다 — 코스 앞이 바뀌었나")
        // 두 손가락: 브레이크를 쥔 채 가속도 밟는다 → 둘 다 엔진에.
        r.gas.performTouchInput { down(GAS_FINGER, center) }
        r.frames(2)
        assertTrue(r.game.gasHeld && r.game.brakeHeld, "두 페달을 함께 밟았는데 엔진엔 하나만 있다(가속 ${r.game.gasHeld} · 브레이크 ${r.game.brakeHeld})")
        r.brake.performTouchInput { up(BRAKE_FINGER) }
        r.frames(2)
        assertTrue(r.game.gasHeld && !r.game.brakeHeld, "브레이크만 뗐는데 가속도 풀렸다")
        r.gas.performTouchInput { up(GAS_FINGER) }
        r.frames(2)
        assertFalse(r.game.gasHeld || r.game.brakeHeld, "다 뗐는데 엔진에 누름이 남았다")
        println("HILL-SOLO brake: 10장 이동 가속 $coasting → 브레이크 $braking")
    }

    // MARK: ③ 한 판 끝까지 — 손가락만으로

    @Test
    fun aWholeRunPlayedOnlyWithFingersThenTheRetryTapStartsAgain() = runDesktopComposeUiTest(W, H) {
        val r = rig()
        val serial0 = r.controller.roundSerial
        // 시작 카드를 누른다(캔버스 탭 = 출발).
        r.canvas.performTouchInput { click(center) }
        r.frames(2)
        assertEquals(HillGame.Phase.Running, r.game.phase, "시작 카드를 눌렀는데 출발하지 않았다")
        assertTrue(r.controller.roundSerial > serial0, "판 번호가 안 올랐다")
        // 가속을 쥐고 달린다 — 4초마다 손을 떼고 브레이크를 0.3초 밟았다가 다시 가속.
        var gasDown = false
        var brakes = 0
        var frame = 0
        val limit = 60 * 150
        while (frame < limit && r.game.phase != HillGame.Phase.Result) {
            val running = r.game.phase == HillGame.Phase.Running
            if (running && !gasDown) {
                r.gas.performTouchInput { down(GAS_FINGER, center) }
                gasDown = true
            }
            if (running && gasDown && frame % 240 == 200) {
                r.gas.performTouchInput { up(GAS_FINGER) }
                gasDown = false
                r.brake.performTouchInput { down(BRAKE_FINGER, center) }
                r.frames(2)
                assertTrue(r.game.brakeHeld || r.game.phase != HillGame.Phase.Running, "판 중 브레이크가 엔진에 안 들어갔다")
                r.frames(16)
                r.brake.performTouchInput { up(BRAKE_FINGER) }
                brakes += 1
            }
            r.frame()
            frame += 1
        }
        assertEquals(HillGame.Phase.Result, r.game.phase, "${limit}장 안에 판이 안 끝났다(거리 ${r.game.distanceMeters} m)")
        val first = r.game.distanceMeters
        val reason = r.game.endReason
        assertTrue(first >= 20, "손가락으로 간 거리가 너무 짧다: $first m")
        assertTrue(brakes >= 1, "브레이크를 한 번도 안 밟았다")
        assertTrue(r.controller.gameOverSerial >= 1, "판 끝 신호가 없다")
        // 결과 카드: 페달은 죽어 있다(보조 기술에도 '사용 중지') — 밟아도 판이 안 선다.
        if (gasDown) r.gas.performTouchInput { up(GAS_FINGER) }
        r.frames(2)
        assertTrue(SemanticsProperties.Disabled in r.gas.fetchSemanticsNode().config, "결과 화면인데 가속 페달이 살아 있다")
        r.gas.performTouchInput { down(GAS_FINGER, center) }
        r.frames(3)
        r.gas.performTouchInput { up(GAS_FINGER) }
        assertEquals(HillGame.Phase.Result, r.game.phase, "결과 화면의 페달이 판을 바꿨다")
        // [다시] = 캔버스 누름 → 시작 전 → 가속을 밟으면 새 판.
        r.canvas.performTouchInput { click(center) }
        r.frames(2)
        assertEquals(HillGame.Phase.Ready, r.game.phase, "결과 카드를 눌렀는데 [다시]가 안 됐다")
        val serial1 = r.controller.roundSerial
        r.gas.performTouchInput { down(GAS_FINGER, center) }
        r.frames(60)
        assertEquals(HillGame.Phase.Running, r.game.phase, "다시 판에서 가속을 밟았는데 출발하지 않았다")
        assertTrue(r.controller.roundSerial > serial1, "다시 판의 판 번호가 안 올랐다")
        assertTrue(r.game.car.cx > r.game.car.originX, "다시 판에서 차가 안 간다")
        r.gas.performTouchInput { up(GAS_FINGER) }
        r.frames(2)
        println("HILL-SOLO run: ${first} m · 끝 $reason · 걸음 $frame 장 · 브레이크 $brakes 번 · 다시 판 출발 OK")
    }
}
