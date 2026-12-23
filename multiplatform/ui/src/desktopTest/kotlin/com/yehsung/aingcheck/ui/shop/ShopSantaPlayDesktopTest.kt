// 〔12-23 · 대표 #d_V4bzaYoVdSR2〕 상점의 잠긴 산타 칸 → 아래 막대에 [도전]. 미션 화면 산타 줄이 설 때만 —
// 행사가 끝났거나 꺼졌으면 · 여는 길이 없는 조립(Windows 동결)이면 얻는 길 글만 남는다(지금 그대로).
package com.yehsung.aingcheck.ui.shop

import androidx.compose.foundation.layout.size
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.getBoundsInRoot
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.runDesktopComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.santa.SantaBoss
import com.yehsung.aingcheck.core.stores.me.MeStore
import com.yehsung.aingcheck.core.stores.me.selectShopItem
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

@OptIn(ExperimentalTestApi::class)
class ShopSantaPlayDesktopTest {
    private fun boss(state: String = "open", off: Boolean = false, owned: Boolean = false) =
        """{"status":"ok","key":"xmas2026_santa","state":"$state","off":$off,"character_id":"aing_santa","starts_at":"2026-12-22T18:00:00+09:00",""" +
            """"ends_at":"2027-01-07T00:00:00+09:00","owned":$owned,"tries":2,"needs_update":false,"min_protocol":15,"server_now":"2026-12-23T10:11:12.345+09:00"}"""

    private fun shop(boss: String, owned: Boolean = false): MeStore {
        val base = MeScreenFixtures.shopState
        val anchor = "\"characters\": ["
        val at = base.indexOf(anchor)
        require(at >= 0)
        val row = "\n    { \"id\": \"aing_santa\", \"price\": 2010, \"owned\": $owned, \"gacha_only\": true, \"gift_only\": true },"
        val json = base.substring(0, at + anchor.length) + row + base.substring(at + anchor.length)
        return loadedMeStore(MeScene(shopState = json, santaBoss = boss), drawable = MeScreenFixtures.androidPortraits + SantaBoss.characterID)
    }

    private fun bar(store: MeStore, onPlay: (() -> Unit)?, check: androidx.compose.ui.test.ComposeUiTest.() -> Unit) = runDesktopComposeUiTest(390, 800) {
        setContent { AingTheme(dark = false) { MeShopScreen(store, onBack = {}, onOpenMachine = {}, modifier = Modifier.size(390.dp, 800.dp), onPlaySanta = onPlay) } }
        waitForIdle()
        onAllNodesWithTag(ShopTags.SANTA_PLAY).assertCountEquals(0)
        store.selectShopItem(SantaBoss.characterID)
        waitForIdle()
        check()
    }

    @Test
    fun lockedSantaOffersTheChallenge() {
        var opened = 0
        bar(shop(boss()), { opened++ }) {
            assertEquals(1, onAllNodesWithText("산타 보스를 잡으면 받아요", useUnmergedTree = true).fetchSemanticsNodes().size)
            val b = onNodeWithTag(ShopTags.SANTA_PLAY).getBoundsInRoot()
            assertTrue((b.bottom - b.top).value >= 44f, "누르는 높이가 44 보다 작다")
            onNodeWithTag(ShopTags.SANTA_PLAY).performClick()
            waitForIdle()
            assertEquals(1, opened)
        }
    }

    @Test
    fun noChallengeWhenClosedOrWithoutTheScreen() {
        for (closed in listOf(boss(off = true), boss(state = "ended"), boss(state = "soon"))) bar(shop(closed), {}) {
            onAllNodesWithTag(ShopTags.SANTA_PLAY).assertCountEquals(0)
            assertEquals(1, onAllNodesWithText("산타 보스를 잡으면 받아요", useUnmergedTree = true).fetchSemanticsNodes().size, "얻는 길 글은 남는다")
        }
        bar(shop(boss()), null) { onAllNodesWithTag(ShopTags.SANTA_PLAY).assertCountEquals(0) }
        bar(shop(boss(owned = true), owned = true), {}) { onAllNodesWithTag(ShopTags.SANTA_PLAY).assertCountEquals(0) }
    }
}
