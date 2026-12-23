// 원본: Sources/CheckCore/TankDuelPicture.swift · TankDuelScene.swift @ games/tank-duel-3dev-1218 — Android
//
// 1:1 판 그림 한 장의 재료(축구 BumpSoccerDuelPicture 와 같은 자리). 엔진 · 세션은 자리 0/1 기준이고, 화면은 늘 **내가 아래쪽**이다
// (자리 1 은 판을 180° 돌려 본다 — TankDuelSeat). 그리는 쪽이 seat 로 한 번 돌린다:
//  · 예측 상태(session.engine) 그대로 그리고, 상대 탱크에만 되감기 따라붙기 어긋남(peerOffset, pt · 엔진 방향)을 더한 뒤 돌린다.
//  · 점수판은 확정 상태에서만, '맞혔어요 · 1점' 띠는 확정된 점수(pointFlash)에서만. 시계 · 멈춤 세기 · '연장' 띠는 예측 상태.
//  · 판이 끝나도 엔진 결과는 띄우지 않는다 — 결과는 서버 state 로 결과 카드가 그린다.
package com.yehsung.aingcheck.core.stores.tankduel

import com.yehsung.aingcheck.core.rules.lockstep.LockstepPoint
import com.yehsung.aingcheck.core.rules.lockstep.TankDuelLockstep
import com.yehsung.aingcheck.core.rules.lockstep.TankDuelSeat
import com.yehsung.aingcheck.core.rules.lockstep.TankDuelSession
import com.yehsung.aingcheck.core.rules.minigame.tank.TankConst
import com.yehsung.aingcheck.core.rules.minigame.tankduel.TankDuelEffect
import com.yehsung.aingcheck.core.rules.minigame.tankduel.TankDuelEngine
import com.yehsung.aingcheck.core.rules.minigame.tankduel.TankDuelHUD
import com.yehsung.aingcheck.core.rules.minigame.tankduel.TankDuelOutcome
import com.yehsung.aingcheck.core.rules.minigame.tankduel.TankDuelPhase
import com.yehsung.aingcheck.core.rules.minigame.tankduel.TankDuelRules

/** 확정된 점수 띠 한 장. */
data class TankDuelPointShow(
    /** 넣은 쪽(화면 기준 — 0 나 · 1 상대). */
    val screenScorer: Int,
    val text: String,
    /** 점수 걸음 뒤 지난 걸음. */
    val since: Int,
)

data class TankDuelPicture(
    val engine: TankDuelEngine,
    val seat: TankDuelSeat,
    val peerOffset: LockstepPoint,
    val hud: TankDuelHUD,
    val point: TankDuelPointShow?,
    val effects: List<TankDuelEffect>,
    val countdownDigit: Int?,
) {
    companion object {
        /** 연출 하나가 사는 걸음(0.5초). */
        const val EFFECT_TICKS: Int = 30

        fun of(session: TankDuelSession, seat: TankDuelSeat, pointFlash: TankDuelPointFlash?, effects: List<TankDuelEffect>, countdownDigit: Int?): TankDuelPicture {
            val e = session.engine.engine
            val offsets = session.smoothOffsets
            val peerOffset = offsets.getOrNull(TankDuelLockstep.smoothPeer) ?: LockstepPoint.zero
            val confirmed = session.confirmedState.engine
            val hud = TankDuelHUD.of(e, seat.side)
            hud.myScore = confirmed.scores[seat.side]
            hud.theirScore = confirmed.scores[1 - seat.side]
            if (e.phase == TankDuelPhase.point || e.phase == TankDuelPhase.finished) {
                hud.banner = null
                hud.outcome = null
                hud.resultLine = null
            }
            val show = e.rules.pointTicks + e.rules.respawnTicks
            val point = pointFlash?.let { flash ->
                val since = e.tickNo - flash.tick.toInt()
                if (since in 0 until show) {
                    val text = TankDuelHUD.pointText(confirmed.lastPoint, seat.side) ?: (if (flash.screenScorer == 0) "맞혔어요 · 1점" else "맞았어요")
                    TankDuelPointShow(flash.screenScorer, text, since)
                } else {
                    null
                }
            }
            val live = effects.filter { e.tickNo >= it.tick.toInt() && e.tickNo - it.tick.toInt() < EFFECT_TICKS }
            return TankDuelPicture(e, seat, peerOffset, hud, point, live, countdownDigit)
        }

        /** 판이 서기 전 · 세션 없이 끝난 판의 배경 — 엔진(보통 막 깐 판) 그대로, 어긋남 · 띠 · 연출 없이. */
        fun preview(e: TankDuelEngine, seat: TankDuelSeat): TankDuelPicture =
            TankDuelPicture(e, seat, LockstepPoint.zero, TankDuelHUD.of(e, seat.side), null, emptyList(), null)
    }
}

/** 판 위에 얹을 글 한 벌(맥 · 아이폰 같은 식). 판 그림 자체는 [TankDuelPicture]. */
data class TankDuelScene(
    val picture: TankDuelPicture? = null,
    val clockText: String? = null,
    val pointText: String? = null,
    val countdownDigit: Int? = null,
    val result: Result? = null,
) {
    data class Result(
        val outcome: TankDuelOutcome,
        val mine: Long,
        val theirs: Long,
        val reason: String,
        val footnote: String,
        val headline: String?,
        val theirsCaption: String,
        val scoreUnknown: Boolean,
        val hidesScore: Boolean,
    )

    companion object {
        /** 판 중 시계와 같은 꼴('1:30'). */
        fun clock(seconds: Int): String {
            val s = maxOf(0, seconds)
            return "${s / 60}:${if (s % 60 < 10) "0" else ""}${s % 60}"
        }
    }
}

/** 지금 그림 재료(판이 섰을 때만). */
fun TankDuelStore.picture(now: Double): TankDuelPicture? {
    val s = session ?: return null
    val seat = match?.seat ?: return null
    return TankDuelPicture.of(s, seat, pointFlash, effects.toList(), countdownDigit(now))
}

/** 판이 서기 전 · 세션 없이 끝난 판의 배경 — 그 판 맵에 두 탱크를 처음 자리에 둔 그림(두 기기 같은 맵). */
fun TankDuelStore.previewPicture(): TankDuelPicture? {
    val m = match ?: return null
    val seat = m.seat ?: return null
    val engine = TankDuelEngine((m.seed ?: 0L).toULong(), m.rules?.engineRules ?: TankDuelRules.standard)
    return TankDuelPicture.preview(engine, seat)
}

/** 지금 얹을 글 한 벌. */
fun TankDuelStore.scene(now: Double): TankDuelScene {
    val m = match ?: return TankDuelScene()
    val pic = picture(now)
    var scene = if (pic != null) {
        TankDuelScene(picture = pic, clockText = pic.hud.clockText, pointText = pic.point?.text, countdownDigit = pic.countdownDigit)
    } else {
        TankDuelScene(
            picture = previewPicture(),
            clockText = if (scoreUnknown || m.isFinished) {
                TankDuelText.unknownScore
            } else {
                TankDuelScene.clock((m.rules?.engineRules ?: TankDuelRules.standard).regulationTicks / TankConst.ticksPerSecond)
            },
        )
    }
    if (m.isFinished) {
        val outcome = m.outcome ?: TankDuelOutcome.draw
        val reason = TankDuelNoticeText.endReason(
            m.endReason, m.outcome, m.meReady, m.opponentReady, m.stake.toInt(), m.endNote, m.rules?.engineRules ?: TankDuelRules.standard,
        )
        val delta = m.rubyDelta ?: 0L
        scene = scene.copy(
            pointText = null, countdownDigit = null,
            result = TankDuelScene.Result(
                outcome = outcome, mine = m.myFinalGoals ?: myScore, theirs = m.theirFinalGoals ?: theirScore, reason = reason,
                footnote = TankDuelText.resultFootnote(m.isVoid, m.stake, delta), headline = if (m.isVoid) TankDuelText.voidHeadline else null,
                theirsCaption = TankDuelText.opponentShort, scoreUnknown = scoreUnknown,
                hidesScore = m.endReason == TankDuelEndReason.noShow || m.endReason == TankDuelEndReason.slowLink,
            ),
        )
    }
    return scene
}
