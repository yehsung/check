@file:OptIn(ExperimentalTestApi::class)
// 원본 없음 — 12-22 입력 연결 검토(안드로이드 android-v4): 혼자 판 탱크도 1:1 과 같은 꼴 — [이어하기] 뒤 3-2-1 동안 흐린 띠 덮개가 엄지를 먹어,
// 3-2-1 동안 이동 막대에 올린 엄지는 판이 다시 흘러도 안 먹었다(떼고 다시 눌러야 감).
// 이 시험은 **손가락**으로 잰다: 판 → [일시정지] → [이어하기] → 3-2-1 동안 이동 막대를 눌러 오른쪽으로 쥐고 떼지 않는다 → 3-2-1 동안은 판이 얼어
// 탱크가 제자리 → 판이 다시 흐르면 탱크가 오른쪽으로 간다 → 떼면 선다. 겨눔 · 지뢰는 3-2-1 동안 그대로 막힌다.
package com.yehsung.aingcheck.ui.games.tank

import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.foundation.layout.size
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.runDesktopComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.foundation.platform.KeyValueStore
import com.yehsung.aingcheck.core.stores.tank.TankPlayModel
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

private class CountdownTouchPrefs : KeyValueStore {
    val map = HashMap<String, Any>()
    override fun getString(key: String): String? = map[key] as? String
    override fun putString(key: String, value: String) { map[key] = value }
    override fun getLong(key: String): Long? = map[key] as? Long
    override fun putLong(key: String, value: Long) { map[key] = value }
    override fun getBoolean(key: String): Boolean? = map[key] as? Boolean
    override fun putBoolean(key: String, value: Boolean) { map[key] = value }
    override fun remove(key: String) { map.remove(key) }
}

class TankCountdownTouchDesktopTest {
    private companion object {
        const val W = 360
        const val H = 780
        const val STEP = 1.0 / 60.0
    }

    @Test
    fun thumbPlacedDuringTheResumeCountdownDrivesTheTankWhenPlayResumes() = runDesktopComposeUiTest(W, H) {
        val m = TankPlayModel(CountdownTouchPrefs(), userID = { "u1" }, seed = { 20261207uL })
        val art = TankArt()
        setContent { AingTheme(dark = true) { TankPhoneScreen(m, art, onBack = {}, modifier = Modifier.size(W.dp, H.dp), frameLoop = false) } }
        waitForIdle()
        onNodeWithTag(TankTags.FROM_START).performClick()
        waitForIdle()
        repeat(60) { m.frame(STEP) }
        waitForIdle()
        assertEquals(TankPlayModel.Phase.playing, m.phase)
        // [일시정지] → [이어하기] → 3-2-1.
        onNodeWithTag(TankTags.PAUSE).performClick()
        waitForIdle()
        onNodeWithTag(TankTags.RESUME).performClick()
        waitForIdle()
        assertEquals(TankPlayModel.Phase.countdown, m.phase, "[이어하기] 뒤 3-2-1 이 아니다")
        // 손가락: 3-2-1 동안 이동 막대에 엄지를 올려 오른쪽으로 민다 — 떼지 않는다.
        onNodeWithTag(TankTags.MOVE_STICK, useUnmergedTree = true).performTouchInput {
            down(center)
            moveBy(Offset(width * 0.4f, 0f))
        }
        waitForIdle()
        // 겨눔 · 지뢰는 3-2-1 동안 막힌다(둘째 손가락).
        val minesBefore = m.screen.engine.mines.size
        onNodeWithTag(TankTags.MINE, useUnmergedTree = true).performTouchInput {
            down(1, center)
            up(1)
        }
        waitForIdle()
        val x0 = m.screen.engine.tanks[0].x
        repeat(60) { m.frame(STEP) }
        waitForIdle()
        assertEquals(TankPlayModel.Phase.countdown, m.phase, "3-2-1 이 1초 만에 끝났다")
        assertEquals(x0, m.screen.engine.tanks[0].x, "3-2-1 동안은 판이 얼어 탱크가 제자리여야 한다")
        repeat(60 * 2 + 10) { m.frame(STEP) }
        waitForIdle()
        assertEquals(TankPlayModel.Phase.playing, m.phase, "3-2-1 이 안 끝났다")
        assertEquals(minesBefore, m.screen.engine.mines.size, "3-2-1 동안 누른 지뢰 단추가 지뢰를 놓았다")
        val x1 = m.screen.engine.tanks[0].x
        repeat(45) { m.frame(STEP) }
        waitForIdle()
        val x2 = m.screen.engine.tanks[0].x
        assertTrue(x2 > x1, "3-2-1 동안 올린 엄지(오른쪽, 떼지 않음) — 판이 다시 흘렀는데 탱크가 안 갔다: $x1 → $x2")
        // 뗀다 → 선다.
        onNodeWithTag(TankTags.MOVE_STICK, useUnmergedTree = true).performTouchInput { up() }
        waitForIdle()
        repeat(2) { m.frame(STEP) }
        val stopped = m.screen.engine.tanks[0].x
        repeat(30) { m.frame(STEP) }
        assertEquals(stopped, m.screen.engine.tanks[0].x, "엄지를 뗐는데 탱크가 계속 간다")
        println("TANK-SOLO-COUNTDOWN 3-2-1 동안 쥔 엄지: 얼어 있는 동안 x=$x0 그대로 · 다시 흐른 뒤 45장 $x1 → $x2 · 뗀 뒤 그대로 $stopped")
    }
}
