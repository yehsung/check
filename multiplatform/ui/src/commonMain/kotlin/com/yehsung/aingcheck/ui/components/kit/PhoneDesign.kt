package com.yehsung.aingcheck.ui.components.kit

import androidx.compose.runtime.staticCompositionLocalOf

/**
 * 폰 앱 새 디자인(새 디자인 4단계 · 로그인 · 공통 상태 · 설정 …)을 쓰는가 — **폰 앱 셸만 true** 를 준다.
 * Windows 앱(v1 동결)은 같은 공용 화면(로그인 · 가입 · 재설정 · 설정 등)을 옛 모양 그대로 그린다 — 옛 기준 그림이 그대로 돌아 Windows 길을 지킨다.
 * 게임 화면은 따로 [com.yehsung.aingcheck.ui.games.LocalGamesPhoneDesign].
 */
val LocalPhoneDesign = staticCompositionLocalOf { false }
