// 원본: Sources/CheckCore/TankDuelPlay.swift(TankDuelEndReason · TankDuelNoticeText) @ games/tank-duel-3dev-1218
package com.yehsung.aingcheck.core.stores.tankduel

import com.yehsung.aingcheck.core.rules.lockstep.TankDuelLockstep
import com.yehsung.aingcheck.core.rules.minigame.tankduel.TankDuelEnd
import com.yehsung.aingcheck.core.rules.minigame.tankduel.TankDuelOutcome
import com.yehsung.aingcheck.core.rules.minigame.tankduel.TankDuelRules
import com.yehsung.aingcheck.core.stores.games.DuelGroupText

/** 서버 `end_reason` 어휘(계약 `CONTRACT-tank-duel.md` §3). 모르는 글자는 [unknown]. */
enum class TankDuelEndReason(val rawValue: String) {
    target("target"),
    time("time"),
    golden("golden"),
    resign("resign"),
    disconnect("disconnect"),
    noShow("no_show"),
    abandoned("abandoned"),
    voidDispute("void_dispute"),
    voidDesync("void_desync"),
    voidNoFinal("void_no_final"),
    voidStalled("void_stalled"),
    voidCap("void_cap"),
    voidInfra("void_infra"),
    slowLink("slow_link"),
    unknown("unknown");

    /** 판이 무효가 되는 갈래(판돈 돌려받음 · 전적 없음). */
    val isVoid: Boolean
        get() = this == voidDispute || this == voidDesync || this == voidNoFinal || this == voidStalled || this == voidCap ||
            this == voidInfra || this == slowLink

    companion object {
        fun server(raw: String?): TankDuelEndReason = entries.firstOrNull { it.rawValue == raw } ?: unknown

        /** 엔진이 끝낸 까닭 → 서버 어휘(연장 0점 비김은 'golden' — 보고와 같은 규칙). */
        fun of(end: TankDuelEnd): TankDuelEndReason = when (end) {
            TankDuelEnd.target -> target
            TankDuelEnd.time -> time
            TankDuelEnd.golden, TankDuelEnd.draw -> golden
            TankDuelEnd.resign -> resign
        }
    }
}

/** 끝 사유 · 결과 문구(늘 내 기준). 진단 어휘는 쓰지 않는다. */
object TankDuelNoticeText {
    const val gameName: String = "아잉 탱크"
    const val duelChip: String = "1:1"

    /** 점수 줄 — 늘 나 먼저('나 3 : 2 상대'). */
    fun scoreLine(mine: Long, theirs: Long): String = "나 $mine : $theirs 상대"

    fun headline(outcome: TankDuelOutcome): String = when (outcome) {
        TankDuelOutcome.win -> "이겼어요"
        TankDuelOutcome.loss -> "졌어요"
        TankDuelOutcome.draw -> "비겼어요"
    }

    const val voidFreeTail: String = "전적에 남지 않아요"

    private fun refundLine(stake: Int?, paid: String = "판돈을 돌려받았어요"): String =
        if (stake != null && stake <= 0) DuelGroupText.stakeFreeMatch else paid

    private fun seconds(ticks: Int): String {
        val hz = TankDuelLockstep.tickHz.toInt()
        return "${(ticks + hz - 1) / hz}초"
    }

    /** 판 시계 길이 글('90초'). */
    fun clockLength(rules: TankDuelRules): String = seconds(rules.regulationTicks)

    /** 연장 길이 글('30초'). */
    fun overtimeLength(rules: TankDuelRules): String = seconds(rules.overtimeTicks)

    /** 머리 소개 한 줄('90초 · 먼저 5점 · 같으면 연장 30초') — 그 판 규칙 값에서 만든다. */
    fun rulesLine(rules: TankDuelRules): String = clockLength(rules) + " · 먼저 ${rules.targetScore}점 · 같으면 연장 " + overtimeLength(rules)

    /** 결과 카드 둘째 줄(내 기준). 사유를 모르면 빈 문자열. */
    fun endReason(
        reason: TankDuelEndReason?,
        outcome: TankDuelOutcome?,
        meReady: Boolean? = null,
        opponentReady: Boolean? = null,
        stake: Int? = null,
        resignReason: String? = null,
        rules: TankDuelRules = TankDuelRules.standard,
    ): String {
        if (reason == null) return ""
        val free = (stake ?: 1) <= 0
        return when (reason) {
            TankDuelEndReason.target -> when (outcome) {
                TankDuelOutcome.win -> "먼저 ${rules.targetScore}번 맞혔어요"
                TankDuelOutcome.loss -> "상대가 먼저 ${rules.targetScore}번 맞혔어요"
                else -> ""
            }
            TankDuelEndReason.time -> when (outcome) {
                TankDuelOutcome.win -> clockLength(rules) + " 끝 — 더 많이 맞혔어요"
                TankDuelOutcome.loss -> clockLength(rules) + " 끝 — 상대가 더 많이 맞혔어요"
                else -> ""
            }
            TankDuelEndReason.golden -> when (outcome) {
                TankDuelOutcome.win -> "연장에서 먼저 맞혔어요"
                TankDuelOutcome.loss -> "연장에서 상대가 먼저 맞혔어요"
                else -> "연장에서도 아무도 못 맞혀 비겼어요"
            }
            TankDuelEndReason.resign ->
                if (outcome == TankDuelOutcome.win) {
                    "상대가 기권했어요"
                } else if (resignReason == "lost_state") {
                    "앱이 다시 켜져 이번 판은 졌어요"
                } else {
                    "기권했어요"
                }
            TankDuelEndReason.disconnect -> when (outcome) {
                TankDuelOutcome.win -> "상대 연결이 끊겼어요"
                TankDuelOutcome.loss -> "연결이 끊겨 이번 판은 졌어요"
                else -> "둘 다 연결이 끊겨 비겼어요"
            }
            TankDuelEndReason.noShow -> {
                val me = meReady ?: false
                val op = opponentReady ?: false
                if (me && !op) {
                    "상대가 준비하지 않아 " + refundLine(stake)
                } else if (!me && op) {
                    "준비하지 않아 판이 열리지 않았어요 · " + refundLine(stake, paid = "판돈은 돌려받았어요")
                } else {
                    "둘 다 준비하지 않아 " + refundLine(stake)
                }
            }
            TankDuelEndReason.abandoned -> if (outcome == TankDuelOutcome.win) "상대가 떠났어요" else "대결을 떠났어요"
            TankDuelEndReason.voidDispute, TankDuelEndReason.voidDesync, TankDuelEndReason.voidNoFinal,
            TankDuelEndReason.voidStalled, TankDuelEndReason.voidCap,
            -> if (free) "판이 무효가 됐어요 · $voidFreeTail" else "판이 무효가 되어 판돈을 돌려받았어요"
            TankDuelEndReason.voidInfra -> "서버 문제로 판이 무효가 됐어요 · " + (if (free) voidFreeTail else "판돈을 돌려받았어요")
            TankDuelEndReason.slowLink ->
                if (free) "연결이 느려 판을 시작하지 않았어요" else "연결이 느려 판을 시작하지 않았어요 · 판돈을 돌려받았어요"
            TankDuelEndReason.unknown -> ""
        }
    }
}
