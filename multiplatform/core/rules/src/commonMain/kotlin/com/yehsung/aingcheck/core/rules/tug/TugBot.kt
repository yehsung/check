// 원본: Sources/CheckCore/TugBot.swift @ 1774ac72(feat/aing-tug) — 아잉 줄다리기 1:1 Android
//
// 아잉 줄다리기 연습판 컴퓨터(대표 #d_xuZ8pQuBpRUh ④ "컴퓨터와 연습 · 세기 셋") — 서버 없음 · 전적 · 루비 없음.
// 박자마다 확률로 누르고, 어긋남은 정규분포(박스-뮬러)로 흩는다. 씨앗 난수라 같은 씨앗이면 같은 판(시험이 잰다).
package com.yehsung.aingcheck.core.rules.tug

import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.floor
import kotlin.math.ln
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sqrt

enum class TugBotLevel(val rawValue: String, val hitChance: Double, val spreadMs: Double, val slipChance: Double) {
    /** 박자를 누를 확률 · 어긋남 표준편차(ms) · 한 번 더 누를(미끄러질) 확률. */
    easy("easy", 0.72, 125.0, 0.10),
    normal("normal", 0.86, 80.0, 0.05),
    hard("hard", 0.95, 45.0, 0.02),
}

/** 작은 씨앗 난수(SplitMix64) — 기기 · 판 번호와 무관하게 같은 씨앗이면 같은 수열. */
class TugRandom(seed: ULong) {
    private var state: ULong = seed

    fun next(): ULong {
        state += 0x9E3779B97F4A7C15uL
        var z = state
        z = (z xor (z shr 30)) * 0xBF58476D1CE4E5B9uL
        z = (z xor (z shr 27)) * 0x94D049BB133111EBuL
        return z xor (z shr 31)
    }

    /** [0, 1). */
    fun unit(): Double = (next() shr 11).toDouble() / (1uL shl 53).toDouble()

    fun gaussian(): Double {
        val u1 = max(unit(), 1e-12)
        val u2 = unit()
        return sqrt(-2 * ln(u1)) * cos(2 * PI * u2)
    }
}

object TugBot {
    /** Swift `.rounded()`(반올림 — 0.5 는 0 에서 먼 쪽). */
    internal fun roundHalfAway(x: Double): Int = if (x >= 0) floor(x + 0.5).toInt() else -floor(-x + 0.5).toInt()

    /** 한 판 내내 누를 시각(판 시작 기준 ms, 오름차순). 각 누름은 제 박자 창 안에 머문다. */
    fun presses(level: TugBotLevel, seed: ULong): List<Int> {
        val rng = TugRandom(seed)
        val out = mutableListOf<Int>()
        for (k in 0 until TugRules.beats) {
            val low = TugRules.bound(k - 1) + 1
            val high = TugRules.bound(k)
            val t = TugRules.beatTimes[k]
            if (rng.unit() < level.hitChance) {
                val off = roundHalfAway(rng.gaussian() * level.spreadMs)
                out.add(min(high, max(low, t + off)))
                if (rng.unit() < level.slipChance) {
                    val extra = roundHalfAway(rng.gaussian() * 150)
                    out.add(min(high, max(low, t + extra)))
                }
            }
        }
        return out.sorted()
    }
}
