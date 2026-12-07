// 〔판 13 · A02〕 본인 루비 내역 — 화면 규칙(금액 글 · 덧붙임 · 날짜 머리 · 묶기). 맥 공용 코어(Sources/CheckCore/RubyLedger.swift)와 같은 값.
// 기준선은 늘 다르게(memory comparison-baseline-must-differ): 받음/씀 · 서울/UTC 날짜 · 아는/모르는 kind · 그릴 수 있는/없는 줄.
package com.yehsung.aingcheck.core.stores.me

import com.yehsung.aingcheck.core.wire.models.RubyLedgerItem
import kotlinx.datetime.TimeZone
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

class RubyLedgerRulesTest {
    private val anAt = "2026-12-05T15:20:00+00:00"

    private fun row(
        id: Long, kind: String? = null, delta: Long? = -1, day: String? = null, label: String? = "줄 $id",
        extra: JsonObject? = null, at: String? = anAt, after: Long? = null,
    ) = RubyLedgerItem(id = id, at = at, kstDay = day, delta = delta, balanceAfter = after, kind = kind, label = label, extra = extra)

    private fun extra(item: RubyLedgerItem) = RubyLedgerRules.extraText(item)

    @Test
    fun amountShowsTheSignWithATrueMinus() {
        assertEquals("+20", RubyLedgerRules.amountText(20))
        assertEquals("−4", RubyLedgerRules.amountText(-4), "빼기는 U+2212(하이픈이 아니다)")
        assertEquals("+0", RubyLedgerRules.amountText(0), "맥과 같게 0 도 받음 꼴")
        assertEquals("", RubyLedgerRules.amountText(null))
        assertTrue(RubyLedgerRules.isGain(20))
        assertTrue(RubyLedgerRules.isGain(0))
        assertFalse(RubyLedgerRules.isGain(-4))
        assertFalse(RubyLedgerRules.isGain(null))
    }

    @Test
    fun titleIsTheServerLabelAndRowsMissingTimeAmountOrLabelAreLeftOut() {
        assertEquals("울트라 사기", RubyLedgerRules.title(row(1, kind = "ultra", label = "울트라 사기")))
        // 이 빌드가 모르는 kind 도 서버 label 그대로(앱 판을 올리지 않아도 새 종류가 보인다).
        assertEquals("새해 선물", RubyLedgerRules.title(row(2, kind = "new_year_gift", label = "  새해 선물 ")))
        assertTrue(RubyLedgerRules.isDrawable(row(3)))
        assertFalse(RubyLedgerRules.isDrawable(row(4, label = " ")), "이름 없는 줄")
        assertFalse(RubyLedgerRules.isDrawable(row(5, label = null)))
        assertFalse(RubyLedgerRules.isDrawable(row(6, delta = null)), "금액 없는 줄")
        assertFalse(RubyLedgerRules.isDrawable(row(7, at = "어제")), "시각을 못 읽는 줄")
        assertFalse(RubyLedgerRules.isDrawable(row(8, at = null)))
    }

    @Test
    fun extraLineUsesOnlyKnownFieldsPerKind() {
        // 〔판 13 · #d_zSMByzrU7v4y〕 10-22 전 상금 줄은 서버가 fee 를 싣는다 — 그 칸은 읽지 않는다(맥 998c14ce 와 같은 글).
        assertEquals(
            "2등 · 판돈 5",
            extra(row(1, "duel_prize", extra = buildJsonObject { put("stake", 5); put("gross", 9); put("fee", 1); put("rank", 2) })),
        )
        assertEquals(
            extra(row(13, "duel_prize", extra = buildJsonObject { put("stake", 5); put("rank", 2) })),
            extra(row(14, "duel_prize", extra = buildJsonObject { put("stake", 5); put("fee", 1); put("rank", 2) })),
            "fee 가 있든 없든 같은 글",
        )
        assertEquals("판돈 5", extra(row(2, "duel_prize", extra = buildJsonObject { put("stake", 5); put("fee", 0) })))
        assertEquals("판돈 5", extra(row(3, "duel_stake", -5, extra = buildJsonObject { put("stake", 5) })))
        assertEquals("판돈 5", extra(row(4, "duel_refund", 5, extra = buildJsonObject { put("stake", 5) })))
        // 뽑기 · 캐릭터 사기는 맥처럼 label 만(캐릭터 이름을 덧붙이지 않는다).
        assertNull(extra(row(5, "gacha", extra = buildJsonObject { put("character", "robot"); put("duplicate", true) })))
        assertNull(extra(row(6, "shop_character", extra = buildJsonObject { put("character", "robot") })))
        assertEquals("12명에게", extra(row(7, "megaphone", extra = buildJsonObject { put("recipients", 12) })))
        assertNull(extra(row(8, "ultra", extra = buildJsonObject { put("count", 1) })), "한 개는 덧붙이지 않는다")
        assertEquals("3개", extra(row(9, "ultra", extra = buildJsonObject { put("count", 3) })))
        // 모르는 kind · extra 없음 · 글자로 온 수는 버린다.
        assertNull(extra(row(10, "mystery", extra = buildJsonObject { put("stake", 5) })))
        assertNull(extra(row(11, "duel_prize")))
        assertNull(extra(row(12, "megaphone", extra = buildJsonObject { put("recipients", "12") })))
    }

    @Test
    fun dayHeadersCountInSeoulDaysWithTheWeekday() {
        // 2026-12-05 15:30 UTC = 2026-12-06 00:30 서울. UTC 로 세면 12-05 가 '오늘'이 된다.
        val now = 1_796_484_600.0
        assertEquals("오늘", RubyLedgerRules.dayLabel("2026-12-06", now))
        assertEquals("어제", RubyLedgerRules.dayLabel("2026-12-05", now))
        assertEquals("12월 4일 금요일", RubyLedgerRules.dayLabel("2026-12-04", now))
        assertEquals("12월 1일 화요일", RubyLedgerRules.dayLabel("2026-12-01", now))
        assertEquals("2025년 12월 31일 수요일", RubyLedgerRules.dayLabel("2025-12-31", now), "지난해부터는 연도를 붙인다")
        assertEquals("어딘가", RubyLedgerRules.dayLabel("어딘가", now))
    }

    @Test
    fun timeBesideTheRowIsTheDeviceClock() {
        val item = row(1, at = "2026-12-06T01:54:42.123+00:00")
        assertEquals("10:54", RubyLedgerRules.timeText(item, TimeZone.of("Asia/Seoul")))
        assertEquals("01:54", RubyLedgerRules.timeText(item, TimeZone.UTC))
        assertEquals("", RubyLedgerRules.timeText(row(2, at = "어제"), TimeZone.UTC))
    }

    @Test
    fun sectionsKeepServerOrderGroupByDayAndSkipRepeatsAndBrokenRows() {
        val now = 1_796_484_600.0
        val items = listOf(
            row(30, day = "2026-12-06"), row(29, day = "2026-12-06"),
            // 날짜 없음 — 시각(2026-12-05 15:20 UTC = 12-06 서울)으로 서울 날짜를 만든다. UTC 로 만들면 '어제'로 간다.
            row(28, day = null),
            row(29, day = "2026-12-06"), // 같은 id 는 한 번만
            row(27, day = "2026-12-05"),
            row(25, day = "2026-12-05", label = null), // 그릴 수 없는 줄은 빠진다
            row(26, day = "2026-12-03"),
        )
        val s = RubyLedgerRules.sections(items, now)
        assertEquals(listOf("오늘", "어제", "12월 3일 목요일"), s.map { it.label })
        assertEquals(listOf(listOf(30L, 29L, 28L), listOf(27L), listOf(26L)), s.map { sec -> sec.items.map { it.id } })
        // 못 읽는 kst_day 도 시각에서 만든다.
        val odd = RubyLedgerRules.sections(listOf(row(5, day = "어딘가", at = "2026-12-04T02:00:00+00:00")), now)
        assertEquals(listOf("2026-12-04" to "12월 4일 금요일"), odd.map { it.key to it.label })
    }

    @Test
    fun talkBackReadsLikeTheMacThenTheTime() {
        val item = row(1, "ultra", -12, label = "울트라 사기", extra = buildJsonObject { put("count", 3) }, after = 125)
        assertEquals("울트라 사기, 3개, 12 루비 씀, 잔액 125, 10:54", RubyLedgerRules.accessibility(item, extra(item), "10:54"))
        val gain = row(2, "welcome", 20, label = "가입 선물")
        assertEquals("가입 선물, 20 루비 받음", RubyLedgerRules.accessibility(gain, null, ""))
    }
}
