// 원본: 아이폰 ios-1027-c 308f9931f Sources/CheckMobileKit/Me/MeWorkSpans.swift(1.0.27 · B47) — 셈.
// 글: 맥 bc3bba523 CheckCore WorkDaySegmentText 가 정본(12-18 인계 b47-1218/HANDOFF-B47-phones.md · 세 기기 같은 글).
// 〔판 16 다음 · 미룬 B47 · 대표 #d_Iw2EJUy9QWzH〕 잔디 자세히 — 날짜 칸을 누르면 값 막대가 한 단계 펼쳐져 그날 근무 구간이 선다.
//
// 한 줄 = `09:12 – 12:40`(KST 24시간 · 두 자리 · en dash 앞뒤 빈칸) · 지금 근무 중이면 `09:05 – 지금`.
// 자정을 넘긴 구간은 걸친 날마다 원래 시각 그대로 서고, 시작 날 칸은 `22:10 – 다음 날 01:20`, 다음 날 칸은 `전날 22:10 – 01:20`.
// 저절로 끝난 구간만 같은 줄 뒤에 까닭 한 마디(네 낱말 · 모르는 낱말·손으로 끝낸 구간은 까닭 없음). 어느 기기였는지는 보이지 않는다(대표 답).
// 여섯 줄을 넘으면 다섯 줄 + `외 N개`.
package com.yehsung.aingcheck.core.stores.me

import com.yehsung.aingcheck.core.rules.insights.KstCalendar
import com.yehsung.aingcheck.core.rules.insights.WorkInsightsDate
import com.yehsung.aingcheck.core.wire.models.WorkSessionRow

/** 근무 구간 하나(초). [end] 가 null 이면 지금 근무 중. [autoClosedReason] 은 서버 낱말 그대로(손으로 끝냈으면 null). */
data class MeWorkSpan(val start: Double, val end: Double?, val autoClosedReason: String?)

object MeWorkSpans {
    /**
     * 세션 행 + 진행 중 세션 시작 → KST 날(그날 0시 초)마다 구간(시작 순). 끝나지 않은 행 · 읽지 못한 행 · 길이 0 이하는 버린다
     * (잔디 합계와 같은 행만 — WorkInsightsDate.parseSessions 와 같은 거름).
     */
    fun byDay(rows: List<WorkSessionRow>, ongoingStart: Double?, now: Double): Map<Double, List<MeWorkSpan>> {
        val spans = ArrayList<MeWorkSpan>(rows.size + 1)
        for (row in rows) {
            val endedText = row.endedAt ?: continue
            val start = WorkInsightsDate.parse(row.startedAt) ?: continue
            val end = WorkInsightsDate.parse(endedText) ?: continue
            if (!(end > start)) continue
            val reason = row.autoClosedReason?.trim()?.takeIf { it.isNotEmpty() }
            spans += MeWorkSpan(start, end, reason)
        }
        if (ongoingStart != null && ongoingStart < now) spans += MeWorkSpan(ongoingStart, null, null)
        val result = HashMap<Double, MutableList<MeWorkSpan>>()
        for (span in spans) {
            val last = span.end ?: now
            var day = KstCalendar.dayStart(span.start)
            // 걸친 날마다(끝이 정확히 자정이면 다음 날에는 넣지 않는다). 이상한 행이 끝없이 돌지 않게 400일에서 멈춘다.
            var guard = 0
            while (day < last && guard < 400) {
                result.getOrPut(day) { mutableListOf() } += span
                val next = KstCalendar.addDays(day, 1)
                if (!(next > day)) break
                day = next
                guard++
            }
        }
        return result.mapValues { (_, list) ->
            list.sortedWith(compareBy<MeWorkSpan> { it.start }.thenBy { it.end ?: Double.MAX_VALUE })
        }
    }
}

/** 〔B47〕 구간 글 — 맥 WorkDaySegmentText 와 같은 글자(세 기기 같게). */
object MeWorkSpanText {
    const val now = "지금"
    const val previousDay = "전날 "
    const val nextDay = "다음 날 "

    /** 한 칸에 펼치는 줄의 상한. 넘치면 마지막 줄을 '외 N개'로 접는다(맥 maxLines). */
    const val maxLines = 6

    /** '09:12 – 12:40' · 자정을 넘기면 '전날 22:10 – 01:20' / '22:10 – 다음 날 01:20' · 진행 중이면 '09:05 – 지금'. [dayStart] = 그 칸 날의 KST 0시(초). */
    fun range(span: MeWorkSpan, dayStart: Double): String = "${startText(span, dayStart)} – ${endText(span, dayStart)}"

    /** 화면 읽기 '09:12부터 12:40까지' · '전날 22:10부터 01:20까지' · '09:05부터 지금까지'(줄표를 읽지 않게). */
    fun spoken(span: MeWorkSpan, dayStart: Double): String = "${startText(span, dayStart)}부터 ${endText(span, dayStart)}까지"

    /** 저절로 끝난 까닭 한 마디(서버 어휘 넷 · 맥과 같은 낱말). 손으로 끝냈거나(null · 빈 낱말) 모르는 낱말이면 null. */
    fun reason(raw: String?): String? = when (raw?.trim()?.lowercase()) {
        "away" -> "자리 비움으로 자동 종료"
        "sleep" -> "잠자기로 자동 종료"
        "long_session" -> "장시간 미확인으로 자동 종료"
        "abandoned" -> "연결이 끊겨 자동 종료"
        else -> null
    }

    /** 넘친 구간을 접는 마지막 줄. */
    fun overflow(count: Int): String = "외 ${count}개"

    /** 줄로 보일 구간과 접힌 수. 여섯 이하면 다 · 넘치면 앞 다섯 + 나머지 수(맥 workDayDetailLines 와 같은 셈). */
    fun shown(spans: List<MeWorkSpan>): Pair<List<MeWorkSpan>, Int> =
        if (spans.size > maxLines) spans.take(maxLines - 1) to (spans.size - (maxLines - 1)) else spans to 0

    private fun startText(span: MeWorkSpan, dayStart: Double): String = (if (span.start < dayStart) previousDay else "") + clock(span.start)

    private fun endText(span: MeWorkSpan, dayStart: Double): String {
        val end = span.end ?: return now
        return (if (end > KstCalendar.addDays(dayStart, 1)) nextDay else "") + clock(end)
    }

    /** KST 두 자리 '09:05'(맥 %02d:%02d — 초는 버린다). */
    private fun clock(seconds: Double): String {
        val t = KstCalendar.localDateTime(seconds)
        return "${t.hour.toString().padStart(2, '0')}:${t.minute.toString().padStart(2, '0')}"
    }
}

/**
 * 〔B47〕 날짜 칸 누름 → 펼침(맥 nextPinned 와 같은 규칙). 근무 없는 날을 누르면 접힌 채([hasSpans] false) ·
 * 다른 칸(또는 처음)이면 펼치고, 이미 고른 칸을 다시 누르면 뒤집는다. ‹ › 와 들어올 때의 자동 선택은 이 규칙을 지나지 않는다.
 */
object MeGrassSpanToggle {
    fun <C> expanded(afterTapping: C, selection: C?, expanded: Boolean, hasSpans: Boolean = true): Boolean = when {
        !hasSpans -> false
        afterTapping == selection -> !expanded
        else -> true
    }
}
