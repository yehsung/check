// 원본: Tests/checkTests/GoldenExport/tank/GoldenExportTank.swift @ c486406c(아잉 탱크 골든 여섯 장 생성기)
package com.yehsung.aingcheck.core.rules.minigame.tank

import com.yehsung.aingcheck.testkit.golden.Golden
import com.yehsung.aingcheck.testkit.golden.GoldenFile
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/**
 * 아잉 탱크 — Kotlin 엔진이 Swift 와 비트로 같다. 골든 여섯 장(규칙 29 · 20판 · 이름 대본 8 · 경계 장면 29 · 봇 30 · 검토 41)의 칸을
 * Swift 생성기와 같은 식으로 Kotlin 이 다시 지어 **칸째로** 견준다(지문 · 걸음 접기 · 사건 틱 · 끝 상태까지).
 * 대본 입력은 골든 칸에서 다시 세운다([TankScript.fromGolden]) — 상수 하나 · 처리 순서 하나를 바꾸면 빨갛다(망가뜨려 본 기록은 커밋 메시지).
 */
class TankGoldenTest {
    private fun obj(id: String, fields: Map<String, JsonElement>): JsonObject = JsonObject(fields + ("id" to JsonPrimitive(id)))
    private fun ints(vs: List<Number>): JsonElement = TankScript.ints(vs)
    private fun ints(vs: IntArray): JsonElement = TankScript.ints(vs.toList())
    private fun hex(v: ULong): JsonElement = TankScript.hex(v)
    private fun hexes(vs: List<ULong>): JsonElement = TankScript.hexes(vs)
    private fun i(v: Int): JsonElement = JsonPrimitive(v)

    /** 골든 칸과 Kotlin 이 지은 칸을 id 순서까지 견준다. 다른 칸 이름과 앞 글자를 실패 문구에 싣는다. */
    private fun assertCases(file: GoldenFile, built: List<JsonObject>) {
        assertEquals(file.cases.map { it["id"] }, built.map { it["id"] }, "${file.golden} case id 목록이 다르다")
        for ((want, got) in file.cases.zip(built)) {
            val keys = (want.keys + got.keys).filter { want[it] != got[it] }
            assertTrue(
                keys.isEmpty(),
                file.failure(
                    (want["id"] as JsonPrimitive).content,
                    keys.joinToString("\n") { "$it: 골든 ${want[it].toString().take(160)} · Kotlin ${got[it].toString().take(160)}" },
                ),
            )
        }
    }

    @Test
    fun rulesMatchSwift() {
        val file = Golden.load("tank/rules")
        val k = TankConst
        val constants: Map<String, Int> = mapOf(
            "cell" to k.cell, "cols" to k.cols, "rows" to k.rows, "ticksPerSecond" to k.ticksPerSecond,
            "introTicks" to k.introTicks, "clearTicks" to k.clearTicks, "hitTicks" to k.hitTicks, "allClearTicks" to k.allClearTicks,
            "overTicks" to k.overTicks, "timeLimit" to k.timeLimit, "timeWarnFrom" to k.timeWarnFrom, "lives" to k.lives, "lastStage" to k.lastStage,
            "meRadius" to k.meRadius, "meSpeed" to k.meSpeed, "meDiagonal" to k.meDiagonal, "meSlow" to k.meSlow, "meSlowDiagonal" to k.meSlowDiagonal,
            "meShellSpeed" to k.meShellSpeed, "meMaxShells" to k.meMaxShells, "meCool" to k.meCool, "meBounces" to k.meBounces,
            "fireBuffer" to k.fireBuffer, "assistOffset" to k.assistOffset, "assistStep" to k.assistStep,
            "shellHalf" to k.shellHalf, "muzzleGap" to k.muzzleGap, "shooterImmune" to k.shooterImmune, "reflectImmune" to k.reflectImmune,
            "shellLife" to k.shellLife, "shellPair" to k.shellPair, "aimTolerance" to k.aimTolerance, "tripleSpread" to k.tripleSpread,
            "shieldFront" to k.shieldFront, "mineFuse" to k.mineFuse, "mineHalf" to k.mineHalf, "mineReach" to k.mineReach,
            "mineLastSecond" to k.mineLastSecond, "stickyEvery" to k.stickyEvery, "stickyLife" to k.stickyLife, "stickyMax" to k.stickyMax,
            "buildEvery" to k.buildEvery, "buildTicks" to k.buildTicks, "buildMax" to k.buildMax, "buildNear" to k.buildNear,
            "callEvery" to k.callEvery, "callPrep" to k.callPrep, "callTicks" to k.callTicks, "callReach" to k.callReach,
            "ramStraight" to k.ramStraight, "ramToward" to k.ramToward, "ramPause" to k.ramPause, "bossInvuln" to k.bossInvuln,
            "bossBonus" to k.bossBonus, "bossNear" to k.bossNear, "bossFar" to k.bossFar, "bossShellSpeed2" to k.bossShellSpeed2,
            "summonEvery" to k.summonEvery, "summonMax" to k.summonMax, "ghostTicks" to k.ghostTicks, "ghostArm" to k.ghostArm,
            "ghostNear" to k.ghostNear, "stageScore" to k.stageScore, "timeCap" to k.timeCap, "maxScore" to k.maxScore,
        )
        val cases = mutableListOf(obj("constants", constants.mapValues { i(it.value) }))
        for (kind in TankKind.entries) {
            val s = kind.spec
            cases += obj(
                "kind-${kind.key}",
                mapOf(
                    "raw" to i(kind.rawValue), "letter" to JsonPrimitive(kind.letter.toString()), "radius" to i(s.radius), "speed" to i(s.speed),
                    "period" to i(s.period), "rotation" to i(s.rotation), "cool" to i(s.cool), "maxShells" to i(s.maxShells),
                    "shellSpeed" to i(s.shellSpeed), "bounces" to i(s.bounces), "jitter" to i(s.jitter), "fireChance" to i(s.fireChance),
                    "wanders" to JsonPrimitive(kind.wanders), "gathers" to JsonPrimitive(kind.gathers),
                ),
            )
        }
        cases += obj("tables", mapOf("q" to ints(TankMath.q), "t" to ints(TankMath.t)))
        cases += obj(
            "dir",
            mapOf(
                "x" to ints((0 until 256).map { TankMath.dirX(it) }), "y" to ints((0 until 256).map { TankMath.dirY(it) }),
                "wrap" to ints(listOf(-1, 256, -257, 511).map { TankMath.dirX(it) * 10_000 + TankMath.dirY(it) }),
            ),
        )
        // index 표본 512: SplitMix64(0x7A4C) 로 dx · dy ∈ [−3000, 3000], 앞 8개는 축 · 0 벡터
        val r = TankRandom(0x7A4CuL)
        val dxs = mutableListOf(0, 5, 0, -5, 0, 1000, -1000, 3)
        val dys = mutableListOf(0, 0, 5, 0, -5, 1000, 1000, -7)
        while (dxs.size < 512) {
            dxs += r.roll(6001) - 3000
            dys += r.roll(6001) - 3000
        }
        cases += obj(
            "index",
            mapOf("previous" to i(77), "dx" to ints(dxs), "dy" to ints(dys), "k" to ints(dxs.zip(dys).map { TankMath.index(it.first, it.second, 77) })),
        )
        // 포탄 속도 벡터 · 나가는 자리: 음수를 1024 로 나눌 때 0 쪽 버림(`/` — shr 10 이 아니다).
        val ks = (0 until 64).map { it * 4 + it % 4 }
        val speeds = (TankKind.entries.map { it.spec.shellSpeed }.filter { it > 0 } + TankConst.bossShellSpeed2).toSortedSet().toList()
        cases += obj(
            "velocity",
            mapOf(
                "k" to ints(ks), "speeds" to ints(speeds),
                "vx" to JsonArray(speeds.map { s -> ints(ks.map { s * TankMath.dirX(it) / TankConst.cell }) }),
                "vy" to JsonArray(speeds.map { s -> ints(ks.map { s * TankMath.dirY(it) / TankConst.cell }) }),
            ),
        )
        val offsets = TankKind.entries.map { it.spec.radius + TankConst.muzzleGap }.toSortedSet().toList()
        cases += obj(
            "muzzle",
            mapOf(
                "k" to ints(ks), "offsets" to ints(offsets),
                "dx" to JsonArray(offsets.map { o -> ints(ks.map { o * TankMath.dirX(it) / TankConst.cell }) }),
                "dy" to JsonArray(offsets.map { o -> ints(ks.map { o * TankMath.dirY(it) / TankConst.cell }) }),
            ),
        )
        val wants = (0 until 64).map { (it * 37) % 256 }
        val curs = (0 until 64).map { (it * 91 + 13) % 256 }
        cases += obj("diff", mapOf("want" to ints(wants), "current" to ints(curs), "d" to ints(wants.zip(curs).map { TankMath.diff(it.first, it.second) })))
        for ((seed, stage, attempt) in listOf(Triple(0uL, 1, 0), Triple(0x0123456789ABCDEFuL, 7, 2), Triple(ULong.MAX_VALUE, 20, 9))) {
            val g = TankRandom(seed, stage, attempt)
            val state = g.state
            val outs = (0 until 4).map { g.next() }
            val h = TankRandom(seed, stage, attempt)
            val rollsOf = listOf(100, 7, 256, 1, 3, 1000)
            val rolls = rollsOf.map { h.roll(it) }
            cases += obj(
                "random-$stage-$attempt",
                mapOf(
                    "runSeed" to hex(seed), "stage" to i(stage), "attempt" to i(attempt), "state" to hex(state), "next4" to hexes(outs),
                    "rollsOf" to ints(rollsOf), "rolls" to ints(rolls),
                ),
            )
        }
        for ((n, vals) in listOf(emptyList<Long>(), listOf(0L), listOf(1L, -1L, 0x7FFF_FFFFL, -(1L shl 40)), listOf(13_312L, 11_264L, -1L, 255L)).withIndex()) {
            val h = TankFNV()
            for (v in vals) h.add(v)
            cases += obj("fnv-$n", mapOf("values" to ints(vals), "fnv" to hex(h.value)))
        }
        val scores = mutableListOf<JsonElement>()
        for ((s, t) in listOf(0 to 0L, 0 to 999L, 1 to 0L, 1 to 5L, 1 to 6L, 5 to 600_000L, 13 to 5004L, 20 to 0L, 20 to 599_994L, 20 to (1L shl 40))) {
            val v = TankConst.score(s, t)
            val d = TankConst.decode(v)
            scores += JsonPrimitive("$s $t $v ${d.stage} ${d.deciseconds} ${TankScoreText.score(v)}")
        }
        cases += obj("score", mapOf("rows" to JsonArray(scores)))
        cases += obj(
            "input",
            mapOf(
                "up" to i(TankInput.up), "down" to i(TankInput.down), "left" to i(TankInput.left), "right" to i(TankInput.right),
                "aimShift" to i(4), "aimValid" to i(TankInput.aimValid), "fire" to i(TankInput.fire), "mine" to i(TankInput.mine),
            ),
        )
        val e = TankEvents
        val events = mapOf(
            "fire" to e.fire, "fizzle" to e.fizzle, "enemyFire" to e.enemyFire, "bounce" to e.bounce, "blockBroken" to e.blockBroken,
            "shellsCollide" to e.shellsCollide, "mineArmed" to e.mineArmed, "mineBoom" to e.mineBoom, "enemyDown" to e.enemyDown,
            "bossHit" to e.bossHit, "bossShrug" to e.bossShrug, "reflect" to e.reflect, "meHit" to e.meHit, "timeUp" to e.timeUp,
            "stageStart" to e.stageStart, "stageClear" to e.stageClear, "allClear" to e.allClear, "gameOver" to e.gameOver,
            "checkpoint" to e.checkpoint, "stickyDrop" to e.stickyDrop, "blockPlacing" to e.blockPlacing, "blockPlaced" to e.blockPlaced,
            "callerRing" to e.callerRing, "meetingStart" to e.meetingStart, "minionSummon" to e.minionSummon, "rammerTurn" to e.rammerTurn,
            "shellFizzled" to e.shellFizzled, "result" to e.result, "placingFailed" to e.placingFailed,
        )
        cases += obj("events", events.mapValues { i(it.value) })
        cases += obj("phases", TankPhase.entries.associate { it.swiftName to i(it.rawValue) })
        cases += obj(
            "fingerprint",
            mapOf(
                "header" to JsonPrimitive(TankEngine.headerFieldNames.joinToString(" ")),
                "unit" to JsonPrimitive(TankEngine.unitFieldNames.joinToString(" ")),
                "shell" to JsonPrimitive(TankEngine.shellFieldNames.joinToString(" ")),
                "mine" to JsonPrimitive(TankEngine.mineFieldNames.joinToString(" ")),
                "sticky" to JsonPrimitive(TankEngine.stickyFieldNames.joinToString(" ")),
            ),
        )
        assertCases(file, cases)
    }

    @Test
    fun stagesMatchSwift() {
        val file = Golden.load("tank/stages")
        val cases = TankStages.all.map { def ->
            val layout = def.parse()!!
            val g = TankEngine(0xC0FFEEuL, def.number)
            g.start()
            obj(
                "stage-${def.number}",
                mapOf(
                    "number" to i(def.number), "line" to JsonPrimitive(def.line), "rows" to JsonArray(def.rows.map { JsonPrimitive(it) }),
                    "bossHP" to i(def.bossHP), "bossPhase2" to JsonPrimitive(def.bossPhase2), "me" to i(layout.me),
                    "enemies" to JsonPrimitive(layout.enemies.joinToString(" ") { "${it.kind.letter}@${it.cell}" }),
                    "spawns" to ints(layout.spawns), "checkpoint" to i(TankStages.checkpoint(def.number)),
                    "startFingerprint" to hex(g.fingerprint), "startValues" to ints(g.fingerprintValues()),
                ),
            )
        }
        assertCases(file, cases)
    }

    /** 대본 장 하나: 골든 칸에서 대본을 세워 돌리고, Swift scriptCase 와 같은 칸을 지어 견준다. */
    private fun replay(file: GoldenFile): Int {
        var ticks = 0
        val built = file.cases.map { c ->
            val script = TankScript.fromGolden(c)
            ticks += script.inputs.size
            TankScript.scriptCase(
                script,
                every = (c["every"] as JsonPrimitive).content.toInt(),
                must = (c["must"] as? JsonPrimitive)?.content,
                eventList = c.containsKey("eventList"),
            )
        }
        assertCases(file, built)
        return ticks
    }

    @Test
    fun scriptedMatchSwift() {
        val file = Golden.load("tank/scripted")
        assertEquals(8, file.cases.size)
        replay(file)
    }

    @Test
    fun scenesMatchSwift() {
        val file = Golden.load("tank/scenes")
        assertEquals(29, file.cases.size)
        replay(file)
    }

    @Test
    fun runsMatchSwift() {
        val file = Golden.load("tank/runs")
        assertEquals(30, file.cases.size)
        replay(file)
    }

    @Test
    fun reviewMatchSwift() {
        val file = Golden.load("tank/review")
        assertEquals(41, file.cases.size)
        val ticks = replay(file)
        // 1 → 20 한 번에: 20판을 모두 깨고 결과까지(점수 2099218 — 골든 spec 글자).
        val full = file.case("rv-full-1-20")
        val end = (full["end"] as JsonPrimitive).content.split(' ')
        assertEquals("2099218", end[0], "1→20 점수")
        assertEquals(TankPhase.RESULT.rawValue.toString(), end[1], "1→20 끝 단계")
        assertTrue(ticks > 10_000, "검토 장이 너무 짧다($ticks 틱)")
    }

    /** 기준선(다른 입력이면 다른 바이트): 대본 하나의 첫 입력을 바꾸면 그 칸이 갈린다 — 견주기가 비어 있지 않다. */
    @Test
    fun replayDiscriminates() {
        val file = Golden.load("tank/scripted")
        val c = file.case("self-hit")
        val s = TankScript.fromGolden(c)
        val same = TankScript.scriptCase(s, 60, null, false)
        assertEquals(c["final"], same["final"])
        val changed = TankScript(s.name, s.seed, s.start, s.rows, s.bossHP, s.bossPhase2, s.scene, s.sets,
            listOf(TankInput.make(aim = 1, fire = true)) + s.inputs.drop(1))
        assertTrue(TankScript.scriptCase(changed, 60, null, false)["fold"] != c["fold"], "입력을 바꿨는데 접기가 같다")
    }
}
