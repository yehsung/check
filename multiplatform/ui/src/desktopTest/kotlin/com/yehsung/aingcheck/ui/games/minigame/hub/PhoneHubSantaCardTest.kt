// 〔12-23 · 대표 #d_V4bzaYoVdSR2 · 규칙 .iamceo/santa-entry-1223/SPEC.md〕 게임 고르기 맨 위 '산타 보스전' 카드.
//  ① 산타 줄이 있을 때만 선다 — 없으면 빈 자리도 없다('혼자' 머리가 원래 자리) · 잡은 뒤에는 둘째 줄만 바뀐다
//  ② 순서: 머리 → 진행 중 대결 띠 → 카드 → 혼자 · 누르면 여는 길 하나 · 읽는 말 '산타 보스전 도전'
//  ③ 보는 중에 생기거나 사라지면 손가락이 닿아 있는 동안에는 아래 칸을 밀지 않는다(손을 떼면 바뀐다)
//  ④ 화면이 설 때 읽기를 한 번만 부탁한다 · 큰 글자 · 좁은 폭에서 글이 산타 그림 위로 올라가지 않는다
package com.yehsung.aingcheck.ui.games.minigame.hub

import androidx.compose.foundation.layout.size
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.ComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.getBoundsInRoot
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.runDesktopComposeUiTest
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.session.app.AppConfig
import com.yehsung.aingcheck.core.stores.games.GamesLiveOpponent
import com.yehsung.aingcheck.core.stores.games.GamesStore
import com.yehsung.aingcheck.core.stores.me.SantaBossRowModel
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.ui.games.minigame.UiGamesHarness
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.test.TestScope
import kotlin.math.abs
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

@OptIn(ExperimentalTestApi::class)
class PhoneHubSantaCardTest {
    private val open = SantaBossRowModel(owned = false, until = "1월 6일까지")
    private var row by mutableStateOf<SantaBossRowModel?>(null)
    private var opened = 0
    private var reads = 0

    private fun ComposeUiTest.hub(width: Int = 390, fontScale: Float = 1f, dark: Boolean = false, live: Boolean = false, tiles: MutableList<Any> = mutableListOf()) {
        val h = UiGamesHarness(TestScope(), AppConfig(duelsEnabled = true)) { null }
        if (live) {
            h.chess.activeMatchID = "m-chess"
            h.chess.liveOpponent = GamesLiveOpponent("민준", "u-minjun", null, "shiba", myTurn = true)
        }
        val store = GamesStore(h.context)
        setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f, fontScale)) {
                AingTheme(dark = dark) {
                    PhoneGamesHub(
                        store, GamesHubBoardFactsSnapshot(), { SwiftDate(1_789_621_500.0) }, { tiles += it }, {}, {}, Modifier.size(width.dp, 900.dp),
                        santa = GamesHubSanta({ row }, { reads++ }, { opened++ }),
                    )
                }
            }
        }
        waitForIdle()
    }

    private fun ComposeUiTest.box(tag: String) = onNodeWithTag(tag, useUnmergedTree = true).getBoundsInRoot()
    private fun ComposeUiTest.soloTop() = box(PhoneGamesHubTags.group(GamesHubGroup.solo)).top.value

    @Test
    fun cardOnlyWithTheRowAndLeavesNoGap() {
        var without = 0f
        runDesktopComposeUiTest(390, 900) {
            hub()
            onNodeWithTag(PhoneGamesHubTags.SANTA).assertDoesNotExist()
            without = soloTop()
            assertEquals(1, reads, "화면이 설 때 읽기 부탁은 한 번")
        }
        runDesktopComposeUiTest(390, 900) {
            row = open
            hub()
            val card = box(PhoneGamesHubTags.SANTA)
            // 바깥 여백까지 잰 칸 — 폭 390, 높이 108.
            assertEquals(108f, (card.bottom - card.top).value, 0.6f, "카드 높이")
            assertTrue(card.bottom.value <= soloTop(), "카드가 '혼자' 머리 위에 있지 않다")
            assertEquals("산타 보스전 도전", onNodeWithTag(PhoneGamesHubTags.SANTA).fetchSemanticsNode().config[SemanticsProperties.ContentDescription].joinToString())
            onNodeWithTag(PhoneGamesHubTags.SANTA).performClick()
            waitForIdle()
            assertEquals(1, opened)
            // 잡은 뒤: 카드는 남고 자리도 그대로.
            row = open.copy(owned = true)
            waitForIdle()
            assertEquals(card, box(PhoneGamesHubTags.SANTA))
            // 서버가 끄거나 행사가 끝남: 카드가 빈 자리 없이 접힌다.
            row = null
            waitForIdle()
            onNodeWithTag(PhoneGamesHubTags.SANTA).assertDoesNotExist()
            assertEquals(without, soloTop(), "카드가 사라진 자리가 비어 있다")
        }
    }

    @Test
    fun cardStandsBelowTheLiveBand() = runDesktopComposeUiTest(390, 900) {
        row = open
        hub(live = true)
        val band = box(PhoneGamesHubTags.BAND)
        val card = box(PhoneGamesHubTags.SANTA)
        assertTrue(band.bottom < card.top, "대결 띠가 카드보다 먼저다")
        assertTrue(card.bottom.value <= soloTop())
    }

    /** 누르고 있는 동안 산타 값이 도착해도 손가락 밑의 칸이 밀리지 않고, 누른 그 게임이 열린다. */
    @Test
    fun lateCardWaitsForTheFinger() = runDesktopComposeUiTest(390, 900) {
        val tiles = mutableListOf<Any>()
        hub(tiles = tiles)
        val before = soloTop()
        val tile = PhoneGamesHubTags.tile("timing_bar")
        onNodeWithTag(tile).performTouchInput { down(center) }
        waitForIdle()
        row = open
        waitForIdle()
        onNodeWithTag(PhoneGamesHubTags.SANTA).assertDoesNotExist()
        assertEquals(before, soloTop(), "손가락이 닿아 있는데 칸이 밀렸다")
        onNodeWithTag(tile).performTouchInput { up() }
        waitForIdle()
        assertEquals(1, tiles.size, "누르던 칸이 열리지 않았다")
        assertEquals(0, opened, "산타가 대신 열렸다")
        onNodeWithTag(PhoneGamesHubTags.SANTA).assertExists()

        // 사라질 때도 같다. 그 사이 손을 떼도 꺼진 판은 열리지 않는다.
        onNodeWithTag(PhoneGamesHubTags.SANTA).performTouchInput { down(center) }
        waitForIdle()
        row = null
        waitForIdle()
        onNodeWithTag(PhoneGamesHubTags.SANTA).assertExists()
        onNodeWithTag(PhoneGamesHubTags.SANTA).performTouchInput { up() }
        waitForIdle()
        assertEquals(0, opened, "꺼진 판이 열렸다")
        onNodeWithTag(PhoneGamesHubTags.SANTA).assertDoesNotExist()
        assertEquals(before, soloTop())
    }

    /** 큰 글자 · 좁은 폭: 카드가 아래로 늘어나고 [도전]이 카드 안에 다 들어온다. */
    @Test
    fun largeTextAndNarrowWidthGrowDownward() {
        for ((width, scale) in listOf(320 to 1f, 320 to 2f, 390 to 2f, 390 to 1.3f)) runDesktopComposeUiTest(width, 900) {
            row = open
            hub(width = width, fontScale = scale)
            val card = box(PhoneGamesHubTags.SANTA)
            val play = box(PhoneGamesHubTags.SANTA_PLAY)
            assertTrue(play.bottom.value <= card.bottom.value - 8f, "$width·$scale [도전]이 카드 밖으로 나갔다 $play $card")
            assertTrue(play.right.value <= width - 16 - 112 + 0.6f, "$width·$scale [도전]이 산타 그림에 닿았다")
            assertTrue((card.bottom - card.top).value >= 107.4f)
            if (scale == 2f) assertTrue((card.bottom - card.top).value > 120f, "$width·$scale 큰 글자인데 카드가 늘지 않았다")
        }
    }

    /** 두 모드가 완전히 같은 카드다(규칙: 어두움 · 밝음은 같은 구성 — 이 카드는 색까지 같다). */
    @Test
    fun bothModesDrawTheSameCard() {
        fun pixels(dark: Boolean): List<Int> {
            var out = emptyList<Int>()
            runDesktopComposeUiTest(390, 900) {
                row = open
                hub(dark = dark)
                val card = box(PhoneGamesHubTags.SANTA)
                val image = onRoot().captureToImage()
                val map = IntArray(image.width * image.height).also { image.readPixels(it) }
                // 둥근 모서리 바깥(바탕색)은 뺀다.
                out = (card.top.value.toInt() + 24 until card.bottom.value.toInt() - 24 step 3).flatMap { y -> (40 until 350 step 3).map { x -> map[y * image.width + x] } }
            }
            return out
        }
        val dark = pixels(true)
        val light = pixels(false)
        assertTrue(dark.toSet().size > 200, "카드 그림이 그려지지 않았다(${dark.toSet().size}색)")
        val far = dark.zip(light).count { (a, b) -> (0..2).any { abs((a shr (it * 8) and 255) - (b shr (it * 8) and 255)) > 2 } }
        assertEquals(0, far, "두 모드의 카드가 다르다")
    }
}
