// 원본: 없음 — 〔판 16〕 눈사람 아잉이 잠긴 칸(대표 #d_r0BGZibHjzXD "일단 출시해놓고. 흭득조건은 1월 공개 예정으로 해놓자").
// 인계: .claude/reward-plan-1218/HANDOFF-snowman-showcase-1218.md '세 기기' 3번 — 아이폰 · 맥과 한 글자도 다르지 않게.
package com.yehsung.aingcheck.core.rules.character

import com.yehsung.aingcheck.core.rules.achievements.EventMission

/**
 * 눈사람 아잉이의 잠긴 칸 글자. 얻는 방법 · 기간은 아직 정하지 않았다 — 날짜를 앱에 박지 않는다.
 * 1월 행사가 근무 미션으로 정해져 `event_missions` 에 `character_id = aing_snowman` 줄이 오면, 앱 업데이트 없이 그 줄의 글자로 바뀐다
 * (아래 줄 '겨울 이벤트' · 안내 = 그 줄의 부제, 부제가 비면 제목).
 */
object SnowmanAingShowcase {
    /** 상점 · 고르기 잠긴 칸의 아래 줄(자물쇠 옆). */
    const val lockedCaption = "1월 공개 예정"
    /** 잠긴 칸을 눌렀을 때 · 말풍선 · 읽기 이름 — 얻는 길. */
    const val lockedHint = "얻는 방법은 1월에 공개돼요"
    /** 행사 줄이 왔을 때의 아래 줄. */
    const val eventCaption = "겨울 이벤트"

    /** 아래 줄 — [event] = 눈사람을 주는 이벤트 미션 줄(없으면 null). */
    fun caption(event: EventMission?): String = if (event != null) eventCaption else lockedCaption

    /** 얻는 길 — 행사 줄의 부제(비면 제목), 줄이 없으면 [lockedHint]. */
    fun hint(event: EventMission?): String =
        event?.let { e -> e.subtitle.ifEmpty { e.title } } ?: lockedHint
}
