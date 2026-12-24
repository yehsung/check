package com.yehsung.aingcheck.ui.screens.messages

import androidx.compose.ui.unit.dp
import kotlin.test.Test
import kotlin.test.assertEquals

class ChatComposerBottomGapTest {
    // 없으면: 막대가 화면 끝에서 아이폰과 다른 높이에 뜨거나 · 세 단추 자리로 내려가 눌리지 않는다.
    @Test
    fun theBarSitsTwentyEightAboveTheScreenEdgeWithoutEnteringTheButtons() {
        assertEquals(28.dp, 24.dp + ChatComposerBottomGap.padding(24.dp, keyboardShown = false), "제스처 줄")
        assertEquals(8.dp, ChatComposerBottomGap.padding(16.dp, keyboardShown = false), "좁은 줄은 8 을 넘지 않는다")
        assertEquals(8.dp, ChatComposerBottomGap.padding(48.dp, keyboardShown = false), "세 단추 위")
        assertEquals(8.dp, ChatComposerBottomGap.padding(0.dp, keyboardShown = false), "막대 없는 기기")
        assertEquals(8.dp, ChatComposerBottomGap.padding(24.dp, keyboardShown = true), "자판 위")
    }
}
