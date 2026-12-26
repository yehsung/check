// 〔B5 · 새 디자인 동작 바뀜 — 대표 #d_UZXsEuAZkARC〕 상점 사기 확인 = 아래 확인 시트(C20). 고르는 것 · 결과 · 문구는 그대로.
package com.yehsung.aingcheck.ui.shop

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.me.MeCharacterName
import com.yehsung.aingcheck.core.stores.me.MeText
import com.yehsung.aingcheck.core.stores.me.selectShopItem
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import com.yehsung.aingcheck.ui.components.kit.ConfirmSheetTags
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenTicking
import com.yehsung.aingcheck.ui.screens.settingscommon.RepoScreenArt
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenScene
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

@OptIn(ExperimentalTestApi::class)
class ShopBuyConfirmSheetDesktopTest {
    private val art = RepoScreenArt(DesktopSnapshots.DENSITY) { DesktopSnapshots.repoImage(it) }

    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    /** 사기 단추 → 아래 확인 시트(제목 · 설명 · [구매하기] 주 단추). 취소 = 안 삼 · [구매하기] = 사기 시작(지금과 같은 한 곳 `confirmPurchase`). */
    @Test
    fun buyAsksInABottomSheetAndOnlyConfirmBuys() {
        val store = loadedMeStore(MeScene())
        val balance = requireNotNull(store.rubyBalance)
        val row = store.shopCharacters.first { it.owned != true && it.gachaOnly != true && it.giftOnly != true && (it.price ?: Long.MAX_VALUE) <= balance }
        runComposeUiTest {
            setContent {
                CompositionLocalProvider(LocalScreenTicking provides false) {
                    ScreenScene(false, art, Modifier.size(390.dp, 844.dp)) { modifier ->
                        Box(modifier.background(AingTheme.colors.background)) { MeShopScreen(store, onBack = {}, onOpenMachine = {}) }
                    }
                }
            }
            waitForIdle()
            onNodeWithTag(ShopTags.tile(row.id)).performScrollTo().performClick()
            waitForIdle()
            onNodeWithTag(ShopTags.BUY).assertIsEnabled().performClick()
            waitForIdle()
            onNodeWithTag(ConfirmSheetTags.SHEET).assertExists()
            onNodeWithTag(ConfirmSheetTags.TITLE).assertTextEquals(MeText.purchaseConfirmTitle(MeCharacterName.display(row.id)))
            onNodeWithTag(ConfirmSheetTags.MESSAGE).assertTextEquals(MeText.purchaseConfirmMessage(requireNotNull(row.price), balance))
            onNodeWithTag(ConfirmSheetTags.CONFIRM).assertTextEquals(MeText.buyAction)
            onNodeWithTag(ConfirmSheetTags.CANCEL).performClick()
            waitForIdle()
            onNodeWithTag(ConfirmSheetTags.SHEET).assertDoesNotExist()
            assertNull(store.purchasingID, "취소는 사지 않는다")
            onNodeWithTag(ShopTags.BUY).performClick()
            waitForIdle()
            onNodeWithTag(ConfirmSheetTags.CONFIRM).performClick()
            waitForIdle()
            onNodeWithTag(ConfirmSheetTags.SHEET).assertDoesNotExist()
        }
        assertEquals(row.id, store.purchasingID, "[구매하기]가 사기를 시작했다")
    }

    /** 창을 연 사이 고른 것이 풀리면(이미 산 것으로 밝혀졌을 때) 창이 접히고, 다른 것을 골라도 저절로 다시 뜨지 않는다. */
    @Test
    fun theSheetClosesWhenThePickIsClearedUnderneath() {
        val store = loadedMeStore(MeScene())
        val balance = requireNotNull(store.rubyBalance)
        val row = store.shopCharacters.first { it.owned != true && it.gachaOnly != true && it.giftOnly != true && (it.price ?: Long.MAX_VALUE) <= balance }
        runComposeUiTest {
            setContent {
                CompositionLocalProvider(LocalScreenTicking provides false) {
                    ScreenScene(false, art, Modifier.size(390.dp, 844.dp)) { modifier ->
                        Box(modifier.background(AingTheme.colors.background)) { MeShopScreen(store, onBack = {}, onOpenMachine = {}) }
                    }
                }
            }
            waitForIdle()
            onNodeWithTag(ShopTags.tile(row.id)).performScrollTo().performClick()
            waitForIdle()
            onNodeWithTag(ShopTags.BUY).performClick()
            waitForIdle()
            onNodeWithTag(ConfirmSheetTags.SHEET).assertExists()
            runOnIdle { store.selectShopItem(row.id) } // 고른 것이 풀린다
            waitForIdle()
            onNodeWithTag(ConfirmSheetTags.SHEET).assertDoesNotExist()
            runOnIdle { store.selectShopItem(row.id) }
            waitForIdle()
            onNodeWithTag(ConfirmSheetTags.SHEET).assertDoesNotExist()
        }
    }
}
