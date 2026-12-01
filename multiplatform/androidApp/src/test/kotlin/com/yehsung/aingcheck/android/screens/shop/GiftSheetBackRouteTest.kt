// 〔다음 판 · 대표 #d_QR1TSc3nIagn — 판 10 심사 계정 확인(11-28) 때 본 것〕 로그인 때 뜬 선물 창에서 시스템 뒤로 가기를 누르면 창만 닫혀야 한다.
// 두 길을 잰다: ① 창(대화상자)이 뒤로를 받는 보통 길 ② 창이 받지 못해 뒤로가 액티비티로 온 길(판 10 에서 앱이 나간 길) — 셸의 탭 첫 화면처럼
// 내비게이션이 뺄 것이 없을 때 액티비티가 끝나지 않아야 한다. Robolectric · 창 없음.
package com.yehsung.aingcheck.android.screens.shop

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.Text
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.runAndroidComposeUiTest
import androidx.test.espresso.Espresso
import com.yehsung.aingcheck.ui.shop.MeScene
import com.yehsung.aingcheck.ui.shop.MeScreenFixtures
import com.yehsung.aingcheck.ui.shop.loadedMeStore
import com.yehsung.aingcheck.ui.theme.AingTheme
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = "w400dp-h800dp-xhdpi")
class GiftSheetBackRouteTest {
    private fun drinkStore() = loadedMeStore(
        MeScene(shopState = MeScreenFixtures.isulShopState(), giftPending = MeScreenFixtures.drinkPending()),
        drawable = MeScreenFixtures.androidPortraits,
    )

    // 없으면: 창이 받은 뒤로 가기가 창을 닫지 못하거나 앱을 닫는다.
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun backOnTheSheetClosesOnlyTheSheet() {
        val store = drinkStore()
        assertNotNull("장면: 로그인 뒤 선물 창이 떠 있다", store.cakeGiftSheet)
        runAndroidComposeUiTest<ComponentActivity> {
            setContent { AingTheme(dark = false) { Box(Modifier.fillMaxSize()) { Text("지금 탭"); CakeGiftSheetRoute(store) } } }
            waitForIdle()
            Espresso.pressBackUnconditionally()
            waitForIdle()
            assertNull("뒤로 가기 = 창만 닫힘", store.cakeGiftSheet)
            assertFalse("앱(액티비티)은 그대로", requireNotNull(activity).isFinishing)
        }
    }

    // 없으면: 뒤로가 창이 아니라 액티비티로 오면(판 10 심사 계정에서 본 그대로) 탭 첫 화면에서 앱이 끝난다.
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun backReachingTheActivityStillClosesOnlyTheSheet() {
        val store = drinkStore()
        assertNotNull(store.cakeGiftSheet)
        runAndroidComposeUiTest<ComponentActivity> {
            setContent { AingTheme(dark = false) { Box(Modifier.fillMaxSize()) { Text("지금 탭"); CakeGiftSheetRoute(store) } } }
            waitForIdle()
            val host = requireNotNull(activity)
            runOnUiThread { host.onBackPressedDispatcher.onBackPressed() }
            waitForIdle()
            assertNull("액티비티로 온 뒤로도 창만 닫는다", store.cakeGiftSheet)
            assertFalse("앱(액티비티)은 그대로", host.isFinishing)
            // 창이 닫힌 뒤의 뒤로는 다시 셸 · 시스템 몫이다(처리기가 꺼진다 — 탭 첫 화면이면 앱이 닫히는 보통 동작).
            runOnUiThread { host.onBackPressedDispatcher.onBackPressed() }
            waitForIdle()
        }
    }
}
