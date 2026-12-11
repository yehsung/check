// 〔B4 · 새 디자인 동작 바뀜 — 대표 #d_4ipI2nzxoLHP〕 지금 탭 근무 단추 아래 설명 줄(폰 · 맥 · PC 근무)을 설정 '근무' 묶음 설명 줄로 옮겼다.
// 인계: .claude/mobile-design-1207/handoff/behavior-1208.md B4 — 폰 설정에 '근무' 머리 + 설명 줄 둘 · Windows(데스크톱 글)는 지금처럼 없음.
package com.yehsung.aingcheck.ui.screens.settingscommon

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performScrollTo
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

    @Test
    fun phoneSettingsCarryTheWorkCaptionsMovedFromTheNowTab() {
        val store = ScreenScenes.me(settings = true)
        runComposeUiTest {
            setContent {
                ScreenScene(false, art, Modifier) {
                    Box(Modifier.size(380.dp, 2400.dp)) { SettingsScreen(store, AppearanceStore(ScreenMemoryPrefs()), NoSettingsActions, scrollable = true) }
                }
            }
            waitForIdle()
            onNodeWithTag(SettingsTags.WORK_FOOTER).performScrollTo()
            onNodeWithText(NowText.settingsWorkSection).assertExists()
            for (line in NowText.settingsWorkFooter) onNodeWithText(line).assertExists()
        }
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
