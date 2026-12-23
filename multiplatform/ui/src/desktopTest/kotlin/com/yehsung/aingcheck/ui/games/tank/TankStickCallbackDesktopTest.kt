@file:OptIn(ExperimentalTestApi::class)
// 원본 없음 — 12-22 입력 연결 검토 안드로이드 4번(⑤ · ⑥):
//  ① 막대의 손짓 고리(pointerInput)는 처음 한 번만 선다 — 화면이 새 콜백을 넘겨도 손가락은 **지금** 콜백으로 가야 한다(rememberUpdatedState).
//     전에는 처음 합성 때 콜백을 쥔 채 돌아, 스토어 · facts 를 다시 만들면 손가락이 옛 것으로 갔다.
//  ② 한 막대에 손가락 둘 = 먼저 누른 손가락이 이긴다(TankStick 머리말): 둘째는 무시 · 첫 손가락을 떼면 막대가 놓인다(둘째가 남아 있어도) ·
//     모두 뗀 뒤 다음 누름부터 다시 받는다.
package com.yehsung.aingcheck.ui.games.tank

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.runDesktopComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class TankStickCallbackDesktopTest {
    private val tag = "stick-under-test"

    @Test
    fun aFingerAfterTheCallbackChangedReachesTheNewCallback() = runDesktopComposeUiTest(300, 300) {
        var generation by mutableIntStateOf(1)
        val calls = mutableListOf<String>()
        setContent {
            val g = generation
            AingTheme(dark = true) {
                Box(Modifier.size(300.dp)) {
                    TankStick(tag, "이동", TankColors.meHull, TankPalette(true),
                        onMove = { _, _, _ -> calls += "move@$g" }, onEnd = { _, _, _ -> calls += "end@$g" })
                }
            }
        }
        waitForIdle()
        onNodeWithTag(tag, useUnmergedTree = true).performTouchInput { down(center); moveBy(Offset(width * 0.4f, 0f)); up() }
        waitForIdle()
        assertTrue(calls.isNotEmpty() && calls.all { it.endsWith("@1") }, "첫 콜백: $calls")
        calls.clear()
        // 화면이 새 콜백을 넘긴다(예: facts · 스토어를 다시 만듦) — 손짓 고리는 그대로다.
        generation = 2
        waitForIdle()
        onNodeWithTag(tag, useUnmergedTree = true).performTouchInput { down(center); moveBy(Offset(width * 0.4f, 0f)); up() }
        waitForIdle()
        assertTrue(calls.isNotEmpty(), "손가락이 아무 콜백에도 안 갔다")
        assertTrue(calls.all { it.endsWith("@2") }, "새 콜백을 넘겼는데 손가락이 옛 콜백으로 갔다: $calls")
    }

    @Test
    fun twoFingersOnOneStickTheFirstWins() = runDesktopComposeUiTest(300, 300) {
        val moves = mutableListOf<Pair<Double, Double>>()
        var ends = 0
        setContent {
            AingTheme(dark = true) {
                Box(Modifier.size(300.dp)) {
                    TankStick(tag, "이동", TankColors.meHull, TankPalette(true),
                        onMove = { dx, dy, _ -> moves += dx to dy }, onEnd = { _, _, _ -> ends += 1 })
                }
            }
        }
        waitForIdle()
        val stick = onNodeWithTag(tag, useUnmergedTree = true)
        // 첫 손가락: 위로 끈다.
        stick.performTouchInput { down(0, center); moveBy(0, Offset(0f, -height * 0.4f)) }
        waitForIdle()
        assertTrue(moves.last().second < 0, "첫 손가락(위)이 막대를 안 움직였다: $moves")
        val n = moves.size
        // 둘째 손가락: 같은 막대 오른쪽을 누르고 끈다 — 무시한다.
        stick.performTouchInput { down(1, center + Offset(width * 0.3f, 0f)); moveBy(1, Offset(width * 0.1f, height * 0.1f)) }
        waitForIdle()
        assertTrue(moves.drop(n).all { it.second < 0 && it.first == moves[n - 1].first }, "둘째 손가락이 막대 방향을 바꿨다: ${moves.drop(n)}")
        assertEquals(0, ends, "둘째 손가락이 막대를 놓게 했다")
        // 첫 손가락을 뗀다 → 놓인다(둘째가 남아 있어도).
        stick.performTouchInput { up(0) }
        waitForIdle()
        assertEquals(1, ends, "첫 손가락을 뗐는데 막대가 안 놓였다")
        val afterFirstUp = moves.size
        // 남은 둘째 손가락을 움직여도 막대는 받지 않는다(이어받지 않는다).
        stick.performTouchInput { moveBy(1, Offset(width * 0.05f, 0f)) }
        waitForIdle()
        assertEquals(afterFirstUp, moves.size, "첫 손가락을 뗀 뒤 남은 손가락이 막대를 이어받았다")
        // 모두 뗀 뒤 새 누름은 받는다.
        stick.performTouchInput { up(1) }
        waitForIdle()
        stick.performTouchInput { down(2, center); moveBy(2, Offset(width * 0.4f, 0f)) }
        waitForIdle()
        assertTrue(moves.size > afterFirstUp && moves.last().first > 0, "모두 뗀 뒤 새 누름(오른쪽)을 막대가 안 받았다")
        stick.performTouchInput { up(2) }
        waitForIdle()
        assertEquals(2, ends)
    }
}
