// 계약: server-contract.md §3-12 · §13-7 app_notice_feed · NT-03 · WBS WP-17 '공지 카드'(제목 · 본문 · 링크 · 닫기) · 가정 A-09 · layout-B.md
//
// 〔판 10 · WP-17〕 지금 탭 맨 위 운영자 공지 한 장 — 데스크톱 오프스크린.
//  ① 스냅숏(밝음 · 어둠): 제목 · 본문 · [링크] · 닫기. 기준선 = 제목 한 글자만 다른 카드. 골든: ui/snapshots/screens/now/desktop/.
//  ② [닫기] → 스토어가 그 id 를 이 계정에 남기고 카드가 사라진다 · [링크] → 서버가 준 주소를 연다 · 링크가 없으면 단추가 없다 · 고를 카드가 없으면 아무것도 안 그린다.
package com.yehsung.aingcheck.ui.screens.now

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.platform.UriHandler
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.notice.AppNoticeCard
import com.yehsung.aingcheck.core.stores.notice.AppNoticeRules
import com.yehsung.aingcheck.core.stores.notice.AppNoticeStore
import com.yehsung.aingcheck.core.wire.models.NoticePlatform
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenTicking
import com.yehsung.aingcheck.ui.screens.settingscommon.DemoFixtures
import com.yehsung.aingcheck.ui.screens.settingscommon.RepoScreenArt
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenHarness
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenScene
import com.yehsung.aingcheck.ui.shop.W4cDesktopSnapshots
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

@OptIn(ExperimentalTestApi::class, ExperimentalCoroutinesApi::class)
class WP17AppNoticeDesktopTest {
    private val art = RepoScreenArt(DesktopSnapshots.DENSITY) { DesktopSnapshots.repoImage(it) }

    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private fun frame(dark: Boolean, content: @Composable () -> Unit): @Composable () -> Unit = {
        CompositionLocalProvider(LocalScreenTicking provides false) {
            ScreenScene(dark, art, Modifier.size(W.dp, H.dp)) { modifier ->
                Box(modifier.background(AingTheme.colors.background).padding(16.dp)) { content() }
            }
        }
    }

    private fun card(title: String = "12월 1일 그룹 개편 안내", link: String? = "https://aing-check.vercel.app/notice") = AppNoticeCard(
        id = "n-1201", title = title,
        body = "12월 1일부터 팀이 그룹으로 바뀌어요. 여러 그룹에 들 수 있고, 지금 탭에서 그룹을 골라 볼 수 있어요.",
        linkURL = link, linkLabel = if (link == null) null else "자세히 보기", teamIDs = emptyList(),
    )

    @Test
    fun noticeCardLight() {
        W4cDesktopSnapshots.check(
            "screens/now", "wp17-app-notice-light", W, H,
            frame(false) { AppNoticeCardView(card(), onDismiss = {}) },
            frame(false) { AppNoticeCardView(card("12월 1일 그룹 개편 안내!"), onDismiss = {}) },
        )
    }

    @Test
    fun noticeCardDark() {
        W4cDesktopSnapshots.check(
            "screens/now", "wp17-app-notice-dark", W, H,
            frame(true) { AppNoticeCardView(card(), onDismiss = {}) },
            frame(true) { AppNoticeCardView(card("12월 1일 그룹 개편 안내!"), onDismiss = {}) },
        )
    }

    @Test
    fun dismissRemembersAndLinkOpensTheServerAddress() = runTest {
        val h = ScreenHarness(this, DemoFixtures(DemoFixtures.base))
        h.override = { r ->
            if (r.path == "/rest/v1/rpc/app_notice_feed") {
                """{"status":"ok","items":[{"v":1,"id":"n-1","title":"점검 안내","body":"오늘 밤 잠깐 멈춰요","link_url":"https://aing-check.vercel.app/n1","link_label":"보러 가기","team_ids":null}]}"""
            } else {
                null
            }
        }
        h.signIn()
        advanceUntilIdle()
        val store = AppNoticeStore(h.context, h.storeScope, NoticePlatform.android)
        store.appDidBecomeActive()
        advanceUntilIdle()
        val opened = ArrayList<String>()
        val uri = object : UriHandler {
            override fun openUri(uri: String) {
                opened += uri
            }
        }
        runComposeUiTest {
            setContent { CompositionLocalProvider(LocalUriHandler provides uri) { frame(false) { AppNoticeSlot(store, emptySet()) }() } }
            waitForIdle()
            onNodeWithText("점검 안내").assertExists()
            onNodeWithTag(AppNoticeTags.LINK).assertExists()
            onNodeWithText("보러 가기").performClick()
            waitForIdle()
            onNodeWithTag(AppNoticeTags.DISMISS).performClick()
            waitForIdle()
            onNodeWithTag(AppNoticeTags.CARD).assertDoesNotExist()
        }
        assertEquals(listOf("https://aing-check.vercel.app/n1"), opened)
        assertEquals(listOf("n-1"), AppNoticeRules.decodeDismissed(h.prefs.getString(AppNoticeRules.dismissedKey(DemoFixtures.DEMO_USER))))
        assertNull(store.visibleNotice(emptySet()))
        // 링크가 없는 공지는 단추가 없다(기준선: 위 카드에는 있었다).
        runComposeUiTest {
            setContent { frame(false) { AppNoticeCardView(card(link = null), onDismiss = {}) }() }
            waitForIdle()
            onNodeWithTag(AppNoticeTags.CARD).assertExists()
            onNodeWithTag(AppNoticeTags.LINK).assertDoesNotExist()
        }
        // 스토어가 없는 조립(시험 · 다른 조립)은 아무것도 그리지 않는다.
        runComposeUiTest {
            setContent { frame(false) { AppNoticeSlot(null, emptySet()) }() }
            waitForIdle()
            onNodeWithTag(AppNoticeTags.CARD).assertDoesNotExist()
        }
    }

    companion object {
        const val W = 380
        const val H = 200
    }
}
