// 〔판 10 · WP-19〕 글자 규칙(대표 DV-09 #d_rqHKpxTJvoil — 맥 `groupWording` · 아이폰 1.0.20 과 같다): 그룹 화면 문(`ServerGateState.groupWording`)이
// 열렸으면 화면 글자를 '그룹' 낱말로, 닫힌 동안(legacy)은 판 9 글자('팀')를 한 글자도 바꾸지 않는다.
//
// 스토어를 쥔 화면은 스토어 문(`store.context.serverGate`)을 바로 읽는다. 이 값은 스토어 없이 여러 곳에서 그리는 공용 조각(차단 확인 등)이
// 읽는다 — Android 셸이 서버 문 흐름에서 넣는다. 기본값 false = legacy(시험 · Windows 동결 조립은 넣지 않아 판 9 글자 그대로).
package com.yehsung.aingcheck.ui.components

import androidx.compose.runtime.compositionLocalOf

/** 화면 글자를 '그룹' 낱말로 읽을까(켜는 날 문이 바뀌면 다시 그린다 — static 이 아니다). */
val LocalGroupWording = compositionLocalOf { false }
