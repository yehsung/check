package com.yehsung.aingcheck.core.rules.minigame.hill

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.long
import java.io.File
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

// 언덕 묘기 코스(12-18 · #d_PZX2vbgQZGea) — JS 시험판 · 맥 Swift 와 비트까지 같은지.
// 골든 `contract/hill-stunt/hill-stunt.json` ← `.claude/games-fb-1212/hill/head-1225/golden-stunt-1225.js`(맥 HillStuntGoldenTests 와 같은 파일).
class HillStuntGoldenTest {
    private val golden: JsonObject by lazy {
        val mpRoot = File(requireNotNull(System.getProperty("aingcheck.mpRoot")) { "aingcheck.mpRoot 가 없다 — Gradle 시험 작업으로 돌린다" })
        Json.parseToJsonElement(File(mpRoot.parentFile, "contract/hill-stunt/hill-stunt.json").readText()).jsonObject
    }

    private fun fnv(fields: List<Long>): String {
        var h = 0xcbf29ce484222325uL
        for (f in fields) {
            var v = f.toULong()
            repeat(8) {
                h = h xor (v and 0xffuL)
                h *= 0x100000001b3uL
                v = v shr 8
            }
        }
        return h.toString(16).padStart(16, '0')
    }

    private fun JsonObject.long(key: String): Long = this[key]!!.jsonPrimitive.long
    private fun JsonObject.int(key: String): Int = long(key).toInt()
    private fun JsonObject.text(key: String): String = this[key]!!.jsonPrimitive.content

    private fun fingerprint(g: HillGame): List<Long> {
        val s = g.stunt
        return g.fingerprintFields + (s?.fingerprintFields(g.terrain.fallenPlanks.size) ?: emptyList())
    }

    private fun row(kind: HillGame.Event.Kind): Pair<Int, Int> = when (kind) {
        is HillGame.Event.Kind.Coffee -> 0 to kind.index
        is HillGame.Event.Kind.CoffeeMissed -> 1 to kind.index
        is HillGame.Event.Kind.Landing -> 2 to kind.centimetersPerSecond
        HillGame.Event.Kind.Crash -> 3 to 0
        HillGame.Event.Kind.Respawn -> 4 to 0
        is HillGame.Event.Kind.StageChanged -> 5 to kind.stage.rawValue
        is HillGame.Event.Kind.Ended -> 6 to kind.reason.rawValue
        HillGame.Event.Kind.LoopIn -> 7 to 0
        HillGame.Event.Kind.LoopSlow -> 8 to 0
        HillGame.Event.Kind.Loop -> 9 to 1
        is HillGame.Event.Kind.Flip -> 10 to kind.turns
    }

    private fun zoneFields(z: HillStuntZone): Map<String, Long> {
        val o = linkedMapOf("type" to z.piece.rawValue.toLong(), "k" to z.index.toLong(), "F" to z.startN.toLong(),
            "E" to z.shapeEndN.toLong(), "T" to z.endN.toLong(), "g" to z.growth.toLong())
        when (z.piece) {
            HillStuntPiece.drop -> { o["eN"] = z.edgeN.toLong(); o["bN"] = z.bottomN.toLong(); o["H"] = z.height }
            HillStuntPiece.pit -> { o["pN"] = z.lipN.toLong(); o["wN"] = z.widthN.toLong(); o["K"] = z.kick; o["LD"] = z.landDrop }
            HillStuntPiece.hump -> { o["sN"] = z.riseN.toLong(); o["LN"] = z.lengthN.toLong(); o["H"] = z.height }
            HillStuntPiece.kicker -> {
                o["rN"] = z.rampN.toLong(); o["pN"] = z.lipN.toLong(); o["lN"] = z.landN.toLong(); o["GN"] = z.gapN.toLong()
                o["K"] = z.kick; o["LD"] = z.landDrop
            }
            HillStuntPiece.bridge -> { o["aN"] = z.anchorN.toLong(); o["BN"] = z.spanN.toLong(); o["planks"] = z.planks.toLong() }
            HillStuntPiece.rollers -> { o["sN"] = z.riseN.toLong(); o["c"] = z.count.toLong(); o["L"] = z.lengthN.toLong(); o["H"] = z.height }
            HillStuntPiece.valley -> {
                o["vN"] = z.valleyN.toLong(); o["Le"] = z.enterN.toLong(); o["B"] = z.floorN.toLong(); o["Lx"] = z.exitN.toLong()
                o["D"] = z.depth; o["KK"] = z.lipHeight
            }
            HillStuntPiece.loop -> o["eN"] = z.entryN.toLong()
        }
        return o
    }

    @Test
    fun fiveCoursesMatchPlacementCupsAndNodeHeights() {
        val courses = golden["courses"]!!.jsonArray.map { it.jsonObject }
        assertEquals(5, courses.size)
        for (c in courses) {
            val seed = c.text("seed").toULong()
            val course = HillStuntCourse(seed)
            val zones = c["zones"]!!.jsonArray.map { it.jsonObject }
            assertEquals(zones.size, course.zones.size, "씨앗 $seed 조각 수")
            for ((z, want) in course.zones.zip(zones)) {
                for ((key, value) in zoneFields(z)) assertEquals(want.long(key), value, "씨앗 $seed 조각 ${z.index} $key")
                val boost = want["boost"]?.jsonArray?.map { it.jsonPrimitive.long.toInt() }
                assertEquals(boost != null, z.hasBoost, "씨앗 $seed 조각 ${z.index} 가속 판")
                if (boost != null) assertEquals(boost, listOf(z.boostFrom, z.boostTo))
            }
            assertEquals(c["cups"]!!.jsonArray.map { it.jsonPrimitive.long.toInt() }, course.cups, "씨앗 $seed 커피 자리")
            val t = HillTerrain(seed, course)
            val hs = (c.int("heightsFrom")..c.int("heightsTo")).map { t.nodeHeight(it.toLong()) }
            assertEquals(c.text("heightsFnv"), fnv(hs), "씨앗 $seed 마디 높이 지문")
            for (s in c["samples"]!!.jsonArray) {
                val p = s.jsonArray.map { it.jsonPrimitive.long }
                assertEquals(p[1], t.nodeHeight(p[0]), "씨앗 $seed 마디 ${p[0]}")
            }
        }
    }

    @Test
    fun eightyOneRunsReplayBitExact() {
        val runs = golden["runs"]!!.jsonArray.map { it.jsonObject }
        assertEquals(83, runs.size)
        for (run in runs) {
            val seed = run.text("seed").toULong()
            val modeObj = run["mode"]!!.jsonObject
            val mode = if (modeObj.text("kind") == "duel") HillGame.Mode.Duel(modeObj.int("goal"), modeObj.int("limit")) else HillGame.Mode.Solo
            val game = HillGame(seed, mode, HillGame.Course.stunt)
            val startN = run["startN"]
            if (startN != null && startN !is JsonNull) game.startForTesting(startN.jsonPrimitive.long * HillTerrain.node) else game.action()
            val label = "$seed ${run.text("bot")} ${startN ?: ""}"
            val inputs = run["inputs"]!!.jsonArray.map { it.jsonPrimitive.long.toInt() }
            val checks = run["checks"]!!.jsonArray.map { it.jsonPrimitive.content }
            val events = ArrayList<List<Int>>()
            val causes = ArrayList<List<Int>>()
            var seen = game.eventCount
            var steps = 0
            var checkIndex = 0
            var i = 0
            while (i + 1 < inputs.size) {
                val key = inputs[i]
                repeat(inputs[i + 1]) {
                    if (game.phase == HillGame.Phase.Running) game.setControls(gas = key and 1 != 0, brake = key and 2 != 0)
                    game.step()
                    steps += 1
                    for (e in game.events(seen)) {
                        val (k, v) = row(e.kind)
                        events += listOf(e.seq, e.tick, k, v)
                        if (k == 3) causes += listOf(e.tick, game.crashCause?.rawValue ?: -1)
                    }
                    seen = game.eventCount
                    if (steps % 60 == 0) {
                        val want = checks.getOrElse(checkIndex) { "-" }
                        checkIndex += 1
                        val got = fingerprint(game)
                        if (fnv(got) != want) {
                            val near = (run["raws"] as JsonArray).map { it.jsonArray }.firstOrNull { it[0].jsonPrimitive.long >= steps }
                            throw AssertionError("$label: $steps 걸음 지문이 다르다 · 가까운 원본 ${near?.get(0)} ${near?.get(1)} · 지금 $got")
                        }
                    }
                }
                i += 2
            }
            assertEquals(run.int("steps"), steps, "$label 걸음 수")
            assertEquals(checks.size, checkIndex, "$label 지문 수")
            assertEquals(run["final"]!!.jsonArray.map { it.jsonPrimitive.content.toLong() }, fingerprint(game), "$label 끝 지문")
            assertEquals(run.int("score"), game.score, "$label 점수")
            val wantEnd = run["endReason"]?.let { if (it is JsonNull) -1 else it.jsonPrimitive.long.toInt() } ?: -1
            assertEquals(wantEnd, game.endReason?.rawValue ?: -1, "$label 끝난 까닭")
            // 화면이 멈춰 그릴 자세는 머리가 닿아 끝난 판에만 있다(빠짐 · 커피 · 1:1 다시 서기에는 없다).
            assertEquals(game.endReason == HillGame.EndReason.crashed, game.headTouchPose != null, "$label 닿은 자세")
            assertEquals(run["events"]!!.jsonArray.map { r -> r.jsonArray.map { it.jsonPrimitive.long.toInt() } }, events, "$label 사건")
            assertEquals(run["causes"]!!.jsonArray.map { r -> r.jsonArray.map { it.jsonPrimitive.long.toInt() } }, causes, "$label 넘어진 까닭")
        }
    }

    @Test
    fun classicCourseUntouched() {
        val g = HillGame(20_261_218uL)
        assertTrue(g.course == HillGame.Course.classic && g.stunt == null && g.terrain.stunt == null)
        assertEquals(HillGame.coffeeMeters, g.cupMeters)
        val s = HillGame(20_261_218uL, course = HillGame.Course.stunt)
        assertTrue(s.stunt != null && s.cupMeters != HillGame.coffeeMeters)
        // 사본은 묘기 상태 · 무너진 널까지 따로 간다.
        val copy = s.copy()
        assertEquals(s, copy)
    }

    /** 앱이 묘기 코스를 쓴다 — 혼자 판 · 1:1 판 번호 2 · 4(서버 hill_duel_*_version 과 같은 값으로 올린다). */
    @Test
    fun appsUseTheStuntCourse() {
        assertEquals(HillGame.Course.stunt, HillCourse.current)
        assertTrue(HillCourse.terrainVersion == 2 && HillCourse.physicsVersion == 4, "넘어지는 때가 다른 옛 앱(2 · 3)과는 한 판을 못 한다")
        assertTrue(HillGame(20_261_218uL, course = HillCourse.current).terrain.stunt != null)
        assertEquals("공중에서 한 바퀴 돌면 커피 +20%", HillStuntText.startLine(HillGame.Course.stunt))
        assertEquals(null, HillStuntText.startLine(HillGame.Course.classic))
    }
}
