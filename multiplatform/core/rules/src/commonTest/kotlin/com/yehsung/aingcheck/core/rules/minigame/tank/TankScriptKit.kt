// 원본: Tests/checkTests/TankTestSupport.swift @ c486406c(대본 세우기 · 다시 돌리기 · 접기) + GoldenExportTank.swift 의 scriptCase
package com.yehsung.aingcheck.core.rules.minigame.tank

import com.yehsung.aingcheck.testkit.golden.Golden
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.boolean
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonPrimitive

/**
 * 골든 대본 한 건(Swift `TankScript`). 대본은 골든 칸(seed · start · scene · rows · bossHP · sets · inputs)에서 다시 세운다 —
 * 맥 고정물 파일을 읽지 않는다(골든이 곧 입력이다). 돌린 결과로 Swift `scriptCase` 와 같은 칸을 지어 골든 칸과 통째로 견준다.
 */
class TankScript(
    val name: String,
    val seed: ULong,
    val start: Int,
    val rows: List<String>,
    val bossHP: Int?,
    val bossPhase2: Boolean?,
    val scene: Boolean,
    val sets: List<List<String>>,
    val inputs: List<Int>,
) {
    class Run(val engine: TankEngine, val fold: ULong, val events: List<Int>, val samples: List<ULong>) {
        /** 사건이 있는 틱마다 (틱, 비트)를 FNV 로 접은 값 · 그런 틱 수. */
        fun eventsFold(): Pair<ULong, Int> {
            val h = TankFNV()
            var n = 0
            for (t in 1 until events.size) {
                if (events[t] == 0) continue
                h.add(t)
                h.add(events[t])
                n += 1
            }
            return Pair(h.value, n)
        }
    }

    fun build(): TankEngine {
        val custom = if (rows.isEmpty()) emptyMap() else mapOf(start to TankStageDef(start, "장면", rows, bossHP, bossPhase2))
        val g = TankEngine(seed, start, custom)
        g.start()
        if (scene) {
            g.phase = TankPhase.PLAYING
            g.phaseLeft = 0
            g.stageTick = 0
        }
        for (op in sets) apply(g, op)
        return g
    }

    fun run(every: Int): Run {
        val g = build()
        val h = TankFNV()
        h.add(g.fingerprint)
        h.add(g.events.toULong())
        val evs = mutableListOf(g.events)
        val samples = mutableListOf<ULong>()
        for ((n, v) in inputs.withIndex()) {
            g.tick(v)
            val fp = g.fingerprint
            h.add(fp)
            h.add(g.events.toULong())
            evs += g.events
            if ((n + 1) % every == 0) samples += fp
        }
        return Run(g, h.value, evs, samples)
    }

    companion object {
        fun apply(g: TankEngine, op: List<String>) {
            val a = op.drop(1).mapNotNull { it.toIntOrNull() }
            when (op[0]) {
                "shell" -> {
                    g.shells += TankShell(g.nextShellId, a[0], a[1], a[2], a[3], a[4], a[5], a[6], a[7])
                    g.nextShellId += 1
                }
                "mine" -> {
                    g.mines += TankMine(g.nextMineId, a[0], a[1], a[2], a[3])
                    g.nextMineId += 1
                }
                "tank" -> {
                    val slot = op[1].toInt()
                    val v = op[3].toInt()
                    val t = g.tanks[slot]
                    when (op[2]) {
                        "x" -> t.x = v
                        "y" -> t.y = v
                        "aim" -> t.aim = v
                        "cool" -> t.cool = v
                        "hp" -> t.hp = v
                        "timer" -> t.timer = v
                        "shieldDir" -> t.shieldDir = v
                        "invuln" -> t.invuln = v
                        "dir" -> t.dir = v
                        "alive" -> t.alive = v != 0
                        else -> error("모르는 탱크 칸 ${op[2]}")
                    }
                }
                "game" -> {
                    val v = op[2].toInt()
                    when (op[1]) {
                        "stageTick" -> g.stageTick = v
                        "lives" -> g.lives = v
                        "groupTicks" -> g.groupTicks = v
                        else -> error("모르는 판 칸 ${op[1]}")
                    }
                }
                "cell" -> g.cells[a[0]] = a[1]
                "sticky" -> {
                    g.sticky += TankSticky(a[0], a[1], a[2])
                    g.sticky.sortBy { it.cell }
                }
                else -> error("모르는 조작 ${op[0]}")
            }
        }

        /** 'v' · 'v*n' 토막 풀기. */
        fun unRle(text: String): List<Int> {
            if (text.isEmpty()) return emptyList()
            val out = mutableListOf<Int>()
            for (tok in text.split(' ')) {
                val parts = tok.split('*')
                val v = parts[0].toInt()
                val n = if (parts.size > 1) parts[1].toInt() else 1
                repeat(n) { out += v }
            }
            return out
        }

        /** 입력을 '값*수' 토막으로 줄여 적기(Swift `rle`). */
        fun rle(values: List<Int>): String {
            val out = mutableListOf<String>()
            var i = 0
            while (i < values.size) {
                var j = i
                while (j < values.size && values[j] == values[i]) j += 1
                out += if (j - i > 1) "${values[i]}*${j - i}" else "${values[i]}"
                i = j
            }
            return out.joinToString(" ")
        }

        /** 골든 칸에서 대본을 다시 세운다. */
        fun fromGolden(c: JsonObject): TankScript = TankScript(
            name = (c["id"] as JsonPrimitive).content,
            seed = Golden.hex64((c["seed"] as JsonPrimitive).content),
            start = c["start"]!!.jsonPrimitive.int,
            rows = (c["rows"] as? JsonArray)?.map { it.jsonPrimitive.content } ?: emptyList(),
            bossHP = c["bossHP"]?.jsonPrimitive?.int,
            bossPhase2 = c["bossPhase2"]?.jsonPrimitive?.boolean,
            scene = c["scene"]!!.jsonPrimitive.boolean,
            sets = c["sets"]!!.jsonArray.map { e -> e.jsonPrimitive.content.split(' ') },
            inputs = unRle((c["inputs"] as JsonPrimitive).content),
        )

        fun hex(v: ULong): JsonElement = JsonPrimitive(Golden.hex64Text(v))
        fun hexes(vs: List<ULong>): JsonElement = JsonPrimitive(vs.joinToString(" ") { Golden.hex64Text(it) })
        fun ints(vs: List<Number>): JsonElement = JsonPrimitive(vs.joinToString(" ") { it.toString() })

        /** Swift `GoldenExportTank.scriptCase` 와 같은 칸(대본을 돌려 지은 값). */
        fun scriptCase(c: TankScript, every: Int, must: String?, eventList: Boolean): JsonObject {
            val run = c.run(every)
            val g = run.engine
            val ev = run.eventsFold()
            val f = linkedMapOf<String, JsonElement>(
                "id" to JsonPrimitive(c.name),
                "seed" to hex(c.seed), "start" to JsonPrimitive(c.start), "scene" to JsonPrimitive(c.scene),
                "sets" to JsonArray(c.sets.map { JsonPrimitive(it.joinToString(" ")) }), "inputs" to JsonPrimitive(rle(c.inputs)),
                "ticks" to JsonPrimitive(c.inputs.size), "every" to JsonPrimitive(every), "samples" to hexes(run.samples),
                "fold" to hex(run.fold), "final" to hex(g.fingerprint), "eventsFold" to hex(ev.first), "eventTicks" to JsonPrimitive(ev.second),
                "end" to ints(listOf(g.score, g.phase.rawValue, g.stage, g.lives, g.cleared, g.clearGroupTicks, g.groupTicks, g.tickNo)),
            )
            if (c.rows.isNotEmpty()) {
                f["rows"] = JsonArray(c.rows.map { JsonPrimitive(it) })
                if (c.bossHP != null) {
                    f["bossHP"] = JsonPrimitive(c.bossHP)
                    f["bossPhase2"] = JsonPrimitive(c.bossPhase2 ?: false)
                }
            }
            if (must != null) f["must"] = JsonPrimitive(must)
            if (eventList) {
                f["eventList"] = JsonPrimitive(
                    (1 until run.events.size).filter { run.events[it] != 0 }.joinToString(" ") { "$it:${run.events[it].toString(16)}" },
                )
            }
            return JsonObject(f)
        }
    }
}
