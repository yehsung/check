// 원본: Tests/checkTests/GoldenExport/games-tetris-minigame/GoldenExportBumpSoccer.swift @ fbf6b878(bump-soccer 골든 아홉 장 생성기)
package com.yehsung.aingcheck.core.rules.minigame.bumpsoccer

import com.yehsung.aingcheck.testkit.golden.Golden
import com.yehsung.aingcheck.testkit.golden.GoldenFile
import com.yehsung.aingcheck.testkit.golden.hex64
import com.yehsung.aingcheck.testkit.golden.int
import com.yehsung.aingcheck.testkit.golden.long
import com.yehsung.aingcheck.testkit.golden.string
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/**
 * 아잉 박치기 축구 — Kotlin 엔진이 Swift 와 비트로 같다. 상수 · 상태 칸 표(이름 · 묶음 · 종류 · 묶음 값) · isqrt · 1:1 대본 8 ·
 * 연습 대본 12(세기 셋 × 사람 꼴 넷 — K2 어려움 계획 포함) · 컴퓨터끼리 9 · 사슬 · 판 1 경계 장면 24.
 *
 * 입력은 골든 spec 글자대로 여기서 다시 만든다(Swift 와 같은 정의 — [BumpSoccerScriptKit]). 대조는 Swift 가 낸 값과 Kotlin 이 돈 값이다
 * (상수 하나 · 처리 순서 하나를 바꾸면 빨갛다 — 망가뜨려 본 기록은 커밋 메시지).
 */
class BumpSoccerGoldenTest {
    private fun longs(text: String): List<Long> = if (text.isEmpty()) emptyList() else text.split(' ').map { it.toLong() }
    private fun hexes(text: String): List<ULong> = if (text.isEmpty()) emptyList() else text.split(' ').map { Golden.hex64(it) }
    private fun hex(v: ULong): String = BumpSoccerScriptKit.hex(v)

    private fun JsonObject.value(key: String): String {
        return (this[key] as JsonPrimitive).content
    }

    private fun assertCase(file: GoldenFile, id: String, want: Map<String, String>, got: Map<String, String>) {
        val diff = want.keys.filter { want[it] != got[it] }
        assertTrue(diff.isEmpty(), file.failure(id, diff.joinToString("\n") { "$it: 골든 ${want[it]} · Kotlin ${got[it]}" }))
    }

    @Test
    fun constantsMatchSwift() {
        val file = Golden.load("bump-soccer/constants")
        val k = BumpSoccerConst
        val ai = BumpSoccerAI
        val expected: Map<String, Map<String, String>> = buildMap {
            put("field", mapOf("unit" to k.unit, "fieldW" to k.fieldW, "ceiling" to k.ceiling, "goalDepth" to k.goalDepth, "barMid" to k.barMid,
                "barR" to k.barR, "barSlope" to k.barSlope, "bodyR" to k.bodyR, "ballR" to k.ballR, "goalMouthReach" to k.goalMouthReach,
                "xMin" to k.xMin, "xMax" to k.xMax).mapValues { it.value.toString() })
            put("body", mapOf("move" to k.move, "accel" to k.accel, "jumpV" to k.jumpV, "bodyGravity" to k.bodyGravity,
                "jumpBuffer" to k.jumpBuffer).mapValues { it.value.toString() })
            put("ball", mapOf("ballGravity" to k.ballGravity, "drag" to k.drag, "maxBall" to k.maxBall, "eGround" to k.eGround,
                "groundFriction" to k.groundFriction, "roll" to k.roll, "restVY" to k.restVY, "eWall" to k.eWall, "eCeiling" to k.eCeiling,
                "eBar" to k.eBar, "eHead" to k.eHead, "headLift" to k.headLift).mapValues { it.value.toString() })
            put("kick", mapOf("kickActive" to "${k.kickActive}", "kickCool" to "${k.kickCool}", "kickOffX" to "${k.kickOffX}",
                "kickOffY" to "${k.kickOffY}", "kickR" to "${k.kickR}", "kickLowBelow" to "${k.kickLowBelow}", "kickMidBelow" to "${k.kickMidBelow}",
                "kickLow" to "${k.kickLowVX} ${k.kickLowVY}", "kickMid" to "${k.kickMidVX} ${k.kickMidVY}", "kickHigh" to "${k.kickHighVX} ${k.kickHighVY}",
                "knockVX" to "${k.knockVX}", "knockVY" to "${k.knockVY}"))
            put("match", mapOf("goalFreeze" to k.goalFreeze, "kickoffWait" to k.kickoffWait, "goldenFreeze" to k.goldenFreeze,
                "startXL" to k.startXL, "startXR" to k.startXR, "ball0X" to k.ball0X, "ball0Y" to k.ball0Y, "concedeDX" to k.concedeDX,
                "concedeY" to k.concedeY, "tickHz" to k.tickHz, "checkpointEvery" to k.checkpointEvery, "engineVersion" to k.engineVersion,
                "histSlots" to BumpSoccerGame.HIST_SLOTS.toLong()).mapValues { it.value.toString() })
            for ((id, r) in listOf("rules-duel" to BumpSoccerRules.duel, "rules-practice" to BumpSoccerRules.practice,
                "rules-prototype-parity" to BumpSoccerRules.prototypeParity)) {
                put(id, mapOf("liveTicks" to "${r.liveTicks}", "goldenTicks" to "${r.goldenTicks}", "winGoals" to "${r.winGoals}",
                    "introTicks" to "${r.introTicks}", "goldenReset" to "${r.goldenReset}"))
            }
            for ((i, r) in BumpSoccerAI.table.withIndex()) {
                put("rung-${i + 1}", mapOf("react" to r.react, "think" to r.think, "speedPct" to r.speedPct, "jumpPm" to r.jumpPm,
                    "kickPm" to r.kickPm, "aimPt" to r.aimPt, "pressPm" to r.pressPm).mapValues { it.value.toString() })
            }
            put("ai", mapOf("home" to ai.home, "keepVX" to ai.keepVX, "keepLow" to ai.keepLow, "keepHigh" to ai.keepHigh, "keepTicks" to ai.keepTicks,
                "landHorizon" to ai.landHorizon, "headY" to ai.headY, "crossHorizon" to ai.crossHorizon).mapValues { it.value.toString() })
            put("ai-plan", mapOf("planFrom" to ai.planFrom, "planThink" to ai.planThink, "planGuard" to ai.planGuard,
                "planHeadTicks" to ai.planHeadTicks, "planHeadDY" to ai.planHeadDY, "planKickTicks" to ai.planKickTicks,
                "hopBehindLow" to ai.hopBehindLow, "hopBehindHigh" to ai.hopBehindHigh, "hopBallY" to ai.hopBallY).mapValues { it.value.toString() })
            put("phase-codes", BumpSoccerPhase.entries.associate { it.name to "${it.rawValue}" })
            put("end-codes", mapOf("running" to "0") + BumpSoccerWinner.entries.associate { it.name to "${it.rawValue}" })
            put("event-bits", BumpSoccerEvents.named.associate { it.first to "${it.second}" })
            put("practice-levels", BumpSoccerPracticeLevel.entries.associate { it.rawValue to "${it.rung}" })
        }
        // planMeet 은 골든 칸이 아니다(K2 — 대본 판 practice-scripts · cpu-vs-cpu 가 잰다).
        for (c in file.cases) {
            val id = c.string("id")
            if (id == "backdrop") continue
            val want = c.keys.filter { it != "id" }.associateWith { c.value(it) }
            val got = expected[id] ?: error("모르는 상수 묶음 $id")
            assertEquals(want.keys, got.keys, file.failure(id, "칸 이름이 다르다"))
            assertCase(file, id, want, got)
        }
        val b = file.case("backdrop")
        assertEquals(hex(BumpSoccerBackdrop.duelSalt), b.string("duelSalt"))
        assertEquals(b.string("practice"), BumpSoccerPracticeLevel.entries.joinToString(" ") { "${it.rawValue}:${BumpSoccerBackdrop.practice(it).rawValue}" })
        val seeds = longs(b.string("duelSeeds"))
        assertEquals(16, seeds.size)
        assertEquals(b.string("duelPicks"), seeds.joinToString(" ") { BumpSoccerBackdrop.duel(it).rawValue }, file.failure("backdrop", "1:1 하늘(K3)"))
    }

    @Test
    fun stateFieldTableMatchesSwift() {
        val file = Golden.load("bump-soccer/state-fields")
        val t = file.case("table")
        val f = BumpSoccerGame.stateFields
        assertEquals(t.long("count"), f.size.toLong())
        assertEquals(t.string("names"), f.joinToString(" ") { it.name })
        assertEquals(t.string("groups"), f.joinToString(" ") { it.group.name })
        assertEquals(t.string("kinds"), f.joinToString(" ") { it.kind.name })
        assertEquals(t.long("fp"), f.count { it.group == BumpSoccerStateField.Group.fp }.toLong())
        assertEquals(t.long("fpCPU"), f.count { it.group == BumpSoccerStateField.Group.fpCPU }.toLong())
        assertEquals(t.long("extra"), f.count { it.group == BumpSoccerStateField.Group.extra }.toLong())

        val s = file.case("packed-sample")
        val scripts = Golden.load("bump-soccer/practice-scripts")
        val c = scriptCase(scripts.case(s.string("case")))
        val run = BumpSoccerScriptKit.run(c, maxTicks = s.long("afterTicks"))
        assertEquals(s.long("afterTicks"), run.game.tickNo)
        assertEquals(s.string("packed"), run.game.packedState().joinToString(" "), file.failure("packed-sample", "묶음 값"))
        assertEquals(s.string("fingerprint"), hex(run.game.fingerprint()))
        // 묶음 → 되풀기 → 같은 판(강제 되감기 ② 의 뿌리).
        val back = BumpSoccerGame.unpack(run.game.packedState(), c.newGame())
        assertEquals(run.game, back)
    }

    @Test
    fun isqrtMatchesSwift() {
        val file = Golden.load("bump-soccer/isqrt")
        for (c in file.cases) {
            val ins = hexes(c.string("in")).map { it.toLong() }
            val outs = longs(c.string("out"))
            assertEquals(outs.size, ins.size)
            for (i in ins.indices) assertEquals(outs[i], BumpSoccerConst.isqrt(ins[i]), file.failure(c.string("id"), "in ${ins[i]}"))
        }
    }

    private fun scriptCase(c: JsonObject): BumpSoccerScriptKit.Case = BumpSoccerScriptKit.Case(
        id = c.string("id"), rules = c.string("rules"), seed = c.hex64("seed"), cpuLeft = c.int("cpuLeft"), cpuRight = c.int("cpuRight"),
        key = c.hex64("key"), phases = BumpSoccerScriptKit.phases(c.string("phases")),
    )

    private fun checkScripts(file: GoldenFile): Int {
        val styles = file.case("styles")
        for ((sn, s) in BumpSoccerScriptKit.styles) {
            assertEquals(styles.string(sn), listOf(s.maxLen, s.pLeft, s.pRight, s.pJump, s.pKick).joinToString(" "), file.failure("styles", sn))
        }
        var n = 0
        for (c in file.cases) {
            if (c.string("id") == "styles") continue
            val sc = scriptCase(c)
            val run = BumpSoccerScriptKit.run(sc)
            val g = run.game
            val want = listOf("every120", "chain", "endTick", "finish", "winner", "goalsL", "goalsR", "ownGoalsL", "ownGoalsR", "final", "finalFields",
                "events", "eventTicks").associateWith { c.value(it) }
            val got = mapOf(
                "every120" to run.every120.joinToString(" ") { hex(it) }, "chain" to hex(run.chain.value), "endTick" to "${g.tickNo}",
                "finish" to (g.finish?.rawValue ?: "none"), "winner" to listOf("running", "left", "right", "draw")[g.endCode.toInt()],
                "goalsL" to "${g.goalsL}", "goalsR" to "${g.goalsR}", "ownGoalsL" to "${g.ownGoalsL}", "ownGoalsR" to "${g.ownGoalsR}",
                "final" to hex(g.fingerprint()), "finalFields" to g.fingerprintFields().take(32).joinToString(" "),
                "events" to hex(run.events.value), "eventTicks" to "${run.eventTicks}",
            )
            assertCase(file, sc.id, want, got)
            n += 1
        }
        return n
    }

    @Test
    fun duelScriptsMatchSwift() {
        assertEquals(8, checkScripts(Golden.load("bump-soccer/duel-scripts")))
    }

    @Test
    fun practiceScriptsMatchSwift() {
        assertEquals(12, checkScripts(Golden.load("bump-soccer/practice-scripts")))
    }

    @Test
    fun cpuVersusCpuMatchesSwift() {
        assertEquals(9, checkScripts(Golden.load("bump-soccer/cpu-vs-cpu")))
    }

    @Test
    fun chainMatchesSwift() {
        val file = Golden.load("bump-soccer/chain")
        for (c in file.cases) {
            assertEquals(c.string("chain"), hex(BumpSoccerChain.of(hexes(c.string("checkpoints")))), file.failure(c.string("id"), "사슬"))
        }
        // 실제 판 사슬(duel-brawl-left)은 대본으로도 다시 만든다.
        val duel = Golden.load("bump-soccer/duel-scripts").case("duel-brawl-left")
        val real = BumpSoccerScriptKit.run(scriptCase(duel)).every120
        assertEquals(file.case("duel-brawl-left").string("checkpoints"), real.joinToString(" ") { hex(it) })
    }

    @Test
    fun scenesMatchSwift() {
        val file = Golden.load("bump-soccer/scenes")
        assertEquals(24, file.cases.size)
        for (c in file.cases) {
            val id = c.string("id")
            val g = BumpSoccerScriptKit.sceneStart(c.string("set"))
            val every30 = mutableListOf<ULong>()
            val fold = BumpSoccerFNV()
            val events = BumpSoccerFNV()
            var eventTicks = 0
            var steps = 0
            for ((l, r) in BumpSoccerScriptKit.sceneInputs(c.string("inputs"))) {
                if (g.isOver) break
                val ev = g.tick(BumpSoccerInput.ofBits(l), BumpSoccerInput.ofBits(r))
                steps += 1
                val fp = g.fingerprint()
                fold.add(fp)
                if (steps % 30 == 0) every30 += fp
                if (ev != 0) {
                    events.add(g.tickNo)
                    events.add(ev.toULong())
                    eventTicks += 1
                }
            }
            val want = listOf("steps", "endTick", "every30", "stepFold", "final", "finalFields", "events", "eventTicks").associateWith { c.value(it) }
            val got = mapOf(
                "steps" to "$steps", "endTick" to "${g.tickNo}", "every30" to every30.joinToString(" ") { hex(it) }, "stepFold" to hex(fold.value),
                "final" to hex(g.fingerprint()), "finalFields" to g.fingerprintFields().take(32).joinToString(" "), "events" to hex(events.value),
                "eventTicks" to "$eventTicks",
            )
            assertCase(file, id, want, got)
        }
    }

    /** 끝난 판은 정말 아무것도 안 바꾼다(마지막 걸음 사건도 그대로) — Swift `tick` 첫 줄. */
    @Test
    fun finishedGameIgnoresTicks() {
        val g = BumpSoccerScriptKit.sceneStart("phase=0 phaseLeft=0 goalsL=4 ball.x=71680 ball.y=2048 ball.vx=600")
        var guard = 0
        while (!g.isOver && guard++ < 400) g.tick(BumpSoccerInput.none, BumpSoccerInput.none)
        assertTrue(g.isOver, "다섯째 골로 끝나야 한다")
        val before = g.packedState()
        assertEquals(0, g.tick(BumpSoccerInput(right = true, jump = true), BumpSoccerInput(left = true, kick = true)))
        assertTrue(before.contentEquals(g.packedState()))
        assertEquals(BumpSoccerFinish.goals, g.finish)
    }
}
