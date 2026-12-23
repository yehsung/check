// 원본 없음 — 12-22 입력 연결 검토 안드로이드 4번: 막대 끝이 화면 가장자리에서 22dp(여백 16 + 띠 안쪽 6) — 제스처 내비의 뒤로 가기 띠와 겹친다.
// 가장자리에서 막대를 안쪽으로 끌면 시스템이 손가락을 가져가 막대가 놓이고(판 중) 뒤로 가기가 기권 확인을 연다. 막대 자리를 시스템 몸짓에서 뺀다.
package com.yehsung.aingcheck.ui.games.tank

import androidx.compose.ui.Modifier

/** 막대 자리를 시스템 뒤로 가기 몸짓에서 뺀다(안드로이드 `systemGestureExclusion` · 데스크톱은 그대로). 막대 하나 104dp — 가장자리마다 200dp 한도 안. */
internal expect fun Modifier.tankStickGestureExclusion(): Modifier
