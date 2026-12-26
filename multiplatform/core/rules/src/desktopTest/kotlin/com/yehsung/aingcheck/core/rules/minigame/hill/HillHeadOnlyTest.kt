package com.yehsung.aingcheck.core.rules.minigame.hill

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.long
import java.io.File
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.floor
import kotlin.math.hypot
import kotlin.math.sin
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

// 언덕 드라이브 — 머리가 땅에 닿을 때만 넘어진다(12-25 · 대표 #d_SirxW9zVBNVU "머리가 땅에 닿을 때만 끝나게 하기"). 맥 · 아이폰 `HillHeadOnlyTests` 와 같은 시험.
// 고치기 전: ① 바퀴가 처음 닿는 걸음에 땅과 45° 넘게 벌어지면 끝 · ② 낭떠러지 밑에서 9 m/s 넘게 박으면 끝. 땅의 기울기를 차 앞뒤 1 m 로 재서
// 골짜기 · 다리 · 웅덩이 가장자리에서는 벽을 기울기로 읽었다 — 눈에는 8° 기운 차가 넘어졌다(이용자 제보 셋).
// 판(누름 대본)은 골든 `contract/hill-stunt/hill-stunt.json` 의 `old` 가 달린 것 여섯 — 앞 규칙이 끝낸 걸음 · 까닭 · 그때 머리와 땅 사이(cm).
class HillHeadOnlyTest {
    private val runs: List<JsonObject> by lazy {
        val mpRoot = File(requireNotNull(System.getProperty("aingcheck.mpRoot")) { "aingcheck.mpRoot 가 없다 — Gradle 시험 작업으로 돌린다" })
        val golden = Json.parseToJsonElement(File(mpRoot.parentFile, "contract/hill-stunt/hill-stunt.json").readText()).jsonObject
        golden["runs"]!!.jsonArray.map { it.jsonObject }
    }

    private fun JsonObject.int(key: String): Int = this[key]!!.jsonPrimitive.long.toInt()
    private fun JsonObject.text(key: String): String = this[key]!!.jsonPrimitive.content
    private fun JsonObject.inputs(): List<Int> = this["inputs"]!!.jsonArray.map { it.jsonPrimitive.long.toInt() }

    /** 머리 원(차체 로컬 (−0.25, 0.80) · 반지름 0.32 m)과 땅 꺾은선 사이(m). 땅에 묻히면 음수. 엔진 셈을 쓰지 않고 실수로 다시 잰다. */
    private fun headGap(car: HillCar, terrain: HillTerrain): Double {
        val a = car.a / Q * 2 * PI
        val x = car.cx / Q - 0.25 * cos(a) - 0.8 * sin(a)
        val y = car.cy / Q - 0.25 * sin(a) + 0.8 * cos(a)
        var best = Double.POSITIVE_INFINITY
        val n0 = floor(x * 2).toLong()
        for (n in n0 - 3..n0 + 3) {
            val x0 = n / 2.0
            val y0 = terrain.nodeHeight(n) / Q
            val dy = terrain.nodeHeight(n + 1) / Q - y0
            val t = (((x - x0) * 0.5 + (y - y0) * dy) / (0.25 + dy * dy)).coerceIn(0.0, 1.0)
            val d = hypot(x - x0 - t * 0.5, y - y0 - t * dy)
            val under = x >= x0 && x < x0 + 0.5 && y < y0 + dy * (x - x0) * 2
            best = minOf(best, if (under) -d else d)
        }
        return best - 0.32
    }

    private fun degrees(a: Long): Double {
        val d = (a and HillFixed.turnMask) / Q * 360
        return if (d > 180) d - 360 else d
    }

    /** 한 걸음 두고, 넘어졌다면 머리가 닿아서인지 · 안 넘어졌다면 머리가 떠 있는지 본다. 널이 떨어지면 땅이 바뀌므로 걸음 앞의 땅으로 잰다. */
    private fun step(g: HillGame, gas: Boolean, brake: Boolean): String? {
        g.setControls(gas = gas, brake = brake)
        val ground = g.terrain
        val wasResting = g.respawnTicksLeft > 0
        val crashes = g.crashCount
        g.step()
        if (wasResting || g.stunt?.loop != null) return null
        val gap = headGap(g.car, ground)
        val place = "걸음 ${g.tick} · ${g.score} m · 각 ${degrees(g.car.a).toInt()}° · 머리와 땅 사이 ${(gap * 100).toInt()} cm · 까닭 ${g.crashCause}"
        if (g.car.crashed != (gap < 0) && abs(gap) > 0.003) {
            return (if (g.car.crashed) "머리가 떠 있는데 넘어졌다" else "머리가 닿았는데 안 넘어졌다") + " — " + place
        }
        if (g.crashCause == HillStuntCause.landing || g.crashCause == HillStuntCause.hard) return "없앤 까닭이 나왔다 — $place"
        val fell = g.crashCause == HillStuntCause.pit || g.crashCause == HillStuntCause.gap || g.crashCause == HillStuntCause.short
        if ((g.endReason == HillGame.EndReason.crashed || g.crashCount > crashes) && !g.car.crashed && !fell) {
            return "빠지지도 머리가 닿지도 않았는데 끝났다 — $place"
        }
        return null
    }

    /** 제보 셋 + 세게 박음: 앞 규칙이 끝낸 걸음에 머리는 1.4 m 넘게 떠 있고, 이제 그 뒤로 10초를 더 달린다. */
    @Test
    fun reportedRunsKeepGoing() {
        val tapes = runs.filter { it["old"] != null }
        assertEquals(
            listOf("reportSmallTilt", "reportSmallTilt", "reportAirBrake", "reportAirBrake", "reportTilt", "reportHard"),
            tapes.map { it.text("bot") },
        )
        for (tape in tapes) {
            val label = "${tape.text("bot")} ${tape.text("seed")}"
            val old = tape["old"]!!.jsonObject
            val g = HillGame(tape.text("seed").toULong(), HillGame.Mode.Solo, HillGame.Course.stunt)
            g.action()
            var steps = 0
            var atOldEnd = 0
            val inputs = tape.inputs()
            for (i in 0 until inputs.size - 1 step 2) repeat(inputs[i + 1]) {
                val bad = step(g, gas = inputs[i] and 1 != 0, brake = inputs[i] and 2 != 0)
                assertEquals(null, bad, label)
                steps += 1
                if (steps == old.int("tick")) {
                    atOldEnd = g.score
                    assertTrue(abs((headGap(g.car, g.terrain) * 100).toInt() - old.int("headGapCm")) <= 2, "$label 머리 높이")
                    assertTrue(g.phase == HillGame.Phase.Running && !g.car.crashed, "$label: 머리가 ${old.int("headGapCm")} cm 떠 있는데 끝났다")
                }
            }
            assertEquals(old.int("tick") + 1_200, steps, label)
            assertTrue(g.phase == HillGame.Phase.Running && g.score > atOldEnd + 50, "$label: $atOldEnd → ${g.score} m")
        }
    }

    /** 하루 코스 28일 · 가속만: 모두 머리가 닿아 끝나고 '머리가 닿았어요' 가 뜬다. */
    @Test
    fun gasOnlyEndsAtTheHead() {
        for (day in 1..28) {
            val g = HillGame((20_261_200 + day).toULong(), HillGame.Mode.Solo, HillGame.Course.stunt)
            while (g.phase == HillGame.Phase.Ready || g.phase == HillGame.Phase.Running) {
                assertEquals(null, step(g, gas = true, brake = false), "12월 ${day}일")
            }
            assertTrue(g.endReason == HillGame.EndReason.crashed && g.car.crashed, "12월 ${day}일 끝 ${g.endReason}")
            assertEquals("머리가 닿았어요", HillStuntText.endBubble(g))
            assertFalse(HillStuntText.isShout(g))
            val score = g.score
            while (g.phase != HillGame.Phase.Result) g.step()
            assertEquals(score, g.score)
            assertEquals(null, HillStuntText.endBubble(g))
        }
    }

    /** 아무렇게나 누른 판 24개(혼자 · 1:1): 걸음마다 넘어짐 = 머리가 땅에 닿음. */
    @Test
    fun crashMeansHeadOnEveryStep() {
        for (k in 0 until 24) {
            var x = (k + 1).toULong() * 0x9E37_79B9_7F4A_7C15uL
            fun roll(n: Int): Int {
                x = x xor (x shl 13)
                x = x xor (x shr 7)
                x = x xor (x shl 17)
                return (x % n.toULong()).toInt()
            }
            val g = HillGame((20_261_201 + k).toULong(), if (k % 3 == 0) HillGame.Mode.duelStandard else HillGame.Mode.Solo, HillGame.Course.stunt)
            g.action()
            val cap = (7 + roll(8)).toLong() * HillFixed.one / 120
            var gas = true
            var brake = false
            var left = 0
            while (g.phase == HillGame.Phase.Running && g.tick < 9_000) {
                if (left == 0) {
                    left = 12 + roll(36)
                    val r = roll(3)
                    gas = if (g.car.airborne) r == 0 else g.car.cvx < cap
                    brake = g.car.airborne && r == 1
                }
                left -= 1
                assertEquals(null, step(g, gas, brake), "판 $k")
            }
            assertTrue(g.tick > 600, "판 $k 가 너무 짧아 본 것이 없다")
        }
    }

    /** 코를 세운 채 끼어도 커피가 떨어지면 끝난다 — 간 거리는 남고 '커피가 떨어졌어요' 가 뜬다. */
    @Test
    fun stuckCarEndsWhenTheCoffeeRunsOut() {
        val run = runs.first { it.text("bot") == "stuck" }
        val g = HillGame(run.text("seed").toULong(), HillGame.Mode.Solo, HillGame.Course.stunt)
        g.action()
        var still = 0
        var bubble: String? = null
        var last = g.car.cx
        val inputs = run.inputs()
        for (i in 0 until inputs.size - 1 step 2) repeat(inputs[i + 1]) {
            g.setControls(gas = inputs[i] and 1 != 0, brake = inputs[i] and 2 != 0)
            g.step()
            if (g.phase == HillGame.Phase.Running) {
                still = if (HillFixed.magnitude(g.car.cx - last) < HillFixed.one / 500 && abs(degrees(g.car.a)) > 60) still + 1 else 0
                last = g.car.cx
            } else {
                bubble = bubble ?: HillStuntText.endBubble(g)
            }
        }
        assertTrue(still > 1_200, "10초 넘게 선 채 끼는 판이어야 한다($still 걸음)")
        assertTrue(g.phase == HillGame.Phase.Result && g.endReason == HillGame.EndReason.outOfCoffee && g.car.fuel == 0 && !g.car.crashed)
        assertEquals(215, g.score)
        assertEquals("커피가 떨어졌어요", bubble)
    }

    /** 1:1 다시 선 차는 넘어지기 전에 공중에서 돈 각을 안 이어받는다 — 다시 서고 1초 안에 공짜 한 바퀴가 없다. */
    @Test
    fun respawnForgetsTheAirTurn() {
        val tapes = runs.filter { it.text("bot") == "respawnNoFlip" }
        assertEquals(2, tapes.size)
        for (run in tapes) {
            val g = HillGame(run.text("seed").toULong(), HillGame.Mode.duelStandard, HillGame.Course.stunt)
            g.action()
            var respawnedAt = -1
            var seen = g.eventCount
            val inputs = run.inputs()
            for (i in 0 until inputs.size - 1 step 2) repeat(inputs[i + 1]) {
                g.setControls(gas = inputs[i] and 1 != 0, brake = inputs[i] and 2 != 0)
                g.step()
                for (e in g.events(seen)) {
                    if (e.kind is HillGame.Event.Kind.Respawn) {
                        respawnedAt = e.tick
                        assertEquals(0L, g.stunt?.airRot, "다시 섰는데 돈 각이 남았다")
                    }
                    if (e.kind is HillGame.Event.Kind.Flip && respawnedAt >= 0) {
                        assertTrue(e.tick - respawnedAt > 120, "다시 서고 ${e.tick - respawnedAt} 걸음에 공짜 한 바퀴")
                    }
                }
                seen = g.eventCount
            }
            assertTrue(respawnedAt >= 0)
        }
    }

    /** 1:1 물리 판 번호 4 — 넘어지는 때가 다른 앞 앱(3)과는 한 판을 못 한다. */
    @Test
    fun physicsVersion() {
        assertTrue(HillCourse.physicsVersion == 4 && HillCourse.terrainVersion == 2)
    }

    private companion object {
        const val Q = 16_777_216.0
    }
}
