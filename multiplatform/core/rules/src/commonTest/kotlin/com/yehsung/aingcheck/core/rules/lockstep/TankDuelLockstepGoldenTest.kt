// 원본: Tests/checkTests/GoldenExport/games-tetris-minigame/GoldenExportTankDuel.swift(wire · lockstep) ·
//       Tests/checkTests/TankDuelLockstepTestSupport.swift(TankLockstepPair · TankDuelScript.brawl)
package com.yehsung.aingcheck.core.rules.lockstep

import com.yehsung.aingcheck.core.rules.minigame.tankduel.TankDuelEngine
import com.yehsung.aingcheck.core.rules.minigame.tankduel.TankDuelEvents
import com.yehsung.aingcheck.core.rules.minigame.tankduel.TankDuelGoldenTest
import com.yehsung.aingcheck.core.rules.minigame.tankduel.TankDuelInput
import com.yehsung.aingcheck.core.rules.minigame.tankduel.TankDuelRules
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
 * 아잉 탱크 1:1 되감기 — Kotlin 장 v2 · 설정 · 자리 돌리기 · 판 행 · 짝 판 5개가 Swift 와 같다(골든 `tank-duel/wire` · `tank-duel/lockstep`).
 * 짝 판 숫자(끝 걸음 · 지문 · 사슬 · 점수 틱 · 되감기 · 멈춤 · 보낸 장)가 같다 = 세션의 시간 맞추기 · 멈춤 · 보내기 박자까지 같다.
 */
class TankDuelLockstepGoldenTest {
    private fun longs(text: String): List<Long> = if (text.isEmpty()) emptyList() else text.split(' ').map { it.toLong() }
    private fun ints(text: String): List<Int> = if (text.isEmpty()) emptyList() else text.split(' ').map { it.toInt() }
    private fun hex(v: ULong): String = "0x" + v.toString(16).padStart(16, '0')
    private fun JsonObject.value(key: String): String = (this[key] as JsonPrimitive).content

    private fun assertCase(file: GoldenFile, id: String, want: Map<String, String>, got: Map<String, String>) {
        val diff = want.keys.filter { want[it] != got[it] }
        assertTrue(diff.isEmpty(), file.failure(id, diff.joinToString("\n") { "$it: 골든 ${want[it]} · Kotlin ${got[it]}" }))
    }

    @Test
    fun wireMatchesSwift() {
        val file = Golden.load("tank-duel/wire")
        var frames = 0
        var rejects = 0
        for (c in file.cases) {
            val id = c.string("id")
            val text = c.string("text")
            if (c.containsKey("reject")) {
                val why = when (val d = LockstepWire.decode(text, LockstepWireFrame.wideVersion)) {
                    is LockstepWireDecoded.Ok -> "accepted"
                    is LockstepWireDecoded.Rejected -> d.reason.name
                }
                assertEquals(c.string("reject"), why, file.failure(id, "버리는 까닭"))
                rejects += 1
                continue
            }
            val held = c.obj("held")
            val edge = c.obj("edge")
            val cp = (c["checkpoint"] as? JsonObject)?.let { LockstepCheckpoint(it.long("tick"), Golden.hex64(it.string("fp"))) }
            val f = LockstepWireFrame(
                side = c.long("side"), seq = c.long("seq"), cur = c.long("cur"), lead10 = c.long("lead10"), echo = c.long("echo"),
                holdMs = c.long("holdMs"), acks = longs(c.string("acks")), held = LockstepWireRun(held.long("start"), ints(held.string("values"))),
                edge = LockstepWireRun(edge.long("start"), ints(edge.string("values"))), checkpoint = cp, wireVersion = LockstepWireFrame.wideVersion,
            )
            assertEquals(text, LockstepWire.encode(f), file.failure(id, "정본 글자"))
            val clipped = LockstepWire.clipped(f.held) != f.held || LockstepWire.clipped(f.edge) != f.edge
            assertEquals(c.value("clipped"), "$clipped", file.failure(id, "잘림"))
            val back = (LockstepWire.decode(text, LockstepWireFrame.wideVersion) as? LockstepWireDecoded.Ok)?.frame
                ?: fail(file.failure(id, "제 글자를 못 푼다"))
            assertEquals(f.copy(held = LockstepWire.clipped(f.held), edge = LockstepWire.clipped(f.edge)), back, file.failure(id, "다시 풀기"))
            // v1 채널은 v2 장을 'version' 으로 버린다.
            val v1 = LockstepWire.decode(text) as? LockstepWireDecoded.Rejected ?: fail(file.failure(id, "v1 채널이 v2 장을 받았다"))
            assertEquals(LockstepWireRejection.version, v1.reason)
            frames += 1
        }
        assertEquals(12, frames)
        assertEquals(9, rejects)
    }

    @Test
    fun lockstepTablesMatchSwift() {
        val file = Golden.load("tank-duel/lockstep")
        val s = TankDuelLockstep.standardConfig
        val cfg = file.cases.first { it.string("id") == "config-tank" }
        val got = mapOf(
            "inputDelay" to s.inputDelay, "edgeDelay" to s.edgeDelay, "rollbackMax" to s.rollbackMax, "sendHz" to s.sendHz, "tickHz" to s.tickHz,
            "checkpointEvery" to s.checkpointEvery, "wireVersion" to s.wireVersion, "resyncGapTicks" to s.resyncGapTicks,
            "syncMaxSlowPerStep" to s.syncMaxSlowPerStep, "smoothSnapPoints" to s.smoothSnapPoints.toLong(), "maxTicksPerFrame" to s.maxTicksPerFrame,
            "heldMax" to s.heldMax.toLong(), "edgeMax" to s.edgeMax.toLong(), "pointsPerCell" to TankDuelLockstep.pointsPerCell.toLong(),
        ).mapValues { "${it.value}" }
        assertCase(file, "config-tank", got.keys.associateWith { cfg.value(it) }, got)
        val d = file.cases.first { it.string("id") == "delays" }
        val chosen = longs(d.string("rttP90Ms")).map { TankDuelLockstep.delays(it) }
        assertEquals(d.string("inputDelay"), chosen.joinToString(" ") { "${it.first}" })
        assertEquals(d.string("edgeDelay"), chosen.joinToString(" ") { "${it.second}" })
        val t = file.cases.first { it.string("id") == "topic" }
        assertEquals(t.string("topic"), TankDuelLockstep.topic(t.string("matchID")))
        var rows = 0
        for (k in file.cases.filter { it.string("id").startsWith("rules-") }) {
            val v = k.string("row").split(' ').map { it.toLongOrNull() }
            val ok = TankDuelLockstep.rules(v[0], v[1], v[2], v[3], v[4], v[5], v[6], v[7], v[8], v[9], v[10]) != null
            assertEquals(k.value("accepted"), "$ok", file.failure(k.string("id"), "판 행"))
            rows += 1
        }
        assertEquals(4, rows)
        val seat = TankDuelSeat(1)
        val st = file.cases.first { it.string("id") == "seat-1" }
        val seatGot = mapOf(
            "engineMove" to ints(st.string("screenMove")).map { seat.engineMove(it) },
            "engineAim" to ints(st.string("screenAim")).map { seat.engineAim(it) },
            "engineCell" to ints(st.string("screenCell")).map { seat.engineCell(it) },
            "screenX" to ints(st.string("engineX")).map { seat.screenX(it) },
        ).mapValues { it.value.joinToString(" ") }
        assertCase(file, "seat-1", seatGot.keys.associateWith { st.value(it) }, seatGot)
        // 입력 두 갈래는 되돌리면 같은 입력이다.
        for (packed in listOf(0, 1, 15, 4096 + 16 * 200 + 5, 8191, 8192 + 7, 16384 + 4096, 24575 + 8192 - 8192)) {
            val i = TankDuelInput.ofPacked(packed)
            assertEquals(i, TankDuelLockstep.engineInput(TankDuelLockstep.tickInput(i)))
        }
    }

    /** 두 세션을 한 시계로 돌린다(Swift `TankLockstepPair` 그대로 — 장은 늘 글자(v2)를 거쳐 건넨다). */
    class TankPair(seed: Long, config: LockstepConfig, private val fps: Double, private val script: (Long, Int) -> TankDuelInput) {
        private val rules = TankDuelRules(targetScore = 3, regulationTicks = 1_800, overtimeTicks = 600, startIntroTicks = 60)
        val a = LockstepSession(TankDuelLockstepEngine(TankDuelLockstep.newDuel(seed, rules)), 0, config)
        val b = LockstepSession(TankDuelLockstepEngine(TankDuelLockstep.newDuel(seed, rules)), 1, config)
        private val toB = mutableListOf<Pair<LockstepWireFrame, Double>>()
        private val toA = mutableListOf<Pair<LockstepWireFrame, Double>>()
        var now = 0.0
        var delayAB = 0.0
        var delayBA = 0.0
        var blockBA = false
        val confirmedA = mutableListOf<Pair<Long, Int>>()

        fun step() {
            now += 1 / fps
            val inA = toA.filter { it.second <= now + 1e-9 }.map { it.first }
            toA.removeAll { it.second <= now + 1e-9 }
            val inB = toB.filter { it.second <= now + 1e-9 }.map { it.first }
            toB.removeAll { it.second <= now + 1e-9 }
            val oa = a.frame(now, inA) { k, _ -> TankDuelLockstep.tickInput(script(k, 0)) }
            val ob = b.frame(now, inB) { k, _ -> TankDuelLockstep.tickInput(script(k, 1)) }
            confirmedA += oa.confirmed
            oa.outgoing?.let { toB += roundTrip(it) to now + delayAB }
            ob.outgoing?.let { if (!blockBA) toA += roundTrip(it) to now + delayBA }
        }

        private fun roundTrip(f: LockstepWireFrame): LockstepWireFrame =
            (LockstepWire.decode(LockstepWire.encode(f), LockstepWireFrame.wideVersion) as? LockstepWireDecoded.Ok)?.frame ?: error("장 왕복 실패")
    }

    @Test
    fun pairRunsMatchSwift() {
        val file = Golden.load("tank-duel/lockstep")
        var n = 0
        var anyRollback = false
        var anyStall = false
        for (c in file.cases.filter { it.string("id").startsWith("pair-") }) {
            val id = c.string("id")
            val input = c.obj("input")
            val net = longs(input.string("net"))
            val config = TankDuelLockstep.config(net[0], net[1], TankDuelLockstep.rollbackMax, TankDuelLockstep.sendHz)!!
            val delays = longs(input.string("delayMs"))
            val block = (input["blockBAms"] as? JsonPrimitive)?.let { longs(it.content) }
            val p = TankPair(input.long("seed"), config, input.long("fps").toDouble(), TankDuelGoldenTest.brawl(input.long("scriptKey").toULong()))
            p.delayAB = delays[0].toDouble() / 1_000
            p.delayBA = delays[1].toDouble() / 1_000
            while (p.now < 200 && !(p.a.isPeerCaughtUp && p.b.isPeerCaughtUp)) {
                if (block != null) p.blockBA = p.now * 1_000 >= block[0].toDouble() && p.now * 1_000 < block[1].toDouble()
                p.step()
            }
            val fa = p.a.final ?: fail(file.failure(id, "a 가 끝나지 않았다"))
            val fb = p.b.final ?: fail(file.failure(id, "b 가 끝나지 않았다"))
            val ra = TankDuelReport.of(fa) ?: fail("a 보고 없음")
            val points = p.confirmedA.filter { it.second and (TankDuelEvents.point or TankDuelEvents.trade) != 0 }.map { it.first }
            fun pair(x: Number, y: Number) = "$x $y"
            val want = listOf("endTick", "fingerprint", "chain", "checkpoints", "scores", "winner", "reason", "pointTicksA", "sameOnB", "rollbacks",
                "maxRollbackDepth", "framesSent", "stallFrames").associateWith { c.value(it) }
            val got = mapOf(
                "endTick" to "${fa.endTick}", "fingerprint" to hex(fa.fingerprint), "chain" to hex(fa.chain), "checkpoints" to "${fa.checkpointCount}",
                "scores" to pair(ra.scoreL, ra.scoreR), "winner" to ra.winnerSide, "reason" to ra.reason, "pointTicksA" to points.joinToString(" "),
                "sameOnB" to "${fb.fingerprint == fa.fingerprint && fb.chain == fa.chain && fb.endTick == fa.endTick}",
                "rollbacks" to pair(p.a.stats.rollbacks, p.b.stats.rollbacks),
                "maxRollbackDepth" to pair(p.a.stats.maxRollbackDepth, p.b.stats.maxRollbackDepth),
                "framesSent" to pair(p.a.stats.framesSent, p.b.stats.framesSent), "stallFrames" to pair(p.a.stats.stallFrames, p.b.stats.stallFrames),
            )
            assertCase(file, id, want, got)
            anyRollback = anyRollback || p.a.stats.rollbacks > 0
            anyStall = anyStall || p.a.stats.stallFrames > 0
            n += 1
        }
        assertEquals(5, n)
        assertTrue(anyRollback && anyStall, "짝 판에 되감기 · 멈춤이 실제로 있어야 한다")
        assertEquals(TankDuelEngine(5uL, TankDuelRules.standard).fingerprint, TankDuelLockstep.newDuel(5, TankDuelRules.standard).fingerprint)
    }
}
