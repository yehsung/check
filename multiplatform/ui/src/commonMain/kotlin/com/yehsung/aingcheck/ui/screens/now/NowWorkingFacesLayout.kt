package com.yehsung.aingcheck.ui.screens.now

import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

/**
 * 〔B1〕 얼굴 줄 자리 값(시안 `.crew` · `.cw`) — 지금 탭 얼굴 줄과 메시지 탭 '지금 근무 중' 줄이 같은 값을 쓴다
 * (아이폰 `NowWorkingFaces` · 299fbb45 — 얼굴 52 · 칸 60 · 사이 12~24 · 안쪽 위 14 · 아래 12 · 좌우 16 · 이름 type12 500 label2).
 */
object NowWorkingFacesLayout {
    val FACE = 52.dp
    /** 얼굴 칸 폭(이름 말줄임 폭). */
    val CELL = 60.dp
    val MIN_GAP = 12.dp
    val MAX_GAP = 24.dp
    val INSET_TOP = 14.dp
    val INSET_BOTTOM = 12.dp
    val INSET_SIDE = 16.dp

    /** 칸 사이: 다 들어가면 줄 폭에 고르게(12 … 24), 넘치면 12 로 두고 옆으로 넘긴다. */
    fun gap(available: Dp, count: Int): Dp =
        if (count <= 1) 0.dp else ((available - CELL * count) / (count - 1)).coerceIn(MIN_GAP, MAX_GAP)
}
