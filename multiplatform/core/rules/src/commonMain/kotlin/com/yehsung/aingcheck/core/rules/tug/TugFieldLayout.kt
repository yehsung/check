// 원본: Sources/CheckCore/GamesTugLayout.swift @ games/yut-tug-ui-ios 0ed434ee0 — Android
//
// 아잉 줄다리기 새 판 배치(디자인 확정 #d_GyLV4nDDYMBE ⑦) — 순수 계산. 밧줄은 판 왼쪽 끝에서 오른쪽 끝까지, 두 아잉이는 양 끝.
// 줄 자리(내 쪽 +, −line … line)만큼 **밧줄 · 리본 · 두 아잉이가 함께** 내 쪽(왼쪽)으로 간다. 바닥 세 선은 제자리. 아이폰 · 맥과 같은 수.
package com.yehsung.aingcheck.core.rules.tug

import kotlin.math.max
import kotlin.math.min

data class TugFieldLayout(val width: Float, val height: Float, val figureRatio: Float = 0.30f) {
    /** 한 칸(줄 자리 1)의 폭 — 내 선 · 상대 선이 가운데에서 폭의 18% 떨어지게. */
    val unit: Float get() = width * 0.18f / TugRules.line
    val centerX: Float get() = width / 2
    /** 바닥 위끝(하늘 62% · 마루 38%). */
    val floorTop: Float get() = height * 0.62f
    val ropeY: Float get() = height * 0.50f
    val myLineX: Float get() = centerX - TugRules.line * unit
    val opponentLineX: Float get() = centerX + TugRules.line * unit
    /** 아잉이 한 마리 크기(폭의 21% 를 넘지 않는다). */
    val figure: Float get() = min(height * figureRatio, width * 0.21f)
    val labelY: Float get() = ropeY - figure * 0.78f

    fun shift(position: Int): Float = max(-TugRules.line, min(TugRules.line, position)) * unit
    fun ribbonX(position: Int): Float = centerX - shift(position)
    /** 아잉이는 제 선 조금 안쪽(폭의 29% · 71%)에서 시작한다 — 다 끌어도 이긴 쪽 몸이 판 안에 남고, 진 쪽은 가운데 너머로 끌려온다. */
    fun myFigureX(position: Int): Float = width * 0.29f - shift(position)
    fun opponentFigureX(position: Int): Float = width * 0.71f - shift(position)
}

/** 위 막대(빨간 점 = 리본 자리). 막대 양 끝 띠 = 내 선 · 상대 선 너머. */
data class TugBarLayout(val width: Float) {
    val reach: Float get() = width * 0.4f
    fun dotX(position: Int): Float = width / 2 - max(-TugRules.line, min(TugRules.line, position)).toFloat() / TugRules.line * reach
    val zoneWidth: Float get() = width / 2 - reach
}

/** 박자 점 줄 — 최근 [count] 박자(끝난 것 = 맞춤/빗나감, 안 온 것 = 빈 점). */
object TugBeatDots {
    enum class Dot { hit, missed, upcoming }

    /** 앞으로 올 박자는 적어도 셋(남은 만큼) 보이고, 나머지 자리는 가장 최근에 끝난 박자들. */
    fun dots(grades: List<TugRules.Grade>, count: Int = 12): List<Dot> {
        val remaining = max(0, TugRules.beats - grades.size)
        val upcoming = min(remaining, max(count - grades.size, min(3, count)))
        val closed = grades.takeLast(max(0, count - upcoming)).map { if (it == TugRules.Grade.miss) Dot.missed else Dot.hit }
        return closed + List(count - closed.size) { Dot.upcoming }
    }

    /** '박자 맞춤 n/k' — 끝난 박자 가운데 빗나가지 않은 수. */
    fun hitCount(grades: List<TugRules.Grade>): Int = grades.count { it != TugRules.Grade.miss }
}
