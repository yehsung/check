// 원본: Sources/CheckMobileKit/Groups/GroupDepartureNoticeOverlay.swift(아이폰 1.0.24 19e842e0 — B43)
// 〔판 14 · B43〕 내보내짐 · 해산 한 줄 덮개: 탭 막대 위 · 4초 뒤 스스로 닫힘 · 누르면 닫힘 · 화면 읽기가 바로 읽는 자리(live region).
// 그려진 덮개를 잰다 — 판정(언제 · 어떤 말)은 GroupDepartureNoticeTest 몫.
package com.yehsung.aingcheck.android.shell

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.getBoundsInRoot
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36], qualifiers = "w393dp-h852dp")
class GroupDepartureNoticeOverlayTest {
    @get:Rule
    val compose = createComposeRule()

    private val line = "‘주말 스터디’ 그룹에서 나가게 됐어요"

    private fun show(tabBarShown: Boolean = true, onDismiss: (String) -> Unit = {}): () -> String? {
        var text by mutableStateOf<String?>(line)
        compose.setContent {
            Box(Modifier.fillMaxSize().testTag("root")) {
                GroupDepartureNoticeOverlay(
                    text = text,
                    tabBarShown = tabBarShown,
                    onDismiss = { onDismiss(it); if (text == it) text = null },
                    modifier = Modifier.align(Alignment.BottomCenter),
                )
            }
        }
        return { text }
    }

    @Test
    fun closesByItselfAfterFourSeconds() {
        compose.mainClock.autoAdvance = false
        val dismissed = mutableListOf<String>()
        val text = show(onDismiss = { dismissed += it })
        compose.mainClock.advanceTimeBy(300)
        compose.onNodeWithText(line).assertExists()
        compose.mainClock.advanceTimeBy(GroupDepartureNoticeMetrics.SHOW_MILLIS - 600)
        assertEquals("4초 전에 닫혔다", emptyList<String>(), dismissed)
        compose.mainClock.advanceTimeBy(600)
        assertEquals(listOf(line), dismissed)
        assertEquals(null, text())
        compose.mainClock.advanceTimeBy(500)
        compose.onAllNodesWithTag(GroupDepartureNoticeMetrics.TAG).assertCountEquals(0)
    }

    @Test
    fun tapClosesAndScreenReaderReadsIt() {
        val dismissed = mutableListOf<String>()
        show(onDismiss = { dismissed += it })
        compose.waitForIdle()
        val node = compose.onNodeWithTag(GroupDepartureNoticeMetrics.TAG)
        assertEquals("화면 읽기가 나타나는 순간 읽는다", LiveRegionMode.Polite, node.fetchSemanticsNode().config.getOrNull(SemanticsProperties.LiveRegion))
        node.performClick()
        compose.waitForIdle()
        assertEquals(listOf(line), dismissed)
    }

    @Test
    fun sitsAboveTheTabBarAndLowerWhenTheBarIsHidden() {
        val root = { compose.onNodeWithTag("root").getBoundsInRoot() }
        show(tabBarShown = true)
        compose.waitForIdle()
        val withBar = compose.onNodeWithTag(GroupDepartureNoticeMetrics.TAG).getBoundsInRoot()
        assertTrue("탭 막대(56)를 가린다 $withBar", withBar.bottom <= root().bottom - ShellTabMetrics.barHeight)
        assertTrue("화면 밖 $withBar", withBar.left >= root().left && withBar.right <= root().right)
    }

    @Test
    fun withoutTheBarItSitsNearTheBottom() {
        val root = { compose.onNodeWithTag("root").getBoundsInRoot() }
        show(tabBarShown = false)
        compose.waitForIdle()
        val noBar = compose.onNodeWithTag(GroupDepartureNoticeMetrics.TAG).getBoundsInRoot()
        assertTrue("막대가 없는데 막대 자리만큼 떴다 $noBar", noBar.bottom > root().bottom - ShellTabMetrics.barHeight)
    }
}
