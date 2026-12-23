// 원본: 없음 — 〔판 15 · 결재 #d_UMZl7FceLmbN · #d_XUlH4NKXHOvx〕 받은 확성기 배너 ··· (SPEC .claude/mobile-design-1207/megaphone-report-1212 §2 · §3 · §9).
// 그려진 카드를 잰다: 남의 배너는 누를 것이 둘(··· · ✕) · 내 배너는 하나 · ··· 읽는 이름 '{이름} 신고 · 차단' · ✕ 와 같은 원 44 · 사이 14(중심 사이 44).
// 흐름: ··· 를 열면 그 배너를 붙들고, 항목을 고르면 그 배너만 닫히고 대상(보낸 사람 · 메시지 id)이 부른 쪽에 간다.
package com.yehsung.aingcheck.android.shell

import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.getBoundsInRoot
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithContentDescription
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import com.yehsung.aingcheck.core.rules.text.BlockReportText
import com.yehsung.aingcheck.core.stores.messages.MegaphoneBannerAction
import com.yehsung.aingcheck.core.stores.messages.MegaphoneBannerActionTarget
import com.yehsung.aingcheck.core.stores.messages.MegaphoneBannerStore
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.feature.phone.messages.MegaphoneBannerPhoneText
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36])
class MegaphoneBannerMenuCardTest {
    @get:Rule
    val compose = createComposeRule()

    private val peer = "00000000-0000-4000-8000-0000000000aa"

    /** 보여 주는 시간(1분)은 흐르지 않고, 닫은 뒤 쉬는 0.4초만 곧바로 지난다(다음 장을 띄워 보려고). */
    private fun store() = MegaphoneBannerStore(
        null, CoroutineScope(Dispatchers.Unconfined), null, clock = { SwiftDate(1_800_000_000.0) },
        schedule = { after, fire -> if (after < 1.0) fire() },
    )

    @Test
    fun othersBannerHasMenuBesideCloseOwnBannerDoesNot() {
        val store = store()
        compose.setContent { MegaphoneBannerOverlay(store, me = "00000000-0000-4000-8000-0000000000bb", onAction = { _, _ -> }) }
        store.presentFromPush("mp-1", senderName = "보낸사람", body = "다들 화이팅", senderID = peer)
        compose.waitForIdle()
        compose.onAllNodes(hasClickAction()).assertCountEquals(2)
        compose.onAllNodesWithContentDescription(MegaphoneBannerPhoneText.menuAccessibilityLabel("보낸사람")).assertCountEquals(1)
        compose.onAllNodesWithContentDescription(BlockReportText.menuAccessibilityLabel).assertCountEquals(0)
        val menu = compose.onNodeWithTag(MegaphoneBannerTags.MENU).getBoundsInRoot()
        val close = compose.onNodeWithTag(MegaphoneBannerTags.CLOSE).getBoundsInRoot()
        assertEquals("··· 누르는 자리가 44 가 아니다: $menu", 44f, (menu.right - menu.left).value, 0.5f)
        val centres = ((close.left + close.right) / 2 - (menu.left + menu.right) / 2).value
        assertEquals("··· 와 ✕ 원 중심 사이가 44(원 30 · 사이 14)가 아니다", 44f, centres, 0.5f)
        assertTrue("··· 가 ✕ 왼쪽이 아니다", menu.right <= close.left + 0.5f.let { androidx.compose.ui.unit.Dp(it) })

        store.dismissCurrent()
        store.presentOwn("내 말", senderName = "나")
        compose.waitForIdle()
        assertTrue("전제: 내 배너가 떴다", store.current?.isOwn == true)
        compose.onAllNodesWithTag(MegaphoneBannerTags.MENU).assertCountEquals(0)
        compose.onAllNodes(hasClickAction()).assertCountEquals(1)
    }

    // 기준선: onAction 이 없는 조립(옛 자리)은 ··· 를 그리지 않는다 — 아래 '있다'가 늘 참으로 초록이 되지 않게.
    @Test
    fun noMenuWithoutHandler() {
        val store = store()
        compose.setContent { MegaphoneBannerOverlay(store) }
        store.presentFromPush("mp-1", senderName = "보낸사람", body = "다들 화이팅", senderID = peer)
        compose.waitForIdle()
        compose.onAllNodesWithTag(MegaphoneBannerTags.MENU).assertCountEquals(0)
    }

    @Test
    fun pickingClosesThatBannerAndHandsOverTheTarget() {
        val store = store()
        val picked = mutableListOf<Pair<MegaphoneBannerAction, MegaphoneBannerActionTarget>>()
        compose.setContent { MegaphoneBannerOverlay(store, me = null, onAction = { a, t -> picked += a to t }) }
        store.presentFromPush("mp-1", senderName = "보낸사람", body = "다들 화이팅", senderID = peer, messageID = "msg-1")
        compose.waitForIdle()
        compose.onNodeWithTag(MegaphoneBannerTags.MENU).performClick()
        compose.waitForIdle()
        assertTrue("메뉴를 열었는데 배너를 붙들지 않았다", store.isMenuHeld)
        compose.onAllNodesWithTag(MegaphoneBannerTags.menuItem(MegaphoneBannerAction.report)).assertCountEquals(1)
        compose.onAllNodesWithTag(MegaphoneBannerTags.menuItem(MegaphoneBannerAction.block)).assertCountEquals(1)
        compose.onNodeWithTag(MegaphoneBannerTags.menuItem(MegaphoneBannerAction.report)).performClick()
        compose.waitForIdle()
        assertNull("고르면 그 배너가 먼저 닫혀야 한다(시트를 닫으면 같은 배너가 또 뜨지 않게)", store.current)
        assertFalse("고른 뒤 붙들기가 남았다", store.isMenuHeld)
        assertEquals(1, picked.size)
        val (action, target) = picked.single()
        assertEquals(MegaphoneBannerAction.report, action)
        assertEquals(peer, target.senderID)
        assertEquals("msg-1", target.messageID)
        assertEquals("다들 화이팅", target.body)
    }

    // 없으면: 결과 한 줄이 글자 수(22자)로 4초를 정해, 한 줄로 그려진 긴 글도 4초 · 두 줄로 그려진 짧은 글도 3초가 된다(SPEC §2-3 '두 줄이면 4초').
    @Test
    fun resultLineStaysFourSecondsOnlyWhenDrawnOnTwoLines() {
        assertEquals(3_000L, MegaphoneBannerToastMetrics.showMillis(1))
        assertEquals(4_000L, MegaphoneBannerToastMetrics.showMillis(2))
    }
}
