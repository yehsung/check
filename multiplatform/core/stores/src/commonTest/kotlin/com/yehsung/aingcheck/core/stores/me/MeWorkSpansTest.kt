// 원본: 아이폰 ios-1027-c 308f9931f Tests/CheckMobileKitTests/V1027GrassSpansTests.swift(1.0.27 · B47) — 같은 셈.
// 글은 맥 bc3bba523 V0409WorkDaySegmentsTests 와 같다(WorkDaySegmentText 정본 · 12-18 세 기기 맞추기).
// 〔판 16 다음 · 미룬 B47〕 잔디 자세히 날짜 칸 펼침의 근무 구간: 날마다 나누기 · 자정 넘김 · 진행 중 · 까닭 글 · 펼침 규칙 · 칸 없는 서버.
package com.yehsung.aingcheck.core.stores.me

import com.yehsung.aingcheck.core.rules.insights.KstCalendar
import com.yehsung.aingcheck.core.wire.models.WorkSessionRow
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class MeWorkSpansTest {
    private fun row(start: String, end: String?, reason: String? = null) = WorkSessionRow(userId = "u", startedAt = start, endedAt = end, autoClosedReason = reason)

    private val day16 = KstCalendar.date(2026, 9, 16)!!
    private val day17 = KstCalendar.date(2026, 9, 17)!!

    // 없으면: 구간이 엉뚱한 날에 서거나 · 자정을 넘긴 구간이 한 날에만 서거나 · 끝나지 않은 행 · 길이 0 행이 줄로 선다 · 지금 근무가 안 보인다
    //   · 맥과 다른 꼴('~' · 앞 0 없음 · 전날/다음 날 없음)로 선다.
    @Test
    fun spansSplitByKstDayAndReadLikeTheMac() {
        val rows = listOf(
            row("2026-09-16T05:05:00Z", "2026-09-16T06:00:00Z", "away"),
            row("2026-09-16T01:00:00Z", "2026-09-16T04:00:00Z"),
            row("2026-09-16T14:30:00Z", "2026-09-16T16:00:00Z", "sleep"), // KST 23:30 ~ 다음 날 01:00
            row("2026-09-17T00:05:00Z", "2026-09-17T00:40:00Z"), // KST 09:05 ~ 09:40
            row("2026-09-16T08:00:00Z", null), // 끝나지 않은 행
            row("2026-09-16T09:00:00Z", "2026-09-16T09:00:00Z"), // 길이 0
        )
        val ongoing = KstCalendar.date(2026, 9, 17, 13)!! + 40 * 60.0 // 13:40 KST
        val now = KstCalendar.date(2026, 9, 17, 14)!! + 5 * 60.0
        val byDay = MeWorkSpans.byDay(rows, ongoing, now)
        assertEquals(setOf(day16, day17), byDay.keys)
        assertEquals(
            listOf("10:00 – 13:00", "14:05 – 15:00", "23:30 – 다음 날 01:00"),
            byDay.getValue(day16).map { MeWorkSpanText.range(it, day16) },
            "시작 순 · 두 자리 · en dash · 자정 넘김은 시작 날에 '다음 날'",
        )
        assertEquals(
            listOf("전날 23:30 – 01:00", "09:05 – 09:40", "13:40 – 지금"),
            byDay.getValue(day17).map { MeWorkSpanText.range(it, day17) },
            "자정 넘김은 다음 날에도 '전날' · 진행 중은 '지금'",
        )
        assertEquals(listOf(null, "자리 비움으로 자동 종료", "잠자기로 자동 종료"), byDay.getValue(day16).map { MeWorkSpanText.reason(it.autoClosedReason) })
        assertEquals("13:40부터 지금까지", MeWorkSpanText.spoken(byDay.getValue(day17).last(), day17))
        assertEquals("전날 23:30부터 01:00까지", MeWorkSpanText.spoken(byDay.getValue(day17).first(), day17))
        assertEquals("23:30부터 다음 날 01:00까지", MeWorkSpanText.spoken(byDay.getValue(day16).last(), day16))
        // 끝이 정확히 자정이면 다음 날에는 넣지 않고 '다음 날'도 붙이지 않는다(맥 end > nextDay).
        val atMidnight = MeWorkSpans.byDay(listOf(row("2026-09-16T14:00:00Z", "2026-09-16T15:00:00Z")), null, now)
        assertEquals(setOf(day16), atMidnight.keys)
        assertEquals("23:00 – 00:00", MeWorkSpanText.range(atMidnight.getValue(day16).single(), day16))
        // 전날 시작해 아직 하는 근무.
        val overnightNow = MeWorkSpans.byDay(emptyList(), KstCalendar.date(2026, 9, 16, 22)!! + 10 * 60.0, now)
        assertEquals("전날 22:10 – 지금", MeWorkSpanText.range(overnightNow.getValue(day17).single(), day17))
        assertEquals("22:10 – 지금", MeWorkSpanText.range(overnightNow.getValue(day16).single(), day16))
    }

    // 없으면: 맥과 다른 까닭 글이 서거나 · 모르는 낱말에 '저절로 끝남' 같은 맥에 없는 글이 붙거나 · 손으로 끝낸 구간에 빈 까닭이 붙는다.
    @Test
    fun reasonWordsMatchTheMac() {
        assertEquals("자리 비움으로 자동 종료", MeWorkSpanText.reason("away"))
        assertEquals("잠자기로 자동 종료", MeWorkSpanText.reason("sleep"))
        assertEquals("장시간 미확인으로 자동 종료", MeWorkSpanText.reason("long_session"))
        assertEquals("연결이 끊겨 자동 종료", MeWorkSpanText.reason("abandoned"))
        assertNull(MeWorkSpanText.reason("phone_no_reply"), "근무 기록 칸에 없는 낱말(서버 CHECK 는 넷) — 까닭 없음")
        assertNull(MeWorkSpanText.reason("server_cleanup"), "모르는 낱말 — 까닭 없음")
        assertNull(MeWorkSpanText.reason(null))
        assertNull(MeWorkSpanText.reason("  "))
    }

    // 없으면: 구간이 많은 날 값 막대가 끝없이 길어지거나 · 맥과 다른 수에서 접히거나 · '외 N개'의 N 이 틀린다.
    @Test
    fun moreThanSixSpansFoldIntoFiveLinesAndARemainder() {
        fun spans(n: Int) = List(n) { MeWorkSpan(day16 + 3_600.0 * (it + 1), day16 + 3_600.0 * (it + 1) + 600, null) }
        val (six, sixFolded) = MeWorkSpanText.shown(spans(6))
        assertEquals(6, six.size, "여섯은 다 보인다")
        assertEquals(0, sixFolded)
        val (nine, nineFolded) = MeWorkSpanText.shown(spans(9))
        assertEquals(5, nine.size, "넘치면 다섯 줄")
        assertEquals(4, nineFolded)
        assertEquals("외 4개", MeWorkSpanText.overflow(nineFolded))
        assertEquals(spans(9).take(5), nine, "앞(이른 시각) 다섯")
    }

    // 없으면: 같은 칸을 다시 눌러도 안 접히거나 · 다른 칸을 누르면 접히거나 · 근무 없는 날을 눌러 두면 ‹ › 로 옮긴 날이 저절로 펼쳐진다.
    @Test
    fun tappingTheSameCellToggles() {
        assertTrue(MeGrassSpanToggle.expanded(1, null, expanded = false), "처음 누름 = 펼침")
        assertTrue(MeGrassSpanToggle.expanded(2, 1, expanded = false), "다른 칸 = 펼침")
        assertTrue(MeGrassSpanToggle.expanded(2, 1, expanded = true), "다른 칸 = 펼친 채")
        assertFalse(MeGrassSpanToggle.expanded(1, 1, expanded = true), "같은 칸 = 접기")
        assertTrue(MeGrassSpanToggle.expanded(1, 1, expanded = false), "같은 칸 = 다시 펼치기")
        assertFalse(MeGrassSpanToggle.expanded(2, 1, expanded = true, hasSpans = false), "근무 없는 날 = 접힌 채")
        assertFalse(MeGrassSpanToggle.expanded(1, 1, expanded = false, hasSpans = false), "근무 없는 날은 다시 눌러도 접힌 채")
    }

    // 없으면: 까닭 칸을 묻지 않거나 · 칸이 없는 옛 서버(42703)에서 기록이 통째로 '불러오지 못함'이 된다.
    @Test
    fun recordsAskForTheReasonAndFallBackWithoutItOnAnOldServer() = runTest {
        for (oldServer in listOf(false, true)) {
            val selects = mutableListOf<String>()
            val h = MeHarness(this) { r ->
                when {
                    r.method == "GET" && r.path == "/rest/v1/work_sessions" -> {
                        val select = r.queryValue("select").orEmpty()
                        selects += select
                        if (oldServer && select.contains("auto_closed_reason")) {
                            MeReply.Json("""{"code":"42703","details":null,"hint":null,"message":"column work_sessions.auto_closed_reason does not exist"}""", status = 400)
                        } else {
                            val reason = if (select.contains("auto_closed_reason")) ""","auto_closed_reason":"away"""" else ""
                            MeReply.Json("""[{"id":"s1","user_id":"user-1","started_at":"2026-09-16T01:00:00Z","ended_at":"2026-09-16T04:00:00Z","duration_seconds":10800$reason}]""")
                        }
                    }
                    r.method == "GET" && r.path == "/rest/v1/profiles" -> MeReply.Json("[]")
                    else -> null
                }
            }
            h.signIn()
            h.store.launch { h.store.loadRecords() }
            advanceUntilIdle()
            assertTrue(selects.first().endsWith(",auto_closed_reason"), "같은 GET 에 까닭 칸 — $oldServer")
            assertEquals(if (oldServer) 2 else 1, selects.size, "옛 서버만 칸 없이 한 번 더")
            assertTrue(h.store.recordsState.hasLoaded && !h.store.recordsState.hasFailed, "기록은 선다 — $oldServer")
            val span = h.store.workSpansByDay.getValue(day16).single()
            assertEquals("10:00 – 13:00", MeWorkSpanText.range(span, day16))
            assertEquals(if (oldServer) null else "away", span.autoClosedReason)
        }
    }
}
