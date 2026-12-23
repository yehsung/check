// 원본: Sources/CheckCore/TugRules.swift @ 1774ac72(feat/aing-tug) — 아잉 줄다리기 1:1 Android
//
// 아잉 줄다리기 판 규칙(tug/SPEC.md §1) — 서버 초안 `tug__beat_at` · `tug__bound` · `tug__power` · `tug__judge` 와 **글자 그대로 같은 식**.
// 같은 판정 표(Tests/checkTests/Fixtures/tug/judge.tsv — 맥 TugRulesTests · 서버 하네스 t_00_rules 가 같은 파일)를 TugRulesTableTest 가 잰다.
// 시각은 모두 판 시작(`start_at`) 기준 밀리초 정수. 박자 번호 k 는 0부터.
package com.yehsung.aingcheck.core.rules.tug

import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

object TugRules {
    /** 박자 수(k = 0 … 40). */
    const val beats: Int = 41
    /** 줄 끝 선 — 처음 |pos| ≥ 15 인 박자에서 끝. */
    const val line: Int = 15
    /** 판 길이(ms) — 마지막 박자 19250 + 750. */
    const val durationMs: Int = 20_000
    const val countdownMs: Int = 3_000
    /** 첫 박자 시각. */
    const val firstBeatMs: Int = 500
    /** 처음 · 마지막 박자 바깥 창(ms). */
    const val edgeMs: Int = 250
    /** 서버가 받는 어긋남 범위(±250). */
    const val maxOffsetMs: Int = 250
    const val maxExtras: Int = 30
    /** 이보다 가까운 두 누름은 하나로 본다(사람 손으로 못 내는 빠르기 — 자동 누르기 거르기). */
    const val debounceMs: Int = 40

    /** 박자 k 앞 간격(k ≥ 1): k ≤ 23 은 500, 그 뒤 10ms 씩 줄어 400 에서 멈춘다. */
    fun interval(k: Int): Int = if (k <= 23) 500 else max(400, 500 - 10 * (k - 23))

    val beatTimes: List<Int> = buildList {
        add(firstBeatMs)
        for (k in 1 until beats) add(this[k - 1] + interval(k))
    }

    fun beatAt(k: Int): Int {
        if (k < 0) return firstBeatMs
        return if (k < beats) beatTimes[k] else beatTimes[beats - 1]
    }

    /** 박자 k 에 드는 누름의 윗경계(포함). k < 0 은 첫 박자 앞 경계. */
    fun bound(k: Int): Int {
        if (k < 0) return beatTimes[0] - edgeMs
        if (k >= beats - 1) return beatTimes[beats - 1] + edgeMs
        return beatTimes[k] + (beatTimes[k + 1] - beatTimes[k]) / 2
    }

    /** 시작 뒤 [elapsedMs] 까지 경계가 지난(더는 바뀌지 않는) 박자 수. */
    fun beatsClosed(elapsedMs: Int): Int {
        var n = 0
        while (n < beats && bound(n) <= elapsedMs) n += 1
        return n
    }

    /** 누른 시각 → 박자 번호(범위 밖이면 null). */
    fun beatIndex(pressAtMs: Int): Int? {
        if (pressAtMs <= bound(-1) || pressAtMs > bound(beats - 1)) return null
        var k = 0
        while (pressAtMs > bound(k)) k += 1
        return k
    }

    fun base(hit: Int?): Int {
        hit ?: return 0
        val a = abs(hit)
        return when {
            a <= 60 -> 3
            a <= 120 -> 2
            a <= 200 -> 1
            else -> 0
        }
    }

    fun power(hit: Int?, extra: Int): Int = max(0, base(hit) - extra)

    /** 41칸 (hits, extras) — 서버로 보내는 값의 정본. */
    data class Resolved(val hits: List<Int?>, val extras: List<Int>)

    /** 누름 목록(판 시작 기준 ms) → 41칸 (hits, extras). */
    fun resolve(presses: List<Int>): Resolved {
        val hits = MutableList<Int?>(beats) { null }
        val counts = MutableList(beats) { 0 }
        for (p in presses) {
            val k = beatIndex(p) ?: continue
            val off = p - beatTimes[k]
            counts[k] += 1
            val current = hits[k]
            if (current == null || abs(off) < abs(current)) hits[k] = off
        }
        return Resolved(hits, counts.map { max(0, it - 1) })
    }

    enum class Result(val rawValue: String) { challengerWin("challenger_win"), opponentWin("opponent_win"), draw("draw"), none("none") }

    enum class Reason(val rawValue: String) { pull("pull"), time("time"), none("none") }

    // 세 판 두 판(대표 #d_6SQBVdnxN5ur "한 판 20초 그대로, 세 판 중 두 판 이기기" · #d_kH9fVK4xqz7l "비긴 판도 한 판으로 치고, 세 판 끝나 같으면 비김")

    /** 한 대결의 판 수 — 서버 `tug_rounds` · 맥 `TugRules.rounds` 와 같다. 먼저 두 판을 이기면 끝 · 세 판 뒤 이긴 판 수가 같으면 비김. */
    const val rounds: Int = 3
    /** 판 사이 쉼(ms) — 서버 `tug_round_break_ms` 와 같다(점수 · 3초 세기 포함). */
    const val roundBreakMs: Int = 4_000

    /** 세 판 승부 — 서버 `tug__rounds_judge` · 기준 `gen_judge.rounds_result`(rounds.tsv) · 맥 `TugRules.roundsResult` 와 같다. */
    fun roundsResult(results: List<Result>, rounds: Int = TugRules.rounds): Result {
        val need = rounds / 2 + 1
        val played = results.filter { it != Result.none }
        val c = played.count { it == Result.challengerWin }
        val o = played.count { it == Result.opponentWin }
        if (c >= need) return Result.challengerWin
        if (o >= need) return Result.opponentWin
        if (played.size >= rounds) return if (c > o) Result.challengerWin else if (o > c) Result.opponentWin else Result.draw
        return Result.none
    }

    /** [beat] = 결판 박자(pull) · 40(time) · −1(없음). [pos] = 그 시점 줄 자리(+ = 신청자 쪽). */
    data class Judgement(val result: Result, val reason: Reason, val beat: Int, val pos: Int)

    /** 판정 — 서버 `tug__judge` 와 같다. [final] 이 아니면 두 배열이 **둘 다 있는** 박자까지만 본다. */
    fun judge(challengerHits: List<Int?>, challengerExtras: List<Int>, opponentHits: List<Int?>, opponentExtras: List<Int>, final: Boolean): Judgement {
        val nc = min(challengerHits.size, challengerExtras.size)
        val no = min(opponentHits.size, opponentExtras.size)
        val upto = if (final) beats else minOf(nc, no, beats)
        var pos = 0
        for (k in 0 until upto) {
            val pc = if (k < nc) power(challengerHits[k], challengerExtras[k]) else 0
            val po = if (k < no) power(opponentHits[k], opponentExtras[k]) else 0
            pos += pc - po
            if (pos >= line) return Judgement(Result.challengerWin, Reason.pull, k, pos)
            if (pos <= -line) return Judgement(Result.opponentWin, Reason.pull, k, pos)
        }
        if (final || (nc >= beats && no >= beats)) {
            if (pos > 0) return Judgement(Result.challengerWin, Reason.time, beats - 1, pos)
            if (pos < 0) return Judgement(Result.opponentWin, Reason.time, beats - 1, pos)
            return Judgement(Result.draw, Reason.time, beats - 1, 0)
        }
        return Judgement(Result.none, Reason.none, -1, pos)
    }

    /** 화면용 줄 자리(내 쪽 +) — 끝나지 않은 박자도 아는 만큼 더한다(길이가 달라도 된다). 선 밖으로는 안 나간다. */
    fun displayPosition(myHits: List<Int?>, myExtras: List<Int>, opponentHits: List<Int?>, opponentExtras: List<Int>): Int {
        var pos = 0
        for (k in 0 until minOf(myHits.size, myExtras.size, beats)) pos += power(myHits[k], myExtras[k])
        for (k in 0 until minOf(opponentHits.size, opponentExtras.size, beats)) pos -= power(opponentHits[k], opponentExtras[k])
        return max(-line, min(line, pos))
    }

    /** 박자 하나의 이름표(화면 '영차!' 글자 · 색). */
    enum class Grade { great, good, ok, miss, slip }

    fun grade(hit: Int?, extra: Int): Grade {
        if (extra > 0 && base(hit) > 0) return Grade.slip
        return when (base(hit)) {
            3 -> Grade.great
            2 -> Grade.good
            1 -> Grade.ok
            else -> Grade.miss
        }
    }
}

/** 한 판 동안의 내 누름 장부(판 시작 기준 ms). 키 반복은 부르는 쪽이 거르고, 40ms 안 연타는 여기서 거른다. */
data class TugPressLog(val presses: List<Int> = emptyList()) {
    /** 한 번 누름 — 받았으면 새 장부, 아니면(범위 밖 · 너무 빠른 연타) null. */
    fun press(atMs: Int): TugPressLog? {
        if (TugRules.beatIndex(atMs) == null) return null
        val last = presses.lastOrNull()
        if (last != null && atMs - last < TugRules.debounceMs) return null
        return TugPressLog(presses + atMs)
    }

    /** 경계가 지난 박자까지의 (hits, extras) — 서버 보고 · 방송에 싣는 값(앞부분은 바뀌지 않는다). */
    fun closed(elapsedMs: Int): TugRules.Resolved {
        val n = TugRules.beatsClosed(elapsedMs)
        val all = TugRules.resolve(presses)
        return TugRules.Resolved(all.hits.take(n), all.extras.take(n))
    }

    /** 지금 박자까지(아직 열려 있는 박자 포함) — 화면이 내 힘을 곧바로 그리는 값. */
    fun open(elapsedMs: Int): TugRules.Resolved {
        val all = TugRules.resolve(presses)
        var n = TugRules.beatsClosed(elapsedMs)
        val last = presses.lastOrNull()
        if (n < TugRules.beats && last != null && TugRules.beatIndex(last) == n) n += 1
        return TugRules.Resolved(all.hits.take(n), all.extras.take(n))
    }
}
