// 원본: Sources/CheckCore/BumpSoccerPracticeRun.swift @ feat/bump-soccer-mac-1206 8da3fc60(맥 먼저 · 아이폰이 같은 값을 쓴다)
//
// 연습 한 판 구동(RULES §3): 컴퓨터 살구 아잉과 한 경기 · 순위 · 루비 · 서버 · 기록 없음. 이 값 하나가 연습 화면 판의 전부다.
//   · 프레임 → 정수 걸음: 프레임 사이 나노초를 × 120 으로 쌓아 10⁹ 마다 한 걸음. 한 프레임은 1/30초로 자르고 최대 4걸음(창이 멈췄다 돌아와도
//     순간이동하지 않는다). 실수는 그리기 보간에만 — 걸음의 결과는 엔진이 정하고 이 구동은 '언제 몇 걸음'만 정한다.
//   · 누르고 있기 · 새 누름: BumpSoccerInputLatch 그대로(새 누름은 한 프레임에 걸음이 여럿이어도 첫 걸음에만).
//   · 정지: pause()(눌림 모두 놓음 · 걸음 없음) → resume() → 3-2-1(3초, 걸음 없음) → 판. 정지 상한 없음.
//   · 연출 표지: 엔진 사건에서 읽어 걸음 번호와 함께 적는다(엔진 밖 · 지문 밖).
package com.yehsung.aingcheck.core.stores.bumpsoccer

import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerConst
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerEvents
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerGame
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerInput
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerInputLatch
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerOutcome
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerPhase
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerPracticeLevel
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerSeat
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.sqrt

/** 연습 판의 화면 단계. */
sealed interface BumpSoccerPracticeStage {
    /** 판이 돈다(시작 연출 · 골 연출 포함). */
    data object Playing : BumpSoccerPracticeStage

    /** 정지 — 불투명 가림막 · 걸음 없음. */
    data object Paused : BumpSoccerPracticeStage

    /** [이어하기] 뒤 3-2-1. 남은 나노초. */
    data class Resuming(val nanosLeft: Long) : BumpSoccerPracticeStage

    /** 엔진이 끝냈다 — 결과 카드. */
    data object Finished : BumpSoccerPracticeStage
}

/** 그리기용 자세(엔진 pt · y 위로 +). 걸음 사이를 섞을 때만 실수다. */
data class BumpSoccerPose(
    val ballX: Double,
    val ballY: Double,
    val leftX: Double,
    val leftY: Double,
    val rightX: Double,
    val rightY: Double,
) {
    companion object {
        fun of(game: BumpSoccerGame): BumpSoccerPose {
            val u = BumpSoccerConst.unit.toDouble()
            return BumpSoccerPose(
                game.ball.x / u, game.ball.y / u, game.bodyL.x / u, game.bodyL.y / u, game.bodyR.x / u, game.bodyR.y / u,
            )
        }

        /** 직전(a) → 이번(b) 사이 t. 한 걸음에 18pt 보다 더 움직인 값(골 뒤 다시 놓기)은 섞지 않는다. */
        fun mix(a: BumpSoccerPose, b: BumpSoccerPose, t: Double): BumpSoccerPose {
            val k = minOf(maxOf(t, 0.0), 1.0)
            fun m(x: Double, y: Double): Double = if (abs(y - x) > 18) y else x + (y - x) * k
            return BumpSoccerPose(m(a.ballX, b.ballX), m(a.ballY, b.ballY), m(a.leftX, b.leftX), m(a.leftY, b.leftY),
                m(a.rightX, b.rightX), m(a.rightY, b.rightY))
        }
    }
}

/** 연출 표지 하나(엔진 밖). 좌표는 엔진 pt(y 위로 +). */
data class BumpSoccerEffect(val kind: Kind, val side: Int, val x: Double, val y: Double, val degrees: Double, val tick: Long) {
    enum class Kind { kick, pong, knock }

    /** 그리는 걸음 수(번쩍 0.12초 · 고리 0.25초 · 별 0.5초). */
    val lifeTicks: Long
        get() = when (kind) {
            Kind.kick -> 15
            Kind.pong -> 30
            Kind.knock -> 60
        }
}

/** 연습 한 판(사람 = 왼쪽 자리 · 컴퓨터 = 오른쪽 — 엔진이 채운다). */
class BumpSoccerPracticeRun(val level: BumpSoccerPracticeLevel, val seed: ULong) {
    var game: BumpSoccerGame = BumpSoccerGame.practice(level, seed)
        private set
    var stage: BumpSoccerPracticeStage = BumpSoccerPracticeStage.Playing
        private set
    var previous: BumpSoccerPose = BumpSoccerPose.of(game)
        private set

    /** 쌓인 걸음 조각(나노초 × 120, 10⁹ = 한 걸음). */
    var accumulator: Long = 0
        private set
    private val latch = BumpSoccerInputLatch()
    private val effects = ArrayDeque<BumpSoccerEffect>()
    var kickoffTick: Long = 0
        private set
    var goalTick: Long? = null
        private set
    var goldenTick: Long? = null
        private set
    var ticksRun: Long = 0
        private set

    val isPlaying: Boolean get() = stage == BumpSoccerPracticeStage.Playing
    val isPaused: Boolean get() = stage == BumpSoccerPracticeStage.Paused
    val isFinished: Boolean get() = stage == BumpSoccerPracticeStage.Finished

    /** 프레임 루프를 돌려야 하나(판 · 3-2-1). 정지 · 결과에서는 멈춘다. */
    val runsFrameLoop: Boolean get() = stage == BumpSoccerPracticeStage.Playing || stage is BumpSoccerPracticeStage.Resuming

    /** 3-2-1 의 지금 숫자. 아니면 null. */
    val countdownDigit: Int?
        get() {
            val s = stage as? BumpSoccerPracticeStage.Resuming ?: return null
            val digit = ((s.nanosLeft + NANOS_PER_SECOND - 1) / NANOS_PER_SECOND).toInt()
            return minOf(maxOf(digit, 1), 3)
        }

    val interpolation: Double get() = accumulator.toDouble() / NANOS_PER_SECOND.toDouble()

    /** 지금 그릴 자세(직전 걸음 → 이번 걸음 보간). */
    val pose: BumpSoccerPose get() = BumpSoccerPose.mix(previous, BumpSoccerPose.of(game), if (isPlaying) interpolation else 1.0)

    val myGoals: Long get() = game.goalsL
    val theirGoals: Long get() = game.goalsR
    val outcome: BumpSoccerOutcome? get() = BumpSoccerSeat.left.outcome(game.winner)
    val resultLine: String get() = BumpSoccerNoticeText.practiceResult(myGoals, theirGoals)

    /** '나 ▼' 를 그리나(킥오프 뒤 1초 · 시작 연출 동안). */
    val showsMeMarker: Boolean
        get() {
            if (isFinished) return false
            if (game.phase == BumpSoccerPhase.intro) return true
            return game.tickNo - kickoffTick < ME_MARKER_TICKS && game.phase != BumpSoccerPhase.goalFreeze
        }

    val liveEffects: List<BumpSoccerEffect> get() = effects.filter { game.tickNo - it.tick < it.lifeTicks }

    // MARK: 입력(연습은 늘 왼쪽 자리 — 화면 방향 = 엔진 방향)

    fun setHeld(left: Boolean, right: Boolean) {
        if (!isPlaying) return
        latch.heldLeft = left
        latch.heldRight = right
    }

    fun pressJump() {
        if (isPlaying) latch.pressJump()
    }

    fun pressKick() {
        if (isPlaying) latch.pressKick()
    }

    fun releaseAll() = latch.releaseAll()

    // MARK: 정지 · 이어하기

    fun pause(): Boolean = when (stage) {
        BumpSoccerPracticeStage.Playing, is BumpSoccerPracticeStage.Resuming -> {
            stage = BumpSoccerPracticeStage.Paused
            latch.releaseAll()
            accumulator = 0
            true
        }
        else -> false
    }

    fun resume(): Boolean {
        if (stage != BumpSoccerPracticeStage.Paused) return false
        stage = BumpSoccerPracticeStage.Resuming(RESUME_NANOS)
        latch.releaseAll()
        return true
    }

    // MARK: 프레임

    /** 프레임 하나(흐른 나노초). 반환 = 돈 걸음 수(0…4). */
    fun advance(nanoseconds: Long): Int {
        val ns = minOf(maxOf(nanoseconds, 0), MAX_FRAME_NANOS)
        when (val s = stage) {
            BumpSoccerPracticeStage.Paused, BumpSoccerPracticeStage.Finished -> return 0
            is BumpSoccerPracticeStage.Resuming -> {
                val rest = s.nanosLeft - ns
                if (rest > 0) {
                    stage = BumpSoccerPracticeStage.Resuming(rest)
                } else {
                    stage = BumpSoccerPracticeStage.Playing
                    accumulator = 0
                }
                return 0
            }
            BumpSoccerPracticeStage.Playing -> Unit
        }
        accumulator += ns * BumpSoccerConst.tickHz
        var n = 0
        while (accumulator >= NANOS_PER_SECOND && n < MAX_TICKS_PER_FRAME && isPlaying) {
            accumulator -= NANOS_PER_SECOND
            step()
            n += 1
        }
        if (accumulator >= NANOS_PER_SECOND) accumulator = NANOS_PER_SECOND - 1
        if (!isPlaying) accumulator = 0
        return n
    }

    private fun step() {
        previous = BumpSoccerPose.of(game)
        val events = game.tick(BumpSoccerInput.ofBits(latch.next()), BumpSoccerInput.none)
        ticksRun += 1
        note(events)
        if (game.isOver) {
            stage = BumpSoccerPracticeStage.Finished
            latch.releaseAll()
        }
    }

    private fun note(events: Int) {
        val t = game.tickNo
        fun has(bit: Int) = events and bit != 0
        if (has(BumpSoccerEvents.kickoff) || has(BumpSoccerEvents.goldenStart)) kickoffTick = t
        if (has(BumpSoccerEvents.goalL) || has(BumpSoccerEvents.goalR)) goalTick = t
        if (has(BumpSoccerEvents.goldenStart)) goldenTick = t
        val u = BumpSoccerConst.unit.toDouble()
        val ballX = game.ball.x / u
        val ballY = game.ball.y / u
        val heading = atan2(game.ball.vy.toDouble(), game.ball.vx.toDouble()) * 180 / PI
        for (side in 0..1) {
            val kickBall = if (side == 0) BumpSoccerEvents.kickBallL else BumpSoccerEvents.kickBallR
            val touch = if (side == 0) BumpSoccerEvents.touchL else BumpSoccerEvents.touchR
            val knock = if (side == 0) BumpSoccerEvents.knockL else BumpSoccerEvents.knockR
            if (has(kickBall)) {
                add(BumpSoccerEffect(BumpSoccerEffect.Kind.kick, side, ballX, ballY, heading, t))
            } else if (has(touch) && !recent(BumpSoccerEffect.Kind.pong, side, 12)) {
                val body = game.body(side)
                val bx = body.x / u
                val by = body.y / u
                val dx = ballX - bx
                val dy = ballY - by
                val d = maxOf(sqrt(dx * dx + dy * dy), 0.001)
                val r = BumpSoccerConst.bodyR / u
                add(BumpSoccerEffect(BumpSoccerEffect.Kind.pong, side, bx + dx / d * r, by + dy / d * r, heading, t))
            }
            if (has(knock)) {
                val hit = game.body(1 - side)
                add(BumpSoccerEffect(BumpSoccerEffect.Kind.knock, 1 - side, hit.x / u, hit.y / u + BumpSoccerConst.bodyR / u, 90.0, t))
            }
        }
    }

    private fun recent(kind: BumpSoccerEffect.Kind, side: Int, within: Long): Boolean =
        effects.any { it.kind == kind && it.side == side && game.tickNo - it.tick < within }

    private fun add(effect: BumpSoccerEffect) {
        effects.addLast(effect)
        while (effects.size > MAX_EFFECTS) effects.removeFirst()
    }

    companion object {
        const val NANOS_PER_SECOND: Long = 1_000_000_000

        /** 한 프레임 상한(1/30초). */
        const val MAX_FRAME_NANOS: Long = 33_333_333
        const val MAX_TICKS_PER_FRAME: Int = 4

        /** [이어하기] 뒤 3-2-1. */
        const val RESUME_NANOS: Long = 3 * NANOS_PER_SECOND

        /** '나 ▼' 를 보이는 걸음(킥오프 뒤 1초). */
        const val ME_MARKER_TICKS: Long = 120
        const val MAX_EFFECTS: Int = 12
    }
}
