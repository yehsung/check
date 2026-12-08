// 원본: Tests/checkTests/GoldenExport/games-tetris-minigame/GoldenExportBumpSoccerLockstep.swift @ fbf6b878(wire · lockstep 생성기) ·
//       Tests/checkTests/BumpSoccerLockstepTestSupport.swift(LockstepPair · LockstepScript.brawl)
package com.yehsung.aingcheck.core.rules.lockstep

import com.yehsung.aingcheck.core.rules.format.roundedHalfAwayFromZero
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerEvents
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerGame
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerInput
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerRules
import com.yehsung.aingcheck.testkit.golden.Golden
import com.yehsung.aingcheck.testkit.golden.GoldenFile
import com.yehsung.aingcheck.testkit.golden.long
import com.yehsung.aingcheck.testkit.golden.obj
import com.yehsung.aingcheck.testkit.golden.string
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue
import kotlin.test.fail

/**
 * 1:1 되감기 — Kotlin 장 부호화 · 세션이 Swift 와 같다. wire: 손으로 짠 장 12 + 무작위 8 의 정본 글자 · 다시 풀기, 버리는 장 34 의 까닭,
 * 모르는 칸 무시. lockstep: 표준 설정 · 왕복 → D/De · p90 · 토픽 · 판 행 받기, 그리고 두 세션을 한 시계로 돌리는 짝 판 7(지연 0 · 50/70ms ·
 * 110/130ms · 1초 막힘 · 120Hz D6 · 144Hz 2초 막힘 · 한쪽만 2초 막힘)의 끝 걸음 · 지문 · 사슬 · 골 걸음 · 세션 숫자(되감기 · 멈춤 · 보낸 장 ·
 * 늦음)까지. 짝 판 숫자가 같다 = 세션의 시간 맞추기 · 멈춤 · 보내기 박자까지 Swift 와 같은 실수 연산을 한다.
 */
class BumpSoccerLockstepGoldenTest {
    private fun longs(text: String): List<Long> = if (text.isEmpty()) emptyList() else text.split(' ').map { it.toLong() }
    private fun hex(v: ULong): String = "0x" + v.toString(16).padStart(16, '0')
    private fun digits(values: List<Int>): String = values.joinToString("")
    private fun parseDigits(text: String): List<Int> = text.map { it - '0' }
    private fun JsonObject.value(key: String): String = (this[key] as JsonPrimitive).content

    private fun assertCase(file: GoldenFile, id: String, want: Map<String, String>, got: Map<String, String>) {
        val diff = want.keys.filter { want[it] != got[it] }
        assertTrue(diff.isEmpty(), file.failure(id, diff.joinToString("\n") { "$it: 골든 ${want[it]} · Kotlin ${got[it]}" }))
    }

    @Test
    fun wireMatchesSwift() {
        val file = Golden.load("bump-soccer/wire")
        var frames = 0
        var rejects = 0
        for (c in file.cases) {
            val id = c.string("id")
            val text = c.string("text")
            if (c.containsKey("reject")) {
                val why = when (val d = LockstepWire.decode(text)) {
                    is LockstepWireDecoded.Ok -> "accepted"
                    is LockstepWireDecoded.Rejected -> d.reason.name
                }
                assertEquals(c.string("reject"), why, file.failure(id, "버리는 까닭"))
                rejects += 1
                continue
            }
            val held = c.obj("held")
            val edge = c.obj("edge")
            val acks = longs(c.string("acks"))
            val cp = (c["checkpoint"] as? JsonObject)?.let { LockstepCheckpoint(it.long("tick"), Golden.hex64(it.string("fp"))) }
            val f = LockstepWireFrame(
                side = c.long("side"), seq = c.long("seq"), cur = c.long("cur"), lead10 = c.long("lead10"), echo = c.long("echo"),
                holdMs = c.long("holdMs"), acks = acks, held = LockstepWireRun(held.long("start"), parseDigits(held.string("values"))),
                edge = LockstepWireRun(edge.long("start"), parseDigits(edge.string("values"))), checkpoint = cp,
            )
            assertEquals(text, LockstepWire.encode(f), file.failure(id, "정본 글자"))
            val clipped = LockstepWire.clipped(f.held) != f.held || LockstepWire.clipped(f.edge) != f.edge
            assertEquals(c.value("clipped"), "$clipped", file.failure(id, "잘림"))
            val back = (LockstepWire.decode(text) as? LockstepWireDecoded.Ok)?.frame ?: fail(file.failure(id, "제 글자를 못 푼다"))
            assertEquals(f.copy(held = LockstepWire.clipped(f.held), edge = LockstepWire.clipped(f.edge)), back, file.failure(id, "다시 풀기"))
            frames += 1
        }
        assertEquals(20, frames)
        assertEquals(35, rejects)
        assertEquals("0x0000000000000000", hex(0u))
        assertEquals("ls:bump_soccer:6f9619ff-8b86-d011-b42d-00c04fc964ff", BumpSoccerLockstep.topic("6F9619FF-8B86-D011-B42D-00C04FC964FF"))
        assertTrue(digits(listOf(1, 2)) == "12")
    }

    @Test
    fun lockstepTablesMatchSwift() {
        val file = Golden.load("bump-soccer/lockstep")
        val s = LockstepConfig.standard
        fun ms(x: Double): String = "${roundedHalfAwayFromZero(x * 1_000).toLong()}"
        val c = file.case("config-standard")
        assertCase(file, "config-standard", c.keys.filter { it != "id" }.associateWith { c.value(it) }, mapOf(
            "inputDelay" to "${s.inputDelay}", "edgeDelay" to "${s.edgeDelay}", "rollbackMax" to "${s.rollbackMax}", "sendHz" to "${s.sendHz}",
            "tickHz" to "${s.tickHz}", "maxTicksPerFrame" to "${s.maxTicksPerFrame}", "maxValuesPerRun" to "${s.maxValuesPerRun}",
            "checkpointEvery" to "${s.checkpointEvery}", "checkpointRepeats" to "${s.checkpointRepeats}", "stallDilateMs" to ms(s.stallDilateSeconds),
            "syncIntervalMs" to ms(s.syncIntervalSeconds), "syncMaxSlowPerStep" to "${s.syncMaxSlowPerStep}", "resyncGapTicks" to "${s.resyncGapTicks}",
            "smoothKeepPer60HzPermille" to ms(s.smoothKeepPer60Hz), "smoothSnapPoints" to "${s.smoothSnapPoints.toLong()}",
            "smoothFastKeepPer60HzPermille" to ms(s.smoothFastKeepPer60Hz), "smoothFastUntilPoints" to "${s.smoothFastUntilPoints.toLong()}",
            "awayGapMs" to ms(LockstepWaitLevel.awayGapSeconds), "awayGraceMs" to ms(LockstepWaitLevel.awayGraceSeconds),
            "remoteHorizonTicks" to "${s.remoteHorizonTicks}", "waitHintMs" to ms(LockstepWaitLevel.hintSeconds),
            "waitCurtainMs" to ms(LockstepWaitLevel.curtainSeconds),
        ))
        val d = file.case("delays")
        val rtts = longs(d.string("rttP90Ms"))
        val chosen = rtts.map { LockstepDelays.choose(it) }
        assertEquals(d.string("inputDelay"), chosen.joinToString(" ") { "${it.first}" })
        assertEquals(d.string("edgeDelay"), chosen.joinToString(" ") { "${it.second}" })
        assertEquals(d.string("slowLink"), rtts.joinToString("") { if (LockstepDelays.isSlowLink(it)) "1" else "0" })
        var p90s = 0
        var topics = 0
        var rows = 0
        for (k in file.cases) {
            val id = k.string("id")
            when {
                id.startsWith("p90-") -> {
                    assertEquals(k.long("p90"), LockstepDelays.p90(longs(k.string("samples"))) ?: -1, file.failure(id, "p90"))
                    p90s += 1
                }
                id.startsWith("topic-") -> {
                    assertEquals(k.string("topic"), LockstepTopic.make(k.string("game"), k.string("matchID")) ?: "", file.failure(id, "토픽"))
                    topics += 1
                }
                id.startsWith("net-") -> {
                    val v = k.string("row").split(' ').map { it.toLongOrNull() }
                    val ok = LockstepConfig.matchRow(v[0], v[1], v[2], v[3]) != null
                    assertEquals(k.value("accepted"), "$ok", file.failure(id, "판 행"))
                    rows += 1
                }
            }
        }
        assertEquals(listOf(4, 4, 7), listOf(p90s, topics, rows))
    }

    /** 두 세션을 한 시계로 돌린다(Swift `LockstepPair` 그대로 — 장은 늘 글자를 거쳐 건넨다). */
    class Pair2(config: LockstepConfig, private val fps: Double, private val script: (Long, Int) -> Int) {
        private val rules = BumpSoccerRules(3_600, 1_200, 3, 60, true)
        val a = LockstepSession(BumpSoccerDuelEngine(BumpSoccerGame.duel(rules)), 0, config)
        val b = LockstepSession(BumpSoccerDuelEngine(BumpSoccerGame.duel(rules)), 1, config)
        private val toB = mutableListOf<Pair<LockstepWireFrame, Double>>()
        private val toA = mutableListOf<Pair<LockstepWireFrame, Double>>()
        var now = 0.0
        var delayAB = 0.0
        var delayBA = 0.0
        var blockAB = false
        var blockBA = false
        val confirmedA = mutableListOf<Pair<Long, Int>>()

        fun step() {
            now += 1 / fps
            val inA = toA.filter { it.second <= now + 1e-9 }.map { it.first }
            toA.removeAll { it.second <= now + 1e-9 }
            val inB = toB.filter { it.second <= now + 1e-9 }.map { it.first }
            toB.removeAll { it.second <= now + 1e-9 }
            val oa = a.frame(now, inA) { k, _ -> BumpSoccerLockstep.tickInput(BumpSoccerInput.ofBits(script(k, 0))) }
            val ob = b.frame(now, inB) { k, _ -> BumpSoccerLockstep.tickInput(BumpSoccerInput.ofBits(script(k, 1))) }
            confirmedA += oa.confirmed
            oa.outgoing?.let { if (!blockAB) toB += roundTrip(it) to now + delayAB }
            ob.outgoing?.let { if (!blockBA) toA += roundTrip(it) to now + delayBA }
        }

        private fun roundTrip(f: LockstepWireFrame): LockstepWireFrame =
            (LockstepWire.decode(LockstepWire.encode(f)) as? LockstepWireDecoded.Ok)?.frame ?: error("장 왕복 실패")
    }

    companion object {
        private const val GAMMA: ULong = 0x9E3779B97F4A7C15uL

        fun mix64(value: ULong): ULong {
            var z = value
            z = (z xor (z shr 30)) * 0xBF58476D1CE4E5B9uL
            z = (z xor (z shr 27)) * 0x94D049BB133111EBuL
            return z xor (z shr 31)
        }

        /** brawl(key): seg = t / 9 — 골든 spec `script`. */
        fun brawl(key: ULong): (Long, Int) -> Int = { t, seat ->
            val seg = (t / 9).toULong()
            val r = mix64(key + GAMMA * (2uL * seg + seat.toULong() + 1uL))
            val dirRoll = (r shr 16) and 1023uL
            var b = if (dirRoll < 400uL) 1 else if (dirRoll < 800uL) 2 else 0
            if (t % 9 == 0L) {
                if ((r shr 26) and 1023uL < 250uL) b = b or 4
                if ((r shr 36) and 1023uL < 350uL) b = b or 8
            }
            b
        }
    }

    @Test
    fun pairRunsMatchSwift() {
        val file = Golden.load("bump-soccer/lockstep")
        var n = 0
        var anyRollback = false
        var anyStall = false
        for (c in file.cases.filter { it.string("id").startsWith("pair-") }) {
            val id = c.string("id")
            val input = c.obj("input")
            val net = longs(input.string("net"))
            val config = LockstepConfig(net[0], net[1], net[2], net[3])
            val delays = longs(input.string("delayMs"))
            val blockBA = (input["blockBAms"] as? JsonPrimitive)?.let { longs(it.content) }
            val blockAB = (input["blockABms"] as? JsonPrimitive)?.let { longs(it.content) }
            val p = Pair2(config, input.long("fps").toDouble(), brawl(input.long("scriptKey").toULong()))
            p.delayAB = delays[0].toDouble() / 1_000
            p.delayBA = delays[1].toDouble() / 1_000
            while (p.now < 200 && !(p.a.isPeerCaughtUp && p.b.isPeerCaughtUp)) {
                if (blockBA != null) p.blockBA = p.now * 1_000 >= blockBA[0].toDouble() && p.now * 1_000 < blockBA[1].toDouble()
                if (blockAB != null) p.blockAB = p.now * 1_000 >= blockAB[0].toDouble() && p.now * 1_000 < blockAB[1].toDouble()
                p.step()
            }
            val fa = p.a.final ?: fail(file.failure(id, "a 가 끝나지 않았다"))
            val fb = p.b.final ?: fail(file.failure(id, "b 가 끝나지 않았다"))
            val ra = BumpSoccerDuelReport.of(fa) ?: fail("a 보고 없음")
            val rb = BumpSoccerDuelReport.of(fb) ?: fail("b 보고 없음")
            val goals = p.confirmedA.filter { it.second and (BumpSoccerEvents.goalL or BumpSoccerEvents.goalR) != 0 }.map { it.first }
            fun pair(x: Number, y: Number) = "$x $y"
            val want = listOf("endTick", "fp", "chain", "checkpoints", "goals", "winner", "reason", "goalTicks", "bothAgree", "rollbacks",
                "maxRollbackDepth", "framesSent", "stallFrames", "longestStallMs", "late").associateWith { c.value(it) }
            val got = mapOf(
                "endTick" to "${fa.endTick}", "fp" to hex(fa.fingerprint), "chain" to hex(fa.chain), "checkpoints" to "${fa.checkpointCount}",
                "goals" to pair(ra.goalsL, ra.goalsR), "winner" to ra.winnerSide, "reason" to ra.reason, "goalTicks" to goals.joinToString(" "),
                "bothAgree" to "${ra.agrees(rb)}", "rollbacks" to pair(p.a.stats.rollbacks, p.b.stats.rollbacks),
                "maxRollbackDepth" to pair(p.a.stats.maxRollbackDepth, p.b.stats.maxRollbackDepth),
                "framesSent" to pair(p.a.stats.framesSent, p.b.stats.framesSent), "stallFrames" to pair(p.a.stats.stallFrames, p.b.stats.stallFrames),
                "longestStallMs" to pair(
                    roundedHalfAwayFromZero(p.a.stats.longestStallSeconds * 1_000).toLong(),
                    roundedHalfAwayFromZero(p.b.stats.longestStallSeconds * 1_000).toLong(),
                ),
                "late" to listOf(fa.lateP50 ?: -1, fa.lateP95 ?: -1, fb.lateP50 ?: -1, fb.lateP95 ?: -1).joinToString(" "),
            )
            assertCase(file, id, want, got)
            anyRollback = anyRollback || p.a.stats.rollbacks > 0
            anyStall = anyStall || p.a.stats.stallFrames > 0
            n += 1
        }
        assertEquals(7, n)
        assertTrue(anyRollback && anyStall, "짝 판에 되감기 · 멈춤이 실제로 있어야 한다(기준선이 다른 판)")
    }
}
