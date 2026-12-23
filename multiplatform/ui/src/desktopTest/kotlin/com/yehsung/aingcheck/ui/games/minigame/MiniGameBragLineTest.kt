// 〔판 16 · 12-18 기능 조사 16번〕 결과 칸 자랑하기 한 줄 — 세 상태의 글 · 단추가 켜졌는지 · 두 모드 같은 구성.
package com.yehsung.aingcheck.ui.games.minigame

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.runDesktopComposeUiTest
import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.stores.minigame.MiniGameBrag
import com.yehsung.aingcheck.ui.shop.W4cDesktopSnapshots
import kotlin.test.Test
import kotlin.test.assertEquals

@OptIn(ExperimentalTestApi::class)
class MiniGameBragLineTest {
    private fun brag(state: MiniGameBrag.State, failure: String? = null) =
        MiniGameBrag(MiniGameKind.flappy, "2026-12-18", "bbbbbbbb-0000-4000-8000-00000000000b", "민트", state, failure)

    @Test
    fun threeStatesInBothModes() {
        for (dark in listOf(false, true)) runDesktopComposeUiTest(390, 200) {
            var current by mutableStateOf(brag(MiniGameBrag.State.ready))
            var taps = 0
            setContent { W4cDesktopSnapshots.frame(dark, 390, 200) { MiniGameBragLine(current, onSend = { taps += 1 }) }() }
            onNodeWithText("오늘 순위에서 민트님을 앞질렀어요").assertExists()
            onNodeWithTag(MiniGameScreenTags.BRAG_SEND).assertIsEnabled().performClick()
            assertEquals(1, taps)
            onNodeWithText("자랑하기").assertExists()
            current = brag(MiniGameBrag.State.sending)
            waitForIdle()
            onNodeWithTag(MiniGameScreenTags.BRAG_SEND).assertIsNotEnabled()
            current = brag(MiniGameBrag.State.sent)
            waitForIdle()
            onNodeWithText("보냈어요").assertExists()
            onNodeWithTag(MiniGameScreenTags.BRAG_SEND).assertIsNotEnabled()
            current = brag(MiniGameBrag.State.failed, "근무 중일 때만 메시지를 보낼 수 있어요")
            waitForIdle()
            onNodeWithText("다시 보내기").assertExists()
            onNodeWithText("근무 중일 때만 메시지를 보낼 수 있어요").assertExists()
            onNodeWithTag(MiniGameScreenTags.BRAG_SEND).assertIsEnabled()
        }
    }
}
