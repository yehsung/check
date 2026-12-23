// 원본: Tests/checkTests/GoldenExport/games-tetris-minigame/GoldenExportHill.swift @ 4147d183(hill/rules · hill/terrain · hill/scripted · hill/game · hill/duel-game 생성기)
package com.yehsung.aingcheck.core.rules.minigame.hill

import com.yehsung.aingcheck.core.rules.minigame.Fnv1a64
import com.yehsung.aingcheck.core.rules.minigame.GoldenFailures
import com.yehsung.aingcheck.core.rules.minigame.GoldenOps
import com.yehsung.aingcheck.testkit.golden.Golden
import com.yehsung.aingcheck.testkit.golden.hex64
import com.yehsung.aingcheck.testkit.golden.int
import com.yehsung.aingcheck.testkit.golden.long
import com.yehsung.aingcheck.testkit.golden.string
import kotlinx.serialization.json.JsonObject
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/**
 * 아잉 언덕 드라이브 — Kotlin 엔진이 Swift 와 **비트로** 같다(설계서 §3.10 다섯 묶음 + 게임 층 혼자 · 1:1):
 * 상수 · 사분면 표 · 방향 · 정수 연산 · 해시 · 커피 · 하루 코스 · 걸음 단위 · 지형(씨앗 넷 · 음수 마디 · 가장 가까운 점) ·
 * 결정성 대본(120걸음마다 차 18칸) · 로봇 테이프 · 무작위 입력 대본 16(음수 x · 10 km 너머 · 넘어진 뒤 구르기) ·
 * 정수 운전 판 · 무작위 판 · 코스 끝(지나친 컵 28 놓침) · 흐름(누적기 · 보간 장 · [다시] · 코스 바꾸기 · 그만두기) ·
 * 1:1(넘어짐 → 다시 출발 · 결승 · 연료 끝 · 3분 · 넘어짐 멈춤 중 3분) · 걸음마다 화면 · 방송 파생 값(hud — 연료 천분율 · 다음 커피 ·
 * duelStatus · 남은 걸음 · 다시 설 x).
 *
 * 입력을 만드는 규칙은 골든 spec 글자를 보고 여기서 다시 만든다(Swift 생성기와 같은 정의). 대조는 Swift 가 낸 값과 Kotlin 이 돈
 * 값 — 같은 입력이면 영원히 초록인 비교가 아니다(엔진 상수 하나를 바꾸면 빨갛다는 것을 손으로 확인했다).
 */
class HillGoldenTest {

    // MARK: 도우미(Swift GoldenExportHill 과 같은 정의)

    private fun longs(text: String): List<Long> = if (text.isEmpty()) emptyList() else text.split(' ').map { it.toLong() }

    private fun fnv(fields: List<Long>): ULong {
        val h = Fnv1a64()
        for (f in fields) h.add(f)
        return h.value
    }

    private fun bit(flag: Boolean): Long = if (flag) 1L else 0L

    private fun carRow(car: HillCar): List<Long> =
        car.fingerprintFields + listOf(car.tick.toLong(), car.contacts.toLong(), bit(car.airborne), bit(car.crashed))

    private fun eventText(e: HillGame.Event): String {
        val body = when (val k = e.kind) {
            is HillGame.Event.Kind.Coffee -> "coffee:${k.index}"
            is HillGame.Event.Kind.CoffeeMissed -> "missed:${k.index}"
            is HillGame.Event.Kind.Landing -> "landing:${k.centimetersPerSecond}"
            HillGame.Event.Kind.Crash -> "crash:0"
            HillGame.Event.Kind.Respawn -> "respawn:0"
            is HillGame.Event.Kind.StageChanged -> "stage:${k.stage.rawValue}"
            is HillGame.Event.Kind.Ended -> "end:${k.reason.rawValue}"
            // 묘기 코스(12-18) 사건 — 고전 코스 골든엔 나오지 않는다(HillStuntGoldenTest 가 본다).
            HillGame.Event.Kind.LoopIn -> "loopIn:0"
            HillGame.Event.Kind.LoopSlow -> "loopSlow:0"
            HillGame.Event.Kind.Loop -> "loop:1"
            is HillGame.Event.Kind.Flip -> "flip:${k.turns}"
        }
        return "${e.seq}@${e.tick}:$body"
    }

    private fun firstDiff(want: List<Long>, got: List<Long>): String {
        val i = (0 until maxOf(want.size, got.size)).firstOrNull { want.getOrNull(it) != got.getOrNull(it) }
            ?: return "같다"
        return "칸 $i 부터 갈린다(Swift ${want.getOrNull(i)} · Kotlin ${got.getOrNull(i)}, 길이 Swift ${want.size} · Kotlin ${got.size})"
    }

    // MARK: 입력 규칙

    /** 꼴: (maxLen, b0, b1, b2) — 섞음 · 가속 위주 · 뒤로 위주 · 1~6걸음마다 바꿈. */
    private val randomStyles: List<List<ULong>> = listOf(
        listOf(120uL, 20uL, 65uL, 90uL), listOf(200uL, 10uL, 90uL, 100uL), listOf(200uL, 10uL, 25uL, 95uL), listOf(6uL, 25uL, 50uL, 75uL),
    )

    private fun randomTape(key: ULong, style: Int, steps: Int): IntArray {
        val s = randomStyles[style]
        val out = IntArray(steps)
        var n = 0
        var k = 0uL
        while (n < steps) {
            val r = HillFixed.mix64(key + 0x9E3779B97F4A7C15uL * (k + 1uL))
            k += 1uL
            val pick = (r shr 32) % 100uL
            val code = if (pick < s[1]) 0 else if (pick < s[2]) 1 else if (pick < s[3]) 2 else 3
            val length = (1uL + r % s[0]).toInt()
            for (i in 0 until length) {
                if (n >= steps) break
                out[n] = code
                n += 1
            }
        }
        return out
    }

    private fun integerPolicy(car: HillCar): Pair<Boolean, Boolean> {
        var a = car.a
        if (a >= HillFixed.turn / 2) a -= HillFixed.turn
        val deg = HillFixed.turn / 360
        if (car.airborne) {
            if (a > 10 * deg) return Pair(false, true)
            if (a < -10 * deg) return Pair(true, false)
            return Pair(false, false)
        }
        if (a > 25 * deg) return Pair(false, true)
        if (a > 15 * deg) return Pair(false, false)
        return Pair(true, false)
    }

    // MARK: hill/rules

    @Test
    fun rulesMatchSwift() {
        val golden = Golden.load("hill/rules")
        val f = GoldenFailures(golden)

        val c = golden.case("constants")
        val ints = mapOf(
            "hillTerrainVersion" to HillTerrain.hillTerrainVersion.toLong(), "hillPhysicsVersion" to HillCar.hillPhysicsVersion.toLong(),
            "one" to HillFixed.one, "turn" to HillFixed.turn, "quarter" to HillFixed.quarter,
            "radiansToTurnUnits" to HillFixed.radiansToTurnUnits, "node" to HillTerrain.node, "flatEnd" to HillTerrain.flatEnd,
            "rampEnd" to HillTerrain.rampEnd,
        )
        for ((k, v) in ints) f.check("constants", c.int(k).toLong() == v) { "$k Swift ${c.int(k)} · Kotlin $v" }
        val lines = mapOf(
            "octaveSpan" to HillTerrain.octaveSpan, "octaveMinAmp" to HillTerrain.octaveMinAmp, "octaveMaxAmp" to HillTerrain.octaveMaxAmp,
            "difficultyX" to HillTerrain.difficultyX, "difficultyD" to HillTerrain.difficultyD,
            "probeX" to HillCar.probeX, "probeY" to HillCar.probeY, "probeRadius" to HillCar.probeRadius,
            "car" to listOf(
                HillCar.gravityPerStep, HillCar.invBodyMass, HillCar.invBodyInertia, HillCar.invWheelMass, HillCar.wheelRadius,
                HillCar.rearAnchorX, HillCar.frontAnchorX, HillCar.anchorY, HillCar.restLength, HillCar.travelMin, HillCar.travelMax,
                HillCar.springY, HillCar.damperY, HillCar.springX, HillCar.damperX, HillCar.bumpStop, HillCar.tireFriction,
                HillCar.rimSpeedMax, HillCar.motorAccel, HillCar.brakeDecel, HillCar.reverseAccel, HillCar.reverseSpeedMax,
                HillCar.motorReaction, HillCar.airTiltAccel, HillCar.airTiltMax, HillCar.rollResistance, HillCar.airDrag,
                HillCar.angularDamping, HillCar.vmaxPerStep, HillCar.vyMaxPerStep, HillCar.slop, HillCar.correction,
                HillCar.bodyFriction, HillCar.third, HillCar.headX, HillCar.headY, HillCar.headRadius, HillCar.fuelFull.toLong(),
                HillCar.startX, HillCar.startBodyLift, HillCar.startWheelGap,
            ),
            "game" to listOf(
                HillGame.maxScore, HillGame.serverSecondsPerMeterNumerator, HillGame.serverSecondsPerMeterDenominator,
                HillGame.stepsPerSecond, HillGame.unitsPerStep, HillGame.maxStepUnits, HillGame.crashHoldTicks,
                HillGame.outOfCoffeeHoldTicks, HillGame.courseEndHoldTicks, HillGame.goalHoldTicks, HillGame.timeUpHoldTicks,
                HillGame.stillTicksToEnd, HillGame.emptyTicksToEnd, HillGame.fuelWarningTicks, HillGame.pixelsPerMeterAtZoomOne,
                HillGame.screenAnchorX, HillGame.screenAnchorY, HillGame.landingEventMinCentimetersPerSecond,
                HillGame.duelRespawnTicks, HillGame.skyBlendMeters, HillGame.eventKeep,
            ).map { it.toLong() },
            "game64" to listOf(
                HillGame.stillSpeedPerStep, HillGame.coffeeReach, HillGame.coffeeBelow, HillGame.coffeeAbove, HillGame.coffeeLift,
                HillGame.cameraLeadSeconds, HillGame.cameraLeadMin, HillGame.cameraLeadMax, HillGame.cameraZoomDepth,
                HillGame.cameraZoomSpeed, HillGame.cameraCarLift, HillGame.cameraAhead, HillGame.cameraGroundLift,
                HillGame.wobbleSpring, HillGame.wobbleDamping, HillGame.wobbleKick, HillGame.wobbleLimit, HillGame.wheelSpinPerMeter,
                HillGame.duelRespawnBack,
            ),
            "stageStartMeters" to HillGame.stageStartMeters.map { it.toLong() },
            "skyThresholdMeters" to HillGame.skyThresholdMeters.map { it.toLong() },
            "duelStandard" to (HillGame.Mode.duelStandard as HillGame.Mode.Duel).let { listOf(it.goalMeters.toLong(), it.limitTicks.toLong()) },
        )
        for ((k, v) in lines) {
            val want = longs(c.string(k))
            f.check("constants", want == v) { "$k ${firstDiff(want, v)}" }
        }

        val qt = golden.case("quarter-table")
        f.check("quarter-table", qt.int("count") == HillFixed.quarterTable.size) { "칸 수 Kotlin ${HillFixed.quarterTable.size}" }
        val table = HillFixed.quarterTable
        val samples = longs(qt.string("samples"))
        val gotSamples = (table.indices step 64).map { table[it] }
        f.check("quarter-table", samples == gotSamples) { "표 64칸마다 ${firstDiff(samples, gotSamples)}" }
        f.check("quarter-table", qt.hex64("fnv") == fnv(table)) { "표 1,025칸 FNV Kotlin ${Golden.hex64Text(fnv(table))}" }

        val d = golden.case("directions")
        val angles = longs(d.string("angles"))
        val gotY = angles.map { HillFixed.dirY(it) }
        val gotX = angles.map { HillFixed.dirX(it) }
        f.check("directions", longs(d.string("dirY")) == gotY) { "dirY ${firstDiff(longs(d.string("dirY")), gotY)}" }
        f.check("directions", longs(d.string("dirX")) == gotX) { "dirX ${firstDiff(longs(d.string("dirX")), gotX)}" }
        val sweep = (0 until d.int("sweepCount")).map { it.toLong() * 104_859L + ((it * 7_919) % 4_096).toLong() }
        val sweepFnv = fnv(sweep.flatMap { listOf(HillFixed.dirY(it), HillFixed.dirX(it)) })
        f.check("directions", d.hex64("sweepFnv") == sweepFnv) { "한 바퀴 고르게 ${sweep.size}각 FNV Kotlin ${Golden.hex64Text(sweepFnv)}" }

        val o = golden.case("ops")
        val av = longs(o.string("a"))
        val bv = longs(o.string("b"))
        val mul = ArrayList<Long>()
        val tdiv = ArrayList<Long>()
        val fdivq = ArrayList<Long>()
        val floorDiv = ArrayList<Long>()
        for (a in av) {
            for (b in bv) {
                mul += HillFixed.fmul(a, b)
                tdiv += HillFixed.tdiv(a, b)
                fdivq += HillFixed.fdivq(a, b)
                if (b > 0L) floorDiv += HillFixed.floorDiv(a, b)
            }
        }
        for ((k, got) in listOf("fmul" to mul, "tdiv" to tdiv, "fdivq" to fdivq, "floorDiv" to floorDiv)) {
            val want = longs(o.string(k))
            f.check("ops", want == got) { "$k ${firstDiff(want, got)}" }
        }
        val roots = longs(o.string("roots")).map { HillFixed.intRoot(it) }
        f.check("ops", longs(o.string("intRoot")) == roots) { "intRoot ${firstDiff(longs(o.string("intRoot")), roots)}" }

        val h = golden.case("hash")
        val mixed = GoldenOps.hexes(h.string("mixIn")).map { HillFixed.mix64(it) }
        f.check("hash", GoldenOps.hexes(h.string("mix64")) == mixed) { "mix64 Kotlin ${mixed.map { Golden.hex64Text(it) }}" }
        val signed = ArrayList<Long>()
        for (seed in GoldenOps.hexes(h.string("seeds"))) {
            for (oc in 0 until 4) for (i in longs(h.string("indexes"))) signed += HillFixed.rndSigned(seed, oc, i)
        }
        f.check("hash", longs(h.string("rndSigned")) == signed) { "rndSigned ${firstDiff(longs(h.string("rndSigned")), signed)}" }

        val cf = golden.case("coffee")
        val game = HillGame(cf.hex64("seed"))
        val meters = HillGame.coffeeMeters.map { it.toLong() }
        f.check("coffee", longs(cf.string("meters")) == meters) { "컵 거리 ${firstDiff(longs(cf.string("meters")), meters)}" }
        val world = HillGame.coffeeMeters.indices.flatMap { game.coffeeWorld(it).toList() }
        f.check("coffee", longs(cf.string("world")) == world) { "컵 자리 ${firstDiff(longs(cf.string("world")), world)}" }

        val cs = golden.case("course")
        val seeds = longs(cs.string("epochSeconds")).map { HillCourse.seedForEpochSeconds(it).toLong() }
        f.check("course", longs(cs.string("seeds")) == seeds) { "서울 날짜 ${firstDiff(longs(cs.string("seeds")), seeds)}" }
        val ymd = listOf(HillCourse.seed(2026, 12, 6).toLong(), HillCourse.seed(1999, 1, 31).toLong())
        f.check("course", longs(cs.string("ymd")) == ymd) { "yyyymmdd Kotlin $ymd" }

        val t = golden.case("time")
        val units = longs(t.string("nanoseconds")).map { HillGame.units(it).toLong() }
        f.check("time", longs(t.string("units")) == units) { "units ${firstDiff(longs(t.string("units")), units)}" }
        val stages = longs(t.string("meters")).map { HillGame.Stage.forDistance(it.toInt()).rawValue.toLong() }
        f.check("time", longs(t.string("stage")) == stages) { "단계 ${firstDiff(longs(t.string("stage")), stages)}" }
        val pairs = longs(t.string("deltaPairs"))
        val deltas = (pairs.indices step 2).map { HillGame.Pose.angleDelta(pairs[it], pairs[it + 1]) }
        f.check("time", longs(t.string("angleDelta")) == deltas) { "각 차 ${firstDiff(longs(t.string("angleDelta")), deltas)}" }

        f.assertNone()
        assertTrue(f.compared >= 30, "대조 수가 너무 적다(${f.compared})")
    }

    // MARK: hill/terrain

    @Test
    fun terrainMatchesSwift() {
        val golden = Golden.load("hill/terrain")
        val f = GoldenFailures(golden)
        val seedCases = listOf("day-20261206", "one", "answer", "high-bit-5")
        val terrains = seedCases.map { HillTerrain(golden.case(it).hex64("seed")) }
        for ((n, id) in seedCases.withIndex()) {
            val c = golden.case(id)
            val t = terrains[n]
            val nodes = (0L..2_000L step 50L).map { t.nodeHeight(it) }
            f.check(id, longs(c.string("nodes")) == nodes) { "마디 ${firstDiff(longs(c.string("nodes")), nodes)}" }
            val negative = (-20L..-1L).map { t.nodeHeight(it) }
            f.check(id, longs(c.string("negative")) == negative) { "음수 마디 ${firstDiff(longs(c.string("negative")), negative)}" }
            val span = fnv((0L..8_000L).map { t.nodeHeight(it) })
            f.check(id, c.hex64("spanFnv") == span) { "H(0…8000) 접기 Kotlin ${Golden.hex64Text(span)}" }
            val xs = longs(c.string("groundX"))
            val ground = xs.map { t.ground(it) }
            f.check(id, longs(c.string("ground")) == ground) { "땅 높이 ${firstDiff(longs(c.string("ground")), ground)}" }
            val raw = xs.map { t.height(it) }
            f.check(id, longs(c.string("heightRaw")) == raw) { "마디 식 ${firstDiff(longs(c.string("heightRaw")), raw)}" }
        }
        val spec = golden.case("spec")
        val day = HillTerrain(spec.hex64("seed"))
        f.check("spec", spec.int("h200").toLong() == day.nodeHeight(200) && spec.int("h2000").toLong() == day.nodeHeight(2_000)) {
            "H(200) Kotlin ${day.nodeHeight(200)} · H(2000) Kotlin ${day.nodeHeight(2_000)}"
        }

        val dc = golden.case("difficulty")
        val dd = longs(dc.string("x")).map { HillTerrain.difficulty(it) }
        f.check("difficulty", longs(dc.string("d")) == dd) { "D ${firstDiff(longs(dc.string("d")), dd)}" }
        val sm = longs(dc.string("t")).map { HillTerrain.smooth(it) }
        f.check("difficulty", longs(dc.string("smooth")) == sm) { "smooth ${firstDiff(longs(dc.string("smooth")), sm)}" }

        val rows = longs(golden.case("closest").string("rows"))
        assertEquals(0, rows.size % 8, "가장 가까운 점 행이 8칸씩이 아니다")
        var hits = 0
        for (r in rows.indices step 8) {
            val hit = terrains[rows[r].toInt()].closest(rows[r + 1], rows[r + 2], rows[r + 3])
            if (hit != null) hits += 1
            val got = listOf(bit(hit != null), hit?.nx ?: 0L, hit?.ny ?: 0L, hit?.depth ?: 0L)
            f.check("closest", rows.subList(r + 4, r + 8) == got) { "행 ${r / 8} (${rows.subList(r, r + 4)}) Swift ${rows.subList(r + 4, r + 8)} · Kotlin $got" }
        }
        f.assertNone()
        assertTrue(hits in 1 until rows.size / 8, "탐침이 한쪽으로만 났다 — 비교가 공허하다($hits)")
    }

    // MARK: hill/scripted

    @Test
    fun scriptedCarMatchesSwift() {
        val golden = Golden.load("hill/scripted")
        val f = GoldenFailures(golden)

        // ③ 결정성 대본.
        val sc = golden.case("scripted")
        val t42 = HillTerrain(sc.hex64("seed"))
        val car = HillCar(t42)
        val rows = ArrayList<ULong>()
        val rowValues = ArrayList<List<Long>>()
        for (k in 0 until sc.int("maxSteps")) {
            val brake = (k / 90) % 4 == 3
            car.step(!brake, brake, t42)
            if (car.tick % sc.int("every") == 0) {
                rowValues += listOf(car.tick.toLong()) + car.fingerprintFields
                rows += fnv(rowValues.last())
            }
            if (car.crashed) break
        }
        val wantRows = GoldenOps.hexes(sc.string("rows"))
        val bad = wantRows.indices.firstOrNull { wantRows[it] != rows.getOrNull(it) }
        f.check("scripted", bad == null && rows.size == wantRows.size) {
            "처음 갈린 줄 $bad (tick ${bad?.let { (it + 1) * sc.int("every") }}) Kotlin 값 ${bad?.let { rowValues.getOrNull(it) }} · 줄 수 Swift ${wantRows.size} · Kotlin ${rows.size}"
        }
        f.check("scripted", longs(sc.string("final")) == carRow(car)) { "끝 ${firstDiff(longs(sc.string("final")), carRow(car))}" }
        f.check("scripted", sc.int("distM") == car.distanceMeters && car.tick == 3_652 && car.crashed) {
            "거리 ${car.distanceMeters} · 걸음 ${car.tick} · 넘어짐 ${car.crashed}"
        }

        // ⑤ 로봇 테이프(차만 + 시제품 줍기 규칙).
        val tp = golden.case("tape")
        val day = HillTerrain(tp.hex64("seed"))
        val robot = HillCar(day)
        val refills = ArrayList<Long>()
        val marks = ArrayList<ULong>()
        var cup = 0
        for (token in tp.string("tape").split(' ')) {
            val code = token.substringBefore('x').toInt()
            repeat(token.substringAfter('x').toInt()) {
                robot.step(code and 1 != 0, code and 2 != 0, day)
                if (cup < HillGame.coffeeMeters.size && robot.cx >= (HillGame.coffeeMeters[cup] + 4).toLong() * HillFixed.one) {
                    robot.fuel = HillCar.fuelFull
                    cup += 1
                    refills += robot.tick.toLong()
                }
                if (robot.tick % 600 == 0) marks += fnv(carRow(robot))
            }
        }
        f.check("tape", longs(tp.string("refills")) == refills) { "채운 걸음 Swift ${tp.string("refills")} · Kotlin $refills" }
        val wantMarks = GoldenOps.hexes(tp.string("every600"))
        f.check("tape", wantMarks == marks) { "600걸음 해시: 처음 갈린 자리 ${wantMarks.indices.firstOrNull { wantMarks[it] != marks.getOrNull(it) }?.let { (it + 1) * 600 }}" }
        f.check("tape", longs(tp.string("final")) == carRow(robot) && tp.int("distM") == robot.distanceMeters) {
            "끝 ${firstDiff(longs(tp.string("final")), carRow(robot))}"
        }

        // 무작위 입력 대본 16개.
        var n = 0
        val finals = HashSet<ULong>()
        while (true) {
            val id = "random-$n"
            val c = golden.cases.firstOrNull { it.string("id") == id } ?: break
            val terrain = HillTerrain(c.hex64("seed"))
            val rc = HillCar(terrain, c.long("startX"))
            val refill = c.int("refill")
            var firstCrash = 0
            val every = ArrayList<ULong>()
            val codes = LongArray(4)
            for (code in randomTape(c.hex64("key"), c.int("style"), c.int("steps"))) {
                codes[code] += 1
                rc.step(code and 1 != 0, code and 2 != 0, terrain)
                if (refill > 0 && rc.tick % refill == 0) rc.fuel = HillCar.fuelFull
                if (rc.crashed && firstCrash == 0) firstCrash = rc.tick
                if (rc.tick % 1_000 == 0) every += fnv(carRow(rc))
            }
            f.check(id, longs(c.string("codes")) == codes.toList()) { "입력 열 Swift ${c.string("codes")} · Kotlin ${codes.toList()}" }
            val want = GoldenOps.hexes(c.string("every1000"))
            f.check(id, want == every) { "1,000걸음 해시: 처음 갈린 자리 ${want.indices.firstOrNull { want[it] != every.getOrNull(it) }?.let { (it + 1) * 1_000 }}" }
            f.check(id, longs(c.string("final")) == carRow(rc)) { "끝 ${firstDiff(longs(c.string("final")), carRow(rc))}" }
            f.check(id, c.int("distM") == rc.distanceMeters && c.int("firstCrash") == firstCrash) {
                "거리 ${rc.distanceMeters} · 첫 넘어짐 $firstCrash"
            }
            finals += fnv(carRow(rc))
            n += 1
        }
        f.assertNone()
        assertEquals(16, n, "무작위 대본 수")
        assertEquals(n, finals.size, "대본 끝이 겹친다 — 입력이 차에 안 닿는다")
    }

    // MARK: 게임 층

    private class Run(var game: HillGame) {
        val marks = ArrayList<ULong>()
        val events = ArrayList<String>()
        var steps = 0
        /** 걸음마다 [hudFields] 를 접은 FNV. */
        val hud = Fnv1a64()
    }

    /** 화면 · 1:1 방송(`st`) 이 읽는 파생 값 12칸(Swift GoldenExportHill.hudFields 와 같은 차례) — 판 지문에 없는 것만. */
    private fun hudFields(g: HillGame): List<Long> = listOf(
        g.distanceMeters.toLong(), g.fuel.toLong(), g.fuelPermille.toLong(), bit(g.isFuelLow), (g.metersToNextCoffee ?: -1).toLong(),
        g.duelStatus.rawValue.toLong(), (g.duelTicksLeft ?: -1).toLong(), bit(g.isPlaying), bit(g.isGameOver), g.respawnX,
        g.crashCount.toLong(), g.stage.rawValue.toLong(),
    )

    private fun drain(run: Run, last: Int): Int {
        var seq = last
        for (e in run.game.events(seq)) {
            run.events += eventText(e)
            seq = e.seq
        }
        return seq
    }

    private fun runPolicy(start: HillGame, limit: Int, every: Int, policy: (HillCar) -> Pair<Boolean, Boolean>): Run {
        val run = Run(start)
        run.game.action()
        var last = run.game.eventCount
        while (run.game.phase != HillGame.Phase.Result && run.game.tick < limit) {
            if (run.game.phase == HillGame.Phase.Running) {
                val input = policy(run.game.car)
                run.game.setControls(input.first, input.second)
            }
            run.game.step()
            run.steps += 1
            last = drain(run, last)
            for (x in hudFields(run.game)) run.hud.add(x)
            if (run.game.phase == HillGame.Phase.Running && run.game.tick % every == 0) run.marks += fnv(run.game.fingerprintFields)
        }
        return run
    }

    private fun runTape(start: HillGame, key: ULong, style: Int, maxSteps: Int): Run {
        val run = Run(start)
        run.game.action()
        var last = run.game.eventCount
        for (code in randomTape(key, style, maxSteps)) {
            if (run.game.phase == HillGame.Phase.Result) break
            run.game.setControls(code and 1 != 0, code and 2 != 0)
            run.game.step()
            run.steps += 1
            last = drain(run, last)
            for (x in hudFields(run.game)) run.hud.add(x)
            if (run.steps % 1_000 == 0) run.marks += fnv(run.game.fingerprintFields)
        }
        return run
    }

    private fun checkGame(f: GoldenFailures, id: String, c: JsonObject, run: Run) {
        val want = GoldenOps.hexes(c.string("marks"))
        f.check(id, want == run.marks) {
            "중간 해시 ${want.size}·${run.marks.size}개, 처음 갈린 자리 ${want.indices.firstOrNull { want[it] != run.marks.getOrNull(it) }}"
        }
        val wantEvents = c.string("events").split(' ').filter { it.isNotEmpty() }
        f.check(id, wantEvents == run.events) {
            val i = (0 until maxOf(wantEvents.size, run.events.size)).firstOrNull { wantEvents.getOrNull(it) != run.events.getOrNull(it) }
            "사건 $i 번째 Swift ${i?.let { wantEvents.getOrNull(it) }} · Kotlin ${i?.let { run.events.getOrNull(it) }}"
        }
        f.check(id, longs(c.string("final")) == run.game.fingerprintFields) { "끝 지문 ${firstDiff(longs(c.string("final")), run.game.fingerprintFields)}" }
        f.check(id, c.int("steps") == run.steps && c.int("score") == run.game.score) { "걸음 ${run.steps} · 점수 ${run.game.score}" }
        f.check(id, c.int("endReason") == (run.game.endReason?.rawValue ?: -1)) { "끝 까닭 Kotlin ${run.game.endReason}" }
        f.check(id, c.int("crashCount") == run.game.crashCount && c.int("stage") == run.game.stage.rawValue) {
            "넘어진 수 ${run.game.crashCount} · 단계 ${run.game.stage}"
        }
        f.check(id, longs(c.string("hudFinal")) == hudFields(run.game)) { "끝 hud ${firstDiff(longs(c.string("hudFinal")), hudFields(run.game))}" }
        f.check(id, c.hex64("hud") == run.hud.value) { "걸음마다 hud 접기 Kotlin ${Golden.hex64Text(run.hud.value)}" }
    }

    // MARK: 흐름

    private fun apply(op: String, game: HillGame) {
        val rest = op.substring(1)
        when (op[0]) {
            'f' -> game.advance(HillGame.units(rest.toLong()))
            'g' -> game.setControls(rest.first() == '1', rest.last() == '1')
            'r' -> game.releaseControls()
            'x' -> game.action()
            'q' -> game.interrupt()
            's' -> game.setCourseSeed(rest.toULong())
            't' -> game.step()
            'z' -> {
                var n = 0
                while (game.phase != HillGame.Phase.Result && n < 50_000) {
                    game.step()
                    n += 1
                }
            }
            else -> error("모르는 흐름 연산 $op")
        }
    }

    private fun poseFields(p: HillGame.Pose): List<Long> =
        listOf(p.cx, p.cy, p.a, p.rearX, p.rearY, p.frontX, p.frontY, p.rearSpin, p.frontSpin, p.wob, p.camX, p.camY, p.zoom)

    private fun flowFields(g: HillGame): List<Long> =
        g.fingerprintFields + listOf(
            g.seed.toLong(), g.interpolationPermille.toLong(), bit(g.gasHeld), bit(g.brakeHeld),
            (g.endReason?.rawValue ?: -1).toLong(), g.stage.rawValue.toLong(), g.crashCount.toLong(),
        ) + poseFields(g.previousPose) + poseFields(g.pose)

    private fun checkFlow(f: GoldenFailures, c: JsonObject, start: HillGame) {
        val game = start
        val total = Fnv1a64()
        val hud = Fnv1a64()
        val phases = StringBuilder()
        val marks = ArrayList<ULong>()
        val events = ArrayList<String>()
        var last = game.eventCount
        val ops = c.string("ops").split(' ')
        for ((n, op) in ops.withIndex()) {
            apply(op, game)
            for (e in game.events(last)) {
                events += eventText(e)
                last = e.seq
            }
            phases.append(game.phase.code)
            for (x in flowFields(game)) total.add(x)
            for (x in hudFields(game)) hud.add(x)
            if ((n + 1) % 10 == 0) marks += total.value
        }
        val wantPhases = c.string("phases")
        f.check("flow", wantPhases == phases.toString()) {
            val i = wantPhases.indices.firstOrNull { wantPhases[it] != phases.getOrNull(it) }
            "단계 글자 $i 번째 연산(${i?.let { ops.getOrNull(it) }}) 부터 갈린다"
        }
        val want = GoldenOps.hexes(c.string("marks"))
        f.check("flow", want == marks) {
            val i = want.indices.firstOrNull { want[it] != marks.getOrNull(it) }
            "10연산 해시: 처음 갈린 구간 연산 ${i?.let { it * 10 }}…${i?.let { it * 10 + 9 }} (${i?.let { ops.subList(it * 10, minOf(ops.size, it * 10 + 10)) }})"
        }
        f.check("flow", c.hex64("total") == total.value) { "누적 해시 Kotlin ${Golden.hex64Text(total.value)}" }
        f.check("flow", c.string("events").split(' ').filter { it.isNotEmpty() } == events) { "흐름 사건 Kotlin $events" }
        f.check("flow", longs(c.string("final")) == flowFields(game)) { "끝 흐름 칸 ${firstDiff(longs(c.string("final")), flowFields(game))}" }
        f.check("flow", longs(c.string("hudFinal")) == hudFields(game)) { "끝 hud ${firstDiff(longs(c.string("hudFinal")), hudFields(game))}" }
        f.check("flow", c.hex64("hud") == hud.value) { "연산마다 hud 접기 Kotlin ${Golden.hex64Text(hud.value)}" }
    }

    @Test
    fun soloGameMatchesSwift() {
        val golden = Golden.load("hill/game")
        val f = GoldenFailures(golden)
        val p = golden.case("policy")
        val policy = runPolicy(HillGame(p.hex64("seed")), p.int("limit"), p.int("every")) { integerPolicy(it) }
        checkGame(f, "policy", p, policy)
        for (i in 0 until 3) {
            val c = golden.case("random-$i")
            checkGame(f, "random-$i", c, runTape(HillGame(c.hex64("seed")), c.hex64("key"), c.int("style"), c.int("maxSteps")))
        }
        // 코스 끝: 9,990 m 에 세워 가속만 — 놓침 28 · 다음 커피 없음 · 코스 끝(end:2).
        val ce = golden.case("course-end")
        val far = HillGame(ce.hex64("seed"))
        far.startForTesting(HillCar.startX + ce.int("placeMeters").toLong() * HillFixed.one)
        val courseEnd = runPolicy(far, ce.int("limit"), ce.int("every")) { Pair(true, false) }
        checkGame(f, "course-end", ce, courseEnd)
        val flow = golden.case("flow")
        checkFlow(f, flow, HillGame(flow.hex64("seed")))
        f.assertNone()
        assertTrue(policy.game.score > 1_000 && policy.events.isNotEmpty(), "정수 운전 판이 공허하다(${policy.game.score} m)")
        assertTrue(
            courseEnd.game.endReason == HillGame.EndReason.courseEnd && courseEnd.events.count { ":missed:" in it } == HillGame.coffeeMeters.size,
            "코스 끝 판이 놓침 · 코스 끝을 덮지 못했다(${courseEnd.game.endReason})",
        )
    }

    @Test
    fun duelGameMatchesSwift() {
        val golden = Golden.load("hill/duel-game")
        val f = GoldenFailures(golden)
        val g = golden.case("gas-only")
        val duel = HillGame.Mode.Duel(g.int("goal"), g.int("limit"))
        assertEquals(HillGame.Mode.duelStandard, duel)
        val gas = runPolicy(HillGame(g.hex64("seed"), duel), g.int("limit") + 1_000, g.int("every")) { Pair(true, false) }
        checkGame(f, "gas-only", g, gas)
        // 넘어짐 멈춤 중 3분 끝(한도 = 가속만 판 첫 넘어짐 + 100 — Swift 가 정해 골든에 적었다).
        val tu = golden.case("gas-only-timeup")
        val cut = runPolicy(HillGame(tu.hex64("seed"), HillGame.Mode.Duel(tu.int("goal"), tu.int("limit"))), tu.int("limit") + 1_000, tu.int("every")) {
            Pair(true, false)
        }
        checkGame(f, "gas-only-timeup", tu, cut)
        var n = 0
        while (true) {
            val id = "random-$n"
            val c = golden.cases.firstOrNull { it.string("id") == id } ?: break
            val run = runTape(
                HillGame(c.hex64("seed"), HillGame.Mode.Duel(c.int("goal"), c.int("limit"))), c.hex64("key"), c.int("style"), c.int("maxSteps"),
            )
            checkGame(f, id, c, run)
            n += 1
        }
        val flow = golden.case("flow")
        checkFlow(f, flow, HillGame(flow.hex64("seed"), HillGame.Mode.duelStandard))
        f.assertNone()
        assertEquals(5, n, "1:1 무작위 판 수")
        assertTrue(gas.game.crashCount > 0 && gas.game.endReason == HillGame.EndReason.goal, "가속만 1:1 이 넘어져 다시 서고 결승해야 한다")
        assertTrue(
            cut.game.endReason == HillGame.EndReason.timeUp && cut.game.duelStatus == HillGame.DuelStatus.respawning,
            "넘어짐 멈춤 중 3분 끝이 아니다(${cut.game.endReason} · ${cut.game.duelStatus})",
        )
    }
}
