// 원본: Tests/checkTests/HillDuelRespawnTests.swift(588ec6024 · b662d9247) — 언덕 1:1 넘어진 뒤 다시 서는 자리. 경계값 표는 두 엔진이 같다.
package com.yehsung.aingcheck.core.rules.minigame.hill

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

/**
 * 고치기 전에는 늘 넘어진 자리 4 m 뒤에 속도 0 으로 섰다. 첫 점프대에서는 그 자리가 오르막 위라, 가속만 쥔 사람이 판이 끝날 때까지
 * 되풀이해 넘어졌다(잰 코스 317개 가운데 316개). 웅덩이 받이 위에서는 공중에서 수평을 맞추는 사람도 갇혔다(6개).
 */
class HillDuelRespawnTest {
    /** 시험 씨앗 · 큰 씨앗 · 날짜 씨앗 셋 · 웅덩이로 물러서는 씨앗 · 다리를 되건너는 씨앗 둘. */
    private val seeds = listOf(20_261_221uL, 5_763_585_541_383_647uL, 20_261_224uL, 20_261_231uL, 20_270_105uL,
        5_965_963_272_486_297uL, 3_881_117_159_987_815uL, 327_236_568_848_720uL)
    /** 고치기 전에 수평 손도 판 끝까지 갇히던 씨앗 여섯. */
    private val levelTrapSeeds = listOf(7_758_085_746_791_506uL, 6_030_494_186_537_598uL, 8_675_048_586_123_854uL,
        5_815_233_461_737_531uL, 7_536_291_477_898_854uL, 546_621_957_717_351uL)

    private val node = HillTerrain.node
    private val one = HillFixed.one

    private class Crash(val x: Long, val maxX: Long, val fell: Boolean, val streak: Int, val zone: Int?, val stand: Long)
    private class Run(val game: HillGame, val crashes: List<Crash>)

    private val gas: (HillCar) -> Pair<Boolean, Boolean> = { true to false }

    /** 땅 = 가속, 공중 = ±8° 밖이면 되돌린다. */
    private val level: (HillCar) -> Pair<Boolean, Boolean> = { car ->
        if (!car.airborne) {
            true to false
        } else {
            var a = car.a and HillFixed.turnMask
            if (a >= HillFixed.turn / 2) a -= HillFixed.turn
            when {
                a > HillFixed.turn / 45 -> false to true
                a < -HillFixed.turn / 45 -> true to false
                else -> false to false
            }
        }
    }

    /** 판 끝까지 몰고 넘어질 때마다 적는다. 멈춘 3초 동안 연료 · 거리가 그대로인지도 본다. */
    private fun play(seed: ULong, mode: HillGame.Mode = HillGame.Mode.duelStandard, hand: (HillCar) -> Pair<Boolean, Boolean>): Run {
        val g = HillGame(seed, mode, HillGame.Course.stunt)
        g.action()
        val crashes = ArrayList<Crash>()
        var seen = 0
        while (g.phase == HillGame.Phase.Running) {
            val (gasOn, brakeOn) = hand(g.car)
            g.setControls(gas = gasOn, brake = brakeOn)
            g.step()
            if (g.crashCount == seen) continue
            seen = g.crashCount
            val car = g.car
            val zone = g.terrain.stunt?.zoneAtX(car.cx)
            val cause = g.crashCause
            val fell = cause == HillStuntCause.pit || cause == HillStuntCause.gap || cause == HillStuntCause.loop ||
                (cause == HillStuntCause.short && zone?.piece == HillStuntPiece.pit)
            val streak = g.crashStreak
            val distance = car.distanceMeters
            while (g.phase == HillGame.Phase.Running && g.respawnTicksLeft > 0) g.step()
            if (g.phase != HillGame.Phase.Running) break
            assertTrue(g.car.fuel == car.fuel && g.car.distanceMeters == distance, "멈춘 동안 연료 · 거리가 바뀌었다")
            crashes += Crash(car.cx, car.maxX, fell, streak, zone?.index, g.car.cx)
        }
        return Run(g, crashes)
    }

    /** [x] 에서 넘어졌을 때 실제로 다시 설 x 와 되살릴 다리. */
    private fun stand(course: HillStuntCourse, game: HillGame, x: Long, step: Int = 0, furthest: Long = x): Pair<Long, Int?> {
        val s = HillStuntState()
        val car = game.car
        car.placeUpright(x, game.terrain)
        car.maxX = furthest
        val target = course.crashRespawnX(s, car, step * HillGame.duelSetback)
        return (target - HillGame.duelRespawnBack) to s.bridgeReset
    }

    @Test
    fun gasOnlyPassesTheFirstKicker() {
        for (seed in seeds) {
            val run = play(seed, hand = gas)
            val zone = run.game.terrain.stunt!!.zones[1]
            assertEquals(HillStuntPiece.kicker, zone.piece)
            assertTrue(run.game.car.maxX > zone.endN * node, "씨앗 $seed: ${run.game.car.distanceMeters} m 에서 끝났다")
            assertTrue(run.crashes.count { it.zone == 1 && !it.fell } < 3, "씨앗 $seed: 첫 점프대에서 되풀이해 넘어졌다")
        }
    }

    @Test
    fun levelHandIsNeverStuckAtTheEnd() {
        for (seed in levelTrapSeeds) {
            val g = play(seed, hand = level).game
            assertTrue(g.crashStreak < 3, "씨앗 $seed: 같은 곳에서 ${g.crashStreak + 1}번 잇달아 넘어진 채 끝났다")
        }
    }

    /** 물러서기에는 끝이 있고(출발점 · 가장 멀리 간 곳에서 28 m), 10 m 넘게 나아가면 처음 거리(4 m)로 돌아온다. 넘어져서 앞으로 가는 몫은 1.5 m 까지다. */
    @Test
    fun setbackIsBoundedAndCrashingNeverPays() {
        for (seed in seeds + levelTrapSeeds) {
            val course = HillStuntCourse(seed)
            val runUps = course.zones.map {
                (if (it.piece == HillStuntPiece.pit) it.lipN - 20 else it.startN - 40) * node - HillGame.duelRespawnBack
            }.toSet()
            val origin = HillGame(seed, HillGame.Mode.duelStandard, HillGame.Course.stunt).car.originX
            for (hand in listOf(gas, level)) {
                var previous: Crash? = null
                for (c in play(seed, hand = hand).crashes) {
                    val p = previous
                    assertEquals(if (p != null && c.maxX - p.maxX < 10 * one) p.streak + 1 else 0, c.streak, "씨앗 $seed 잇달아 넘어진 수")
                    assertTrue(c.stand >= origin, "씨앗 $seed: 출발점보다 뒤에 섰다")
                    assertTrue(c.stand <= c.x + HillStunt.LAND_IN, "씨앗 $seed: 넘어져서 앞으로 갔다")
                    if (!c.fell && c.stand !in runUps) {
                        assertTrue(c.stand >= maxOf(origin, minOf(c.x - 4 * one, c.maxX - 28 * one)), "씨앗 $seed: 너무 멀리 물러섰다")
                        if (c.streak == 0) assertTrue(c.stand >= maxOf(origin, c.x - 4 * one), "씨앗 $seed: 처음인데 4 m 넘게 물러섰다")
                    }
                    previous = c
                }
            }
        }
    }

    @Test
    fun firstCrashAtTheKickerStandsWhereTheGapCanBeCleared() {
        for (seed in seeds) {
            val course = HillStuntCourse(seed)
            val z = course.zones[1]
            val game = HillGame(seed, HillGame.Mode.duelStandard, HillGame.Course.stunt)
            val landX = z.landN * node
            for (x in listOf(landX, landX + one, landX + one * 11 / 2)) {
                val at = stand(course, game, x).first
                assertEquals(landX + HillStunt.cm(150), at)
                val car = game.car
                car.placeUpright(at, game.terrain)
                assertTrue(car.rear.x >= landX, "뒷바퀴가 골 위에 뜬다")
            }
            assertEquals(landX + 3 * one, stand(course, game, landX + 7 * one).first)
            // 골 앞: 받이 바로 앞 · 입술 · 오르막 시작 · 오르막 2 m 앞.
            val runUp = (z.startN - 40) * node - HillGame.duelRespawnBack
            val ramp = z.rampN * node
            for (x in listOf(landX - 1, z.lipN * node, ramp, ramp - 2 * one)) assertEquals(runUp, stand(course, game, x).first)
            // 그보다 앞 · 다른 조각은 그대로 4 m 뒤.
            assertEquals(ramp - 6 * one - 1, stand(course, game, ramp - 2 * one - 1).first)
            for (k in listOf(0, 2, 6)) {
                val x = (course.zones[k].startN + 10) * node
                assertEquals(x - 4 * one, stand(course, game, x).first)
            }
        }
    }

    @Test
    fun repeatedCrashStepsBackAndAvoidsHoles() {
        for (seed in seeds) {
            val course = HillStuntCourse(seed)
            val game = HillGame(seed, HillGame.Mode.duelStandard, HillGame.Course.stunt)
            // 첫 둔덕(출발 60 m 뒤) 앞은 맨 언덕이다.
            val plain = course.zones[0].startN * node
            for (step in 0..3) assertEquals(plain - (4 + 8 * step) * one, stand(course, game, plain, step).first)
            // 이미 28 m 넘게 뒤에서 넘어졌으면 4 m 만 더.
            assertEquals(plain - 4 * one, stand(course, game, plain, 3, plain + 40 * one).first)
            val kicker = course.zones.first { it.piece == HillStuntPiece.kicker }
            assertEquals(kicker.landN * node + HillStunt.cm(150), stand(course, game, kicker.landN * node + 20 * one, 3).first)
            val pit = course.zones.first { it.piece == HillStuntPiece.pit }
            assertEquals((pit.lipN - 20) * node - 4 * one, stand(course, game, (pit.lipN + pit.widthN) * node + 12 * one, 1).first)
            val bridge = course.zones.first { it.piece == HillStuntPiece.bridge }
            val bridgeEnd = (bridge.anchorN + bridge.spanN + 1) * node
            assertEquals((bridge.startN - 40) * node - 4 * one to bridge.index, stand(course, game, bridgeEnd + 12 * one, 1), "무너진 다리를 되살리지 않는다")
            assertNull(stand(course, game, bridgeEnd + 14 * one, 1).second)
        }
    }

    /** 씨앗 20261221 의 경계값 — 맥 · 아이폰 엔진과 한 칸도 다르면 안 된다(규칙 문서의 표 그대로). */
    @Test
    fun boundaryTableMatchesTheSwiftEngine() {
        class Row(val name: String, val step: Int, val cx: Long, val respawn: Long, val stand: Long, val ahead: Long = 0L, val bridge: Boolean = false)
        val course = HillStuntCourse(20_261_221uL)
        val game = HillGame(20_261_221uL, HillGame.Mode.duelStandard, HillGame.Course.stunt)
        val rows = listOf(
            Row("오르막 2 m 앞보다 1칸 앞", 0, 3_087_007_743L, 3_087_007_743L, 3_019_898_879L),
            Row("오르막 2 m 앞", 0, 3_087_007_744L, 2_617_245_696L, 2_550_136_832L),
            Row("받이보다 1칸 앞", 0, 3_313_500_159L, 2_617_245_696L, 2_550_136_832L),
            Row("받이", 0, 3_313_500_160L, 3_405_774_848L, 3_338_665_984L),
            Row("받이 + 7 m", 0, 3_430_940_672L, 3_430_940_672L, 3_363_831_808L),
            Row("맨 언덕", 0, 1_107_296_256L, 1_107_296_256L, 1_040_187_392L),
            Row("맨 언덕", 1, 1_107_296_256L, 973_078_528L, 905_969_664L),
            Row("맨 언덕", 2, 1_107_296_256L, 838_860_800L, 771_751_936L),
            Row("맨 언덕", 3, 1_107_296_256L, 704_643_072L, 637_534_208L),
            Row("맨 언덕", 4, 1_107_296_256L, 704_643_072L, 637_534_208L),
            Row("맨 언덕 · 가장 멀리 간 곳은 40 m 앞", 3, 1_107_296_256L, 1_107_296_256L, 1_040_187_392L, ahead = 40 * one),
            Row("건넌 점프대 받이 + 20 m", 3, 3_649_044_480L, 3_405_774_848L, 3_338_665_984L),
            Row("웅덩이 끝 + 12 m", 1, 10_192_158_720L, 9_781_116_928L, 9_714_008_064L),
            Row("다리 끝 + 12 m", 1, 7_751_073_792L, 6_937_378_816L, 6_870_269_952L, bridge = true),
            Row("다리 끝 + 14 m", 1, 7_784_628_224L, 7_650_410_496L, 7_583_301_632L),
        )
        for (r in rows) {
            val step = minOf(r.step, HillGame.duelSetbackSteps)
            val (at, bridge) = stand(course, game, r.cx, step, r.cx + r.ahead)
            assertEquals(r.respawn, at + HillGame.duelRespawnBack, "${r.name} · 잇달아 ${r.step} respawnX")
            assertEquals(r.stand, at, "${r.name} · 잇달아 ${r.step} 다시 서는 x")
            assertEquals(r.bridge, bridge != null, "${r.name} 다리 되살림")
        }
    }

    @Test
    fun soloStillEndsAtTheCrash() {
        for (seed in seeds.take(3)) {
            val g = play(seed, HillGame.Mode.Solo, gas).game
            assertTrue(g.crashCount == 0 && g.endReason != null)
        }
    }
}
