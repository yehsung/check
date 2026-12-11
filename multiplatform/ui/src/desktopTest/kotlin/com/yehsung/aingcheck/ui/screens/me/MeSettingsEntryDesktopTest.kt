// 〔B13 · 새 디자인 동작 바뀜 — 대표 #d_9hEwOpsxynWy "네 가지 모두 추천대로"〕 나 탭 메뉴의 '설정' 줄을 빼고 머리 톱니 하나로 설정에 간다.
// 인계: .claude/mobile-design-1207/handoff/behavior-1208.md B13 — 동작 시험: 톱니 → 설정 · 메뉴에 '설정' 줄 없음 · 톱니 읽는 말 '설정'.
package com.yehsung.aingcheck.ui.screens.me

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.ui.screens.settingscommon.RepoScreenArt
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenScene
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenScenes
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import com.yehsung.aingcheck.core.stores.me.MeStageMood
import com.yehsung.aingcheck.core.stores.me.MeText
import com.yehsung.aingcheck.core.stores.me.MeDestination
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals

@OptIn(ExperimentalTestApi::class)
class MeSettingsEntryDesktopTest {
    private val art = RepoScreenArt(DesktopSnapshots.DENSITY) { DesktopSnapshots.repoImage(it) }

    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    @Test
    fun settingsIsTheHeaderGearOnlyAndTheMenuHasNoSettingsRow() {
        val store = ScreenScenes.me()
        val opened = mutableListOf<MeDestination>()
        runComposeUiTest {
            setContent {
                ScreenScene(false, art, Modifier) {
                    Box(Modifier.size(380.dp, 1600.dp)) {
                        val scope = rememberCoroutineScope()
                        MeHomeScreen(store, MeStageMood.working, open = { opened += it }, scope = scope, scrollable = false)
                    }
                }
            }
            waitForIdle()
            // 메뉴 묶음 안에 '설정' 글이 없다(프로필 · 제보 두 줄).
            onAllNodes(hasText(MeText.settingsTitle) and hasAnyAncestor(hasTestTag(MeAnchor.Menu.tag)), useUnmergedTree = true).assertCountEquals(0)
            onAllNodesWithText(MeText.settingsMenuDetail, useUnmergedTree = true).assertCountEquals(0)
            // 머리 톱니: 읽는 말 '설정' · 누르면 설정.
            onNodeWithTag(MeHomeTags.SETTINGS_GEAR).assert(hasContentDescription(MeText.settingsTitle)).performClick()
            waitForIdle()
        }
        assertEquals<List<MeDestination>>(listOf(MeDestination.Settings), opened.toList())
    }
}
