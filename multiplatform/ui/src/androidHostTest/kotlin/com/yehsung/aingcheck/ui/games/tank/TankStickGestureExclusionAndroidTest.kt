// 원본 없음 — 12-22 입력 연결 검토 안드로이드 4번: 탱크 막대 자리는 시스템 뒤로 가기 몸짓에서 빠진다(systemGestureExclusion).
// 막대 끝이 화면 가장자리에서 22dp — 제스처 내비의 뒤로 가기 띠에서 막대를 안쪽으로 끌면 시스템이 손가락을 가져가 기권 확인이 뜰 수 있었다.
// 안드로이드 뷰가 시스템에 넘기는 빼기 사각형(View.systemGestureExclusionRects)을 잰다 — 두 막대(왼쪽 이동 · 오른쪽 겨눔)마다 하나, 막대 크기 그대로.
package com.yehsung.aingcheck.ui.games.tank

import android.view.View
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.runComposeUiTest
import com.yehsung.aingcheck.ui.theme.AingTheme
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36], qualifiers = "w400dp-h900dp-xhdpi")
class TankStickGestureExclusionAndroidTest {
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun bothSticksAreExcludedFromSystemBackGestures() = runComposeUiTest {
        var view: View? = null
        setContent {
            view = LocalView.current
            AingTheme(dark = true) {
                Row(Modifier.fillMaxWidth()) {
                    TankStick("move", "이동", TankColors.meHull, TankPalette(true), onMove = { _, _, _ -> }, onEnd = { _, _, _ -> })
                    Spacer(Modifier.weight(1f))
                    TankStick("aim", "겨눔", TankColors.shellEn, TankPalette(true), onMove = { _, _, _ -> }, onEnd = { _, _, _ -> })
                }
            }
        }
        waitForIdle()
        val rects = runOnUiThread { view!!.systemGestureExclusionRects.toList() }
        assertEquals("막대 둘이 시스템 몸짓에서 빠져야 한다: $rects", 2, rects.size)
        val px = 104 * 2 // 104dp · xhdpi(밀도 2)
        val left = rects.minBy { it.left }
        val right = rects.maxBy { it.left }
        assertTrue("왼쪽(이동) 막대 사각형: $left", left.left == 0 && left.width() == px && left.height() == px)
        assertTrue("오른쪽(겨눔) 막대 사각형: $right", right.right == 400 * 2 && right.width() == px && right.height() == px)
    }
}
