// 〔판 13 · A02〕 본인 루비 내역 — 화면 규칙. 계약 .claude/feature-survey-1206/server/A02-ruby-ledger-page-contract.md
// 문구 · 줄 규칙은 맥 공용 코어(Sources/CheckCore/RubyLedger.swift — 가지 feat/mac-044-1206, 아이폰이 그대로 가져간다)와 같게 맞춘다
// (인계 .claude/mac-044/ruby-ledger-core-handoff.md). 안드로이드만 다른 것: 끝까지 내리면 저절로 다음 쪽(맥은 [이전 내역 더 보기]) ·
// 다음 쪽 실패 줄 옆에 [다시 시도] 단추가 따로 있다 · 읽는 말 끝에 시각.
package com.yehsung.aingcheck.core.stores.me

import com.yehsung.aingcheck.core.rules.text.MessageThreadBuilder
import com.yehsung.aingcheck.core.wire.SwiftISO8601
import com.yehsung.aingcheck.core.wire.models.RubyLedgerItem
import kotlinx.datetime.DatePeriod
import kotlinx.datetime.DayOfWeek
import kotlinx.datetime.LocalDate
import kotlinx.datetime.TimeZone
import kotlinx.datetime.minus
import kotlinx.datetime.toLocalDateTime
import kotlin.time.Instant
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.longOrNull

object RubyLedgerText {
    const val title = "루비 내역"
    const val entry = "루비 내역"
    /** 상점 막대 루비 칩의 누름 뜻(TalkBack). */
    const val open = "루비 내역 보기"
    const val balanceCaption = "지금 가진 루비"
    const val loading = "불러오는 중이에요"
    const val loadingMore = "이전 내역 불러오는 중이에요"
    const val empty = "아직 루비가 들어오거나 나간 적이 없어요"
    const val unavailable = "지금은 루비 내역을 볼 수 없어요"
    const val failed = "루비 내역을 불러오지 못했어요"
    /** 다음 쪽 실패 — 옆에 [다시 시도] 단추가 있어 '다시 눌러 주세요'는 붙이지 않는다. */
    const val moreFailed = "더 불러오지 못했어요"
    const val end = "처음 내역까지 다 봤어요"
    /** 줄 오른쪽 아래 — 이 줄 뒤 잔액. */
    fun balanceAfter(value: Long): String = "잔액 $value"
}

/** 날짜 한 묶음(서울 날짜 — 서버 `kst_day`, 없거나 못 읽으면 시각에서 만든다). */
data class RubyLedgerSection(val key: String, val label: String, val items: List<RubyLedgerItem>)

object RubyLedgerRules {
    private val seoul = TimeZone.of("Asia/Seoul")
    private val weekdays = mapOf(
        DayOfWeek.MONDAY to "월요일", DayOfWeek.TUESDAY to "화요일", DayOfWeek.WEDNESDAY to "수요일", DayOfWeek.THURSDAY to "목요일",
        DayOfWeek.FRIDAY to "금요일", DayOfWeek.SATURDAY to "토요일", DayOfWeek.SUNDAY to "일요일",
    )

    /** 그릴 수 있는 줄인가 — 맥 코어와 같게 시각(읽히는 것) · 금액 · 이름(label)이 다 있어야 한다. 아니면 그 줄만 뺀다(다음 쪽 커서는 서버 값이라 괜찮다). */
    fun isDrawable(item: RubyLedgerItem): Boolean =
        item.delta != null && !item.label.isNullOrBlank() && item.at?.let(SwiftISO8601::parse) != null

    /** 받음 '+20'(0 도 '+0') · 씀 '−4'(U+2212 — 하이픈이 아니다). 모르면 빈 글. */
    fun amountText(delta: Long?): String = when {
        delta == null -> ""
        delta >= 0 -> "+$delta"
        else -> "−${-delta}"
    }

    /** 받음(초록)인가 — 맥과 같게 0 도 받음 쪽. */
    fun isGain(delta: Long?): Boolean = delta != null && delta >= 0

    /** 줄 제목 — 서버 label 그대로(모르는 kind 도 이것만 그리면 된다). label 없는 줄은 [isDrawable] 에서 빠진다. */
    fun title(item: RubyLedgerItem): String = item.label?.trim().orEmpty()

    /**
     * 덧붙임 한 줄(없으면 null) — 계약 표의 kind 만, extra 의 아는 칸만(맥 코어 RubyLedgerDetail 과 같다):
     *  · duel_prize: 'N등 · 판돈 S'(있는 것만 · 0 은 뺌 — 〔판 13 · #d_zSMByzrU7v4y〕 `fee` 는 읽지 않는다: 앱 어디에도 그 글자를 두지 않는다 · 맥 998c14ce)
     *  · duel_stake · duel_refund: '판돈 S'
     *  · megaphone: 'N명에게'  · ultra: 'N개'(2 이상)  · 그 밖(미니게임 상금은 label 이 이미 'N등 상금')은 없음.
     * 숫자는 숫자로 온 것만 — 글자로 온 숫자는 버린다.
     */
    fun extraText(item: RubyLedgerItem): String? {
        val extra = item.extra ?: return null
        fun long(key: String): Long? = (extra[key] as? JsonPrimitive)?.takeIf { !it.isString }?.longOrNull
        val parts = mutableListOf<String>()
        when (item.kind) {
            "duel_prize" -> {
                long("rank")?.takeIf { it > 0 }?.let { parts += "${it}등" }
                long("stake")?.takeIf { it > 0 }?.let { parts += "판돈 $it" }
            }
            "duel_stake", "duel_refund" -> long("stake")?.takeIf { it > 0 }?.let { parts += "판돈 $it" }
            "megaphone" -> long("recipients")?.takeIf { it > 0 }?.let { parts += "${it}명에게" }
            "ultra" -> long("count")?.takeIf { it > 1 }?.let { parts += "${it}개" }
        }
        return parts.takeIf { it.isNotEmpty() }?.joinToString(" · ")
    }

    /** 줄 옆 시각('14:05' — 말풍선과 같은 24시간제, 기기 시간대). 못 읽으면 빈 글. */
    fun timeText(item: RubyLedgerItem, zone: TimeZone): String {
        val date = item.at?.let(SwiftISO8601::parse) ?: return ""
        return MessageThreadBuilder.clockText(date.timeIntervalSince1970, zone)
    }

    /** 묶음 열쇠: 서버 kst_day 가 날짜로 읽히면 그것, 아니면 시각을 서울 날짜로. 둘 다 못 읽으면 null. */
    fun dayKey(item: RubyLedgerItem): String? {
        item.kstDay?.let { day -> runCatching { LocalDate.parse(day) }.getOrNull()?.let { return it.toString() } }
        val date = item.at?.let(SwiftISO8601::parse) ?: return null
        return Instant.fromEpochSeconds(date.timeIntervalSince1970.toLong()).toLocalDateTime(seoul).date.toString()
    }

    /** 날짜 머리(서울 날짜 기준): '오늘' · '어제' · '12월 1일 화요일' · 올해가 아니면 '2025년 12월 31일 수요일'. 못 읽으면 글자 그대로. */
    fun dayLabel(kstDay: String, nowEpochSeconds: Double): String {
        val day = runCatching { LocalDate.parse(kstDay) }.getOrNull() ?: return kstDay
        val today = Instant.fromEpochSeconds(nowEpochSeconds.toLong()).toLocalDateTime(seoul).date
        if (day == today) return "오늘"
        if (day == today.minus(DatePeriod(days = 1))) return "어제"
        val md = "${day.month.ordinal + 1}월 ${day.day}일 ${weekdays.getValue(day.dayOfWeek)}"
        return if (day.year == today.year) md else "${day.year}년 $md"
    }

    /** 서버 순서(최신부터) 그대로 날짜별로 묶는다. 그릴 수 없는 줄은 빼고, 같은 id 는 한 번만. */
    fun sections(items: List<RubyLedgerItem>, nowEpochSeconds: Double): List<RubyLedgerSection> {
        val out = mutableListOf<RubyLedgerSection>()
        val seen = HashSet<Long>()
        for (item in items) {
            if (!isDrawable(item) || !seen.add(item.id)) continue
            val day = dayKey(item) ?: continue
            val last = out.lastOrNull()
            if (last != null && last.key == day) out[out.lastIndex] = last.copy(items = last.items + item)
            else out += RubyLedgerSection(day, dayLabel(day, nowEpochSeconds), listOf(item))
        }
        return out
    }

    /** 읽는 말 — 맥과 같은 '울트라 사기, 3개, 12 루비 씀, 잔액 125' 뒤에 시각('10:54')을 붙인다. */
    fun accessibility(item: RubyLedgerItem, extra: String?, time: String): String {
        val parts = mutableListOf(title(item))
        extra?.let { parts += it }
        item.delta?.let { d -> parts += if (d >= 0) "$d 루비 받음" else "${-d} 루비 씀" }
        item.balanceAfter?.let { parts += RubyLedgerText.balanceAfter(it) }
        if (time.isNotEmpty()) parts += time
        return parts.joinToString(", ")
    }
}
