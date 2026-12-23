// 원본: 아이폰 1.0.27(ios-1027-c 308f9931f) Sources/CheckCore/Group/FocusSchedule.swift — FocusScheduleRules · FocusScheduleText(세 기기 같은 글).
// 〔판 16 다음 · 미룬 A11 · 대표 #d_tovf0RgIypgx〕 정한 시간에 집중 모드를 저절로 켜기(손으로 켠 집중 모드와 같다 — 메시지 · 대결 신청까지 막힘).
// 서버가 매분 예약을 보고 `profiles.focus_mode` 를 켜고 끈다. 앱은 예약을 읽고(`my_focus_schedule`) 저장할 뿐(`set_focus_schedule`) —
// 켜고 끄는 길은 지금 그대로(`set_focus_mode`). 스위치가 꺼져 있으면 둘 다 `not_enabled` → 줄을 숨긴다.
package com.yehsung.aingcheck.core.stores.messages

import com.yehsung.aingcheck.core.rules.insights.KstCalendar
import com.yehsung.aingcheck.core.wire.models.FocusSchedule
import kotlin.time.Instant

/** 요일 비트 · 시각 규칙(순수). */
object FocusScheduleRules {
    /** 월 … 일(화면 차례 · 비트 차례). */
    val weekdays = listOf("월", "화", "수", "목", "금", "토", "일")
    const val EVERY_DAY = 127
    const val WEEKDAYS_ONLY = 31
    const val WEEKEND = 96

    /** 화면에 처음 놓는 값(예약이 없을 때) — 평일 22:00 ~ 7:00. */
    val suggested = FocusSchedule(startMin = 22 * 60, endMin = 7 * 60, days = WEEKDAYS_ONLY, enabled = true)

    fun bit(index: Int): Int = 1 shl index
    fun contains(days: Int, index: Int): Boolean = days and bit(index) != 0
    fun toggled(days: Int, index: Int): Int = (days xor bit(index)) and EVERY_DAY

    /** 끝 < 시작이면 자정을 넘는다('다음 날'). 같으면 서버가 막는다(`invalid`). */
    fun crossesMidnight(startMin: Int, endMin: Int): Boolean = endMin < startMin

    /** [저장]을 누를 수 있나 — 요일이 하나라도 · 시작 ≠ 끝 · 0~1439. */
    fun canSave(s: FocusSchedule): Boolean =
        s.days and EVERY_DAY != 0 && s.startMin != s.endMin && s.startMin in 0 until 1440 && s.endMin in 0 until 1440

    /** 'H:mm'(24시간 · 앞 0 없음). */
    fun clock(minute: Int): String {
        val m = ((minute % 1440) + 1440) % 1440
        return "${m / 60}:${(m % 60).toString().padStart(2, '0')}"
    }

    /** 한국 시각(초) → 그날 분(0~1439). */
    fun minuteOfDay(seconds: Double): Int {
        val t = KstCalendar.localDateTime(seconds)
        return t.hour * 60 + t.minute
    }

    /** 서버 `until`(ISO8601) → 초. 못 읽으면 null. */
    fun parseInstant(text: String?): Double? = text?.let { runCatching { Instant.parse(it) }.getOrNull() }?.let { it.epochSeconds.toDouble() }

    /** 설정 줄 값의 요일: 일곱 다 '매일' · 월~금 '평일' · 토 · 일 '주말' · 그 밖은 '월 · 수 · 금'. */
    fun daysLabel(days: Int): String {
        val masked = days and EVERY_DAY
        if (masked == EVERY_DAY) return "매일"
        if (masked == WEEKDAYS_ONLY) return "평일"
        if (masked == WEEKEND) return "주말"
        return weekdays.indices.filter { contains(masked, it) }.joinToString(" · ") { weekdays[it] }
    }
}

/** A11 글(세 기기 같은 글 — 아이폰 STRINGS-1027c A11 절). */
object FocusScheduleText {
    const val row = "시간 정해 두기"
    const val off = "꺼짐"
    const val description = "정한 시간이 되면 집중 모드가 저절로 켜지고, 끝나면 꺼져요. 한국 시각 기준이에요."
    const val start = "시작"
    const val end = "끝"
    const val nextDay = "다음 날"
    const val days = "요일"
    const val manualNote = "정한 시간 중에 손으로 끄면, 그 시간이 끝날 때까지 다시 켜지지 않아요."
    const val save = "저장"
    const val turnOff = "정한 시간 끄기"
    const val saveFailed = "저장하지 못했어요. 잠시 뒤 다시 해 주세요."
    const val invalid = "시작과 끝을 다르게 골라 주세요."
    const val noDays = "요일을 하나 이상 골라 주세요."

    /** 화면 읽기 '월요일'. */
    fun weekdaySpoken(index: Int): String = FocusScheduleRules.weekdays.getOrNull(index)?.let { "${it}요일" }.orEmpty()

    /** 설정 줄 오른쪽 값 '평일 22:00 ~ 7:00' · 예약 없음 · 꺼 둠이면 '꺼짐'. */
    fun summary(s: FocusSchedule?): String {
        if (s == null || !s.enabled || s.days and FocusScheduleRules.EVERY_DAY == 0) return off
        return "${FocusScheduleRules.daysLabel(s.days)} ${FocusScheduleRules.clock(s.startMin)} ~ ${FocusScheduleRules.clock(s.endMin)}"
    }

    /** 예약으로 켜져 있을 때 집중 모드 줄 설명 자리 '정한 시간이라 7:00까지 켜져 있어요'(한국 시각). */
    fun onBySchedule(untilSeconds: Double): String = "정한 시간이라 ${FocusScheduleRules.clock(FocusScheduleRules.minuteOfDay(untilSeconds))}까지 켜져 있어요"
}
