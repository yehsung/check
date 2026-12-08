// 원본: Sources/CheckCore/BumpSoccerDuelPicture.swift @ 4cec2889(ios-soccer-1206) — Android
//
// 1:1 판 그림 한 장의 재료(화면 방향 — 나는 늘 왼쪽 · 연보라). 엔진 · 세션은 자리(L/R) 기준이라 여기서 한 번 뒤집는다:
//  · 예측 상태(`session.engine`)에 되감기 따라붙기 어긋남(`smoothOffsets` — 공 · 상대 몸, L2)을 **먼저** 더하고,
//  · 그 뒤에 x → 292 − x(내가 R 이면 — [BumpSoccerSeat.screenXPoints], 보간 · 어긋남 **뒤에**).
//  · '골!' 은 확정된 골([BumpSoccerDuelStore.goalFlash])에서만 · 점수판은 확정 상태에서만(계약 §6-5). 시계 · 단계는 예측 상태.
// 화면 갈래(판 그리기)와 시험이 같은 값을 읽는다.
package com.yehsung.aingcheck.core.stores.bumpsoccer

import com.yehsung.aingcheck.core.rules.lockstep.BumpSoccerDuelSession
import com.yehsung.aingcheck.core.rules.lockstep.BumpSoccerLockstep
import com.yehsung.aingcheck.core.rules.lockstep.LockstepPoint
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerBackdrop
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerConst
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerPhase
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerSeat

/** 확정된 골 연출(화면 자리 · 자책골 · 골 뒤 걸음). */
data class BumpSoccerDuelPictureGoal(val scorer: Int, val own: Boolean, val since: Long)

data class BumpSoccerDuelPicture(
    val backdrop: BumpSoccerBackdrop,
    val pose: BumpSoccerPose,
    val ballVX: Double,
    val ballVY: Double,
    val leftKicking: Boolean,
    val rightKicking: Boolean,
    val leftAirborne: Boolean,
    val rightAirborne: Boolean,
    val tick: Long,
    val phase: BumpSoccerPhase,
    val phaseLeft: Long,
    val introTicks: Long,
    /** 확정된 골. 골 연출 시간(90걸음) 안에서만. */
    val goal: BumpSoccerDuelPictureGoal?,
    val goldenSince: Long?,
    /** 살아 있는 연출(화면 좌표로 뒤집은 것). */
    val effects: List<BumpSoccerEffect>,
    val myGoals: Long,
    val theirGoals: Long,
    val secondsLeft: Long,
    val golden: Boolean,
    val showsMeMarker: Boolean,
    val countdownDigit: Int?,
) {
    companion object {
        /** '나 ▼' 를 보이는 걸음(시작 연출 뒤 1초 — 연습과 같다). */
        const val ME_MARKER_TICKS: Long = 120

        /** 세션 · 자리 · 확정 값 → 그림 재료. */
        fun of(
            session: BumpSoccerDuelSession,
            seat: BumpSoccerSeat,
            backdrop: BumpSoccerBackdrop,
            goalFlash: BumpSoccerDuelGoalFlash?,
            goldenTick: Long?,
            effects: List<BumpSoccerEffect>,
            countdownDigit: Int?,
        ): BumpSoccerDuelPicture {
            val game = session.engine.game
            val u = BumpSoccerConst.unit.toDouble()
            val offsets = session.smoothOffsets
            val ballOff = offsets.getOrNull(BumpSoccerLockstep.smoothBall) ?: LockstepPoint.zero
            val peerOff = offsets.getOrNull(BumpSoccerLockstep.smoothPeer) ?: LockstepPoint.zero
            val me = game.body(seat.side)
            val peer = game.body(1 - seat.side)
            val pose = BumpSoccerPose(
                ballX = seat.screenXPoints(game.ball.x / u + ballOff.x), ballY = game.ball.y / u + ballOff.y,
                leftX = seat.screenXPoints(me.x / u), leftY = me.y / u,
                rightX = seat.screenXPoints(peer.x / u + peerOff.x), rightY = peer.y / u + peerOff.y,
            )
            val perSecond = BumpSoccerConst.tickHz.toDouble() / u
            val goal = goalFlash?.let { flash ->
                val since = game.tickNo - flash.tick
                if (since in 0 until BumpSoccerConst.goalFreeze) BumpSoccerDuelPictureGoal(flash.screenScorer, flash.own, since) else null
            }
            val goldenSince = if (goldenTick != null && game.phase == BumpSoccerPhase.goldenFreeze) maxOf(0L, game.tickNo - goldenTick) else null
            val live = effects.filter { game.tickNo - it.tick < it.lifeTicks && game.tickNo >= it.tick }.map { fx ->
                val screenSide = if (fx.side == seat.side) 0 else 1
                val deg = if (seat == BumpSoccerSeat.left) fx.degrees else 180 - fx.degrees
                BumpSoccerEffect(fx.kind, screenSide, seat.screenXPoints(fx.x), fx.y, deg, fx.tick)
            }
            val confirmed = session.confirmedState.game
            return BumpSoccerDuelPicture(
                backdrop = backdrop, pose = pose,
                ballVX = seat.screenVX(game.ball.vx) * perSecond, ballVY = game.ball.vy * perSecond,
                leftKicking = me.kickT > 0, rightKicking = peer.kickT > 0, leftAirborne = !me.grounded, rightAirborne = !peer.grounded,
                tick = game.tickNo, phase = game.phase, phaseLeft = game.phaseLeft, introTicks = game.rules.introTicks,
                goal = goal, goldenSince = goldenSince, effects = live,
                myGoals = seat.myGoals(confirmed), theirGoals = seat.theirGoals(confirmed),
                secondsLeft = game.secondsLeft, golden = game.golden,
                showsMeMarker = game.phase == BumpSoccerPhase.intro ||
                    (game.tickNo < game.rules.introTicks + ME_MARKER_TICKS && game.phase == BumpSoccerPhase.live),
                countdownDigit = countdownDigit,
            )
        }
    }
}

/** 지금 그림 재료(판이 섰을 때만). */
fun BumpSoccerDuelStore.picture(now: Double): BumpSoccerDuelPicture? {
    val s = session ?: return null
    val m = match ?: return null
    val seat = m.seat ?: return null
    return BumpSoccerDuelPicture.of(s, seat, m.backdrop, goalFlash, goldenTick, effects, countdownDigit(now))
}
