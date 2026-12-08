// 원본: 없음 — 〔판 14 · A45〕 설정 > '로그인한 기기' 누름 시험(데모 서버 · 헤드리스). 설정 메뉴 줄 · 빼기 확인 · 이 기기 로그아웃.
package com.yehsung.aingcheck.ui.screens.settingscommon

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.ComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.me.settingsDidAppear
import com.yehsung.aingcheck.core.wire.models.SignedInDeviceText
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals

@OptIn(ExperimentalTestApi::class, ExperimentalCoroutinesApi::class)
class A45SignedInDevicesDesktopTest {
    private val art = RepoScreenArt(DesktopSnapshots.DENSITY) { DesktopSnapshots.repoImage(it) }
    private val install = "11111111-2222-4333-8444-555555555555"

    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private fun ComposeUiTest.show(content: @Composable () -> Unit) {
        setContent { ScreenScene(false, art, Modifier) { Box(Modifier.size(380.dp, 1400.dp)) { content() } } }
    }

    private fun TestScope.signedIn(override: (RecordedRequest) -> String? = { null }): ScreenHarness {
        val h = ScreenHarness(this, DemoFixtures(DemoFixtures.me), scenario = "me", override = override)
        h.signIn()
        return h
    }

    private fun ScreenHarness.calls(rpc: String): Int = requests.count { it.path == "/rest/v1/rpc/$rpc" }

    /** 다른 기기 [빼기] → 확인(맥이면 한 줄 더) → device_remove 한 번(줄 id + 이 기기 설치 id) → 줄이 빠지고 안내 한 줄. 이 기기 줄엔 [빼기]가 없다. */
    @Test
    fun removeOtherDeviceAsksThenRemoves() = runTest {
        var devices = ScreenScenes.A45_DEVICES
        val h = signedIn { r ->
            when (r.path) {
                "/rest/v1/rpc/my_devices" -> devices
                "/rest/v1/rpc/device_remove" -> """{"status":"ok","device_id":"${ScreenScenes.A45_MAC}","push_stopped":true,"sign_out":"ended"}"""
                else -> null
            }
        }
        advanceUntilIdle()
        val store = h.meStore()
        var signOutAsked = 0
        runComposeUiTest {
            show { SignedInDevicesScreen(store, confirmSignOut = { signOutAsked += 1 }) }
            testScheduler.advanceUntilIdle()
            waitForIdle()
            assertEquals(1, h.calls("my_devices"), "화면을 열면 한 번")
            onNodeWithTag(SignedInDevicesTags.row(ScreenScenes.A45_ANDROID)).assertExists()
            onNodeWithTag(SignedInDevicesTags.remove(ScreenScenes.A45_ANDROID)).assertDoesNotExist()
            onNodeWithText("아이폰").assertExists()
            onNodeWithText(SignedInDeviceText.loggedOut).assertExists()

            // 기준선: 취소하면 아무것도 안 나간다.
            onNodeWithTag(SignedInDevicesTags.remove(ScreenScenes.A45_MAC)).performClick()
            waitForIdle()
            onNodeWithText(SignedInDeviceText.confirmMacLine, substring = true).assertExists()
            onNodeWithText(SignedInDeviceText.cancel).performClick()
            waitForIdle()
            assertEquals(0, h.calls("device_remove"))

            devices = ScreenScenes.A45_DEVICES_NO_MAC
            onNodeWithTag(SignedInDevicesTags.remove(ScreenScenes.A45_MAC)).performClick()
            waitForIdle()
            onNodeWithTag(SignedInDevicesTags.CONFIRM).performClick()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            assertEquals(1, h.calls("device_remove"))
            assertEquals(
                """{"p_device_id":"${ScreenScenes.A45_MAC}","p_installation_id":"$install"}""",
                h.requests.last { it.path == "/rest/v1/rpc/device_remove" }.bodyText,
            )
            onNodeWithTag(SignedInDevicesTags.row(ScreenScenes.A45_MAC)).assertDoesNotExist()
            onNodeWithText(SignedInDeviceText.removedEnded).assertExists()
            assertEquals(2, h.calls("my_devices"), "빼고 나서 다시 읽는다")

            // 이 기기 줄의 [로그아웃]은 설정의 로그아웃 확인 흐름으로(서버 빼기가 아니다).
            onNodeWithTag(SignedInDevicesTags.SIGN_OUT).performClick()
            waitForIdle()
            assertEquals(1, signOutAsked)
            assertEquals(1, h.calls("device_remove"))
        }
    }

    /** 설정: 목록을 받으면 계정 절에 '로그인한 기기 · N대' 줄 → 누르면 화면을 연다. 함수 없는 서버(404)면 줄이 없다. */
    @Test
    fun settingsMenuRowAppearsOnlyWhenServerAnswers() = runTest {
        val h = signedIn { r -> if (r.path == "/rest/v1/rpc/my_devices") ScreenScenes.A45_DEVICES else null }
        advanceUntilIdle()
        val store = h.meStore()
        store.settingsDidAppear()
        advanceUntilIdle()
        var opened = 0
        val actions = object : SettingsActions by NoSettingsActions {
            override fun openSignedInDevices() {
                opened += 1
            }
        }
        runComposeUiTest {
            show { SettingsScreen(store, AppearanceStore(ScreenMemoryPrefs()), actions, scrollable = true) }
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithTag(SignedInDevicesTags.MENU_ROW).performScrollTo().assertExists()
            onNodeWithText("3대").assertExists()
            onNodeWithTag(SignedInDevicesTags.MENU_ROW).performClick()
            waitForIdle()
            assertEquals(1, opened)
        }

        val missing = signedIn()
        advanceUntilIdle()
        val bare = missing.meStore()
        bare.settingsDidAppear()
        advanceUntilIdle()
        assertEquals(1, missing.calls("my_devices"), "물어봤다(404)")
        runComposeUiTest {
            show { SettingsScreen(bare, AppearanceStore(ScreenMemoryPrefs()), NoSettingsActions, scrollable = true) }
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithTag(SettingsTags.SIGN_OUT).performScrollTo().assertExists()
            onNodeWithTag(SignedInDevicesTags.MENU_ROW).assertDoesNotExist()
        }
    }
}
