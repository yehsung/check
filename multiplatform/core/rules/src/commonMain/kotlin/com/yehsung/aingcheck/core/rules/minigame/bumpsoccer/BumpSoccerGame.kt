// 원본: Sources/CheckCore/BumpSoccerGame.swift @ fbf6b878(feat/bump-soccer-1206 — K2 뒤) · 짝 BumpSoccerStateFields.swift
package com.yehsung.aingcheck.core.rules.minigame.bumpsoccer

/*
 * 아잉 박치기 축구 — 정수 엔진(맥 · 아이폰 Swift CheckCore 와 비트까지 같은 판). 설계서 `.claude/minigames-1206/soccer/v2/SPEC-v0.2.md` §5.
 *
 * 세 기기 같음의 뿌리(Swift 머리말 그대로):
 * · 1pt = 256u, y 위로 +, 바닥 y = 0. 걸음 = 1/120초. 모든 값은 Long. 부동소수 · 초월함수 · 벽시계 없음.
 * · 나눗셈은 `/`(0 쪽 자르기 — Swift · Kotlin 같음) 하나뿐이고 곱 · 나눗셈 순서를 Swift 글자 그대로 둔다(`a * b / c`).
 *   음수에 shr · % 를 쓰지 않는다(쓸 곳은 floorMod). 제곱근은 비트 방식 isqrt 만.
 * · 지문 · 난수만 감기 산술(ULong 곱). Swift 물리 곱은 넘치면 죽고 Kotlin 은 감긴다 — 넘침 여유는 Swift 시험이 잰다.
 * · 처리 순서(몸 → 몸끼리 → 공 → 차기 → 공-몸 → 골 → 시계)가 곧 결정성이다. 차기 · 공-몸은 두 자리를 같은 앞 상태에서 판정해 합친다(E2).
 * · 엔진은 '나'를 모른다 — 늘 자리(L/R) 기준. 화면 뒤집기 · 입력 뒤집기는 [BumpSoccerSeat] 한 겹에서만.
 *
 * Swift 는 값 타입이라 대입이 곧 복사다. Kotlin 은 참조라 되감기 · 시험은 [BumpSoccerGame.copy] 를 부른다. `==` 는 판 설정 + 상태 칸 표
 * 전부(묶음)를 견준다(강제 되감기 시험 ② — Swift 합성 `==` 와 같은 뜻).
 *
 * 이 패키지(minigame)는 밖에서 아무것도 들여오지 않는다(TetrisMinigameNoPowStructureTest 의 들여오기 자물쇠) — min/max 는 minOf/maxOf.
 */

/** 정수 수 연산 · 상수. */
object BumpSoccerConst {
    /** 1pt = 256u. */
    const val unit: Long = 256L
    fun pt(v: Long): Long = v * unit

    // 경기장(u)
    const val fieldW: Long = 292L * 256
    const val ceiling: Long = 236L * 256
    const val goalDepth: Long = 24L * 256
    const val barMid: Long = 73L * 256
    const val barR: Long = 3L * 256
    /** 크로스바 윗면 기울기(u/걸음): 윗면에 닿은 걸음마다 공 vx 를 경기장 쪽으로 이만큼(E1 짝). */
    const val barSlope: Long = 4L
    const val bodyR: Long = 18L * 256
    const val ballR: Long = 8L * 256
    /** 몸이 골라인 안으로 들어갈 수 있는 깊이(2pt — E4). */
    const val goalMouthReach: Long = 2L * 256
    const val xMin: Long = goalDepth + bodyR - goalMouthReach
    const val xMax: Long = fieldW - goalDepth - bodyR + goalMouthReach

    // 몸
    const val move: Long = 360L
    const val accel: Long = 60L
    const val jumpV: Long = 936L
    const val bodyGravity: Long = 27L
    const val jumpBuffer: Long = 6L

    // 공
    const val ballGravity: Long = 16L
    const val drag: Long = 1023L
    const val maxBall: Long = 1152L
    const val eGround: Long = 700L
    const val groundFriction: Long = 980L
    const val roll: Long = 1016L
    const val restVY: Long = 64L
    const val eWall: Long = 600L
    const val eCeiling: Long = 700L
    const val eBar: Long = 640L
    const val eHead: Long = 780L
    const val headLift: Long = 400L

    // 차기
    const val kickActive: Long = 12L
    const val kickCool: Long = 36L
    const val kickOffX: Long = 18L * 256
    const val kickOffY: Long = -4L * 256
    const val kickR: Long = 14L * 256
    const val kickLowBelow: Long = -2L * 256
    const val kickMidBelow: Long = 14L * 256
    const val kickLowVX: Long = 555L
    const val kickLowVY: Long = 853L
    const val kickMidVX: Long = 853L
    const val kickMidVY: Long = 469L
    const val kickHighVX: Long = 811L
    const val kickHighVY: Long = -171L
    const val knockVX: Long = 256L
    const val knockVY: Long = 300L

    // 경기
    const val goalFreeze: Long = 90L
    const val kickoffWait: Long = 48L
    const val goldenFreeze: Long = 90L
    const val startXL: Long = 70L * 256
    const val startXR: Long = 222L * 256
    const val ball0X: Long = 146L * 256
    const val ball0Y: Long = 190L * 256
    const val concedeDX: Long = 56L * 256
    const val concedeY: Long = 150L * 256

    const val tickHz: Long = 120L
    const val checkpointEvery: Long = 120L
    /** 엔진 판 번호(서버 `bump_soccer_engine_version`). */
    const val engineVersion: Long = 1L

    /** 비트 방식 정수 바닥 제곱근. 0 이하는 0. Swift 와 줄 단위로 같다. */
    fun isqrt(value: Long): Long {
        if (value <= 0L) return 0L
        var x = value
        var r = 0L
        var b = 1L shl 62
        while (b > x) b = b shr 2
        while (b != 0L) {
            if (x >= r + b) {
                x -= r + b
                r = (r shr 1) + b
            } else {
                r = r shr 1
            }
            b = b shr 2
        }
        return r
    }

    /** 바닥 나머지(m > 0). */
    fun floorMod(a: Long, m: Long): Long {
        val r = a % m
        return if (r < 0L) r + m else r
    }

    fun clamp(v: Long, lo: Long, hi: Long): Long = minOf(maxOf(v, lo), hi)
}

/** 걸음 하나의 입력. 좌 · 우는 누르고 있기, 점프 · 차기는 이번 걸음 새 누름. */
data class BumpSoccerInput(val left: Boolean = false, val right: Boolean = false, val jump: Boolean = false, val kick: Boolean = false) {
    /** 4비트(1 왼 · 2 오 · 4 점프 · 8 차기). */
    val bits: Int get() = (if (left) 1 else 0) or (if (right) 2 else 0) or (if (jump) 4 else 0) or (if (kick) 8 else 0)

    companion object {
        val none = BumpSoccerInput()
        fun ofBits(bits: Int): BumpSoccerInput =
            BumpSoccerInput(left = bits and 1 != 0, right = bits and 2 != 0, jump = bits and 4 != 0, kick = bits and 8 != 0)
    }
}

/** 판 행에 굳는 규칙 값. */
data class BumpSoccerRules(val liveTicks: Long, val goldenTicks: Long, val winGoals: Long, val introTicks: Long, val goldenReset: Boolean) {
    init {
        require(liveTicks > 0 && goldenTicks > 0 && winGoals > 0 && introTicks >= 0) { "박치기 축구 규칙 값이 0 이하다" }
    }

    companion object {
        /** 1:1 본판 — 60초 · 연장 30초 · 먼저 5골 · 시작 연출 0.5초 · 연장은 가운데 킥오프. */
        val duel = BumpSoccerRules(7_200, 3_600, 5, 60, true)
        /** 연습 — 규칙은 1:1 과 같고 시작 연출만 1.25초. */
        val practice = BumpSoccerRules(7_200, 3_600, 5, 150, true)
        /** 원형 대조 전용. */
        val prototypeParity = BumpSoccerRules(7_200, 3_600, 5, 0, false)

        /** 판 행 규칙 값 → 규칙. 없거나 범위 밖이면 null(앱이 죽지 않게). */
        fun matchRow(liveTicks: Long?, goldenTicks: Long?, winGoals: Long?, introTicks: Long?, goldenReset: Boolean?): BumpSoccerRules? {
            if (liveTicks == null || goldenTicks == null || winGoals == null || introTicks == null || goldenReset == null) return null
            if (liveTicks !in 1L..72_000L || goldenTicks !in 1L..72_000L || winGoals !in 1L..99L || introTicks !in 0L..1_200L) return null
            return BumpSoccerRules(liveTicks, goldenTicks, winGoals, introTicks, goldenReset)
        }
    }
}

/** 단계 문. 원시값이 지문 칸 값이다. */
enum class BumpSoccerPhase(val rawValue: Long) {
    live(0), goalFreeze(1), kickoffWait(2), intro(3), goldenFreeze(4);

    companion object {
        fun of(raw: Long): BumpSoccerPhase? = entries.firstOrNull { it.rawValue == raw }
    }
}

enum class BumpSoccerWinner(val rawValue: Long) {
    left(1), right(2), draw(3);

    companion object {
        fun of(raw: Long): BumpSoccerWinner? = entries.firstOrNull { it.rawValue == raw }
    }
}

/** 엔진이 끝낸 까닭(서버 `end_reason` 의 엔진 몫 셋). */
enum class BumpSoccerFinish(val rawValue: String) { goals("goals"), time("time"), golden("golden") }

/** 아잉 몸 하나. */
class BumpSoccerBody(var x: Long) {
    var y: Long = BumpSoccerConst.bodyR
    var vx: Long = 0
    var vy: Long = 0
    var grounded: Boolean = true
    var kickT: Long = 0
    var kickCD: Long = 0
    var kickHit: Boolean = false
    var jumpBuf: Long = 0

    fun copy(): BumpSoccerBody = BumpSoccerBody(x).also {
        it.y = y; it.vx = vx; it.vy = vy; it.grounded = grounded; it.kickT = kickT; it.kickCD = kickCD; it.kickHit = kickHit; it.jumpBuf = jumpBuf
    }

    override fun equals(other: Any?): Boolean = other is BumpSoccerBody && x == other.x && y == other.y && vx == other.vx && vy == other.vy &&
        grounded == other.grounded && kickT == other.kickT && kickCD == other.kickCD && kickHit == other.kickHit && jumpBuf == other.jumpBuf

    override fun hashCode(): Int = ((x * 31 + y) * 31 + vx).hashCode()
}

class BumpSoccerBall(var x: Long = BumpSoccerConst.ball0X, var y: Long = BumpSoccerConst.ball0Y, var vx: Long = 0, var vy: Long = 0) {
    fun copy(): BumpSoccerBall = BumpSoccerBall(x, y, vx, vy)
    override fun equals(other: Any?): Boolean = other is BumpSoccerBall && x == other.x && y == other.y && vx == other.vx && vy == other.vy
    override fun hashCode(): Int = ((x * 31 + y) * 31 + vx * 7 + vy).hashCode()
}

/** 걸음 하나에 일어난 일(비트 — Swift OptionSet 원시값과 같다). 그림 · 효과용 — 엔진 판단에는 안 쓴다. */
object BumpSoccerEvents {
    const val jumpL: Int = 1 shl 0
    const val jumpR: Int = 1 shl 1
    const val kickL: Int = 1 shl 2
    const val kickR: Int = 1 shl 3
    const val kickBallL: Int = 1 shl 4
    const val kickBallR: Int = 1 shl 5
    const val knockL: Int = 1 shl 6
    const val knockR: Int = 1 shl 7
    const val touchL: Int = 1 shl 8
    const val touchR: Int = 1 shl 9
    const val crossbar: Int = 1 shl 10
    const val goalL: Int = 1 shl 11
    const val goalR: Int = 1 shl 12
    const val ownGoal: Int = 1 shl 13
    const val kickoff: Int = 1 shl 14
    const val goldenStart: Int = 1 shl 15
    const val ended: Int = 1 shl 16
    const val live: Int = 1 shl 17
    const val bump: Int = 1 shl 18

    /** 골든 `constants` event-bits 이름 순서. */
    val named: List<Pair<String, Int>> = listOf(
        "jumpL" to jumpL, "jumpR" to jumpR, "kickL" to kickL, "kickR" to kickR, "kickBallL" to kickBallL, "kickBallR" to kickBallR,
        "knockL" to knockL, "knockR" to knockR, "touchL" to touchL, "touchR" to touchR, "crossbar" to crossbar, "goalL" to goalL,
        "goalR" to goalR, "ownGoal" to ownGoal, "kickoff" to kickoff, "goldenStart" to goldenStart, "ended" to ended, "live" to live,
        "bump" to bump,
    )

    fun has(events: Int, bit: Int): Boolean = events and bit != 0
}

/** SplitMix64. 컴퓨터 상대만 쓴다 — 물리에는 난수가 없다. */
class BumpSoccerRandom(var state: ULong) {
    fun next(): ULong {
        state += 0x9E3779B97F4A7C15uL
        var z = state
        z = (z xor (z shr 30)) * 0xBF58476D1CE4E5B9uL
        z = (z xor (z shr 27)) * 0x94D049BB133111EBuL
        return z xor (z shr 31)
    }

    /** [0, n) — `(next() >> 34) % n`(부호 없는). */
    fun roll(n: Long): Long = ((next() shr 34) % n.toULong()).toLong()
}

/** FNV-1a 64. Long 을 작은 끝 8바이트로 넣는다. */
class BumpSoccerFNV {
    var value: ULong = offset
        private set

    fun add(v: Long) = add(v.toULong())

    fun add(v: ULong) {
        var x = v
        repeat(8) {
            value = value xor (x and 0xFFuL)
            value *= prime
            x = x shr 8
        }
    }

    companion object {
        const val offset: ULong = 0xcbf29ce484222325uL
        const val prime: ULong = 0x00000100000001b3uL
    }
}

/** 1초 사슬: 120걸음마다(걸음 > 0) 확정 상태 지문을 걸음 순서로 FNV-1a 에 이어 넣는다. */
class BumpSoccerChain {
    var value: ULong = BumpSoccerFNV.offset
        private set
    var count: Int = 0
        private set

    fun add(checkpoint: ULong) {
        var x = checkpoint
        repeat(8) {
            value = value xor (x and 0xFFuL)
            value *= BumpSoccerFNV.prime
            x = x shr 8
        }
        count += 1
    }

    fun copy(): BumpSoccerChain = BumpSoccerChain().also { it.value = value; it.count = count }

    override fun equals(other: Any?): Boolean = other is BumpSoccerChain && value == other.value && count == other.count
    override fun hashCode(): Int = value.hashCode() * 31 + count

    companion object {
        fun isCheckpoint(tick: Long): Boolean = tick > 0 && tick % BumpSoccerConst.checkpointEvery == 0L

        fun of(checkpoints: List<ULong>): ULong {
            val c = BumpSoccerChain()
            for (v in checkpoints) c.add(v)
            return c.value
        }
    }
}

/**
 * 아잉 박치기 축구 한 판. 1:1 = 두 자리 모두 사람. 연습 = 한쪽(또는 둘 다 — 골든 · 거울 시험)을 컴퓨터가 채운다.
 * 칸 이름 · 순서 · 지문은 [stateFields] 표가 정본(골든 `bump-soccer/state-fields`).
 */
class BumpSoccerGame(val rules: BumpSoccerRules, seed: ULong = 0uL, cpuLeft: Int? = null, cpuRight: Int? = null) {
    /** 컴퓨터 단계(1…10). 0 = 사람. */
    val cpuLeft: Long
    val cpuRight: Long

    var tickNo: Long = 0
    var phase: BumpSoccerPhase
    var phaseLeft: Long
    var clock: Long = 0
    var golden: Boolean = false
    var goalsL: Long = 0
    var goalsR: Long = 0
    /** 마지막으로 공에 닿은 자리(−1 없음 · 0 L · 1 R). */
    var lastTouch: Long = -1
    var touchSerial: Long = 0
    /** 0 진행 · 1 L 승 · 2 R 승 · 3 비김. */
    var endCode: Long = 0
    var bodyL: BumpSoccerBody
    var bodyR: BumpSoccerBody
    var ball: BumpSoccerBall = BumpSoccerBall()
    var rng: BumpSoccerRandom
    var aiL: BumpSoccerAI
    var aiR: BumpSoccerAI
    /** 컴퓨터 눈(늦게 보기)용 공 고리 64칸 × (x, y, vx, vy). */
    var hist: LongArray
    // 지문에 안 들어가는 칸(그림 · 결과용). 걸음은 이 칸들을 읽지 않는다(쓰기만).
    var ownGoalsL: Long = 0
    var ownGoalsR: Long = 0
    var lastGoalSide: Long = -1
    var lastGoalOwn: Boolean = false
    var lastEvents: Int = 0

    init {
        if (cpuLeft != null) require(cpuLeft in 1..10) { "컴퓨터 단계는 1…10" }
        if (cpuRight != null) require(cpuRight in 1..10) { "컴퓨터 단계는 1…10" }
        this.cpuLeft = (cpuLeft ?: 0).toLong()
        this.cpuRight = (cpuRight ?: 0).toLong()
        phase = if (rules.introTicks > 0) BumpSoccerPhase.intro else BumpSoccerPhase.live
        phaseLeft = rules.introTicks
        bodyL = BumpSoccerBody(BumpSoccerConst.startXL)
        bodyR = BumpSoccerBody(BumpSoccerConst.startXR)
        rng = BumpSoccerRandom(seed)
        aiL = BumpSoccerAI(this.cpuLeft)
        aiR = BumpSoccerAI(this.cpuRight)
        val b = BumpSoccerBall()
        hist = LongArray(HIST_SLOTS * 4) { i -> when (i % 4) { 0 -> b.x; 1 -> b.y; 2 -> b.vx; else -> b.vy } }
    }

    // 읽기

    val hasCPU: Boolean get() = cpuLeft != 0L || cpuRight != 0L
    val isOver: Boolean get() = endCode != 0L
    val winner: BumpSoccerWinner? get() = BumpSoccerWinner.of(endCode)
    val endTick: Long? get() = if (isOver) tickNo else null

    val finish: BumpSoccerFinish?
        get() {
            if (!isOver) return null
            if (golden) return BumpSoccerFinish.golden
            if (maxOf(goalsL, goalsR) >= rules.winGoals) return BumpSoccerFinish.goals
            return BumpSoccerFinish.time
        }

    val clockTicksLeft: Long get() = maxOf(0L, (if (golden) rules.goldenTicks else rules.liveTicks) - clock)

    /** 화면 시계(초, 올림). */
    val secondsLeft: Long get() = (clockTicksLeft + BumpSoccerConst.tickHz - 1) / BumpSoccerConst.tickHz

    /** 골 뒤 지난 걸음(골 연출 동안만). */
    val ticksSinceGoal: Long? get() = if (phase == BumpSoccerPhase.goalFreeze) BumpSoccerConst.goalFreeze - phaseLeft else null

    fun body(side: Int): BumpSoccerBody = if (side == 0) bodyL else bodyR

    // 걸음

    /** 한 걸음(1/120초). 컴퓨터 자리의 입력은 무시하고 판단으로 채운다. 끝난 판에서는 아무 일도 안 한다. */
    fun tick(inputL: BumpSoccerInput, inputR: BumpSoccerInput): Int {
        if (endCode != 0L) return 0
        lastEvents = 0
        tickNo += 1
        if (hasCPU) writeHist()
        if (phase != BumpSoccerPhase.live) {
            stepGate()
            return lastEvents
        }
        val inL = if (cpuLeft != 0L) decideAI(0) else inputL
        val inR = if (cpuRight != 0L) decideAI(1) else inputR
        stepLive(inL, inR)
        return lastEvents
    }

    private fun writeHist() {
        val i = (tickNo % HIST_SLOTS).toInt() * 4
        hist[i] = ball.x
        hist[i + 1] = ball.y
        hist[i + 2] = ball.vx
        hist[i + 3] = ball.vy
    }

    private fun stepGate() {
        phaseLeft -= 1
        if (phaseLeft != 0L) return
        when (phase) {
            BumpSoccerPhase.intro, BumpSoccerPhase.kickoffWait -> {
                phase = BumpSoccerPhase.live
                lastEvents = lastEvents or BumpSoccerEvents.live
            }
            BumpSoccerPhase.goalFreeze -> {
                // 방향은 지문 칸(공 x)에서 읽는다 — extra 칸(lastGoalSide)이 미래를 바꾸지 않게.
                resetKickoff(if (ball.x < BumpSoccerConst.fieldW / 2) -1 else 1)
                phase = BumpSoccerPhase.kickoffWait
                phaseLeft = BumpSoccerConst.kickoffWait
                lastEvents = lastEvents or BumpSoccerEvents.kickoff
            }
            BumpSoccerPhase.goldenFreeze -> {
                resetKickoff(0)
                lastTouch = -1
                phase = BumpSoccerPhase.kickoffWait
                phaseLeft = BumpSoccerConst.kickoffWait
                lastEvents = lastEvents or BumpSoccerEvents.kickoff
            }
            BumpSoccerPhase.live -> Unit
        }
    }

    private fun resetKickoff(toward: Long) {
        bodyL = BumpSoccerBody(BumpSoccerConst.startXL)
        bodyR = BumpSoccerBody(BumpSoccerConst.startXR)
        ball = BumpSoccerBall()
        if (toward != 0L) {
            ball.x = BumpSoccerConst.ball0X + toward * BumpSoccerConst.concedeDX
            ball.y = BumpSoccerConst.concedeY
        }
    }

    private fun speedPercent(side: Int): Long {
        val rung = if (side == 0) cpuLeft else cpuRight
        return if (rung == 0L) 100L else BumpSoccerAI.table[(rung - 1).toInt()].speedPct
    }

    private fun stepLive(inL: BumpSoccerInput, inR: BumpSoccerInput) {
        val k = BumpSoccerConst
        val a = bodyL
        val d = bodyR
        val b = ball

        // 1) 몸(왼쪽 → 오른쪽)
        val jl = moveBody(a, inL, k.move * speedPercent(0) / 100)
        val jr = moveBody(d, inR, k.move * speedPercent(1) / 100)
        if (jl and 1 != 0) lastEvents = lastEvents or BumpSoccerEvents.jumpL
        if (jl and 2 != 0) lastEvents = lastEvents or BumpSoccerEvents.kickL
        if (jr and 1 != 0) lastEvents = lastEvents or BumpSoccerEvents.jumpR
        if (jr and 2 != 0) lastEvents = lastEvents or BumpSoccerEvents.kickR

        // 2) 몸끼리
        if (separateBodies(a, d)) lastEvents = lastEvents or BumpSoccerEvents.bump

        // 3) 공 환경
        if (ballEnvironment(b)) lastEvents = lastEvents or BumpSoccerEvents.crossbar

        // 4) 차기(두 자리 함께 — E2)
        kicks(a, d, b)

        // 5) 공-몸(두 자리 함께 — E2)
        ballBodies(b, a, d)
        if (b.y < k.ballR) b.y = k.ballR
        clampSpeed(b)

        // 6) 골 — 크로스바 아래(공 중심 y < 크로스바 가운데)일 때만(E1).
        var scored = -1L
        if (b.y < k.barMid) {
            if (b.x + k.ballR <= k.goalDepth) {
                scored = 1L
            } else if (b.x - k.ballR >= k.fieldW - k.goalDepth) {
                scored = 0L
            }
        }
        if (scored >= 0) {
            if (scored == 0L) goalsL += 1 else goalsR += 1
            val own = lastTouch == 1 - scored
            if (own) {
                if (scored == 0L) ownGoalsR += 1 else ownGoalsL += 1
            }
            lastGoalSide = scored
            lastGoalOwn = own
            lastEvents = lastEvents or (if (scored == 0L) BumpSoccerEvents.goalL else BumpSoccerEvents.goalR)
            if (own) lastEvents = lastEvents or BumpSoccerEvents.ownGoal
            val total = if (scored == 0L) goalsL else goalsR
            if (golden || total >= rules.winGoals) {
                endCode = if (scored == 0L) BumpSoccerWinner.left.rawValue else BumpSoccerWinner.right.rawValue
                lastEvents = lastEvents or BumpSoccerEvents.ended
                return
            }
            phase = BumpSoccerPhase.goalFreeze
            phaseLeft = k.goalFreeze
            lastTouch = -1
            return
        }

        // 7) 시계(살아 있는 걸음만)
        clock += 1
        if (!golden && clock >= rules.liveTicks) {
            if (goalsL != goalsR) {
                endCode = if (goalsL > goalsR) BumpSoccerWinner.left.rawValue else BumpSoccerWinner.right.rawValue
                lastEvents = lastEvents or BumpSoccerEvents.ended
            } else {
                golden = true
                clock = 0
                lastEvents = lastEvents or BumpSoccerEvents.goldenStart
                if (rules.goldenReset) {
                    phase = BumpSoccerPhase.goldenFreeze
                    phaseLeft = k.goldenFreeze
                }
            }
        } else if (golden && clock >= rules.goldenTicks) {
            endCode = BumpSoccerWinner.draw.rawValue
            lastEvents = lastEvents or BumpSoccerEvents.ended
        }
    }

    /** 공에 닿음(마지막 손 · 닿음 번호). 두 자리가 같은 단계에서 함께 닿으면 마지막 손 없음 · 번호 +1. */
    private fun touch(left: Boolean, right: Boolean, kick: Boolean) {
        if (left && right) {
            touchSerial += 1
            lastTouch = -1
            return
        }
        if (!left && !right) return
        val side = if (left) 0L else 1L
        if (lastTouch != side || kick) touchSerial += 1
        lastTouch = side
    }

    /** 차기(두 자리 함께): 쿨다운 −1 · 켜짐 −1 → 같은 앞 상태(몸 · 공)에서 두 판정 → 합쳐 적용. */
    private fun kicks(a: BumpSoccerBody, d: BumpSoccerBody, b: BumpSoccerBall) {
        val k = BumpSoccerConst
        val activeL = arm(a)
        val activeR = arm(d)
        val l = kickProbe(a, activeL, d, 1, b)
        val r = kickProbe(d, activeR, a, -1, b)
        if (l.hit && r.hit) {
            b.vx = l.vx + r.vx
            b.vy = l.vy + r.vy
        } else if (l.hit) {
            b.vx = l.vx
            b.vy = l.vy
        } else if (r.hit) {
            b.vx = r.vx
            b.vy = r.vy
        }
        if (l.hit || l.knock) a.kickHit = true
        if (r.hit || r.knock) d.kickHit = true
        if (l.knock) {
            d.vx += k.knockVX
            d.vy = maxOf(d.vy, k.knockVY)
            d.grounded = false
            lastEvents = lastEvents or BumpSoccerEvents.knockL
        }
        if (r.knock) {
            a.vx -= k.knockVX
            a.vy = maxOf(a.vy, k.knockVY)
            a.grounded = false
            lastEvents = lastEvents or BumpSoccerEvents.knockR
        }
        if (l.hit) lastEvents = lastEvents or BumpSoccerEvents.kickBallL
        if (r.hit) lastEvents = lastEvents or BumpSoccerEvents.kickBallR
        touch(l.hit, r.hit, kick = true)
    }

    /** 공-몸(두 자리 함께): 같은 앞 상태의 공으로 두 몸을 판정하고 더한다 → 위쪽 법선이면 vy ≥ 400. */
    private fun ballBodies(b: BumpSoccerBall, a: BumpSoccerBody, d: BumpSoccerBody) {
        val l = ballBodyProbe(b, a)
        val r = ballBodyProbe(b, d)
        if (l == null && r == null) return
        var up = false
        for (c in listOfNotNull(l, r)) {
            b.x += c.px
            b.y += c.py
            b.vx += c.dvx
            b.vy += c.dvy
            up = up || c.up
        }
        if (up && b.vy < BumpSoccerConst.headLift) b.vy = BumpSoccerConst.headLift
        if (l != null) lastEvents = lastEvents or BumpSoccerEvents.touchL
        if (r != null) lastEvents = lastEvents or BumpSoccerEvents.touchR
        touch(l != null, r != null, kick = false)
    }

    // 지문

    /** 확정 상태 지문(FNV-1a 64). 1:1 은 fp 칸 32개, 컴퓨터가 있는 판은 + fpCPU 칸. */
    fun fingerprint(): ULong {
        val h = BumpSoccerFNV()
        for (v in fingerprintFields()) h.add(v)
        return h.value
    }

    fun fingerprintFields(): LongArray {
        val cpu = hasCPU
        val fields = stateFields.filter { it.group == BumpSoccerStateField.Group.fp || (cpu && it.group == BumpSoccerStateField.Group.fpCPU) }
        return LongArray(fields.size) { fields[it].read(this) }
    }

    /** 모든 칸 값을 표 순서로. */
    fun packedState(): LongArray = LongArray(stateFields.size) { stateFields[it].read(this) }

    /** 깊은 사본(Swift 값 대입과 같은 뜻). */
    fun copy(): BumpSoccerGame {
        val g = BumpSoccerGame(rules, rng.state, cpuLeftOrNull(), cpuRightOrNull())
        g.assign(this)
        return g
    }

    private fun cpuLeftOrNull(): Int? = if (cpuLeft == 0L) null else cpuLeft.toInt()
    private fun cpuRightOrNull(): Int? = if (cpuRight == 0L) null else cpuRight.toInt()

    /** 같은 판 설정의 [other] 상태를 그대로 옮겨 온다(되감기 되돌리기). */
    fun assign(other: BumpSoccerGame) {
        require(rules == other.rules && cpuLeft == other.cpuLeft && cpuRight == other.cpuRight) { "판 설정이 다른 상태는 옮기지 않는다" }
        tickNo = other.tickNo
        phase = other.phase
        phaseLeft = other.phaseLeft
        clock = other.clock
        golden = other.golden
        goalsL = other.goalsL
        goalsR = other.goalsR
        lastTouch = other.lastTouch
        touchSerial = other.touchSerial
        endCode = other.endCode
        bodyL = other.bodyL.copy()
        bodyR = other.bodyR.copy()
        ball = other.ball.copy()
        rng = BumpSoccerRandom(other.rng.state)
        aiL = other.aiL.copy()
        aiR = other.aiR.copy()
        hist = other.hist.copyOf()
        ownGoalsL = other.ownGoalsL
        ownGoalsR = other.ownGoalsR
        lastGoalSide = other.lastGoalSide
        lastGoalOwn = other.lastGoalOwn
        lastEvents = other.lastEvents
    }

    override fun equals(other: Any?): Boolean =
        other is BumpSoccerGame && rules == other.rules && cpuLeft == other.cpuLeft && cpuRight == other.cpuRight &&
            packedState().contentEquals(other.packedState())

    override fun hashCode(): Int = packedState().contentHashCode()

    companion object {
        const val HIST_SLOTS: Int = 64

        /** 1:1 본판(두 자리 사람). */
        fun duel(rules: BumpSoccerRules = BumpSoccerRules.duel): BumpSoccerGame = BumpSoccerGame(rules)

        /** 연습: 사람 = 왼쪽, 컴퓨터 = 오른쪽(세기 → 단계 2 · 5 · 9). */
        fun practice(level: BumpSoccerPracticeLevel, seed: ULong): BumpSoccerGame =
            BumpSoccerGame(BumpSoccerRules.practice, seed, cpuRight = level.rung)

        /** 표 하나. 순서가 곧 지문 순서 · 묶음 순서다. */
        val stateFields: List<BumpSoccerStateField> by lazy { BumpSoccerStateField.makeTable() }

        /** 같은 판 설정의 [template] 사본 위에 묶음 값을 되돌려 놓는다. */
        fun unpack(values: LongArray, template: BumpSoccerGame): BumpSoccerGame {
            require(values.size == stateFields.size) { "묶음 칸 수가 표와 다르다" }
            val g = template.copy()
            for (i in stateFields.indices) stateFields[i].write(g, values[i])
            return g
        }

        /** 몸 하나: 목표 속도로 가속 → 점프 기억 → 차기 켜기 → 중력 · 이동 → 땅 → x 범위. 반환 비트: 1 뜀 · 2 차기 켬. */
        private fun moveBody(c: BumpSoccerBody, input: BumpSoccerInput, speed: Long): Int {
            val k = BumpSoccerConst
            val target = if (input.right && !input.left) speed else if (input.left && !input.right) -speed else 0L
            if (c.vx < target) {
                c.vx = minOf(c.vx + k.accel, target)
            } else if (c.vx > target) {
                c.vx = maxOf(c.vx - k.accel, target)
            }
            var out = 0
            if (input.jump) c.jumpBuf = k.jumpBuffer
            if (c.jumpBuf > 0) {
                if (c.grounded) {
                    c.vy = k.jumpV
                    c.grounded = false
                    c.jumpBuf = 0
                    out = out or 1
                } else {
                    c.jumpBuf -= 1
                }
            }
            if (input.kick && c.kickCD == 0L) {
                c.kickT = k.kickActive
                c.kickCD = k.kickCool
                c.kickHit = false
                out = out or 2
            }
            c.vy -= k.bodyGravity
            c.x += c.vx
            c.y += c.vy
            if (c.y <= k.bodyR) {
                c.y = k.bodyR
                c.vy = 0
                c.grounded = true
            } else {
                c.grounded = false
            }
            if (c.x < k.xMin) {
                c.x = k.xMin
                c.vx = 0
            }
            if (c.x > k.xMax) {
                c.x = k.xMax
                c.vx = 0
            }
            return out
        }

        /** 몸끼리: 겹친 만큼 두 몸이 같은 양(⌈겹침/2⌉) 밀고, 다가오는 법선 속도를 같은 양(rel/2)씩 없앤다. */
        private fun separateBodies(a: BumpSoccerBody, d: BumpSoccerBody): Boolean {
            val k = BumpSoccerConst
            val dx = d.x - a.x
            val dy = d.y - a.y
            val d2 = dx * dx + dy * dy
            val reach = 2 * k.bodyR
            if (d2 >= reach * reach) return false
            val dist = k.isqrt(d2)
            val nx: Long
            val ny: Long
            if (dist == 0L) {
                nx = 1024
                ny = 0
            } else {
                nx = dx * 1024 / dist
                ny = dy * 1024 / dist
            }
            val pen = reach - dist
            val h = (pen + 1) / 2
            a.x -= nx * h / 1024
            a.y -= ny * h / 1024
            d.x += nx * h / 1024
            d.y += ny * h / 1024
            val rel = ((d.vx - a.vx) * nx + (d.vy - a.vy) * ny) / 1024
            if (rel < 0) {
                val hr = rel / 2
                a.vx += hr * nx / 1024
                a.vy += hr * ny / 1024
                d.vx -= hr * nx / 1024
                d.vy -= hr * ny / 1024
            }
            settle(a)
            settle(d)
            return true
        }

        private fun settle(c: BumpSoccerBody) {
            val k = BumpSoccerConst
            if (c.y < k.bodyR) {
                c.y = k.bodyR
                c.vy = maxOf(c.vy, 0L)
            }
            c.x = k.clamp(c.x, k.xMin, k.xMax)
        }

        /** 정지한 원과의 충돌(크로스바 캡슐). */
        private fun collideStatic(b: BumpSoccerBall, cx: Long, cy: Long, rsum: Long, e: Long): Boolean {
            val dx = b.x - cx
            val dy = b.y - cy
            val d2 = dx * dx + dy * dy
            if (d2 >= rsum * rsum) return false
            val d = BumpSoccerConst.isqrt(d2)
            val nx: Long
            val ny: Long
            if (d == 0L) {
                nx = 0
                ny = 1024
            } else {
                nx = dx * 1024 / d
                ny = dy * 1024 / d
            }
            val pen = rsum - d
            b.x += nx * pen / 1024
            b.y += ny * pen / 1024
            val vn = (b.vx * nx + b.vy * ny) / 1024
            if (vn < 0) {
                val j = vn * (1024 + e) / 1024
                b.vx -= j * nx / 1024
                b.vy -= j * ny / 1024
            }
            return true
        }

        /** 공 환경(중력 → 끌림 → 이동 → 바닥 → 천장 → 벽 → 왼쪽 · 오른쪽 크로스바). 컴퓨터 예측도 이 함수 그대로. 반환: 크로스바에 닿았나. */
        fun ballEnvironment(b: BumpSoccerBall): Boolean {
            val k = BumpSoccerConst
            b.vy -= k.ballGravity
            b.vx = b.vx * k.drag / 1024
            b.vy = b.vy * k.drag / 1024
            b.x += b.vx
            b.y += b.vy
            if (b.y < k.ballR) {
                b.y = k.ballR
                if (b.vy < 0) {
                    if (-b.vy >= k.restVY) {
                        b.vy = -b.vy * k.eGround / 1024
                        b.vx = b.vx * k.groundFriction / 1024
                    } else {
                        b.vy = 0
                        b.vx = b.vx * k.roll / 1024
                    }
                }
            }
            if (b.y > k.ceiling - k.ballR) {
                b.y = k.ceiling - k.ballR
                if (b.vy > 0) b.vy = -(b.vy * k.eCeiling / 1024)
            }
            if (b.x < k.ballR) {
                b.x = k.ballR
                if (b.vx < 0) b.vx = -b.vx * k.eWall / 1024
            }
            if (b.x > k.fieldW - k.ballR) {
                b.x = k.fieldW - k.ballR
                if (b.vx > 0) b.vx = -(b.vx * k.eWall / 1024)
            }
            val topL = b.x <= k.goalDepth && b.y > k.barMid
            val leftBarX = k.clamp(b.x, 0, k.goalDepth)
            val hitL = collideStatic(b, leftBarX, k.barMid, k.ballR + k.barR, k.eBar)
            if (hitL && topL) b.vx += k.barSlope
            val topR = b.x >= k.fieldW - k.goalDepth && b.y > k.barMid
            val rightBarX = k.clamp(b.x, k.fieldW - k.goalDepth, k.fieldW)
            val hitR = collideStatic(b, rightBarX, k.barMid, k.ballR + k.barR, k.eBar)
            if (hitR && topR) b.vx -= k.barSlope
            return hitL || hitR
        }

        private fun clampSpeed(b: BumpSoccerBall) {
            val s2 = b.vx * b.vx + b.vy * b.vy
            val m = BumpSoccerConst.maxBall
            if (s2 > m * m) {
                val s = BumpSoccerConst.isqrt(s2)
                b.vx = b.vx * m / s
                b.vy = b.vy * m / s
            }
        }

        private fun arm(c: BumpSoccerBody): Boolean {
            if (c.kickCD > 0) c.kickCD -= 1
            if (c.kickT <= 0) return false
            c.kickT -= 1
            return !c.kickHit
        }

        private class Kick(val hit: Boolean, val vx: Long, val vy: Long, val knock: Boolean)

        private val noKick = Kick(false, 0, 0, false)

        /** 차기 판정 하나(상태를 안 바꿈). 한 번 켜짐에 공 한 번 또는 상대 몸 한 번(공이 먼저). */
        private fun kickProbe(c: BumpSoccerBody, active: Boolean, o: BumpSoccerBody, facing: Long, b: BumpSoccerBall): Kick {
            val k = BumpSoccerConst
            if (!active) return noKick
            val zx = c.x + facing * k.kickOffX
            val zy = c.y + k.kickOffY
            val ddx = b.x - zx
            val ddy = b.y - zy
            val ballReach = k.kickR + k.ballR
            if (ddx * ddx + ddy * ddy <= ballReach * ballReach) {
                val h = b.y - c.y
                val kvx: Long
                val kvy: Long
                if (h < k.kickLowBelow) {
                    kvx = k.kickLowVX; kvy = k.kickLowVY
                } else if (h < k.kickMidBelow) {
                    kvx = k.kickMidVX; kvy = k.kickMidVY
                } else {
                    kvx = k.kickHighVX; kvy = k.kickHighVY
                }
                return Kick(true, facing * kvx + c.vx / 2, kvy, false)
            }
            val ox = o.x - zx
            val oy = o.y - zy
            val bodyReach = k.kickR + k.bodyR
            return Kick(false, 0, 0, ox * ox + oy * oy <= bodyReach * bodyReach)
        }

        private class Probe(val px: Long, val py: Long, val dvx: Long, val dvy: Long, val up: Boolean)

        /** 공-몸 판정 하나(상태를 안 바꿈). */
        private fun ballBodyProbe(b: BumpSoccerBall, c: BumpSoccerBody): Probe? {
            val k = BumpSoccerConst
            val dx = b.x - c.x
            val dy = b.y - c.y
            val d2 = dx * dx + dy * dy
            val rs = k.bodyR + k.ballR
            if (d2 >= rs * rs) return null
            val dist = k.isqrt(d2)
            val nx: Long
            val ny: Long
            if (dist == 0L) {
                nx = 0
                ny = 1024
            } else {
                nx = dx * 1024 / dist
                ny = dy * 1024 / dist
            }
            val pen = rs - dist
            val rvx = b.vx - c.vx
            val rvy = b.vy - c.vy
            val vn = (rvx * nx + rvy * ny) / 1024
            var dvx = 0L
            var dvy = 0L
            if (vn < 0) {
                val j = vn * (1024 + k.eHead) / 1024
                dvx = -(j * nx / 1024)
                dvy = -(j * ny / 1024)
            }
            return Probe(nx * pen / 1024, ny * pen / 1024, dvx, dvy, ny > 512)
        }
    }
}

/** 상태 칸 하나(SPEC-v0.2 §5.8). */
class BumpSoccerStateField(
    val name: String,
    val group: Group,
    val kind: Kind,
    val read: (BumpSoccerGame) -> Long,
    val write: (BumpSoccerGame, Long) -> Unit,
) {
    enum class Group { fp, fpCPU, extra }

    enum class Kind { i64, bool, code, u64 }

    companion object {
        internal fun makeTable(): List<BumpSoccerStateField> {
            val t = mutableListOf<BumpSoccerStateField>()
            fun i64(name: String, group: Group, r: (BumpSoccerGame) -> Long, w: (BumpSoccerGame, Long) -> Unit) {
                t += BumpSoccerStateField(name, group, Kind.i64, r, w)
            }
            fun flag(name: String, group: Group, r: (BumpSoccerGame) -> Boolean, w: (BumpSoccerGame, Boolean) -> Unit) {
                t += BumpSoccerStateField(name, group, Kind.bool, { if (r(it)) 1L else 0L }, { g, v -> w(g, v != 0L) })
            }

            // fp: 1:1 지문 32칸(모의 netsim 순서)
            i64("tick", Group.fp, { it.tickNo }, { g, v -> g.tickNo = v })
            t += BumpSoccerStateField("phase", Group.fp, Kind.code, { it.phase.rawValue }, { g, v -> g.phase = BumpSoccerPhase.of(v) ?: BumpSoccerPhase.live })
            i64("phaseLeft", Group.fp, { it.phaseLeft }, { g, v -> g.phaseLeft = v })
            i64("clock", Group.fp, { it.clock }, { g, v -> g.clock = v })
            flag("golden", Group.fp, { it.golden }, { g, v -> g.golden = v })
            i64("goalsL", Group.fp, { it.goalsL }, { g, v -> g.goalsL = v })
            i64("goalsR", Group.fp, { it.goalsR }, { g, v -> g.goalsR = v })
            i64("lastTouch", Group.fp, { it.lastTouch }, { g, v -> g.lastTouch = v })
            i64("touchSerial", Group.fp, { it.touchSerial }, { g, v -> g.touchSerial = v })
            for ((side, tag) in listOf(0 to "L", 1 to "R")) {
                fun b(g: BumpSoccerGame) = g.body(side)
                i64("body$tag.x", Group.fp, { b(it).x }, { g, v -> b(g).x = v })
                i64("body$tag.y", Group.fp, { b(it).y }, { g, v -> b(g).y = v })
                i64("body$tag.vx", Group.fp, { b(it).vx }, { g, v -> b(g).vx = v })
                i64("body$tag.vy", Group.fp, { b(it).vy }, { g, v -> b(g).vy = v })
                flag("body$tag.grounded", Group.fp, { b(it).grounded }, { g, v -> b(g).grounded = v })
                i64("body$tag.kickT", Group.fp, { b(it).kickT }, { g, v -> b(g).kickT = v })
                i64("body$tag.kickCD", Group.fp, { b(it).kickCD }, { g, v -> b(g).kickCD = v })
                flag("body$tag.kickHit", Group.fp, { b(it).kickHit }, { g, v -> b(g).kickHit = v })
                i64("body$tag.jumpBuf", Group.fp, { b(it).jumpBuf }, { g, v -> b(g).jumpBuf = v })
            }
            i64("ball.x", Group.fp, { it.ball.x }, { g, v -> g.ball.x = v })
            i64("ball.y", Group.fp, { it.ball.y }, { g, v -> g.ball.y = v })
            i64("ball.vx", Group.fp, { it.ball.vx }, { g, v -> g.ball.vx = v })
            i64("ball.vy", Group.fp, { it.ball.vy }, { g, v -> g.ball.vy = v })
            t += BumpSoccerStateField("endCode", Group.fp, Kind.code, { it.endCode }, { g, v -> g.endCode = v })

            // fpCPU: 컴퓨터가 있는 판
            t += BumpSoccerStateField("rng.state", Group.fpCPU, Kind.u64, { it.rng.state.toLong() }, { g, v -> g.rng.state = v.toULong() })
            for ((side, tag) in listOf(0 to "L", 1 to "R")) {
                fun ai(g: BumpSoccerGame) = if (side == 0) g.aiL else g.aiR
                i64("ai$tag.err", Group.fpCPU, { ai(it).err }, { g, v -> ai(g).err = v })
                i64("ai$tag.seenSerial", Group.fpCPU, { ai(it).seenSerial }, { g, v -> ai(g).seenSerial = v })
                i64("ai$tag.target", Group.fpCPU, { ai(it).target }, { g, v -> ai(g).target = v })
            }
            val parts = listOf("x", "y", "vx", "vy")
            for (slot in 0 until BumpSoccerGame.HIST_SLOTS) {
                for ((k, part) in parts.withIndex()) {
                    val i = slot * 4 + k
                    i64("hist[$slot].$part", Group.fpCPU, { it.hist[i] }, { g, v -> g.hist[i] = v })
                }
            }

            // extra
            i64("ownGoalsL", Group.extra, { it.ownGoalsL }, { g, v -> g.ownGoalsL = v })
            i64("ownGoalsR", Group.extra, { it.ownGoalsR }, { g, v -> g.ownGoalsR = v })
            i64("lastGoalSide", Group.extra, { it.lastGoalSide }, { g, v -> g.lastGoalSide = v })
            flag("lastGoalOwn", Group.extra, { it.lastGoalOwn }, { g, v -> g.lastGoalOwn = v })
            t += BumpSoccerStateField("lastEvents", Group.extra, Kind.u64, { it.lastEvents.toLong() and 0xFFFF_FFFFL }, { g, v -> g.lastEvents = v.toInt() })
            return t
        }
    }
}
