// 〔판 22 · 대표 #d_Bkuin2BCekCV "설정과 그룹 설정 모두 줄이기"〕 폰 설정 첫 화면 — 줄마다 제 화면을 한 번 연다 · 모르는 값은 비운다.
package com.yehsung.aingcheck.ui.screens.settingscommon

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.text.BlockReportText
import com.yehsung.aingcheck.core.stores.me.MeText
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals

@OptIn(ExperimentalTestApi::class)
class PhoneSettingsDesktopTest {
    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private val art = RepoScreenArt(DesktopSnapshots.DENSITY) { DesktopSnapshots.repoImage(it) }

    private class Opened : SettingsActions by NoSettingsActions {
        val log = mutableListOf<String>()
        override fun openNotifications() { log += "알림" }
        override fun openRankVisibility() { log += "순위 공개" }
        override fun openBlockedPeople() { log += "차단한 사람" }
        override fun openAppearance() { log += "화면 모드" }
        override fun openWeeklyGoal() { log += "내 주간 목표" }
        override fun openAccountDeletion() { log += "계정 삭제" }
    }

    // 없으면: 한 단계 안으로 옮긴 화면에 들어갈 길이 없거나(기능이 사라짐), 다른 화면이 열린다.
    @Test
    fun everyRowOpensItsOwnScreenOnce() = runComposeUiTest {
        val store = ScreenScenes.me(settings = true, weeklyGoal = ScreenScenes.A48_ON_30)
        val opened = Opened()
        val push = FixedNotificationSettings(NotificationPermission.Denied, null, emptySet())
        setContent {
            ScreenScene(false, art, Modifier) { Box(Modifier.size(360.dp, 640.dp)) { SettingsScreen(store, AppearanceStore(ScreenMemoryPrefs()), opened, notifications = push) } }
        }
        waitForIdle()
        onNode(hasText("꺼짐") and hasAnyAncestor(hasTestTag(SettingsTags.ROW_NOTIFICATIONS))).assertExists()
        val rows = listOf(
            SettingsTags.ROW_NOTIFICATIONS, SettingsTags.ROW_RANK, SettingsTags.ROW_BLOCKED, SettingsTags.ROW_APPEARANCE, WeeklyGoalTags.ROW, SettingsTags.ACCOUNT_DELETION_ROW,
        )
        for (row in rows) onNode(hasClickAction() and hasAnyAncestor(hasTestTag(row))).performScrollTo().performClick()
        waitForIdle()
        assertEquals(listOf("알림", "순위 공개", "차단한 사람", "화면 모드", "내 주간 목표", "계정 삭제"), opened.log)
        // 묶음 제목은 첫 화면에 없다.
        for (title in listOf(MeText.safetySection, MeText.accountSection, MeText.privacySection)) onAllNodesWithText(title).assertCountEquals(0)
    }

    /** 차단한 사람 수: 목록을 받은 뒤에만 말한다('없음'이라고 지어내지 않는다). */
    @Test
    fun blockedCountIsBlankUntilTheListArrives() {
        val store = ScreenScenes.me(settings = true)
        for ((focus, expected) in listOf(null to null, ScreenScenes.blocked(0) to "없음", ScreenScenes.blocked(2) to "2명")) runComposeUiTest {
            setContent {
                ScreenScene(false, art, Modifier) { Box(Modifier.size(380.dp, 1400.dp)) { SettingsScreen(store, AppearanceStore(ScreenMemoryPrefs()), NoSettingsActions, focus = focus) } }
            }
            waitForIdle()
            onNodeWithTag(SettingsTags.ROW_BLOCKED).assertExists()
            onNode(hasText(BlockReportText.blockedListTitle) and hasAnyAncestor(hasTestTag(SettingsTags.ROW_BLOCKED))).assertExists()
            for (text in listOf("없음", "2명")) {
                onAllNodesWithText(text).assertCountEquals(if (text == expected) 1 else 0)
            }
        }
    }
}
