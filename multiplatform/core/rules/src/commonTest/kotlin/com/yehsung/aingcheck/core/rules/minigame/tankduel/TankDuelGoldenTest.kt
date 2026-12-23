// 원본: Tests/checkTests/GoldenExport/games-tetris-minigame/GoldenExportTankDuel.swift(duel-scripts) · TankDuelLockstepTestSupport.swift(brawl)
package com.yehsung.aingcheck.core.rules.minigame.tankduel

import com.yehsung.aingcheck.testkit.golden.Golden
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.boolean
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonPrimitive
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/**
 * 아잉 탱크 1:1 — Kotlin 엔진이 Swift 와 비트로 같다(골든 `tank-duel/duel-scripts` 11판). 칸의 입력(씨앗 · 지도 · 대본 열쇠 · 규칙)에서
 * 판을 다시 돌려 1초마다 지문 · 점수 틱 · 끝 걸음 · 점수 · 이긴 자리 · 끝 까닭 · 끝 상태 값 전부를 견준다.
 */
class TankDuelGoldenTest {
    private fun str(o: JsonObject, k: String): String = (o[k] as JsonPrimitive).content
    private fun hex(v: ULong): String = "0x" + v.toString(16).padStart(16, '0')

    @Test
    fun duelScriptsMatchSwift() {
        val file = Golden.load("tank-duel/duel-scripts")
        assertEquals(11, file.cases.size, "골든 판 수")
        for (c in file.cases) {
            val id = str(c, "id")
            val seed = str(c, "seed").removePrefix("0x").toULong(16)
            val mapIndex = c["mapIndex"]!!.jsonPrimitive.int.let { if (it < 0) null else it }
            val key = str(c, "scriptKey").toULong()
            val still = c["still"]!!.jsonPrimitive.boolean
            val r = str(c, "rules").split(" ").map { it.toInt() }
            val rules = TankDuelRules(r[0], r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8], r[9], r[10])
            val g = TankDuelEngine(seed, rules, mapIndex)
            val script: (Long, Int) -> TankDuelInput = if (still) { _, _ -> TankDuelInput.none } else brawl(key)
            val fps = mutableListOf<ULong>()
            val points = mutableListOf<Int>()
            while (!g.isFinished && g.tickNo < 60_000) {
                val t = (g.tickNo + 1).toLong()
                g.step(script(t, 0), script(t, 1))
                if (g.events and (TankDuelEvents.point or TankDuelEvents.trade) != 0) points += g.tickNo
                if (g.tickNo % 60 == 0) fps += g.fingerprint
            }
            val res = g.result
            val got = mapOf(
                "resolvedMap" to g.mapIndex.toString(),
                "fpEverySecond" to fps.joinToString(" ") { hex(it) },
                "pointTicks" to points.joinToString(" "),
                "endTick" to (res?.tick ?: -1).toString(),
                "scores" to (res?.scores ?: emptyList()).joinToString(" "),
                "winner" to (if (res == null) -1 else (res.winner ?: 2)).toString(),
                "end" to (res?.end?.rawValue ?: 0).toString(),
                "fingerprint" to hex(g.fingerprint),
                "finalValues" to g.fingerprintValues().joinToString(" "),
            )
            val bad = got.filter { (k, v) -> str(c, k) != v }
            assertTrue(
                bad.isEmpty(),
                file.failure(id, bad.entries.joinToString("\n") { (k, v) -> "$k: 골든 ${str(c, k).take(160)} · Kotlin ${v.take(160)}" }),
            )
        }
    }

    @Test
    fun mapsAreWellFormed() {
        for ((i, m) in TankDuelMaps.all.withIndex()) {
            val p = m.parse()
            assertTrue(p != null, "지도 $i(${m.name}) 를 못 읽었다")
            val (cells, spawns) = p!!
            for (c in cells.indices) assertEquals(cells[c], cells[cells.size - 1 - c], "지도 $i 점대칭이 아니다: 칸 $c")
            assertEquals(cells.size - 1 - spawns[0], spawns[1])
        }
    }

    companion object {
        private const val GAMMA: ULong = 0x9E3779B97F4A7C15uL

        fun mix64(value: ULong): ULong {
            var z = value
            z = (z xor (z shr 30)) * 0xBF58476D1CE4E5B9uL
            z = (z xor (z shr 27)) * 0x94D049BB133111EBuL
            return z xor (z shr 31)
        }

        private val moves = intArrayOf(0, 1, 2, 4, 8, 5, 10, 8)

        /** brawl(key): seg = t / 12 — 골든 spec `script`. */
        fun brawl(key: ULong): (Long, Int) -> TankDuelInput = { t, seat ->
            val seg = (t / 12).toULong()
            val r = mix64(key + GAMMA * (2uL * seg + seat.toULong() + 1uL))
            val move = moves[(r and 7uL).toInt()]
            val aim = if ((r shr 8) and 3uL != 0uL) ((r shr 16) and 255uL).toInt() else null
            var fire = false
            var mine = false
            if (t % 12 == 0L) {
                fire = (r shr 24) and 1023uL < 520uL
                mine = (r shr 34) and 1023uL < 30uL
            }
            TankDuelInput(move, aim, fire, mine)
        }
    }
}
