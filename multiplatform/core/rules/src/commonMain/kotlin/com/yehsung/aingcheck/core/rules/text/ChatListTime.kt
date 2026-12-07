// 원본: 없음 — 〔판 14 · F16〕 세 기기 공용 대화 목록 시각(안드로이드가 정본을 먼저 세운다 · 대표 #d_xmRAvukTIJBd "오늘 시각은 13:58, 탈퇴한 사람은 '탈' 글자").
// 정답표: Tests/checkTests/Fixtures/chat-list-time/cases.tsv(18줄 — 맥 · 아이폰 CheckCore 도 같은 표를 읽어 시험한다).
package com.yehsung.aingcheck.core.rules.text

import kotlin.time.Instant
import kotlinx.datetime.DatePeriod
import kotlinx.datetime.LocalDate
import kotlinx.datetime.TimeZone
import kotlinx.datetime.minus
import kotlinx.datetime.toLocalDateTime

/**
 * 대화 목록 줄 오른쪽 위 시각 — 1:1 대화 목록 · 그룹 대화방 목록이 이것 하나만 부른다(말풍선 곁 시각 · 날짜 줄 · 'N분 전' 자리는 쓰지 않는다).
 *
 * - 달력은 **한국 시각** 으로 견준다(기기 시간대와 상관없다).
 * - 오늘 → `13:58`(24시간제 · 말풍선 곁 시각과 같은 꼴 [MessageThreadBuilder.clockText]). 글 날짜가 오늘보다 **뒤**여도(기기 시계가 느릴 때) 시각으로 쓴다.
 * - 하루 전 → `어제`(해가 바뀌어도 어제가 먼저).
 * - 같은 해 → `M월 d일`(앞 0 없음).
 * - 다른 해 → `yyyy. M. d.`(점 · 띄어쓰기 · 끝 점).
 */
object ChatListTime {
    val kst: TimeZone = TimeZone.of("Asia/Seoul")

    fun text(date: Double, now: Double, zone: TimeZone = kst): String {
        val day = localDate(date, zone)
        val today = localDate(now, zone)
        if (day >= today) return MessageThreadBuilder.clockText(date, zone)
        if (day == today.minus(DatePeriod(days = 1))) return "어제"
        val month = day.month.ordinal + 1
        if (day.year == today.year) return "${month}월 ${day.day}일"
        return "${day.year}. $month. ${day.day}."
    }

    private fun localDate(seconds: Double, zone: TimeZone): LocalDate {
        val whole = kotlin.math.floor(seconds)
        val nanos = ((seconds - whole) * 1e9).toLong().coerceIn(0, 999_999_999)
        return Instant.fromEpochSeconds(whole.toLong(), nanos).toLocalDateTime(zone).date
    }
}
