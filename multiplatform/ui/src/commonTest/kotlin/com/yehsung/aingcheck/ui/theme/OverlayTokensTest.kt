// 원본: Sources/check/CheckOverlayWindow.swift ~:2700(말풍선 — fill(white 0.92) · stroke(black 0.10) · 글자 black 0.85 · 화살표 black 0.45, 어둠 모드에서도 흰 캡슐)
//       Sources/check/CheckTodoBoardView.swift:147-162(todoBoardTextHalo — .black 그림자)
// 공용 패치 6(W-6 #7): 데스크톱 오버레이 말풍선 · 보드 토큰. 값은 W5-b2(BubbleStyle) · W5-b3(TodoBoardView 바탕 = 그때 surface)이 쓴 값 그대로다 —
// 12-08 폰 새 디자인(밝은 판 라벤더 안개 · 면 #282A33)이 폰 토큰을 바꿔도 맥 모양 오버레이는 한 비트도 안 바뀐다(숫자로 못 박는다).
package com.yehsung.aingcheck.ui.theme

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import kotlin.test.Test
import kotlin.test.assertEquals

class OverlayTokensTest {
    private fun hex(c: Color): String = (c.toArgb().toLong() and 0xFFFFFFFFL).toString(16).uppercase().padStart(8, '0')

    @Test
    fun bubbleTokensAreTheTemporaryValuesAndTheSameInBothModes() {
        // 맥 말풍선(흰 캡슐 · 글 #0B0B10 — 다크에서도 같다). 폰 밝은 판 면(#F8F6FC) · 글(#241F30)을 따르지 않는다.
        for (c in listOf(AingColors.Light, AingColors.Dark)) {
            val mode = if (c.isDark) "다크" else "라이트"
            assertEquals("EBFFFFFF", hex(c.overlayBubbleFill), "$mode 말풍선 바탕(흰 92%)")
            assertEquals("1A0B0B10", hex(c.overlayBubbleStroke), "$mode 말풍선 테두리")
            assertEquals("D90B0B10", hex(c.overlayBubbleText), "$mode 말풍선 글자")
            assertEquals("730B0B10", hex(c.overlayBubbleArrival), "$mode 도착 강조")
        }
    }

    @Test
    fun boardTokensFollowTheModeAndHaloIsBlack() {
        // 보드 틴트 = 맥 CheckTheme.panel(다크 #2B2E3D) · 라이트 흰색 — 폰 새 면(#282A33 · #F8F6FC)을 따르지 않는다.
        assertEquals("FFFFFFFF", hex(AingColors.Light.boardTint), "라이트 보드 틴트")
        assertEquals("FF2B2E3D", hex(AingColors.Dark.boardTint), "다크 보드 틴트 = 맥 panel")
        for (c in listOf(AingColors.Light, AingColors.Dark)) assertEquals("FF000000", hex(c.boardTextHalo), "글자 후광 = 맥 .black")
    }
}
