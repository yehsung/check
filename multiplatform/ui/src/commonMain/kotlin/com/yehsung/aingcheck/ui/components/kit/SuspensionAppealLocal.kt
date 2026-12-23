// 〔판 16 다음 · 미룬 A15〕 [이의 신청]을 누르면 할 일(나 탭 제보 화면 열기 + 머리 채우기). **정지 중일 때만** 값이 있다 —
// 셸(안드로이드)이 서버 문 `me.suspended` 를 보고 넣는다. 값이 없으면(정지 아님 · Windows · 시험) 안내 줄 옆 단추도, 제보 화면 맨 위 줄도 없다.
package com.yehsung.aingcheck.ui.components.kit

import androidx.compose.runtime.compositionLocalOf

val LocalSuspensionAppeal = compositionLocalOf<(() -> Unit)?> { null }

object SuspensionAppealTags {
    /** 안내 줄 끝 단추(안내 줄 키트가 그린다 — 정지 [이의 신청] 이 가장 흔하다). */
    const val ACTION = "notice-action"
    /** 제보 화면 맨 위 '이용이 정지된 계정이에요 · …' 줄. */
    const val FEEDBACK_LINE = "feedback-appeal-line"
}
