// 원본: 없음 — 대표 12-11 "이거 게임 빨리 내려 일단. 다시 개선해서 내야하니까." (총괄 #iamceo_Py7110vHpr0aQ4J4p4ueQQ · 대표 글 #C7EE8345)
//
// 내린 게임 목록 — **한 곳**. 여기 든 게임은 안드로이드(와 같은 코드를 쓰는 Windows) 앱 어디에도 보이지 않는다:
//   게임 고르기 칸 · '새 게임' 딱지 · 1:1 신청 · 받은 신청 · 방 · 관전(스토어를 만들지 않는다 — AndroidAppConfig 의 떼어 내기 깃발) ·
//   일일 미션 줄 · 그룹 게임 잠그기 목록 · '이 게임을 막아 둔 그룹' 한 줄 · 읽기만 보는 사람의 막힘 요약.
// 게임 코드 · 서버 · 저장 값은 그대로 둔다(지우지 않는다). 다시 열 때는 이 목록에서 그 키를 빼면 된다(대표 결재 뒤).
// 아이폰과 맞춘 숨김 자리 목록: .claude/mobile-design-1207/handoff/android-yut-tug-hidden-1211.md
package com.yehsung.aingcheck.core.rules.groupgames

object GamesTakedown {
    /** 내린 게임 키(그룹 게임 잠그기 키 · 미션 game 값과 같은 글자). 비우면 모두 다시 열린다. */
    val hidden: Set<String> = setOf(GameBlockKeys.yut, GameBlockKeys.tug)

    /** 이 게임(키 · 판 이름 · 미션 이름 — `daily_` · `_duel` 을 떼고 본다)을 숨기는가. */
    fun hides(game: String): Boolean = GameBlockKeys.keyOf(game) in hidden

    /** 그룹 게임 잠그기 목록 · 이름 요약에 보일 게임(§2 차례 그대로 · 내린 게임 뺌). */
    val shownBlockKeys: List<Pair<String, String>> get() = GameBlockKeys.ordered.filterNot { hides(it.first) }
}
