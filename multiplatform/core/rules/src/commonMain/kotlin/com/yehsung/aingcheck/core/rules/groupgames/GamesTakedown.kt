// 원본: 없음 — 대표 12-11 "이거 게임 빨리 내려 일단. 다시 개선해서 내야하니까." (총괄 #iamceo_Py7110vHpr0aQ4J4p4ueQQ · 대표 글 #C7EE8345)
//
// 내린 게임 목록 — **한 곳**. 여기 든 게임은 안드로이드(와 같은 코드를 쓰는 Windows) 앱 어디에도 보이지 않는다:
//   게임 고르기 칸 · '새 게임' 딱지 · 1:1 신청 · 받은 신청 · 방 · 관전(스토어를 만들지 않는다 — AndroidAppConfig 의 떼어 내기 깃발) ·
//   일일 미션 줄 · 그룹 게임 잠그기 목록 · '이 게임을 막아 둔 그룹' 한 줄 · 읽기만 보는 사람의 막힘 요약.
// 게임 코드 · 서버 · 저장 값은 그대로 둔다(지우지 않는다). 다시 열 때는 이 목록에서 그 키를 빼면 된다(대표 결재 뒤).
// 아이폰과 맞춘 숨김 자리 목록: .claude/mobile-design-1207/handoff/android-yut-tug-hidden-1211.md
//
// 〔12-12 새 게임 셋 내림〕 대표 #d_gyqkKyZxfxXW "새 게임 셋을 모두 숨기고 내기"(두 폰에는 세 게임이 보이지 않는다 · 고친 뒤 다음 판에서 함께 연다 ·
// 출시는 기다리지 않는다). 언덕 드라이브(혼자 `hill` · 1:1 `hill_duel` → 같은 키 `hill`) · 박치기 축구(`bump_soccer` — 1:1 + 컴퓨터와 연습) ·
// 아잉 탱크(`tank` — 혼자)를 더했다. 윷 · 줄다리기 자리에 더해 이 셋만의 자리:
//   혼자 언덕 = 폰 조립의 미니게임 목록(MiniGameExposure.phoneVisible → 허브 visibleKinds · 링크 · MiniGameRoute) · 순위 탭 미니게임 칩,
//   1:1 언덕 · 축구 1:1 = AndroidAppConfig 떼어 내기 깃발(스토어 없음 → 실시간 가지 · 받은 신청 · 방 · 배지 없음),
//   탱크 · 축구 연습 = 셸이 칸 재료를 주지 않고(탱크 순위 받기도 없음) 화면 자리에 닿으면 곧바로 물러난다.
// 인계: .claude/games-fb-1212/phone-hide/HANDOFF-android-1212.md
package com.yehsung.aingcheck.core.rules.groupgames

import com.yehsung.aingcheck.core.rules.minigame.tank.TankGroupBlock

object GamesTakedown {
    /**
     * 내린 게임 키(그룹 게임 잠그기 키 · 미션 game 값 · 게임 고르기 칸 blockKey 와 같은 글자). 비우면 모두 다시 열린다.
     * 탱크는 혼자뿐이라 잠그기 목록([GameBlockKeys.ordered])엔 없지만 칸 · 미션 키는 같은 'tank'([TankGroupBlock.key])다.
     */
    val hidden: Set<String> = setOf(
        GameBlockKeys.yut, GameBlockKeys.tug,
        // 〔12-12〕 새 게임 셋(대표 #d_gyqkKyZxfxXW) — 다음 판에서 함께 연다(아래 한 줄을 빼면 된다).
        GameBlockKeys.hill, GameBlockKeys.bumpSoccer, TankGroupBlock.key,
    )

    /** 이 게임(키 · 판 이름 · 미션 이름 — `daily_` · `_duel` 을 떼고 본다)을 숨기는가. */
    fun hides(game: String): Boolean = GameBlockKeys.keyOf(game) in hidden

    /** 그룹 게임 잠그기 목록 · 이름 요약에 보일 게임(§2 차례 그대로 · 내린 게임 뺌). */
    val shownBlockKeys: List<Pair<String, String>> get() = GameBlockKeys.ordered.filterNot { hides(it.first) }
}
