package com.yehsung.aingcheck.android.shell

import android.content.res.Configuration
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.click
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performTouchInput
import androidx.test.core.app.ApplicationProvider
import com.yehsung.aingcheck.android.R
import com.yehsung.aingcheck.ui.theme.AingPalette
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** 〔판 22 · 대표 #d_k4xs0wi71Lmo "마지막 값을 먼저 보이기"〕 실행 중에 마지막 '지금'을 그리는 셸 몫. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36])
class LaunchLookTest {
    @get:Rule
    val compose = createComposeRule()

    @Test
    fun onlyAFreshLaunchWithASavedValueShowsIt() {
        assertTrue(LaunchLookRules.shows(ShellPhase.LAUNCHING, enteredTabs = false, hasLastSeen = true))
        assertFalse("남긴 값이 없으면 지금 실행 화면 그대로", LaunchLookRules.shows(ShellPhase.LAUNCHING, enteredTabs = false, hasLastSeen = false))
        assertFalse("되살아난 실행은 '지금'이 아닌 화면이 설 수 있다", LaunchLookRules.shows(ShellPhase.LAUNCHING, enteredTabs = true, hasLastSeen = true))
        for (phase in listOf(ShellPhase.SIGNED_OUT, ShellPhase.NEEDS_UPDATE, ShellPhase.SIGNED_IN)) {
            assertFalse("$phase", LaunchLookRules.shows(phase, enteredTabs = false, hasLastSeen = true))
        }
    }

    /** 실행 중에는 아무것도 안 눌리고, 덮개가 걷히면 **같은 화면**이 그대로 살아난다(기억한 값이 남는다). */
    @Test
    fun nothingCanBePressedWhileLaunchingAndTheSameScreenComesAlive() {
        var launching by mutableStateOf(true)
        var presses = 0
        var births = 0
        compose.setContent {
            LaunchLookHost(launching) {
                remember { births += 1 }
                Box(Modifier.fillMaxSize().testTag("inside").clickable { presses += 1 })
            }
        }
        compose.onNodeWithTag(LAUNCH_COVER_TAG).assertExists()
        compose.onNodeWithTag("inside").assertDoesNotExist() // 읽기 도구에도 누를 것이 없다
        compose.onRoot().performTouchInput { click() }
        compose.waitForIdle()
        assertEquals(0, presses)
        launching = false
        compose.waitForIdle()
        compose.onNodeWithTag(LAUNCH_COVER_TAG).assertDoesNotExist()
        compose.onNodeWithTag("inside").performTouchInput { click() }
        compose.waitForIdle()
        assertEquals(1, presses)
        assertEquals("화면이 새로 섰다(깜빡인다)", 1, births)
    }

    /** 켜는 첫 순간의 창 바탕 = 앱 바탕색(두 모드) — 어두운 모드에서 하얗게 번쩍이지 않게. */
    @Test
    fun theWindowBackgroundIsTheAppBackgroundInBothModes() {
        val app = ApplicationProvider.getApplicationContext<android.app.Application>()
        for ((night, color) in listOf(Configuration.UI_MODE_NIGHT_NO to AingPalette.background.light, Configuration.UI_MODE_NIGHT_YES to AingPalette.background.dark)) {
            val config = Configuration(app.resources.configuration).apply { uiMode = (uiMode and Configuration.UI_MODE_NIGHT_MASK.inv()) or night }
            val context = app.createConfigurationContext(config)
            fun byte(v: Double) = Math.round(v * 255).toInt()
            assertEquals(android.graphics.Color.rgb(byte(color.r), byte(color.g), byte(color.b)), context.getColor(R.color.aing_window_background))
        }
        val attributes = app.obtainStyledAttributes(R.style.Theme_Aing, intArrayOf(android.R.attr.windowBackground))
        assertEquals(R.color.aing_window_background, attributes.getResourceId(0, 0))
        attributes.recycle()
        val info = app.packageManager.getActivityInfo(android.content.ComponentName(app, MainActivity::class.java), 0)
        assertEquals(R.style.Theme_Aing, info.themeResource)
    }
}
