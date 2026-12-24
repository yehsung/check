package com.yehsung.aingcheck.core.stores

import com.yehsung.aingcheck.core.rules.lockstep.BumpSoccerDuelReport
import com.yehsung.aingcheck.core.rules.lockstep.TankDuelReport
import com.yehsung.aingcheck.core.stores.bumpsoccer.finalBody
import com.yehsung.aingcheck.core.stores.tankduel.finalBody
import kotlin.test.Test
import kotlin.test.assertEquals

/** 판 22 — 탱크 · 축구 1:1 의 최종 보고: 늦음 값이 음수면 0 으로 보낸다(맥 · 아이폰과 같게). 나머지 값과 모름(null)은 그대로다. */
class DuelFinalLateValuesTest {
    private val cases = listOf((-3L to -1L) to (0L to 0L), (-2L to 4L) to (0L to 4L), (0L to 7L) to (0L to 7L), (null to null) to (null to null))

    @Test
    fun negativeLateValuesAreSentAsZero() {
        for ((given, expected) in cases) {
            val tank = TankDuelReport("L", 5, 3, 900, "aa", "bb", "target", given.first, given.second).finalBody()
            assertEquals(expected, tank.lateP50 to tank.lateP95, "탱크 $given")
            assertEquals(listOf<Any>("L", 5L, 3L, 900L, "aa", "bb", "target"), listOf(tank.winnerSide, tank.scoreL, tank.scoreR, tank.endTick, tank.fp, tank.chain, tank.reason))
            val soccer = BumpSoccerDuelReport("R", 1, 2, 800, "cc", "dd", "time", given.first, given.second).finalBody()
            assertEquals(expected, soccer.lateP50 to soccer.lateP95, "축구 $given")
        }
    }
}
