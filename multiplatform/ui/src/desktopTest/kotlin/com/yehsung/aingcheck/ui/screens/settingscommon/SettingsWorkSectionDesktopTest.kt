// 〔B4 · 새 디자인 동작 바뀜 — 대표 #d_4ipI2nzxoLHP〕 지금 탭 근무 단추 아래 설명 줄(폰 · 맥 · PC 근무)을 설정 '근무' 묶음 설명 줄로 옮겼다.
// 인계: .claude/mobile-design-1207/handoff/behavior-1208.md B4 — 폰 설정에 '근무' 머리 + 설명 줄 둘 · Windows(데스크톱 글)는 지금처럼 없음.
package com.yehsung.aingcheck.ui.screens.settingscommon

import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.runtime.Composable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.now.NowText
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import com.yehsung.aingcheck.ui.screens.session.LocalDesktopWording
import kotlin.test.BeforeTest
import kotlin.test.Test

@OptIn(ExperimentalTestApi::class)
class SettingsWorkSectionDesktopTest {
    private val art = RepoScreenArt(DesktopSnapshots.DENSITY) { DesktopSnapshots.repoImage(it) }

    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    /** 폰: '내 주간 목표' 줄이 없으면 첫 화면에, 있으면 그 줄 안쪽 맨 아래에 — 둘 중 한 곳에는 꼭 있다. */
    @Test
    fun phoneShowsTheWorkNotesInExactlyOnePlace() {
        val without = ScreenScenes.me(settings = true)
        val with = ScreenScenes.me(settings = true, weeklyGoal = ScreenScenes.A48_ON_30)
        val goal = checkNotNull(with.weeklyGoal)
        fun notes(expected: Int, content: @Composable () -> Unit) = runComposeUiTest {
            setContent { ScreenScene(false, art, Modifier) { Box(Modifier.size(380.dp, 2400.dp)) { content() } } }
            waitForIdle()
            onAllNodesWithTag(SettingsTags.WORK_FOOTER).assertCountEquals(expected)
            for (line in NowText.settingsWorkFooter) onAllNodesWithText(line).assertCountEquals(expected)
        }
        notes(1) { SettingsScreen(without, AppearanceStore(ScreenMemoryPrefs()), NoSettingsActions) }
        notes(0) { SettingsScreen(with, AppearanceStore(ScreenMemoryPrefs()), NoSettingsActions) }
        notes(1) { WeeklyGoalScreen(goal) }
    }

    @Test
    fun windowsSettingsHaveNoPhoneWorkCaptions() {
        val store = ScreenScenes.me(settings = true)
        runComposeUiTest {
            setContent {
                CompositionLocalProvider(LocalDesktopWording provides true) {
                    ScreenScene(false, art, Modifier) {
                        Box(Modifier.size(380.dp, 2400.dp)) { SettingsScreen(store, AppearanceStore(ScreenMemoryPrefs()), NoSettingsActions, scrollable = true) }
                    }
                }
            }
            waitForIdle()
            onNodeWithTag(SettingsTags.WORK_FOOTER).assertDoesNotExist()
            for (line in NowText.settingsWorkFooter) onNodeWithText(line).assertDoesNotExist()
        }
    }
}
