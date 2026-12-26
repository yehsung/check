// 원본: 없음 — Kotlin 만의 복제 계약. Swift HillGame · HillCar 는 값 타입이라 대입이 곧 복제이고, Kotlin 은 참조라
// HillGame.copy() · HillGame.car(읽을 때마다 사본) · HillCar.copy() 가 그 몫을 한다. 엔진: minigame/hill/HillGame.kt · HillCar.kt.
package com.yehsung.aingcheck.core.rules.minigame.hill

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotEquals
import kotlin.test.assertTrue

/**
 * 복제가 판 상태를 **빠짐없이** 옮기고(같은 입력이면 결과까지 같은 판) 원본과 **엮이지 않는다**(한쪽을 돌려도 다른 쪽은 그대로).
 * 골든([HillGoldenTest])은 Swift 값 타입과 견주므로 이 Kotlin 만의 길을 재지 않는다 — 그래서 따로 잰다. 복제가 빠뜨리기 쉬운 칸이
 * 살아 있는 순간을 고른다: 1:1 넘어짐 멈춤 한가운데(다시 설 x · 남은 멈춤 걸음) · 걸음 누적기 500.
 */
class HillGameCopyTest {
    private fun poseFields(p: HillGame.Pose): List<Long> =
        listOf(p.cx, p.cy, p.a, p.rearX, p.rearY, p.frontX, p.frontY, p.rearSpin, p.frontSpin, p.wob, p.camX, p.camY, p.zoom)

    /** 판 지문 34칸 + 지문에 없는 칸 전부(씨앗 · 판 종류 · 지형 · 누적기 · 누름 · 끝 까닭 · 단계 · 다시 설 x · 넘어진 수 · 차 꼬리 · 장 둘 · 사건). */
    private fun dump(g: HillGame): List<Any?> {
        val car = g.car
        return listOf(
            g.fingerprintFields, g.seed, g.mode, g.terrain, g.phase, g.accumulator, g.gasHeld, g.brakeHeld, g.endReason, g.stage,
            g.respawnX, g.crashCount, g.crashStreak, g.crashMaxX, listOf(car.tick, car.contacts, car.airborne, car.crashed, car.originX),
            poseFields(g.previousPose), poseFields(g.pose), g.recentEvents, g.eventCount,
        )
    }

    /** 1:1 가속만 판(씨앗 20261206)을 첫 넘어짐 멈춤 한가운데(남은 200걸음)까지 돌리고, 걸음 없이 누적기 500 을 남긴다. */
    private fun midRespawn(): HillGame {
        val g = HillGame(20_261_206uL, HillGame.Mode.duelStandard)
        g.setControls(gas = true, brake = false)
        g.action()
        var n = 0
        while (g.respawnTicksLeft != 200 && n < 20_000) {
            if (g.phase == HillGame.Phase.Running) g.setControls(gas = true, brake = false)
            g.step()
            n += 1
        }
        g.advance(500)
        assertTrue(
            g.respawnTicksLeft == 200 && g.accumulator == 500 && g.crashCount == 1 && g.phase == HillGame.Phase.Running,
            "기준 판이 멈춤 한가운데가 아니다(남은 멈춤 ${g.respawnTicksLeft} · 누적기 ${g.accumulator} · 넘어짐 ${g.crashCount})",
        )
        return g
    }

    @Test
    fun copyCarriesEveryFieldAndStaysInStepToTheResult() {
        val a = midRespawn()
        val b = a.copy()
        assertTrue(a !== b, "복제가 같은 객체다 — 아래 비교가 공허하다")
        assertEquals(a, b)
        assertEquals(dump(a), dump(b))
        // 같은 입력이면 결과까지 같은 판 — 다시 설 x · 남은 멈춤 · 지형이 옮겨지지 않았으면 4 m 뒤 다시 서기에서 갈린다.
        var frames = 0
        while (a.phase != HillGame.Phase.Result && frames < 30_000) {
            for (g in listOf(a, b)) {
                if (g.phase == HillGame.Phase.Running) g.setControls(gas = true, brake = false)
                g.advance(1_250)
            }
            assertEquals(dump(a), dump(b), "걸음 ${a.tick} 에서 복제가 갈렸다")
            frames += 1
        }
        assertEquals(HillGame.Phase.Result, b.phase)
        assertEquals(HillGame.EndReason.goal, b.endReason)
        assertTrue(b.crashCount >= 2, "다시 선 뒤 한 번 더 넘어지는 길을 지나지 않았다(${b.crashCount})")
    }

    @Test
    fun copyAndCarReadAreIndependentOfTheOriginal() {
        val a = midRespawn()
        val before = dump(a)
        val b = a.copy()
        repeat(400) { b.step() }
        assertNotEquals(before, dump(b), "복제가 한 걸음도 안 갔다 — 비교가 공허하다")
        assertEquals(before, dump(a), "복제를 돌렸더니 원본이 바뀌었다")
        // 차 읽기 값은 사본이다 — 고쳐도 판은 그대로.
        val car = a.car
        car.fuel = 0
        car.rear.x += 1L
        car.cx += 1L
        assertEquals(before, dump(a), "car 읽기 값을 고쳤더니 판이 바뀌었다")
    }
}
