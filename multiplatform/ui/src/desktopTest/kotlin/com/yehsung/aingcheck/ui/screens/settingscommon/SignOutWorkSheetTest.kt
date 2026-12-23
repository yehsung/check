// 〔판 16 · 12-18 9번〕 근무 중 로그아웃 세 갈래 시트 — 글 · 단추 셋 · 바쁠 때 잠김 · 실패 한 줄 · 두 모드 같은 구성.
package com.yehsung.aingcheck.ui.screens.settingscommon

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
import com.yehsung.aingcheck.ui.shop.W4cDesktopSnapshots
import kotlin.test.Test
import kotlin.test.assertEquals

@OptIn(ExperimentalTestApi::class)
class SignOutWorkSheetTest {
    @Test
    fun threeWaysInBothModes() {
        for (dark in listOf(false, true)) runDesktopComposeUiTest(390, 700) {
            var busy by mutableStateOf(false)
            var failure by mutableStateOf<String?>(null)
            val taps = mutableListOf<String>()
            setContent {
                W4cDesktopSnapshots.frame(dark, 390, 700) {
                    SignOutWorkSheet(onEndWork = { taps += "end" }, onKeepWork = { taps += "keep" }, onDismiss = { taps += "cancel" }, busy = busy, failure = failure)
                }()
            }
            waitForIdle()
            onNodeWithText("로그아웃할까요?").assertExists()
            onNodeWithText("지금 근무 중이에요.").assertExists()
            onNodeWithText("근무도 끝내고 로그아웃").assertExists()
            onNodeWithText("근무는 두고 로그아웃").assertExists()
            onNodeWithTag(SignOutWorkTags.END_WORK).performClick()
            onNodeWithTag(SignOutWorkTags.KEEP_WORK).performClick()
            onNodeWithTag(SignOutWorkTags.CANCEL).performClick()
            assertEquals(listOf("end", "keep", "cancel"), taps)
            busy = true
            waitForIdle()
            onNodeWithTag(SignOutWorkTags.KEEP_WORK).assertIsNotEnabled()
            onNodeWithTag(SignOutWorkTags.CANCEL).assertIsNotEnabled()
            busy = false
            failure = "근무를 끝내지 못했어요. 잠시 후 다시 시도해 주세요"
            waitForIdle()
            onNodeWithTag(SignOutWorkTags.FAILURE).assertExists()
            onNodeWithTag(SignOutWorkTags.END_WORK).assertIsEnabled()
        }
    }
}
