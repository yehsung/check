// 원본: 아이폰 Sources/CheckMobileKit/Games/GamesMiniGameScreen.swift `header` 의 ViewThatFits(한 줄 ↔ 순위 아랫줄) @ ios-hill-1206 8ccdf0f7
//
// 언덕 머리 줄은 코스 칩이 더 서서 큰 글자 · 좁은 폭에서 오늘 순위를 짓누를 수 있다. 같은 내용을 넓은 폭 · 좁은 폭에 놓아
// **실제 자리**(순위 상자의 위 · 왼쪽)가 한 줄 모양 ↔ 아랫줄 모양으로 갈리는지 잰다(기준선이 다른 두 입력).
package com.yehsung.aingcheck.ui.games.minigame.hill

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertLeftPositionInRootIsEqualTo
import androidx.compose.ui.test.assertTopPositionInRootIsEqualTo
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.ui.games.minigame.MiniGameHeaderLine
import kotlin.test.Test

@OptIn(ExperimentalTestApi::class)
class HillHeaderLineDesktopTest {
    @Test
    fun theRankDropsBelowOnlyWhenTheLineDoesNotFit() = runComposeUiTest {
        var width by mutableStateOf(360.dp)
        setContent {
            Box(Modifier.width(width)) {
                MiniGameHeaderLine(
                    left = { Box(Modifier.size(200.dp, 20.dp).testTag("left")) },
                    right = { Box(Modifier.size(100.dp, 30.dp).testTag("right")) },
                )
            }
        }
        // 넓다(200 + 6 + 100 ≤ 360): 한 줄 — 순위는 오른쪽 끝 · 세로 가운데(왼쪽 상자는 30 줄 높이의 가운데 5).
        onNodeWithTag("right").assertLeftPositionInRootIsEqualTo(260.dp).assertTopPositionInRootIsEqualTo(0.dp)
        onNodeWithTag("left").assertLeftPositionInRootIsEqualTo(0.dp).assertTopPositionInRootIsEqualTo(5.dp)
        // 좁다(306 > 280): 순위가 왼쪽 상자 아래 4 로 내려와 왼쪽 맞춤 — 짓눌리지 않는다.
        width = 280.dp
        waitForIdle()
        onNodeWithTag("right").assertLeftPositionInRootIsEqualTo(0.dp).assertTopPositionInRootIsEqualTo(24.dp)
        onNodeWithTag("left").assertTopPositionInRootIsEqualTo(0.dp)
        // 경계: 꼭 맞으면(306) 한 줄이다.
        width = 306.dp
        waitForIdle()
        onNodeWithTag("right").assertLeftPositionInRootIsEqualTo(206.dp).assertTopPositionInRootIsEqualTo(0.dp)
    }
}
