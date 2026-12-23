// 〔판 16 다음 · 미룬 A15〕 [이의 신청]: 정지 중(LocalSuspensionAppeal 값이 있음)일 때만 — '정지로 막혔다' 안내 줄 옆에 저절로 서고
// (다른 안내 줄에는 없다), 제보 화면 맨 위 한 줄에서 누르면 그 자리에서 종류 '요청' · 머리 채움 · 쓰기 칸에 초점.
package com.yehsung.aingcheck.ui.screens.me

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.ComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.text.MessageNoticeText
import com.yehsung.aingcheck.core.stores.games.DuelGroupText
import com.yehsung.aingcheck.core.stores.me.SuspensionAppeal
import com.yehsung.aingcheck.core.wire.models.FeedbackKind
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import com.yehsung.aingcheck.ui.components.kit.InlineNotice
import com.yehsung.aingcheck.ui.components.kit.LocalSuspensionAppeal
import com.yehsung.aingcheck.ui.components.kit.NoticeTone
import com.yehsung.aingcheck.ui.components.kit.SuspensionAppealTags
import com.yehsung.aingcheck.ui.screens.settingscommon.DemoFixtures
import com.yehsung.aingcheck.ui.screens.settingscommon.RepoScreenArt
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenHarness
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenScene
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse

@OptIn(ExperimentalTestApi::class, ExperimentalCoroutinesApi::class)
class A15SuspensionAppealDesktopTest {
    private val art = RepoScreenArt(DesktopSnapshots.DENSITY) { DesktopSnapshots.repoImage(it) }

    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private fun ComposeUiTest.show(content: @Composable () -> Unit) {
        setContent { ScreenScene(false, art, Modifier) { Box(Modifier.size(380.dp, 900.dp)) { content() } } }
    }

    private fun TestScope.signedIn(): ScreenHarness {
        val h = ScreenHarness(this, DemoFixtures(DemoFixtures.me), scenario = "me")
        h.signIn()
        return h
    }

    @Test
    fun onlySuspensionLinesGetTheButtonAndOnlyWhileSuspended() = runComposeUiTest {
        var taps = 0
        var suspended by mutableStateOf(false)
        show {
            CompositionLocalProvider(LocalSuspensionAppeal provides (if (suspended) ({ taps += 1 }) else null)) {
                Column {
                    InlineNotice(MessageNoticeText.suspended, tone = NoticeTone.Warning)
                    InlineNotice(DuelGroupText.suspended, tone = NoticeTone.Warning)
                    InlineNotice("상대가 집중 중이에요", tone = NoticeTone.Info)
                }
            }
        }
        waitForIdle()
        onAllNodesWithTag(SuspensionAppealTags.ACTION).assertCountEquals(0)
        suspended = true
        waitForIdle()
        onAllNodesWithTag(SuspensionAppealTags.ACTION).assertCountEquals(2)
        onAllNodesWithTag(SuspensionAppealTags.ACTION)[0].performClick()
        assertEquals(1, taps)
    }

    @Test
    fun theFeedbackTopLineFillsTheHeadInPlace() = runTest {
        val h = signedIn()
        advanceUntilIdle()
        val store = h.meStore()
        store.feedbackDraft = "갑자기 막혔어요"
        runComposeUiTest {
            var suspended by mutableStateOf(false)
            show {
                CompositionLocalProvider(LocalSuspensionAppeal provides (if (suspended) ({}) else null)) {
                    FeedbackScreen(store, h.storeScope)
                }
            }
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithTag(SuspensionAppealTags.FEEDBACK_LINE).assertDoesNotExist()
            suspended = true
            waitForIdle()
            onNodeWithTag(SuspensionAppealTags.FEEDBACK_LINE).assertExists()
            onNodeWithText(SuspensionAppeal.feedbackLine).assertExists()
            onNodeWithTag(SuspensionAppealTags.ACTION).performClick()
            waitForIdle()
            assertEquals(FeedbackKind.request, store.feedbackKind)
            assertEquals("이용 정지 이의: 갑자기 막혔어요", store.feedbackDraft)
            assertFalse(store.feedbackAppealFocusPending, "화면이 한 번 읽고 끈다")
            onNodeWithTag(FeedbackTags.EDITOR).assertIsFocused()
            onNodeWithTag(SuspensionAppealTags.ACTION).performClick()
            waitForIdle()
            assertEquals("이용 정지 이의: 갑자기 막혔어요", store.feedbackDraft, "두 번 눌러도 머리 하나")
        }
    }
}
