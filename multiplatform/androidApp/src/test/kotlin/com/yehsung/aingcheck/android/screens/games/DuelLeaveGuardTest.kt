// 〔판 16 · 12-18 3번〕 판이 흐르는 동안 시스템 뒤로 가기 · 머리 뒤로 단추가 '나가면 져요' 시트를 먼저 띄우고, [나가기]를 눌러야 떠난다. Robolectric · 창 없음.
package com.yehsung.aingcheck.android.screens.games

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.Text
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.runAndroidComposeUiTest
import com.yehsung.aingcheck.ui.games.duel.DuelLeaveTags
import com.yehsung.aingcheck.ui.theme.AingTheme
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = "w400dp-h800dp-xhdpi")
class DuelLeaveGuardTest {
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun backWhileTheMatchRunsAsksFirst() {
        var left = 0
        var live by mutableStateOf(true)
        var headerBack: () -> Unit = {}
        runAndroidComposeUiTest<ComponentActivity> {
            setContent {
                AingTheme(dark = false) {
                    Box(Modifier.fillMaxSize()) {
                        Text("판")
                        headerBack = rememberDuelLeaveGuard(live) { left += 1 }
                    }
                }
            }
            waitForIdle()
            val host = requireNotNull(activity)
            runOnUiThread { host.onBackPressedDispatcher.onBackPressed() }
            waitForIdle()
            onNodeWithText("지금 나가면 이 판은 져요.").assertExists()
            assertEquals("묻기만 하고 떠나지 않는다", 0, left)
            assertFalse(host.isFinishing)
            onNodeWithTag(DuelLeaveTags.CANCEL).performClick()
            waitForIdle()
            assertEquals(0, left)
            runOnUiThread { headerBack() }
            waitForIdle()
            onNodeWithTag(DuelLeaveTags.LEAVE).performClick()
            waitForIdle()
            assertEquals("머리 뒤로 단추도 묻고, [나가기]로 떠난다", 1, left)
            // 판이 끝나면 묻지 않는다.
            live = false
            waitForIdle()
            runOnUiThread { headerBack() }
            waitForIdle()
            assertEquals(2, left)
        }
    }
}
