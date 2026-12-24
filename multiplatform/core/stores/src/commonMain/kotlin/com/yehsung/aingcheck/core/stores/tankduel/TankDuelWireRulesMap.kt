// 원본: Sources/CheckCore/TankDuelWire.swift 의 엔진 쪽 계산(engineRules · lockstepConfig · activeTopic · seat) · TankDuelLockstep.swift 의
//       `TankDuelFinalBody(report)` · `TankDuelBeat(session)` @ 4cec2889 — Android
//
// 와이어(core:wire)는 엔진(core:rules)을 못 본다 — 판 행 → 엔진 규칙 · 되감기 설정 · 열어도 되는 토픽 · 내 자리는 여기서 읽는다.
package com.yehsung.aingcheck.core.stores.tankduel

import com.yehsung.aingcheck.core.rules.lockstep.TankDuelBeat
import com.yehsung.aingcheck.core.rules.lockstep.TankDuelReport
import com.yehsung.aingcheck.core.rules.lockstep.TankDuelSession
import com.yehsung.aingcheck.core.rules.lockstep.TankDuelLockstep
import com.yehsung.aingcheck.core.rules.lockstep.LockstepConfig
import com.yehsung.aingcheck.core.rules.lockstep.of
import com.yehsung.aingcheck.core.rules.lockstep.LockstepTopic
import com.yehsung.aingcheck.core.rules.lockstep.LockstepWireFrame
import com.yehsung.aingcheck.core.rules.minigame.tankduel.TankDuelRules
import com.yehsung.aingcheck.core.rules.lockstep.TankDuelSeat
import com.yehsung.aingcheck.core.wire.games.TankDuelBeatFields
import com.yehsung.aingcheck.core.wire.games.TankDuelFinalBody
import com.yehsung.aingcheck.core.wire.games.TankDuelFrames
import com.yehsung.aingcheck.core.wire.games.TankDuelNet
import com.yehsung.aingcheck.core.wire.games.TankDuelWireRules
import com.yehsung.aingcheck.core.wire.games.TankDuelServerState

/** 판 행 → 엔진 규칙(틀리면 null — 준비를 거절하고 '업데이트' 안내). 걸음 Hz 가 엔진과 다르면 null. */
val TankDuelWireRules.engineRules: TankDuelRules?
    get() {
        if ((tickHz ?: TankDuelLockstep.tickHz) != TankDuelLockstep.tickHz) return null
        return TankDuelLockstep.rules(
            targetScore, regulationTicks, overtimeTicks, startIntroTicks, pointTicks, respawnTicks, overtimeIntroTicks, turretStep, shellBounces,
            fireCool, maxShells,
        )
    }

/** 판 행 → 되감기 설정(장 v2 · 60Hz · 없거나 범위 밖이면 null). */
val TankDuelNet.lockstepConfig: LockstepConfig?
    get() = TankDuelLockstep.config(inputDelay, edgeDelay, rollbackMax, sendHz)

/** 열어도 되는 토픽(켜짐 · `ls:tank_duel:<uuid 소문자>` 그대로 · 이벤트 `in`). */
val TankDuelFrames.activeTopic: String?
    get() {
        val t = topic ?: return null
        if (on != true || !LockstepTopic.isValid(t, TankDuelLockstep.game) || (event ?: LockstepWireFrame.event) != LockstepWireFrame.event) return null
        return t
    }

/** 내 엔진 자리. 서버 `my_seat`(L/R)가 정본, 없으면 `left_user` 와 내 id. */
fun TankDuelServerState.seat(myID: String?): TankDuelSeat? = when (mySeat) {
    "L" -> TankDuelSeat.left
    "R" -> TankDuelSeat.right
    else -> {
        val left = leftUser
        if (left == null || myID == null) null else TankDuelSeat.of(left, myID)
    }
}

/** 엔진 최종 보고 → `p_final`. 늦음 값은 상대 입력이 쓰기로 한 걸음보다 빨리 오면 음수다(연결이 좋을수록) — 서버는 0 이상만 받는다(맥 · 아이폰과 같게 0 으로). */
fun TankDuelReport.finalBody(): TankDuelFinalBody =
    TankDuelFinalBody(winnerSide, scoreL, scoreR, endTick, fingerprint, chain, reason, lateP50?.coerceAtLeast(0), lateP95?.coerceAtLeast(0))

/** 세션 → 하트비트 칸. */
fun TankDuelSession.beatFields(): TankDuelBeatFields {
    val b = TankDuelBeat.of(this)
    return TankDuelBeatFields(b.confirmedTick, b.scoreL, b.scoreR, b.checkpointTick, b.chain, b.flag)
}
