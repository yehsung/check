// 원본: Sources/check/MiniGameHill.swift @ wt-hill-1206 d47f80cb(HillGameView — 키 누름 · 틱 · onChange(phase) 확정 · 커피 팝) · 설계서 SPEC-v0.1 §2.8 · §5.3
//
// 언덕 드라이브 폰 구동기를 **이 컨트롤러를 실제로 지나며** 잰다(엔진 계약 시험은 페달 배선 · 출구 · 코스 씨앗을 대신하지 못한다).
// 페달이 굳지 않는 출구 다섯(뗌 · 얼림 · 결과 진입 · 그만두기 · 화면 사라짐은 ui 쪽 시험) 중 구동기 몫을 여기서 본다.
package com.yehsung.aingcheck.core.stores.games

import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.stores.minigame.MiniGamePauseState
import com.yehsung.aingcheck.core.rules.minigame.hill.HillCar
import com.yehsung.aingcheck.core.rules.minigame.hill.HillFixed
import com.yehsung.aingcheck.core.rules.minigame.hill.HillGame
import com.yehsung.aingcheck.core.rules.minigame.hill.HillStuntText
import com.yehsung.aingcheck.core.wire.SwiftDate
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

class HillPlayControllerTest {
    private val t0 = SwiftDate(1_000_000.0)
    private fun at(seconds: Double) = t0.addingTimeInterval(seconds)

    private class Rig(val c: GamesPlayController) {
        val finished = mutableListOf<Int>()
        var started = 0
        var t = 0.0

        /** 60Hz 프레임 [frames] 개. [stop] 이 참이면 거기서 멈춘다. */
        fun drive(frames: Int, stop: ((GamesPlayController) -> Boolean)? = null) {
            repeat(frames) {
                t += 1.0 / 60
                c.tick(SwiftDate(1_000_000.0).addingTimeInterval(t))
                if (stop?.invoke(c) == true) return
            }
        }
    }

    private fun rig(seed: ULong = 20_261_206u): Rig {
        val c = GamesPlayController(MiniGameKind.hill, seed)
        val r = Rig(c)
        c.onFinished = { r.finished += it }
        c.onStarted = { r.started += 1 }
        return r
    }

    /** 페달 누름 = 출발: 시작 전이면 어느 페달이든 판을 켠다 · onStarted 한 번 · 가속이 엔진에 닿는다. 음성 짝: 다른 게임은 페달을 무시한다. */
    @Test
    fun aPedalStartsTheRound() {
        val r = rig()
        assertEquals(HillGame.Phase.Ready, r.c.hill.phase)
        assertFalse(r.c.isPlaying)
        r.c.setHillPedals(gas = true, brake = false)
        assertEquals(HillGame.Phase.Running, r.c.hill.phase, "가속 누름이 판을 켜지 않았다")
        assertTrue(r.c.hill.gasHeld)
        assertFalse(r.c.hill.brakeHeld)
        assertEquals(1, r.started, "onStarted 는 판마다 한 번")
        r.c.tick(at(0.0))
        r.drive(120)
        assertTrue(r.c.score >= 1, "가속 2초에 간 거리가 0 이다(${r.c.score}) — 누름이 엔진에 안 닿았다")
        r.c.setHillPedals(gas = false, brake = false)
        assertFalse(r.c.hill.gasHeld, "뗌이 엔진에 안 닿았다")
        assertEquals(1, r.started)

        val brakeFirst = rig()
        brakeFirst.c.setHillPedals(gas = false, brake = true)
        assertEquals(HillGame.Phase.Running, brakeFirst.c.hill.phase, "브레이크 누름도 출발이다")
        assertEquals(1, brakeFirst.started)

        val flappy = GamesPlayController(MiniGameKind.flappy, 5u)
        val before = flappy.flappy.copy()
        flappy.setHillPedals(gas = true, brake = true)
        flappy.releaseHillPedals()
        assertEquals(before, flappy.flappy, "언덕이 아닌 판을 페달이 건드렸다")
        assertFalse(flappy.isPlaying)
    }

    /** 두 손가락: 가속 + 브레이크를 함께 쥐면 둘 다 엔진에 간다(중립은 엔진 규칙). 하나만 떼면 남은 쪽은 그대로다. */
    @Test
    fun bothPedalsTravelTogether() {
        val r = rig()
        r.c.setHillPedals(gas = true, brake = true)
        assertTrue(r.c.hill.gasHeld && r.c.hill.brakeHeld)
        r.c.setHillPedals(gas = false, brake = true)
        assertFalse(r.c.hill.gasHeld)
        assertTrue(r.c.hill.brakeHeld, "한쪽 뗌이 다른 쪽까지 놓았다")
    }

    /** 12월 25일 묘기 코스를 가속만 쥐고 달리다 떠오른 지 0.1초가 지난 장까지. */
    private fun airborneRig(): Rig {
        val r = rig()
        r.c.replaceForTesting(hill = HillGame(20_261_225u, course = HillGame.Course.stunt))
        r.c.setHillPedals(gas = true, brake = false)
        r.c.tick(at(0.0))
        r.drive(3_000) { it.hill.phase != HillGame.Phase.Running || (it.hill.stunt?.airTicks ?: 0) >= 12 }
        r.c.setHillPedals(gas = false, brake = false)
        assertTrue(r.c.hill.phase == HillGame.Phase.Running && r.c.hill.car.airborne, "떠오른 장을 못 만들었다")
        return r
    }

    private fun degrees(r: Rig): Double = (r.c.hill.car.a and HillFixed.turnMask).let { if (it > HillFixed.turn / 2) it - HillFixed.turn else it } * 360.0 / HillFixed.turn

    /** 〔12-25 · #d_SirxW9zVBNVU〕 공중에서 브레이크: 누르면 엔진 브레이크가 서고 앞으로 숙는다 · 떼면 풀린다 — 손 놓은 판과 견줌. */
    @Test
    fun theAirBrakeReachesTheEngine() {
        val coast = airborneRig()
        val brake = airborneRig()
        assertEquals(coast.c.hill, brake.c.hill, "두 판의 앞부분이 같아야 견줄 수 있다")
        brake.c.setHillPedals(gas = false, brake = true)
        assertTrue(brake.c.hill.brakeHeld && !brake.c.hill.gasHeld)
        coast.drive(6)
        brake.drive(6)
        assertTrue(degrees(brake) < degrees(coast) - 3, "공중 브레이크 0.1초가 차를 앞으로 숙이지 않았다: ${degrees(coast)} → ${degrees(brake)}")
        brake.c.setHillPedals(gas = false, brake = false)
        assertFalse(brake.c.hill.brakeHeld, "뗌이 엔진에 안 닿았다")
    }

    /** 〔12-25〕 가속만 쥔 판: 머리가 닿는 장에 끝나고 그 거리가 한 번 확정된다. */
    @Test
    fun gasOnlyEndsWhenTheHeadTouches() {
        val r = rig()
        r.c.replaceForTesting(hill = HillGame(20_261_225u, course = HillGame.Course.stunt))
        r.c.setHillPedals(gas = true, brake = false)
        r.c.tick(at(0.0))
        r.drive(6_000) { it.hill.phase != HillGame.Phase.Running }
        assertTrue(r.c.hill.endReason == HillGame.EndReason.crashed && r.c.hill.car.crashed && r.c.hill.crashCause == null, "끝 ${r.c.hill.endReason}")
        assertEquals("머리가 닿았어요", HillStuntText.endBubble(r.c.hill))
        val score = r.c.score
        r.drive(3_000) { it.hill.phase == HillGame.Phase.Result }
        assertEquals(listOf(score), r.finished)
        assertEquals(null, HillStuntText.endBubble(r.c.hill))
    }

    /** 얼림: 얼리는 순간 둘 다 놓는다 · 얼어 있는 동안 누름은 버리고 뗌은 받는다 · 풀려도 다시 누르기 전엔 안 밟힌다. */
    @Test
    fun freezingReleasesThePedalsAndPressesAreDeadWhileFrozen() {
        val r = rig()
        r.c.setHillPedals(gas = true, brake = false)
        r.c.tick(at(0.0))
        r.drive(30)
        assertTrue(r.c.hill.gasHeld, "전제: 밟는 중")
        r.c.applyPauseState(MiniGamePauseState.Paused)
        assertFalse(r.c.hill.gasHeld, "얼렸는데 가속이 밟힌 채다 — 풀리는 순간 차가 혼자 달린다")
        r.c.setHillPedals(gas = true, brake = true)
        assertFalse(r.c.hill.gasHeld || r.c.hill.brakeHeld, "얼어 있는 동안 누름이 엔진에 닿았다")
        r.c.applyPauseState(MiniGamePauseState.None)
        assertFalse(r.c.hill.gasHeld, "풀림이 옛 누름을 되살렸다")
        r.c.setHillPedals(gas = true, brake = false)
        assertTrue(r.c.hill.gasHeld, "풀린 뒤 다시 누름은 받아야 한다 — 위 단언이 늘 거짓인 게 아니다")
        r.c.releaseAllKeys()
        assertFalse(r.c.hill.gasHeld, "releaseAllKeys 가 언덕 페달을 놓지 않았다")
    }

    /** [그만두기](endRound): 그때 거리로 확정 · 한 번 알림 · 페달 둘을 놓는다 · 결과 화면. */
    @Test
    fun endingConfirmsTheDistanceAndReleases() {
        val r = rig()
        r.c.setHillPedals(gas = true, brake = false)
        r.c.tick(at(0.0))
        r.drive(120)
        val score = r.c.score
        assertTrue(score >= 1, "전제: 간 거리가 있다")
        assertTrue(r.c.hill.gasHeld, "전제: 밟는 중")
        assertEquals(GamesPlayController.EndOutcome.Confirmed(score), r.c.endRound())
        assertEquals(listOf(score), r.finished)
        assertEquals(HillGame.Phase.Result, r.c.hill.phase)
        assertFalse(r.c.hill.gasHeld || r.c.hill.brakeHeld, "그만둔 판에 페달이 밟힌 채 남았다")
        r.drive(60)
        assertEquals(listOf(score), r.finished, "확정 뒤 틱이 또 알렸다")
    }

    /**
     * 끝 연출 → 결과(코스 끝 10 km): 끝에 들어서는 순간 엔진이 페달을 놓고, 결과에서 페달은 새 판을 열지 않는다(결과의 [다시]는 탭).
     * 결과로 넘어갈 때 onFinished 가 **한 번** 온다(맥 `onChange(of: game.phase)`).
     */
    @Test
    fun theNaturalEndReportsOnceAndPedalsDoNotRestart() {
        val r = rig()
        val game = HillGame(20_261_206u)
        game.startForTesting(HillCar.startX + 9_990L * HillFixed.one) // 골든 course-end 와 같은 자리 · 같은 코스(9,995 m 는 넘어진다)
        r.c.replaceForTesting(hill = game)
        r.c.setHillPedals(gas = true, brake = false)
        assertTrue(r.c.hill.gasHeld, "전제: 밟는 중")
        r.c.tick(at(0.0))
        r.drive(60 * 30) { it.hill.phase != HillGame.Phase.Running }
        assertEquals(HillGame.EndReason.courseEnd, r.c.hill.endReason, "10 km 에서 끝나야 한다(${r.c.hill.phase})")
        assertFalse(r.c.hill.gasHeld, "끝 연출에 들어섰는데 가속이 밟힌 채다")
        assertEquals(emptyList(), r.finished, "끝 연출 중엔 아직 확정이 아니다")
        r.drive(60 * 30) { it.hill.phase == HillGame.Phase.Result }
        assertEquals(HillGame.Phase.Result, r.c.hill.phase)
        assertEquals(listOf(HillGame.maxScore), r.finished)
        val started = r.started
        r.c.setHillPedals(gas = true, brake = false)
        assertEquals(HillGame.Phase.Result, r.c.hill.phase, "결과에서 페달이 새 판을 열었다")
        assertFalse(r.c.hill.gasHeld)
        assertEquals(started, r.started)
        r.c.tap()
        assertEquals(HillGame.Phase.Ready, r.c.hill.phase, "결과의 [다시](탭)는 같은 코스 시작 전이다")
        assertFalse(r.c.hill.gasHeld)
    }

    /** 오늘의 코스: 시작 전 화면 · 출발 순간에 주입 씨앗을 다시 묻는다 · 달리는 중엔 자정이 넘어도 코스를 안 바꾼다. 기준선: 주입이 없으면 처음 씨앗 그대로. */
    @Test
    fun theCourseSeedComesFromTheInjectedClockAtTheStart() {
        val r = rig(seed = 1u)
        var today = 20_261_206uL
        r.c.hillCourseSeed = { today }
        assertEquals(20_261_206uL, r.c.hill.seed, "주입하는 순간 시작 전 판을 오늘 코스로 맞춘다")
        today = 20_261_207uL // 시작 전 화면을 띄운 채 자정을 넘겼다.
        r.c.setHillPedals(gas = true, brake = false)
        assertEquals(20_261_207uL, r.c.hill.seed, "출발 순간에 오늘을 다시 묻지 않았다 — 어제 코스로 달린다")
        today = 20_261_208uL
        r.c.tick(at(0.0))
        r.drive(30)
        r.c.setHillPedals(gas = false, brake = true)
        assertEquals(20_261_207uL, r.c.hill.seed, "달리는 중 코스가 바뀌었다")

        val plain = rig(seed = 77u)
        plain.c.setHillPedals(gas = true, brake = false)
        assertEquals(77uL, plain.c.hill.seed, "기준선: 주입이 없으면 처음 씨앗 그대로다")
    }

    /**
     * 프레임 → 정수 걸음(구동기 `tick` 을 지나며 잰다): 벽시계 1초는 주사율과 상관없이 **120걸음**(60Hz 60장 = 120Hz 120장),
     * 반 초는 60걸음 · 멈췄다 돌아온 첫 프레임(3초 차)은 상한 4걸음 · 뒤로 간 시계는 0걸음. 페달은 안 밟는다(탭 출발 — 차는 서 있다).
     */
    @Test
    fun framesBecomeWholeStepsWhateverTheRefreshRate() {
        fun started(): GamesPlayController {
            val c = GamesPlayController(MiniGameKind.hill, 20_261_206u)
            c.tap()
            assertEquals(HillGame.Phase.Running, c.hill.phase)
            c.tick(at(0.0)) // 기준만 잡는다
            return c
        }
        fun steps(hz: Int, frames: Int): Int {
            val c = started()
            var t = 0.0
            repeat(frames) {
                t += 1.0 / hz
                c.tick(at(t))
            }
            return c.hill.tick
        }
        assertEquals(120, steps(hz = 60, frames = 60), "60Hz 1초")
        assertEquals(120, steps(hz = 120, frames = 120), "120Hz 1초 — 주사율이 빠르기를 바꿨다")
        assertEquals(60, steps(hz = 60, frames = 30), "기준선: 반 초는 60걸음")

        val gap = started()
        gap.tick(at(3.0))
        assertEquals(4, gap.hill.tick, "3초 멈춘 뒤 첫 프레임이 한 프레임 상한(4걸음)을 넘었다")

        val back = started()
        back.tick(at(1.0 / 60))
        assertEquals(2, back.hill.tick)
        back.tick(at(-5.0))
        assertEquals(2, back.hill.tick, "뒤로 간 시계가 걸음을 냈다")
    }

    /**
     * 시작 카드 글자(폰 — 아이폰과 한 벌): 규칙 줄은 코어 한 벌 · 조작 줄에 "누르고 있기"(페달은 탭이 아니다) · 행동 줄은 탭과 페달 둘 다.
     * 기준선: 다른 게임의 조작 줄엔 "누르고 있기"가 없다.
     */
    @Test
    fun theStartCardSaysHoldThePedals() {
        val howTo = GamesMiniGameText.howToPlay(MiniGameKind.hill)
        assertTrue(howTo.startsWith(MiniGameKind.hill.howToPlay + "\n"), howTo)
        assertTrue("누르고 있기" in howTo, howTo)
        assertFalse("누르고 있기" in GamesMiniGameText.howToPlay(MiniGameKind.crossy))
        // 조작 줄은 아이폰과 글자까지 같다(ios-hill 8ccdf0f7) — 예전 "… · 브레이크는 멈춘 뒤 뒤로"는 카드 폭에서 "뒤로"만 홀로 꺾였다.
        assertEquals("아래 페달을 누르고 있기", howTo.substringAfter("\n"))
        assertTrue("탭" in GamesMiniGameText.hillStartAction && "페달" in GamesMiniGameText.hillStartAction)
        // 머리 줄 코스 칩(설계서 §5.3): 씨앗 yyyymmdd 의 월 · 일. 기준선: 다른 날 씨앗은 다른 글자.
        assertEquals("12월 6일 코스", GamesMiniGameText.hillCourseChip(20_261_206u))
        assertEquals("1월 1일 코스", GamesMiniGameText.hillCourseChip(20_270_101u))
        // 실제로 탭이 출발시킨다(행동 줄이 거짓말이 아니다).
        val r = rig()
        r.c.tap()
        assertEquals(HillGame.Phase.Running, r.c.hill.phase, "시작 카드 탭이 출발시키지 않는다 — 행동 줄과 다르다")
        assertFalse(r.c.hill.gasHeld, "탭 출발은 페달을 밟지 않는다")
    }

    /** 커피 줍기 → "커피 가득!" 팝 한 번(사건 번호 · 걸음) + 가벼운 햅틱. 다음 판([다시] · 버림)엔 팝이 안 남는다. */
    @Test
    fun pickingCoffeeShowsThePopOnce() {
        val r = rig()
        val game = HillGame(20_261_206u)
        val cupX = game.coffeeWorld(0).first
        game.startForTesting(cupX - 3L * HillFixed.one)
        r.c.replaceForTesting(hill = game)
        assertNull(r.c.hillCoffeePop)
        r.c.setHillPedals(gas = true, brake = false)
        val serial = r.c.tapSerial
        r.c.tick(at(0.0))
        r.drive(60 * 4) { it.hill.nextCoffee > 0 }
        assertEquals(1, r.c.hill.nextCoffee, "전제: 첫 컵을 지났다")
        val pop = assertNotNull(r.c.hillCoffeePop, "컵을 주웠는데 팝이 없다")
        assertEquals(serial + 1, r.c.tapSerial, "줍기 햅틱은 한 번")
        r.drive(30)
        assertEquals(pop, r.c.hillCoffeePop, "같은 줍기가 팝을 다시 세웠다")
        assertEquals(serial + 1, r.c.tapSerial)
        assertNotEquals(HillGame.Phase.Ready, r.c.hill.phase)
        r.c.endRound()
        r.c.tap()
        assertEquals(HillGame.Phase.Ready, r.c.hill.phase)
        r.c.setHillPedals(gas = true, brake = false)
        assertEquals(HillGame.Phase.Running, r.c.hill.phase)
        assertNull(r.c.hillCoffeePop, "앞 판의 팝이 새 판에 남았다")
    }
}
