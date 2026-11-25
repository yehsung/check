// 계약: 인계 android-social-login-handoff.md §5(대결 중이면 판이 끝난 뒤로 미룬다 — 판 화면 위에 덮지 않음) · WBS 덧붙임 6 ② · WP-16
// 〔판 10 WP-16〕 온보딩 '한 번 확인'(만 14세 · 새 약관 판)을 미룰지의 판정 한 자리. 켜는 순간 기존 사용자 모두 age_confirmed=false 가 되므로
// 대결 중인 사람의 판 화면이 확인 화면으로 바뀌면(탭이 통째로 내려간다) 차례 시계가 흐르는 동안 판을 잃는다.
package com.yehsung.aingcheck.core.stores.games

/**
 * 판이 흐르고 있거나(1:1 대결 여섯 · 큐브 · 마작 — 입구 막기와 같은 술어, 같은 계정의 다른 기기 판 포함) 대결 화면(로비 · 판 · 결과 · 관전)이 떠 있으면 참.
 * 아이폰의 '대결 중'(1:1 대결 · 큐브 · 마작 판이 진행 중)과 같은 뜻에 화면 기준을 더했다 — 판이 끝나도 결과 화면을 보는 동안은 덮지 않는다.
 * 일부 값은 Compose 상태가 아니라서(서버가 말한 진행 판 id) 부르는 쪽(셸)이 미루는 동안 1초마다 다시 본다.
 */
val GamesStore.defersOnboardingPrompt: Boolean
    get() = isAnyMatchScreenVisible ||
        hasLiveGomokuMatch || hasLiveChessMatch || hasLiveTetrisMatch || hasLiveReversiMatch ||
        hasLiveCrossyDuelMatch || hasLiveAlkkagiMatch || hasLiveRummyMatch || hasLiveMahjongSeat
