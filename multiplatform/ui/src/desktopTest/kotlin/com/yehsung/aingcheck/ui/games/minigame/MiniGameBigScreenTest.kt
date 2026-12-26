// 원본 없음 — 12-24 고장 고치기(BUGS-OPEN-1224 "펼친 폴드나 가로로 둔 태블릿에서 게임 판이 화면보다 커서 단추를 못 눌러요").
//
// 판은 폭이 정하므로 폭이 넓고 낮은 화면에서는 판이 화면보다 커져 언덕 페달과 테트리스 단추가 높이 0 으로 눌리고 플래피 · 타이밍 바는 아래가 잘렸다.
// 실제 화면(GamesMiniGameScreen isPhone)을 그 크기로 세워 판과 조작 줄이 다 화면 안에 제 높이로 서는지, 페달이 엔진까지 가는지, 폰 세로는 전과 같은지를 잰다.
@file:OptIn(ExperimentalTestApi::class)

package com.yehsung.aingcheck.ui.games.minigame

import androidx.compose.foundation.layout.size
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.test.DesktopComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.runDesktopComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.session.app.AppConfig
import com.yehsung.aingcheck.core.stores.games.GamesPlayController
import com.yehsung.aingcheck.core.stores.games.GamesStore
import com.yehsung.aingcheck.ui.games.minigame.hill.HillPedalTags
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.awaitCancellation
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.test.TestScope
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class MiniGameBigScreenTest {
    private companion object {
        /** 시스템 막대를 뺀 화면(dp): 펼친 폴드 세로 · 가로, 큰 태블릿 가로, 작은 태블릿 가로. */
        val BIG = listOf(673 to 740, 841 to 620, 1280 to 728, 1024 to 528)
    }

    private fun DesktopComposeUiTest.show(kind: MiniGameKind, w: Int, h: Int): GamesPlayController {
        val scope = TestScope()
        val harness = UiGamesHarness(scope, AppConfig()) { r -> UiFixtures.miniGameRoute(r) { 1 } }
        runBlocking { harness.signIn() }
        val store = GamesStore(harness.context)
        store.miniGames.phonePauseRules = true
        store.miniGames.pauseSleep = { awaitCancellation() }
        store.miniGames.openScreen(kind)
        scope.testScheduler.advanceUntilIdle()
        mainClock.autoAdvance = false
        setContent { AingTheme(dark = true) { GamesMiniGameScreen(store, kind, 60, MiniGameArt.empty, null, Modifier.size(w.dp, h.dp), isPhone = true) } }
        repeat(3) {
            mainClock.advanceTimeByFrame()
            scope.testScheduler.runCurrent()
        }
        return requireNotNull(store.miniGames.controller)
    }

    /** 잘리지 않은 자리(화면 밖으로 나간 몫까지 — boundsInRoot 는 화면에 잘린다). */
    private fun DesktopComposeUiTest.whole(tag: String): Rect {
        val node = onNodeWithTag(tag).fetchSemanticsNode()
        val p = node.positionInRoot
        return Rect(p.x, p.y, p.x + node.size.width, p.y + node.size.height)
    }

    private fun assertInside(r: Rect, w: Int, h: Int, what: String) =
        assertTrue(r.left >= -0.5f && r.top >= -0.5f && r.right <= w + 0.5f && r.bottom <= h + 0.5f, "${w}x$h: $what 이 화면 밖이다 — $r")

    /** 판 아래 조작 줄이 제 높이로 화면 안에 서고, 판과 겹치지 않고, 판 폭을 넘지 않는다. */
    private fun DesktopComposeUiTest.assertControls(tags: List<String>, height: Float, w: Int, h: Int) {
        val canvas = whole(MiniGameScreenTags.CANVAS)
        assertInside(canvas, w, h, "판")
        assertTrue(canvas.height >= 240f, "${w}x$h: 판이 너무 작다 — $canvas")
        assertEquals(w / 2f, canvas.center.x, 1f, "${w}x$h: 판이 가운데가 아니다")
        for (tag in tags) {
            val r = whole(tag)
            assertInside(r, w, h, tag)
            assertEquals(height, r.height, 0.5f, "${w}x$h: $tag 이 눌렸다")
            assertTrue(r.top >= canvas.bottom && r.left >= canvas.left - 1f && r.right <= canvas.right + 1f, "${w}x$h: $tag 이 판 아래에 안 섰다 — $r · 판 $canvas")
        }
    }

    @Test
    fun hillPedalsStandInsideABigScreenAndReachTheCar() {
        for ((w, h) in BIG) runDesktopComposeUiTest(w, h) {
            val controller = show(MiniGameKind.hill, w, h)
            assertControls(listOf(HillPedalTags.BRAKE, HillPedalTags.GAS), 92f, w, h)
            onNodeWithTag(HillPedalTags.GAS).performTouchInput { down(center) }
            repeat(2) { mainClock.advanceTimeByFrame() }
            assertTrue(controller.hill.gasHeld, "${w}x$h: 가속을 밟았는데 엔진에 안 들어갔다")
            onNodeWithTag(HillPedalTags.GAS).performTouchInput { up() }
        }
    }

    @Test
    fun tetrisButtonsStandInsideABigScreen() {
        for ((w, h) in BIG) runDesktopComposeUiTest(w, h) {
            show(MiniGameKind.tetris, w, h)
            assertControls(listOf(MiniGameScreenTags.HOLD, MiniGameScreenTags.ROTATE, MiniGameScreenTags.HARD_DROP), 48f, w, h)
        }
    }

    @Test
    fun gamesWithoutButtonsAreNotCutOffEither() {
        for ((w, h) in BIG) for (kind in listOf(MiniGameKind.timingBar, MiniGameKind.flappy, MiniGameKind.crossy)) runDesktopComposeUiTest(w, h) {
            show(kind, w, h)
            assertControls(emptyList(), 0f, w, h)
        }
    }

    /** 폰 세로(411×891 · 360×640 에서 시스템 막대를 뺀 몸)는 전과 같다 — 판이 좌우 16 을 뺀 폭 그대로, 조작 줄도 그 폭. */
    @Test
    fun anUprightPhoneStaysAsItWas() {
        for ((w, h) in listOf(411 to 819, 390 to 844, 360 to 568)) for (kind in listOf(MiniGameKind.hill, MiniGameKind.tetris, MiniGameKind.flappy)) runDesktopComposeUiTest(w, h) {
            show(kind, w, h)
            val canvas = whole(MiniGameScreenTags.CANVAS)
            assertEquals(16f, canvas.left, "${w}x$h ${kind.rawValue}")
            assertEquals(w - 32f, canvas.width, "${w}x$h ${kind.rawValue}: 판이 줄었다")
            assertEquals((w - 32) * 302f / 292f, canvas.height, 1f)
            if (kind == MiniGameKind.hill) assertEquals(16f to w - 16f, whole(HillPedalTags.BRAKE).left to whole(HillPedalTags.GAS).right)
            if (kind == MiniGameKind.tetris) assertEquals(16f to w - 16f, whole(MiniGameScreenTags.HOLD).left to whole(MiniGameScreenTags.HARD_DROP).right)
        }
    }
}
