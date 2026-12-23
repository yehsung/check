// 원본: 없음 — 12-12 새 게임 셋 내림(대표 #d_gyqkKyZxfxXW "새 게임 셋을 모두 숨기고 내기"). 앱 라우트(셸 목적지 Dest.MiniGame)의 몫:
// 폰 조립 목록(MiniGameExposure.phoneVisible — 내린 언덕 드라이브 뺌)을 받은 스토어면 `games/hill` 이 닿아도 화면을 세우지 않고 곧바로 물러난다.
// 셸이 탱크 · 박치기 축구(연습 포함) 자리를 거두는 두 값(NavGraph tankHidden · bumpSoccerHidden)도 같은 스위치를 따른다.
// 기준선: 같은 라우트 · 같은 리그에서 목록만 넓으면(MiniGameRouteHillTest) 언덕 판이 선다.
package com.yehsung.aingcheck.android.screens.games.minigame

import androidx.compose.ui.test.junit4.createComposeRule
import com.yehsung.aingcheck.android.nav.bumpSoccerHidden
import com.yehsung.aingcheck.android.nav.tankHidden
import com.yehsung.aingcheck.android.screens.games.hub.GamesAndroidRig
import com.yehsung.aingcheck.core.rules.groupgames.GamesTakedown
import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.stores.minigame.MiniGameExposure
import com.yehsung.aingcheck.ui.theme.AingTheme
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = "w360dp-h740dp-xhdpi")
class MiniGameRouteTakedownTest {
    @get:Rule
    val compose = createComposeRule()

    /** 〔판 18 다시 엶 · #d_I46mw2DgbD4Q〕 언덕 드라이브(묘기 코스)는 내림에서 빠졌다 — 폰 목록에 서고 `games/hill` 링크가 판을 세운다(막는 것은 스위치 hill_stunt). */
    @Test
    fun hillLinkOpensOnThePhoneListAgain() {
        assertFalse("시험 전제: 언덕 드라이브를 다시 연 판", GamesTakedown.hides("hill"))
        GamesAndroidRig().use { rig ->
            rig.store.miniGames.visibleKinds = MiniGameExposure.phoneVisible // PhoneAppModel 조립과 같은 값
            assertTrue(MiniGameKind.hill in rig.store.miniGames.visibleKinds)
            var backs = 0
            compose.setContent { AingTheme(dark = false) { MiniGameRoute(rig.store, "hill", null, onBack = { backs += 1 }) } }
            compose.waitForIdle()
            assertEquals(MiniGameKind.hill, rig.store.miniGames.controller?.kind)
            assertEquals(0, backs)
        }
    }

    /** 기준선: 같은 폰 목록에서 남은 게임(길건너) 링크는 그대로 판을 세운다. */
    @Test
    fun otherGamesStillOpenOnThePhoneList() {
        GamesAndroidRig().use { rig ->
            rig.store.miniGames.visibleKinds = MiniGameExposure.phoneVisible
            var backs = 0
            compose.setContent { AingTheme(dark = false) { MiniGameRoute(rig.store, "crossy", null, onBack = { backs += 1 }) } }
            compose.waitForIdle()
            assertEquals(MiniGameKind.crossy, rig.store.miniGames.controller?.kind)
            assertEquals(0, backs)
        }
    }

    @Test
    fun shellWithdrawsTankAndSoccerSpots() {
        assertEquals(GamesTakedown.hidesSolo("tank"), tankHidden)
        assertEquals(GamesTakedown.hides("bump_soccer"), bumpSoccerHidden)
        assertTrue("탱크 자리를 거두지 않았다", tankHidden)
        assertTrue("박치기 축구 자리(연습 포함)를 거두지 않았다", bumpSoccerHidden)
    }
}
