// 원본: 없음 — Kotlin 이식에만 있는 위험(참조 타입 복제 · 칸 표 누락)을 잰다. Swift 짝: BumpSoccerStateFieldTests(stateFieldTableCoversEveryStoredProperty) ·
//       BumpSoccerLockstepTests 의 강제 되감기 ②(Swift 는 값 타입이라 대입이 복사다).
package com.yehsung.aingcheck.core.rules.minigame.bumpsoccer

import com.yehsung.aingcheck.core.rules.lockstep.BumpSoccerDuelEngine
import com.yehsung.aingcheck.core.rules.lockstep.BumpSoccerDuelReport
import com.yehsung.aingcheck.core.rules.lockstep.BumpSoccerLockstep
import com.yehsung.aingcheck.core.rules.lockstep.BumpSoccerLockstepGoldenTest
import com.yehsung.aingcheck.core.rules.lockstep.LockstepConfig
import com.yehsung.aingcheck.core.rules.lockstep.LockstepFaults
import com.yehsung.aingcheck.core.rules.lockstep.LockstepSession
import com.yehsung.aingcheck.core.rules.lockstep.LockstepWire
import com.yehsung.aingcheck.core.rules.lockstep.LockstepWireDecoded
import com.yehsung.aingcheck.core.rules.lockstep.LockstepWireFrame
import java.lang.reflect.Modifier
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotEquals
import kotlin.test.assertNotSame
import kotlin.test.assertTrue

class BumpSoccerKotlinCopyTest {
    private fun instanceFields(c: Class<*>): List<String> =
        c.declaredFields.filter { !Modifier.isStatic(it.modifiers) }.map { it.name }.sorted()

    /** 저장 칸을 더하고 표(300칸)를 안 고치면 빨갛다 — Swift `stateFieldTableCoversEveryStoredProperty` 의 Kotlin 짝. */
    @Test
    fun stateFieldTableCoversEveryStoredField() {
        val config = setOf("rules", "cpuLeft", "cpuRight")
        val nested = setOf("bodyL", "bodyR", "ball", "rng", "aiL", "aiR", "hist")
        val game = instanceFields(BumpSoccerGame::class.java)
        val scalars = game.filter { it !in config && it !in nested }
        assertEquals(nested + config, game.filter { it in config || it in nested }.toSet(), "판 칸 이름이 바뀌었다: $game")
        assertEquals(15, scalars.size, "판 낱칸: $scalars")
        val body = instanceFields(BumpSoccerBody::class.java)
        val ball = instanceFields(BumpSoccerBall::class.java)
        val ai = instanceFields(BumpSoccerAI::class.java).filter { it != "rung" }
        val rng = instanceFields(BumpSoccerRandom::class.java)
        val total = scalars.size + 2 * body.size + ball.size + rng.size + 2 * ai.size + BumpSoccerGame.HIST_SLOTS * 4
        assertEquals(BumpSoccerGame.stateFields.size, total, "칸 표 300 = 낱칸 15 + 몸 9×2 + 공 4 + 난수 1 + AI 3×2 + hist 256 (몸 $body · 공 $ball · AI $ai · 난수 $rng)")
        assertEquals(listOf(9, 4, 3, 1), listOf(body.size, ball.size, ai.size, rng.size))
    }

    private fun practiceCase(level: BumpSoccerPracticeLevel) = BumpSoccerScriptKit.Case(
        "copy-${level.rawValue}", "practice", 20_261_219uL, 0, level.rung, 13u, BumpSoccerScriptKit.phases("1000000:brawl:idle"),
    )

    /** 사본은 깊다 — 원본을 더 돌려도 사본은 그대로이고, 표의 어느 칸을 바꿔도 `==` 가 다르다고 한다. */
    @Test
    fun copyIsDeepAndEqualityCoversEveryField() {
        val run = BumpSoccerScriptKit.run(practiceCase(BumpSoccerPracticeLevel.hard), maxTicks = 700)
        val g = run.game
        val snap = g.copy()
        val packed = snap.packedState()
        assertEquals(g, snap)
        assertNotSame(g.bodyL, snap.bodyL)
        assertNotSame(g.hist, snap.hist)
        repeat(50) { g.tick(BumpSoccerInput(right = true, kick = it % 7 == 0), BumpSoccerInput.none) }
        assertTrue(packed.contentEquals(snap.packedState()), "원본을 돌렸더니 사본이 바뀌었다(얕은 복사)")
        assertNotEquals(g, snap)
        // 표의 칸마다 1 을 더하면 같지 않다(같음이 모든 칸을 본다).
        for (f in BumpSoccerGame.stateFields) {
            val other = snap.copy()
            f.write(other, f.read(other) xor 1L)
            assertNotEquals(snap, other, "칸 ${f.name} 이 == 에 안 들어간다")
        }
    }

    /** 강제 되감기: 걸음 k 마다 사본을 떠 5걸음 가 본 뒤 되돌려 다시 가도 끝 지문 · 1초 사슬이 곧장 간 판과 같다. */
    @Test
    fun forcedRollbackReplaysToTheSameGame() {
        for (level in BumpSoccerPracticeLevel.entries) {
            val c = practiceCase(level)
            val straight = BumpSoccerScriptKit.run(c, keepInputs = true)
            val g = c.newGame()
            val inputs = straight.inputs
            val chain = BumpSoccerChain()
            var i = 0
            while (i < inputs.size) {
                if (i % 7 == 3) {
                    val snap = g.copy()
                    for (j in i until minOf(i + 5, inputs.size)) g.tick(BumpSoccerInput.ofBits(inputs[j].second), BumpSoccerInput.ofBits(inputs[j].first))
                    g.assign(snap)
                }
                g.tick(BumpSoccerInput.ofBits(inputs[i].first), BumpSoccerInput.ofBits(inputs[i].second))
                if (BumpSoccerChain.isCheckpoint(g.tickNo)) chain.add(g.fingerprint())
                i += 1
            }
            assertEquals(straight.game, g, "${level.rawValue}: 되감은 판이 곧장 간 판과 다르다")
            assertEquals(straight.chain.value, chain.value)
            assertTrue(straight.game.isOver)
        }
    }

    /** 음성 대조: 되감기를 끈 세션은 늦은 입력을 굳혀 두 기기 보고가 갈린다(검사가 실제로 갈라짐을 잡는다). */
    @Test
    fun disabledRollbackDiverges() {
        fun pairRun(faults: LockstepFaults): Pair<BumpSoccerDuelReport?, BumpSoccerDuelReport?> {
            val cfg = LockstepConfig(4, 8, 20, 30, faults = faults)
            val p = BumpSoccerLockstepGoldenTest.Pair2(cfg, 60.0, BumpSoccerLockstepGoldenTest.brawl(3u))
            p.delayAB = 0.11
            p.delayBA = 0.13
            while (p.now < 200 && !(p.a.isPeerCaughtUp && p.b.isPeerCaughtUp)) p.step()
            return p.a.final?.let { BumpSoccerDuelReport.of(it) } to p.b.final?.let { BumpSoccerDuelReport.of(it) }
        }
        val good = pairRun(LockstepFaults.none)
        assertTrue(good.first!!.agrees(good.second!!))
        val bad = pairRun(LockstepFaults(disableRollback = true))
        val agree = bad.first != null && bad.second != null && bad.first!!.agrees(bad.second!!)
        assertTrue(!agree, "되감기를 껐는데도 두 기기가 같다 — 짝 판이 갈라짐을 못 잰다")
    }

    /** 장 왕복이 세션 사이에서 실제로 글자를 거친다(같은 객체를 넘기지 않는다). */
    @Test
    fun frameTextRoundTrip() {
        val s = LockstepSession(BumpSoccerDuelEngine(BumpSoccerGame.duel()), 0)
        val out = s.frame(0.02) { _, _ -> BumpSoccerLockstep.tickInput(BumpSoccerInput(right = true)) }
        val f: LockstepWireFrame = out.outgoing ?: error("첫 프레임은 늘 보낸다")
        val text = LockstepWire.encode(f)
        assertTrue(text.startsWith("{\"v\":1,\"s\":0,\"q\":1,"), text)
        assertEquals(f, (LockstepWire.decode(text) as LockstepWireDecoded.Ok).frame)
    }
}
