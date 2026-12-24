// 원본: Sources/CheckCore/BumpSoccerDuelWire.swift 의 엔진 쪽 계산(engineRules · lockstepConfig · activeTopic · seat) · BumpSoccerLockstep.swift 의
//       `BumpSoccerDuelFinalBody(report)` · `BumpSoccerDuelBeat(session)` @ 4cec2889 — Android
//
// 와이어(core:wire)는 엔진(core:rules)을 못 본다 — 판 행 → 엔진 규칙 · 되감기 설정 · 열어도 되는 토픽 · 내 자리는 여기서 읽는다.
package com.yehsung.aingcheck.core.stores.bumpsoccer

import com.yehsung.aingcheck.core.rules.lockstep.BumpSoccerDuelBeat
import com.yehsung.aingcheck.core.rules.lockstep.BumpSoccerDuelReport
import com.yehsung.aingcheck.core.rules.lockstep.BumpSoccerDuelSession
import com.yehsung.aingcheck.core.rules.lockstep.BumpSoccerLockstep
import com.yehsung.aingcheck.core.rules.lockstep.LockstepConfig
import com.yehsung.aingcheck.core.rules.lockstep.LockstepTopic
import com.yehsung.aingcheck.core.rules.lockstep.LockstepWireFrame
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerConst
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerRules
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerSeat
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelBeatFields
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelFinalBody
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelFrames
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelNet
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelRules
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelState

/** 판 행 → 엔진 규칙(틀리면 null — 준비를 거절하고 '업데이트' 안내). 걸음 Hz 가 엔진과 다르면 null. */
val BumpSoccerDuelRules.engineRules: BumpSoccerRules?
    get() {
        if ((tickHz ?: 120L) != BumpSoccerConst.tickHz) return null
        return BumpSoccerRules.matchRow(liveTicks, goldenTicks, winGoals, introTicks, goldenReset)
    }

/** 판 행 → 되감기 설정(없거나 범위 밖이면 null). */
val BumpSoccerDuelNet.lockstepConfig: LockstepConfig?
    get() = LockstepConfig.matchRow(inputDelay, edgeDelay, rollbackMax, sendHz)

/** 열어도 되는 토픽(켜짐 · `ls:bump_soccer:<uuid 소문자>` 그대로 · 이벤트 `in`). */
val BumpSoccerDuelFrames.activeTopic: String?
    get() {
        val t = topic ?: return null
        if (on != true || !LockstepTopic.isValid(t, BumpSoccerLockstep.game) || (event ?: LockstepWireFrame.event) != LockstepWireFrame.event) return null
        return t
    }

/** 내 엔진 자리. 서버 `my_seat`(L/R)가 정본, 없으면 `left_user` 와 내 id. */
fun BumpSoccerDuelState.seat(myID: String?): BumpSoccerSeat? = when (mySeat) {
    "L" -> BumpSoccerSeat.left
    "R" -> BumpSoccerSeat.right
    else -> {
        val left = leftUser
        if (left == null || myID == null) null else BumpSoccerSeat.of(left, myID)
    }
}

/** 엔진 최종 보고 → `p_final`. 늦음 값은 상대 입력이 쓰기로 한 걸음보다 빨리 오면 음수다(연결이 좋을수록) — 서버는 0 이상만 받는다(맥 · 아이폰과 같게 0 으로). */
fun BumpSoccerDuelReport.finalBody(): BumpSoccerDuelFinalBody =
    BumpSoccerDuelFinalBody(winnerSide, goalsL, goalsR, endTick, fingerprint, chain, reason, lateP50?.coerceAtLeast(0), lateP95?.coerceAtLeast(0))

/** 세션 → 하트비트 칸. */
fun BumpSoccerDuelSession.beatFields(): BumpSoccerDuelBeatFields {
    val b = BumpSoccerDuelBeat.of(this)
    return BumpSoccerDuelBeatFields(b.confirmedTick, b.goalsL, b.goalsR, b.checkpointTick, b.chain, b.flag)
}
