// 원본: Sources/CheckCore/BumpSoccerLockstep.swift @ fbf6b878
package com.yehsung.aingcheck.core.rules.lockstep

import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerConst
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerGame
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerInput
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerInputLatch
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerRules
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerSeat
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerWinner

/*
 * 아잉 박치기 축구 — 되감기 세션에 엔진 붙이기 · 최종 보고 · 입력 갈래. 갈래 뜻(NET §3.6):
 *   갈래 0(누르고 있기, D)  = 좌 · 우 2비트   (1 왼 · 2 오)      = 엔진 입력 비트 & 3
 *   갈래 1(새 누름, De)     = 점프 · 차기 2비트(1 점프 · 2 차기) = 엔진 입력 비트 >> 2
 * Swift 는 엔진이 프로토콜을 직접 입는다. Kotlin 엔진(minigame 패키지)은 밖을 들여오지 못하므로(초월함수 자물쇠) 이 겉싸개가 입는다.
 */

/** 박치기 축구 엔진 겉싸개. [game] 은 세션이 쥔 예측 상태 — 바깥은 읽기만 한다. */
class BumpSoccerDuelEngine(val game: BumpSoccerGame) : LockstepEngine<BumpSoccerDuelEngine> {
    override fun lockstepStep(left: LockstepTickInput, right: LockstepTickInput): Int =
        game.tick(BumpSoccerLockstep.engineInput(left), BumpSoccerLockstep.engineInput(right))

    override val lockstepEndTick: Long? get() = game.endTick

    override fun lockstepFingerprint(): ULong = game.fingerprint()

    /** 공 · 상대 몸(pt). 화면은 이 어긋남을 더한 뒤 자리 뒤집기를 한다. */
    override fun lockstepSmoothedPoints(mySide: Int): List<LockstepPoint> {
        val peer = game.body(1 - mySide)
        val u = BumpSoccerConst.unit.toDouble()
        return listOf(LockstepPoint(game.ball.x / u, game.ball.y / u), LockstepPoint(peer.x / u, peer.y / u))
    }

    override fun lockstepCopy(): BumpSoccerDuelEngine = BumpSoccerDuelEngine(game.copy())

    override fun equals(other: Any?): Boolean = other is BumpSoccerDuelEngine && game == other.game
    override fun hashCode(): Int = game.hashCode()
}

typealias BumpSoccerDuelSession = LockstepSession<BumpSoccerDuelEngine>

/**
 * 1:1 화면의 프레임 한 번: 내 입력은 [latch](화면 방향 → [seat] 로 엔진 방향). 걸음마다 `latch.next()` 를 한 번 부른다.
 * 보이는 멈춤(0.3초 넘어 작은 표시 · 가림막) 중인 프레임이면 끝에 새 누름을 버린다(L1). 누르고 있기는 그대로 이어진다.
 */
fun BumpSoccerDuelSession.frame(now: Double, inbox: List<LockstepWireFrame>, seat: BumpSoccerSeat, latch: BumpSoccerInputLatch): LockstepFrameOutput {
    val out = frame(now, inbox) { _, _ ->
        val bits = latch.next()
        BumpSoccerLockstep.tickInput(seat.engineInput(bits and 1 != 0, bits and 2 != 0, bits and 4 != 0, bits and 8 != 0))
    }
    if (waitLevel(now) != LockstepWaitLevel.none && (out.stalled || out.advanced == 0L)) latch.dropPresses()
    return out
}

object BumpSoccerLockstep {
    const val smoothBall: Int = 0
    const val smoothPeer: Int = 1

    /** 대결 머리(서버 · 토픽 게임 글자). */
    const val game: String = "bump_soccer"

    fun tickInput(input: BumpSoccerInput): LockstepTickInput = LockstepTickInput(held = input.bits and 3, edge = input.bits shr 2)

    fun engineInput(t: LockstepTickInput): BumpSoccerInput = BumpSoccerInput.ofBits((t.held and 3) or ((t.edge and 3) shl 2))

    /** 판 행 → 엔진 시작 상태. 규칙 값이 틀리면 null. */
    fun newDuel(liveTicks: Long?, goldenTicks: Long?, winGoals: Long?, introTicks: Long?, goldenReset: Boolean?): BumpSoccerGame? =
        BumpSoccerRules.matchRow(liveTicks, goldenTicks, winGoals, introTicks, goldenReset)?.let { BumpSoccerGame.duel(it) }

    /** 판 행 → 세션. 규칙 · 통신 값 중 하나라도 없으면 null(준비 거절). */
    fun session(seat: BumpSoccerSeat, rules: BumpSoccerRules?, config: LockstepConfig?): BumpSoccerDuelSession? {
        if (rules == null || config == null) return null
        return LockstepSession(BumpSoccerDuelEngine(BumpSoccerGame.duel(rules)), seat.side, config)
    }

    /** 입력 토픽 — `ls:bump_soccer:<판 uuid 소문자>`. */
    fun topic(matchID: String): String? = LockstepTopic.make(game, matchID)
}

/** 서버 `bump_soccer_report(kind:'final')` 의 `p_final`. 두 기기 보고는 늦음 둘을 빼고 견준다. */
data class BumpSoccerDuelReport(
    /** "L" · "R" · "draw". */
    val winnerSide: String,
    val goalsL: Long,
    val goalsR: Long,
    val endTick: Long,
    val fingerprint: String,
    val chain: String,
    /** "goals" · "time" · "golden". */
    val reason: String,
    val lateP50: Long?,
    val lateP95: Long?,
) {
    /** 두 기기가 같아야 하는 값(+ 끝 사유) — 서버 ② 견줌과 같다. */
    fun agrees(other: BumpSoccerDuelReport): Boolean =
        winnerSide == other.winnerSide && goalsL == other.goalsL && goalsR == other.goalsR && endTick == other.endTick &&
            fingerprint == other.fingerprint && chain == other.chain && reason == other.reason

    companion object {
        fun of(final: LockstepFinal<BumpSoccerDuelEngine>): BumpSoccerDuelReport? {
            val g = final.state.game
            val w = g.winner ?: return null
            val finish = g.finish ?: return null
            return BumpSoccerDuelReport(
                winnerSide = when (w) {
                    BumpSoccerWinner.left -> "L"
                    BumpSoccerWinner.right -> "R"
                    BumpSoccerWinner.draw -> "draw"
                },
                goalsL = g.goalsL, goalsR = g.goalsR, endTick = final.endTick,
                fingerprint = LockstepWire.hex16(final.fingerprint), chain = LockstepWire.hex16(final.chain),
                reason = finish.rawValue, lateP50 = final.lateP50, lateP95 = final.lateP95,
            )
        }
    }
}

/** 하트비트(`beat`) 재료 — 확정 걸음 · 확정 점수 · 최근 사슬 · 깃발. */
data class BumpSoccerDuelBeat(
    val confirmedTick: Long,
    val goalsL: Long,
    val goalsR: Long,
    val checkpointTick: Long?,
    val chain: String?,
    /** "desync" 또는 null. */
    val flag: String?,
) {
    companion object {
        fun of(s: BumpSoccerDuelSession): BumpSoccerDuelBeat {
            val c = s.confirmedState.game
            val so = s.chainSoFar
            return BumpSoccerDuelBeat(
                confirmedTick = s.confirmedTick, goalsL = c.goalsL, goalsR = c.goalsR, checkpointTick = so?.first,
                chain = so?.let { LockstepWire.hex16(it.second) }, flag = if (s.desyncTick == null) null else "desync",
            )
        }
    }
}
