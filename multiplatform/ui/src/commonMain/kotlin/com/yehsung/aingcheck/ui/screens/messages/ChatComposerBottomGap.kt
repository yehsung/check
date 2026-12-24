// 원본: Sources/CheckMobileKit/Messages/ChatComposerBottomGap.swift(폰 1.0.31 · 대표 #d_zmcoC4tQRQlM)
package com.yehsung.aingcheck.ui.screens.messages

import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.runtime.Composable
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

/**
 * 대화 입력 막대 아래 빈 틈(1:1 · 그룹 한 값) — 막대 아래 끝에서 화면 아래 끝까지 28(아이폰과 같은 값).
 *
 * 아이폰과 다른 점 하나: 막대를 시스템 자리(제스처 줄 · 세 단추) 안으로 **내리지는 않는다**. 제스처 줄(24)은 4 를 더해 28 이고, 세 단추(48)는
 * 이미 28 을 넘고 단추가 보이는 자리라 예전처럼 그 위 8 이다. 자판 위도 8.
 */
object ChatComposerBottomGap {
    val overGestureBar: Dp = 28.dp
    val plain: Dp = 8.dp

    /** 막대에 줄 아래 여백([navInset] = 시스템 막대 자리 — 셸이 이미 비워 둔 몫). */
    fun padding(navInset: Dp, keyboardShown: Boolean): Dp =
        if (keyboardShown || navInset <= 0.dp || navInset >= overGestureBar) plain else minOf(plain, overGestureBar - navInset)
}

@Composable
internal fun chatComposerBottomGap(): Dp = ChatComposerBottomGap.padding(
    navInset = WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding(),
    keyboardShown = WindowInsets.ime.asPaddingValues().calculateBottomPadding() > 0.dp,
)
