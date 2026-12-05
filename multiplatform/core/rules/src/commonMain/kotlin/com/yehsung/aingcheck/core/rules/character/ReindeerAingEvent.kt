// 원본: Sources/CheckCore/CharacterKit/ReindeerAing.swift:794-815(ReindeerAingEvent — 글자 · 키 · 기간) @ b72e9bc0 (맥 0.4.0)
package com.yehsung.aingcheck.core.rules.character

import com.yehsung.aingcheck.core.wire.SwiftDate

/**
 * 순록 아잉이의 얻는 길 — 크리스마스 근무 미션(대표 #d_NIXcpCrxw7xF "근무 미션 · 12-14~25 · 맥 먼저"). 목표 · 진행 · 제목은 서버 응답
 * (`event_missions`)이 말하고, 여기는 잠긴 칸 글자 · 받기 키 · 기간 경계만 둔다(맥과 한 글자도 다르지 않다).
 */
object ReindeerAingEvent {
    /** 서버 이벤트 미션 키. */
    const val missionKey = "xmas2026_work20"
    /** 상점 · 고르기 잠긴 칸의 아래 줄(자물쇠 옆). */
    const val lockedCaption = "크리스마스 이벤트"
    /** 기간 중(2026-12-14 ~ 12-25 KST) 잠긴 칸을 눌렀을 때 · 말풍선 — 얻는 길. */
    const val lockedHintDuring = "12/14~12/25 근무 20시간이면 받아요"
    /** 기간이 끝난 뒤(2026-12-26 00:00 KST ~) — 이제 얻는 길이 없다. 무엇의 보상이었는지만 말한다. */
    const val lockedHintAfter = "2026 크리스마스 이벤트 보상이에요"

    /** 기간 시작 2026-12-14 00:00 KST(포함) — 서버 정의표 `starts_at` 과 같은 순간. */
    val startsAt: SwiftDate = SwiftDate.fromEpochMillis(1_797_174_000_000L)
    /** 기간 끝 2026-12-26 00:00 KST(제외) — 서버 `ends_at`. 이 순간부터 잠긴 칸 글자가 '보상이에요'로 바뀐다. */
    val endsAt: SwiftDate = SwiftDate.fromEpochMillis(1_798_210_800_000L)
    /** 받기 마감 2027-01-01 00:00 KST(제외) — 서버 `claim_until`(그 뒤엔 미션 줄이 사라진다). */
    val claimUntil: SwiftDate = SwiftDate.fromEpochMillis(1_798_729_200_000L)

    /** 잠긴 칸의 얻는 길 — 날짜로 고른다(기간 끝 전 = 기간 중 글자). 서버 행이 12-14 아침에 생기므로 그 전에는 칸 자체가 없다. */
    fun lockedHint(now: SwiftDate): String = if (now < endsAt) lockedHintDuring else lockedHintAfter
}
