// 〔판 16 다음 · 미룬 A11 · 대표 #d_tovf0RgIypgx〕 설정 > 집중 모드 '시간 정해 두기' — 데모 서버 · 헤드리스.
// 없으면: 스위치가 꺼진 서버에도 줄이 서거나 · 예약으로 켜졌는데 '정한 시간이라 7:00까지'가 안 보이거나 · 자정을 넘는데 '다음 날'이 없거나 ·
// 요일을 다 끄고도 [저장]이 눌리거나 · [정한 시간 끄기]가 값을 지우거나(enabled 만 false 여야 한다) · 두 모드의 화면 구성이 갈린다.
package com.yehsung.aingcheck.ui.screens.settingscommon

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.ComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.messages.FocusScheduleText
import com.yehsung.aingcheck.core.stores.messages.MessagesStore
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import com.yehsung.aingcheck.ui.shop.W4cDesktopSnapshots
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals

@OptIn(ExperimentalTestApi::class, ExperimentalCoroutinesApi::class)
class A11FocusScheduleDesktopTest {
    private val art = RepoScreenArt(DesktopSnapshots.DENSITY) { DesktopSnapshots.repoImage(it) }

    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private fun ComposeUiTest.show(content: @Composable () -> Unit) {
        setContent { ScreenScene(false, art, Modifier) { Box(Modifier.size(380.dp, 1400.dp)) { content() } } }
    }

    private class Rig(val h: ScreenHarness, val store: MessagesStore) {
        fun saves(): List<String> = h.requests.filter { it.path == "/rest/v1/rpc/set_focus_schedule" }.map { it.bodyText }
    }

    private suspend fun TestScope.rig(read: String = ON_BY_SCHEDULE, save: (RecordedRequest) -> String = { ON_BY_SCHEDULE }): Rig {
        val h = ScreenHarness(this, DemoFixtures(DemoFixtures.base))
        h.serverMode = TestServerMode.group
        h.override = { r ->
            when {
                r.rpcName == ServerModeFixtures.APP_BOOTSTRAP ->
                    ServerModeFixtures.withServerBundle(ServerModeFixtures.appBootstrap(TestServerMode.group), ServerModeFixtures.FOCUS_BUNDLE)
                r.rpcName == "my_focus_schedule" -> read
                r.rpcName == "set_focus_schedule" -> save(r)
                r.method == "GET" && r.path == "/rest/v1/profiles" && r.query.any { it.second == "focus_mode" } -> """[{"focus_mode":true}]"""
                else -> null
            }
        }
        h.signIn()
        advanceUntilIdle()
        val store = MessagesStore(h.context, h.storeScope, ScreenTestCollation, newLocalID = { "local-1" }, focusSendGate = true)
        store.appDidBecomeActive()
        store.focusSettingsDidAppear()
        advanceUntilIdle()
        return Rig(h, store)
    }

    /** 설정: 예약을 받는 서버면 집중 모드 줄 아래 '시간 정해 두기 · 평일 22:00 ~ 7:00' › · 설명 자리 '정한 시간이라 7:00까지 켜져 있어요'. 꺼진 서버는 줄이 없다. */
    @Test
    fun settingsRowFollowsTheServerAndOpensTheScreen() = runTest {
        val r = rig()
        val me = r.h.meStore()
        var opened = 0
        val actions = object : SettingsActions by NoSettingsActions {
            override fun openFocusSchedule() {
                opened += 1
            }
        }
        runComposeUiTest {
            show { SettingsScreen(me, AppearanceStore(ScreenMemoryPrefs()), actions, scrollable = true, focus = r.store) }
            waitForIdle()
            onNodeWithTag(FocusScheduleTags.ROW).performScrollTo().assertExists()
            onNodeWithText("평일 22:00 ~ 7:00").assertExists()
            onNodeWithText("정한 시간이라 7:00까지 켜져 있어요").assertExists()
            onNodeWithTag(FocusScheduleTags.ROW).performClick()
            waitForIdle()
            assertEquals(1, opened)
        }
        // 기준선: 스위치가 꺼진 서버(not_enabled) — 줄도 설명도 지금 그대로.
        val off = rig(read = """{"status":"not_enabled"}""")
        val me2 = off.h.meStore()
        runComposeUiTest {
            show { SettingsScreen(me2, AppearanceStore(ScreenMemoryPrefs()), NoSettingsActions, scrollable = true, focus = off.store) }
            waitForIdle()
            onNodeWithTag(SettingsTags.FOCUS_MODE).performScrollTo().assertExists()
            onNodeWithTag(FocusScheduleTags.ROW).assertDoesNotExist()
            onNodeWithText("정한 시간이라 7:00까지 켜져 있어요").assertDoesNotExist()
        }
    }

    /** 화면: 저장된 값으로 선다 · 자정을 넘으면 '다음 날' · 요일을 다 끄면 [저장] 잠김 · [저장]은 분 · 요일 비트 · [정한 시간 끄기]는 값을 남기고 enabled false. */
    @Test
    fun screenSavesKoreanMinutesAndTurnOffKeepsTheValues() = runTest {
        val r = rig()
        var closed = 0
        runComposeUiTest {
            show { FocusScheduleScreen(r.store, onClose = { closed += 1 }, scrollable = false) }
            waitForIdle()
            onNodeWithText("22:00").assertExists()
            onNodeWithText("7:00").assertExists()
            onNodeWithTag(FocusScheduleTags.NEXT_DAY).assertExists()
            // 평일(월~금) 끄기 → 요일 없음 → [저장] 잠김.
            for (i in 0..4) onNodeWithTag(FocusScheduleTags.day(i)).performClick()
            waitForIdle()
            onNodeWithTag(FocusScheduleTags.SAVE).assertIsNotEnabled()
            // 토 · 일 켜기 → 주말.
            onNodeWithTag(FocusScheduleTags.day(5)).performClick()
            onNodeWithTag(FocusScheduleTags.day(6)).performClick()
            waitForIdle()
            onNodeWithTag(FocusScheduleTags.SAVE).assertIsEnabled().performClick()
            testScheduler.advanceUntilIdle()
            waitForIdle()
        }
        assertEquals(listOf("""{"p_start_min":1320,"p_end_min":420,"p_days":96,"p_enabled":true}"""), r.saves())
        assertEquals(1, closed, "저장되면 설정으로 돌아간다")

        val again = rig()
        runComposeUiTest {
            show { FocusScheduleScreen(again.store, onClose = {}, scrollable = false) }
            waitForIdle()
            onNodeWithTag(FocusScheduleTags.TURN_OFF).performClick()
            testScheduler.advanceUntilIdle()
            waitForIdle()
        }
        assertEquals(listOf("""{"p_start_min":1320,"p_end_min":420,"p_days":31,"p_enabled":false}"""), again.saves())
    }

    /** 두 모드 실제 그림(구성은 같고 색만 다르다 — #r_HxsSbcUerv2o). 기준선 = 같은 값인데 예약이 꺼져 있다([정한 시간 끄기]가 없다). */
    @Test fun screenDark() = runTest { shot(dark = true) }

    @Test fun screenLight() = runTest { shot(dark = false) }

    private suspend fun TestScope.shot(dark: Boolean) {
        val weekdays = rig()
        val savedOff = rig(read = ON_BY_SCHEDULE.replace("\"enabled\":true", "\"enabled\":false"))
        W4cDesktopSnapshots.check(
            "focus-schedule", if (dark) "screen-dark" else "screen-light", W, H,
            W4cDesktopSnapshots.frame(dark, W, H) { FocusScheduleScreen(weekdays.store, onClose = {}, scrollable = false) },
            W4cDesktopSnapshots.frame(dark, W, H) { FocusScheduleScreen(savedOff.store, onClose = {}, scrollable = false) },
        )
    }

    private companion object {
        const val W = 390
        const val H = 560
        const val ON_BY_SCHEDULE =
            """{"status":"ok","schedule":{"start_min":1320,"end_min":420,"days":31,"enabled":true},"focus_mode":true,"by_schedule":true,""" +
                """"until":"2026-12-19T07:00:00+09:00"}"""
    }
}
