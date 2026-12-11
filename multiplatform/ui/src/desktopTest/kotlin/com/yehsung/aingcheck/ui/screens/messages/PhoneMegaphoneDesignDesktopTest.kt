// 계약: .claude/mobile-design-1207/handoff/ios-to-android-1211.md §5(아이폰 445dabe8) · 상시 #r_HxsSbcUerv2o(두 모드 구성 하나)
// 〔새 디자인 3단계 · 확성기〕 폰 그림(isPhone) — 보내기 시트(입력칸 C22 · 글꼴 토큰) · 지난 확성기(얼굴 40 · 사이 12 · 이름 type16 · 시각 type12 label3Text)를
// 두 모드로 그려 기준 그림과 대조한다. Windows 길(isPhone 거짓)은 wp14-* 기준 그림이 그대로 지킨다.
// 기준 그림 = ui/snapshots/screens/messages/desktop/phone-megaphone-{sheet,feed}-{dark,light}.png.
package com.yehsung.aingcheck.ui.screens.messages

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.messages.MessagesStore
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenTicking
import com.yehsung.aingcheck.ui.screens.settingscommon.RepoScreenArt
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenScene
import com.yehsung.aingcheck.ui.shop.W4cDesktopSnapshots
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue
import kotlinx.coroutines.ExperimentalCoroutinesApi

@OptIn(ExperimentalTestApi::class, ExperimentalCoroutinesApi::class)
class PhoneMegaphoneDesignDesktopTest {
    private val art = RepoScreenArt(DesktopSnapshots.DENSITY) { DesktopSnapshots.repoImage(it) }

    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private fun frame(dark: Boolean, heightDp: Int, content: @Composable () -> Unit): @Composable () -> Unit = {
        CompositionLocalProvider(LocalScreenTicking provides false) {
            ScreenScene(dark, art, Modifier.size(W.dp, heightDp.dp)) { modifier ->
                Box(modifier.background(AingTheme.colors.background)) { content() }
            }
        }
    }

    private fun sheetStore(second: String) =
        WP14Scenes.store(groups = WP14Scenes.twoGroups(second), select = "g-2", draft = "오늘 저녁 8시에 그룹 대항 오목 한 판 해요!")

    private fun feedStore(ownerOfSecond: Boolean) = WP14Scenes.store(
        groups = listOf(WP14Scenes.group("g-1", "소마 15기"), WP14Scenes.group("g-2", "주말 스터디", role = if (ownerOfSecond) "owner" else "member")),
        select = "g-2",
        feed = listOf(
            WP14Scenes.feedRow("x1", 12, "g-2", name = "민트"),
            WP14Scenes.feedRow("x2", 40, "g-1", name = "보리", sender = "d0000000-0000-4000-8000-0000000000a3"),
            WP14Scenes.feedRow("x3", 90, "g-2", name = "탈퇴한 사용자", sender = null, deleted = true),
        ),
    )

    private fun sheet(store: MessagesStore, dark: Boolean) = frame(dark, SHEET_H) { MessagesMegaphoneSheet(store, rubyBalance = 100, onClose = {}, isPhone = true) }
    private fun feed(store: MessagesStore, dark: Boolean) = frame(dark, FEED_H) { MessagesMegaphoneFeedPage(store, onBack = {}, isPhone = true) }

    private fun sheetShot(dark: Boolean) = W4cDesktopSnapshots.check(
        "screens/messages", "phone-megaphone-sheet-${mode(dark)}", W, SHEET_H,
        sheet(sheetStore("주말 스터디"), dark), sheet(sheetStore("주말 스터디반"), dark),
    )

    private fun feedShot(dark: Boolean) = W4cDesktopSnapshots.check(
        "screens/messages", "phone-megaphone-feed-${mode(dark)}", W, FEED_H,
        feed(feedStore(ownerOfSecond = true), dark), feed(feedStore(ownerOfSecond = false), dark),
    )

    @Test fun sheetDark() = sheetShot(true)
    @Test fun sheetLight() = sheetShot(false)
    @Test fun feedDark() = feedShot(true)
    @Test fun feedLight() = feedShot(false)

    /** 지난 확성기 폰 줄: 얼굴 40 · 얼굴과 글 사이 12(Windows 길은 32 · 10 그대로). */
    @Test
    fun phoneFeedRowFaceIs40WithGap12AndWindowsKeeps32() {
        val store = feedStore(ownerOfSecond = true)
        fun faceAndName(isPhone: Boolean): Pair<Float, Float> {
            var out = 0f to 0f
            runComposeUiTest {
                setContent { frame(false, FEED_H) { MessagesMegaphoneFeedPage(store, onBack = {}, isPhone = isPhone) }() }
                waitForIdle()
                val row = onNodeWithTag(MessagesTags.megaphoneFeedRow("x1")).fetchSemanticsNode().boundsInRoot
                val name = onNodeWithText("민트", useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
                val d = density.density
                out = (name.left - row.left) / d to row.height / d
            }
            return out
        }
        val phone = faceAndName(true)
        val windows = faceAndName(false)
        // 이름 시작 = 카드 안쪽 여백 + 얼굴 + 사이.
        assertEquals(phone.first - windows.first, (40f + 12f) - (32f + 10f), 0.5f, "폰 얼굴 · 사이가 40 · 12 가 아니다(폰 $phone · Windows $windows)")
        assertTrue(phone.second >= windows.second, "폰 줄이 Windows 줄보다 낮다(얼굴 40 인데)")
    }

    private fun mode(dark: Boolean) = if (dark) "dark" else "light"

    private companion object {
        const val W = 380
        const val SHEET_H = 640
        const val FEED_H = 640
    }
}
