// 원본: 없음 — 〔판 14 · A48〕 설정 > '내 주간 목표' 누름 시험(데모 서버 · 헤드리스). 설정 줄이 서는 때 · 고르개 → [저장] 본문 · 다시 읽기 · 비우기 · invalid 글.
package com.yehsung.aingcheck.ui.screens.settingscommon

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.ComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.now.WeeklyGoalStore
import com.yehsung.aingcheck.core.wire.models.WeeklyGoalText
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull

@OptIn(ExperimentalTestApi::class, ExperimentalCoroutinesApi::class)
class A48WeeklyGoalDesktopTest {
    private val art = RepoScreenArt(DesktopSnapshots.DENSITY) { DesktopSnapshots.repoImage(it) }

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

    private fun ScreenHarness.bodies(rpc: String): List<String> = requests.filter { it.path == "/rest/v1/rpc/$rpc" }.map { it.bodyText }

    /** 설정 줄: 출시 빌드 · 꺼짐이면 없다(지금 설정 화면) · 디버그 미리 보기면 꺼져 있어도 '내 주간 목표 · 주 30시간' · 누르면 화면을 연다. 켜지면 출시 빌드도 선다. */
    @Test
    fun settingsRowFollowsSwitchAndPreview() {
        val releaseOff = ScreenScenes.me(settings = true, weeklyGoal = ScreenScenes.A48_OFF_30)
        val debugOff = ScreenScenes.me(settings = true, weeklyGoal = ScreenScenes.A48_OFF_30, weeklyGoalPreview = true)
        val releaseOn = ScreenScenes.me(settings = true, weeklyGoal = ScreenScenes.A48_ON_30)
        var opened = 0
        val actions = object : SettingsActions by NoSettingsActions {
            override fun openWeeklyGoal() {
                opened += 1
            }
        }
        runComposeUiTest {
            show { SettingsScreen(releaseOff, AppearanceStore(ScreenMemoryPrefs()), actions, scrollable = true) }
            waitForIdle()
            onNodeWithTag(WeeklyGoalTags.ROW).assertDoesNotExist()
            onNodeWithText(WeeklyGoalText.sectionTitle).assertDoesNotExist()
        }
        runComposeUiTest {
            show { SettingsScreen(debugOff, AppearanceStore(ScreenMemoryPrefs()), actions, scrollable = true) }
            waitForIdle()
            onNodeWithTag(WeeklyGoalTags.ROW).performScrollTo().assertExists()
            onNodeWithText(WeeklyGoalText.hours(30)).assertExists()
            onNodeWithTag(WeeklyGoalTags.ROW).performClick()
            waitForIdle()
            assertEquals(1, opened)
        }
        runComposeUiTest {
            show { SettingsScreen(releaseOn, AppearanceStore(ScreenMemoryPrefs()), actions, scrollable = true) }
            waitForIdle()
            onNodeWithTag(WeeklyGoalTags.ROW).performScrollTo().assertExists()
        }
    }

    /**
     * 내 목표가 없는 사람: 고르개는 고리의 그룹 목표(20)에서 시작 — 열기만 하면 아무것도 쓰지 않는다. [+] → 21 → [저장] → `{"p_hours":21}` 한 번 →
     * 곧바로 21 로 그리고 my_weekly_goal 을 한 번 더 읽는다 → '저장했어요.' → [내 목표 없애기] → `{"p_hours":null}`(키를 빼지 않는다) → '내 목표를 없앴어요.'.
     */
    @Test
    fun saveSendsHoursThenRereadsAndClearSendsExplicitNull() = runTest {
        var answer = ScreenScenes.A48_OFF_NONE
        val h = signedIn { r ->
            when (r.path) {
                "/rest/v1/rpc/my_weekly_goal" -> answer
                "/rest/v1/rpc/my_weekly_goal_set" -> {
                    val cleared = r.bodyText.contains("null")
                    answer = if (cleared) ScreenScenes.A48_OFF_NONE else ScreenScenes.A48_OFF_30.replace("30", "21")
                    """{"status":"ok","goal_hours":${if (cleared) "null" else "21"},"updated_at":"2026-09-17T05:05:00+00:00"}"""
                }
                else -> null
            }
        }
        advanceUntilIdle()
        val store = WeeklyGoalStore(h.context, h.storeScope, preview = true)
        store.load("g-1")
        advanceUntilIdle()
        runComposeUiTest {
            show { WeeklyGoalScreen(store) }
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithTag(WeeklyGoalTags.PREVIEW).assertExists()
            onNodeWithTag(WeeklyGoalTags.VALUE, useUnmergedTree = true).assertTextEquals("20시간")
            onNodeWithText(WeeklyGoalText.noGoalLine).assertExists()
            onNodeWithTag(WeeklyGoalTags.CLEAR).assertDoesNotExist()
            assertEquals(emptyList(), h.bodies("my_weekly_goal_set"), "열기만 해서는 쓰지 않는다")

            onNodeWithContentDescription("늘리기").performClick()
            waitForIdle()
            onNodeWithTag(WeeklyGoalTags.VALUE, useUnmergedTree = true).assertTextEquals("21시간")
            onNodeWithTag(WeeklyGoalTags.SAVE).assertIsEnabled().performClick()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            assertEquals(listOf("""{"p_hours":21}"""), h.bodies("my_weekly_goal_set"))
            assertEquals(2, h.bodies("my_weekly_goal").size, "저장 뒤 한 번 더 읽는다")
            assertEquals(21, store.goal?.goalHours)
            onNodeWithText(WeeklyGoalText.saved).assertExists()
            onNodeWithTag(WeeklyGoalTags.SAVE).assertIsNotEnabled()

            onNodeWithTag(WeeklyGoalTags.CLEAR).performClick()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            assertEquals(listOf("""{"p_hours":21}""", """{"p_hours":null}"""), h.bodies("my_weekly_goal_set"))
            assertEquals(null, store.goal?.goalHours)
            onNodeWithText(WeeklyGoalText.cleared).assertExists()
            onNodeWithTag(WeeklyGoalTags.CLEAR).assertDoesNotExist()
        }
    }

    /** 미리 보기 한 줄은 디버그 빌드 · 꺼짐일 때만 — 켜진 뒤에는 디버그 빌드도 출시 빌드와 같은 화면. */
    @Test
    fun previewLineOnlyWhileSwitchedOff() {
        val on = ScreenScenes.weeklyGoal(ScreenScenes.A48_ON_30, preview = true)
        val off = ScreenScenes.weeklyGoal(ScreenScenes.A48_OFF_30, preview = true)
        runComposeUiTest {
            show { WeeklyGoalScreen(on) }
            waitForIdle()
            onNodeWithTag(WeeklyGoalTags.SAVE).assertExists()
            onNodeWithTag(WeeklyGoalTags.PREVIEW).assertDoesNotExist()
        }
        runComposeUiTest {
            show { WeeklyGoalScreen(off) }
            waitForIdle()
            onNodeWithTag(WeeklyGoalTags.PREVIEW).assertExists()
        }
    }

    /** 서버가 범위 밖이라고 답하면 그룹 목표와 같은 글 한 줄 · 값은 그대로(다시 읽지 않는다). */
    @Test
    fun invalidAnswerShowsRangeLine() = runTest {
        val h = signedIn { r ->
            when (r.path) {
                "/rest/v1/rpc/my_weekly_goal" -> ScreenScenes.A48_OFF_30
                "/rest/v1/rpc/my_weekly_goal_set" -> """{"status":"invalid"}"""
                else -> null
            }
        }
        advanceUntilIdle()
        val store = WeeklyGoalStore(h.context, h.storeScope, preview = true)
        store.load(null)
        advanceUntilIdle()
        runComposeUiTest {
            show { WeeklyGoalScreen(store) }
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithTag(WeeklyGoalTags.VALUE, useUnmergedTree = true).assertTextEquals("30시간")
            onNodeWithContentDescription("줄이기").performClick()
            onNodeWithTag(WeeklyGoalTags.SAVE).performClick()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithText(WeeklyGoalText.invalid).assertExists()
            assertEquals(30, assertNotNull(store.goal).goalHours)
            assertEquals(1, h.bodies("my_weekly_goal").size)
        }
    }
}
