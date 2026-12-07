// 원본: 없음 — 〔판 14 · B10 · #d_SYtpjKuTFxfA〕 앱 안 새 글 배너 카드(MessageBannerOverlay)를 그려서 잰다:
// 글(알림과 같은 제목 · 서식 기호를 벗긴 본문) · 누르면 그 대화 · [닫기]와 위로 쓸기는 열지 않고 닫기 · 화면 읽기 라벨 · TalkBack 이 켜져 있으면 저절로 안 닫힘.
package com.yehsung.aingcheck.android.shell

import android.view.accessibility.AccessibilityManager
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipeUp
import androidx.test.core.app.ApplicationProvider
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.feature.phone.messages.MessageBanner
import com.yehsung.aingcheck.feature.phone.messages.MessageBannerStore
import com.yehsung.aingcheck.feature.phone.messages.MessageBannerText
import com.yehsung.aingcheck.feature.phone.push.PhonePushContent
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

@OptIn(ExperimentalCoroutinesApi::class)
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36], qualifiers = "w393dp-h852dp")
class MessageBannerCardTest {
    @get:Rule
    val compose = createComposeRule()

    private val at = SwiftDate.fromReferenceDate(800_000_000.0)
    private val dm = MessageBanner(PhonePushContent.Message("p-1"), "하늘", "**오늘** 저녁 같이 먹어요", at)

    private fun rig(): Pair<MessageBannerStore, MutableList<PhonePushContent>> {
        val scope = TestScope()
        val store = MessageBannerStore(scope) { at }
        val opened = mutableListOf<PhonePushContent>()
        store.onOpen = { opened += it }
        compose.setContent { MessageBannerOverlay(store, avatarURL = { null }, groupPhotoPath = { null }) }
        return store to opened
    }

    @Test
    fun cardShowsTheNotificationWordsAndTapOpensThatConversation() {
        val (store, opened) = rig()
        store.present(dm)
        compose.waitForIdle()
        compose.onAllNodesWithTag(MessageBannerTags.CARD).assertCountEquals(1)
        compose.onAllNodesWithText("하늘").assertCountEquals(1)
        compose.onAllNodesWithText("오늘 저녁 같이 먹어요").assertCountEquals(1)
        compose.onAllNodesWithText("**", substring = true).assertCountEquals(0)
        compose.onAllNodesWithText(MessageBannerText.close).assertCountEquals(1)

        compose.onNodeWithTag(MessageBannerTags.CARD).performClick()
        compose.waitForIdle()
        assertNull("누르면 닫힌다", store.current)
        assertEquals(listOf<PhonePushContent>(PhonePushContent.Message("p-1")), opened)
    }

    @Test
    fun closeAndSwipeUpDismissWithoutOpening() {
        val (store, opened) = rig()
        store.present(dm)
        compose.waitForIdle()
        compose.onNodeWithTag(MessageBannerTags.CLOSE).performClick()
        compose.waitForIdle()
        assertNull(store.current)

        store.present(dm.copy(content = PhonePushContent.TeamChat("t-1"), title = "소마 그룹", body = "민지: 회의 5분 전"))
        compose.waitForIdle()
        assertNotNull(store.current)
        compose.onNodeWithTag(MessageBannerTags.CARD).performTouchInput { swipeUp() }
        compose.waitForIdle()
        assertNull("위로 쓸면 닫힌다", store.current)
        assertEquals("[닫기] · 쓸기는 대화를 열지 않는다", emptyList<PhonePushContent>(), opened)
    }

    @Test
    fun screenReaderReadsTheSameWordsOffersOpenAndHoldsTheBanner() {
        val manager = ApplicationProvider.getApplicationContext<android.content.Context>().getSystemService(AccessibilityManager::class.java)
        shadowOf(manager).setTouchExplorationEnabled(true)
        val (store, _) = rig()
        compose.waitForIdle()
        assertTrue("오버레이가 TalkBack 켬 여부를 스토어에 안 넘긴다", store.holdsAutoDismiss())
        store.present(dm)
        compose.waitForIdle()
        val config = compose.onNodeWithTag(MessageBannerTags.CARD).fetchSemanticsNode().config
        assertEquals("하늘, 오늘 저녁 같이 먹어요", config.getOrNull(SemanticsProperties.ContentDescription)?.joinToString())
        assertEquals(LiveRegionMode.Polite, config.getOrNull(SemanticsProperties.LiveRegion))
        assertEquals(MessageBannerText.openAction, config.getOrNull(SemanticsActions.OnClick)?.label)
        shadowOf(manager).setTouchExplorationEnabled(false)
        compose.waitForIdle()
        assertTrue("끄면 다시 센다", !store.holdsAutoDismiss())
    }
}
