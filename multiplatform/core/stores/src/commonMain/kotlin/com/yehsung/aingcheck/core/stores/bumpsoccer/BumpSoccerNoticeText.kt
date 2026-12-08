// 원본: Sources/CheckCore/BumpSoccerNoticeText.swift @ fbf6b878(끝 사유 · 결과 문구 — 골든 `bump-soccer/results`)
//       + feat/bump-soccer-mac-1206 4a04683c(12-07 K5 — '60초 끝' · '먼저 5골' 숫자를 규칙 값에서)
package com.yehsung.aingcheck.core.stores.bumpsoccer

import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerConst
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerFinish
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerOutcome
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerPracticeLevel
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerRules
import com.yehsung.aingcheck.core.stores.games.DuelGroupText

/** 서버 `end_reason` 어휘(NET §3.4 · RULES §2.13). 모르는 글자는 [unknown]. */
enum class BumpSoccerEndReason(val rawValue: String) {
    goals("goals"),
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
        fun server(raw: String?): BumpSoccerEndReason = entries.firstOrNull { it.rawValue == raw } ?: unknown

        fun of(finish: BumpSoccerFinish): BumpSoccerEndReason = when (finish) {
            BumpSoccerFinish.goals -> goals
            BumpSoccerFinish.time -> time
            BumpSoccerFinish.golden -> golden
        }
    }
}

/** 끝 사유 · 결과 문구(늘 내 기준). 진단 어휘는 쓰지 않는다. */
object BumpSoccerNoticeText {
    const val gameName: String = "아잉 박치기 축구"
    /** 캔버스 머리 띠 왼쪽 알약(1:1). */
    const val duelChip: String = "1:1"
    /** 연습 결과 칩. */
    const val noRecord: String = "기록 없음"

    fun levelName(level: BumpSoccerPracticeLevel): String = when (level) {
        BumpSoccerPracticeLevel.easy -> "쉬움"
        BumpSoccerPracticeLevel.normal -> "보통"
        BumpSoccerPracticeLevel.hard -> "어려움"
    }

    /** 연습 머리 띠 알약 — '연습 · 보통'. */
    fun practiceChip(level: BumpSoccerPracticeLevel): String = "연습 · " + levelName(level)

    /** 점수 줄 — 늘 나 먼저('나 3 : 2 상대'). */
    fun scoreLine(mine: Long, theirs: Long): String = "나 $mine : $theirs 상대"

    fun headline(outcome: BumpSoccerOutcome): String = when (outcome) {
        BumpSoccerOutcome.win -> "이겼어요"
        BumpSoccerOutcome.loss -> "졌어요"
        BumpSoccerOutcome.draw -> "비겼어요"
    }

    /** 연습 결과 한 줄 — '이겼어요 · 3 : 1'(늘 내 골 먼저). */
    fun practiceResult(mine: Long, theirs: Long): String {
        val outcome = if (mine > theirs) BumpSoccerOutcome.win else if (mine < theirs) BumpSoccerOutcome.loss else BumpSoccerOutcome.draw
        return headline(outcome) + " · $mine : $theirs"
    }

    /** 판돈 0 판의 무효 꼬리. */
    const val voidFreeTail: String = "전적에 남지 않아요"

    /** 판돈 0 판이면 '판돈 없는 판이에요', 그 밖(모름 포함) [paid](Swift `DuelGroupText.refundLine`). */
    private fun refundLine(stake: Int?, paid: String = "판돈을 돌려받았어요"): String =
        if (stake != null && stake <= 0) DuelGroupText.stakeFreeMatch else paid

    /**
     * 판 시계 길이 글('60초') — 규칙 값(`liveTicks` ÷ 걸음 Hz)에서 만든다(12-07 K5 · 맥 4a04683c `clockLength` 그대로).
     * 나누어떨어지지 않으면 올림.
     */
    fun clockLength(rules: BumpSoccerRules): String {
        val hz = BumpSoccerConst.tickHz
        return "${(rules.liveTicks + hz - 1) / hz}초"
    }

    /** 연장 길이 글('30초') — 규칙 값(`goldenTicks` ÷ 걸음 Hz). 나누어떨어지지 않으면 올림(맥 5dbb33d8 `goldenLength`). */
    fun goldenLength(rules: BumpSoccerRules): String {
        val hz = BumpSoccerConst.tickHz
        return "${(rules.goldenTicks + hz - 1) / hz}초"
    }

    /**
     * 머리 소개 한 줄('60초 · 먼저 5골 · 같으면 연장 30초') — 고정 글자가 아니라 그 판 규칙 값에서 만든다(맥 5dbb33d8 `rulesLine` — 1:1 은 서버 판 행 값,
     * 연습은 엔진 값). 서버가 판 행 규칙을 바꾼 날 머리 글과 끝 사유('60초 끝' · '먼저 5골')가 서로 다른 숫자를 말하지 않게.
     */
    fun rulesLine(rules: BumpSoccerRules): String = clockLength(rules) + " · 먼저 ${rules.winGoals}골 · 같으면 연장 " + goldenLength(rules)

    /**
     * 결과 카드 둘째 줄(내 기준). 사유를 모르면 빈 문자열.
     * [rules] = 그 판 규칙 — '60초 끝' · '먼저 5골' 의 숫자를 여기서 읽는다(12-07 K5 — 1:1 은 서버 판 행 값, 연습은 엔진 값). 모르면 1:1 본판 값.
     */
    fun endReason(
        reason: BumpSoccerEndReason?,
        outcome: BumpSoccerOutcome?,
        meReady: Boolean? = null,
        opponentReady: Boolean? = null,
        stake: Int? = null,
        resignReason: String? = null,
        rules: BumpSoccerRules = BumpSoccerRules.duel,
    ): String {
        if (reason == null) return ""
        val free = (stake ?: 1) <= 0
        return when (reason) {
            BumpSoccerEndReason.goals -> when (outcome) {
                BumpSoccerOutcome.win -> "먼저 ${rules.winGoals}골을 넣었어요"
                BumpSoccerOutcome.loss -> "상대가 먼저 ${rules.winGoals}골을 넣었어요"
                else -> ""
            }
            BumpSoccerEndReason.time -> when (outcome) {
                BumpSoccerOutcome.win -> clockLength(rules) + " 끝 — 골이 더 많아요"
                BumpSoccerOutcome.loss -> clockLength(rules) + " 끝 — 상대 골이 더 많아요"
                else -> ""
            }
            BumpSoccerEndReason.golden -> when (outcome) {
                BumpSoccerOutcome.win -> "연장에서 먼저 넣었어요"
                BumpSoccerOutcome.loss -> "연장에서 상대가 먼저 넣었어요"
                else -> "연장에서도 골이 안 나 비겼어요"
            }
            BumpSoccerEndReason.resign ->
                if (outcome == BumpSoccerOutcome.win) {
                    "상대가 기권했어요"
                } else if (resignReason == "lost_state") {
                    "앱이 다시 켜져 이번 판은 졌어요"
                } else {
                    "기권했어요"
                }
            BumpSoccerEndReason.disconnect -> when (outcome) {
                BumpSoccerOutcome.win -> "상대 연결이 끊겼어요"
                BumpSoccerOutcome.loss -> "연결이 끊겨 이번 판은 졌어요"
                else -> "둘 다 연결이 끊겨 비겼어요"
            }
            BumpSoccerEndReason.noShow -> {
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
            BumpSoccerEndReason.abandoned -> if (outcome == BumpSoccerOutcome.win) "상대가 떠났어요" else "대결을 떠났어요"
            BumpSoccerEndReason.voidDispute, BumpSoccerEndReason.voidDesync, BumpSoccerEndReason.voidNoFinal,
            BumpSoccerEndReason.voidStalled, BumpSoccerEndReason.voidCap,
            -> if (free) "판이 무효가 됐어요 · $voidFreeTail" else "판이 무효가 되어 판돈을 돌려받았어요"
            BumpSoccerEndReason.voidInfra -> "서버 문제로 판이 무효가 됐어요 · " + (if (free) voidFreeTail else "판돈을 돌려받았어요")
            BumpSoccerEndReason.slowLink ->
                if (free) "연결이 느려 판을 시작하지 않았어요" else "연결이 느려 판을 시작하지 않았어요 · 판돈을 돌려받았어요"
            BumpSoccerEndReason.unknown -> ""
        }
    }
}
