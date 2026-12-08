// 원본 없음 — 게임 탭 박치기 축구 카드(안드로이드 12-08 앱 배선 · 아이폰 `bumpSoccerCard` 와 같은 자리 · 같은 글)를 화면으로 잰다.
//
//  ① 카드는 폰 조립이 재료(GamesHubBumpSoccer)를 넣을 때만 선다 — 데스크톱 · Windows 허브(재료 없음)엔 없다. 기준선: 넣으면 선다.
//  ② 열린 카드: 제목 · 부제('1:1 대결 · 컴퓨터와 연습도 돼요') · 꺾쇠 · 누르면 GamesDestination.BumpSoccer.
//  ③ 그룹이 막은 카드(지금은 자리만 — 판 14 합칠 때 실제 막힘에 잇는다): 다른 대결 카드의 잠금 꼴(판 14 ca1993db) 그대로 — 칩 '잠김' + 까닭 한 줄 ·
//     흐림 · 안 눌림. 기준선: 열린 카드는 눌리고 '잠김'이 없다.
//  ④ 두 모드(밝음 · 어두움) 구성이 같다(대표 상시 규칙) — 의미 나무의 꼬리표 · 글 · 꺼짐 · 자리(px)가 같고, 픽셀은 다르다(모드가 먹었다).
//  렌더 PNG 는 ui/build/aingcheck-snapshots/desktop/bump-soccer-card-*.png · bump-soccer-hub-*.png(사람이 직접 본다).
package com.yehsung.aingcheck.ui.games.bumpsoccer

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.DesktopComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.runDesktopComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.session.app.AppConfig
import com.yehsung.aingcheck.core.rules.groupgames.GameBlockText
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerPhoneText
import com.yehsung.aingcheck.core.stores.games.GamesDestination
import com.yehsung.aingcheck.core.stores.games.GamesStore
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import com.yehsung.aingcheck.ui.components.SnapshotCompare
import com.yehsung.aingcheck.ui.games.minigame.MiniGameArt
import com.yehsung.aingcheck.ui.games.minigame.UiGamesHarness
import com.yehsung.aingcheck.ui.games.minigame.hub.BumpSoccerHubCard
import com.yehsung.aingcheck.ui.games.minigame.hub.GamesHubBoardFactsSnapshot
import com.yehsung.aingcheck.ui.games.minigame.hub.GamesHubBumpSoccer
import com.yehsung.aingcheck.ui.games.minigame.hub.GamesHubScreen
import com.yehsung.aingcheck.ui.games.minigame.hub.GamesHubTags
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.test.TestScope
import java.io.File
import kotlin.math.roundToInt
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalTestApi::class)
class BumpSoccerHubCardDesktopTest {
    private companion object {
        const val W = 390
        const val CARD_H = 140
        const val HUB_H = 1_700
        val LOCK = GameBlockText.reason(listOf("콩이네"))
    }

    private val now = SwiftDate(1_789_621_500.0)
    private val art by lazy {
        MiniGameArt(DesktopSnapshots.repoImage(MiniGameArt.FLAPPY_SIDE_SOURCE), DesktopSnapshots.repoImage(MiniGameArt.FLAPPY_NEGATIVE_SOURCE))
    }

    private fun store(): GamesStore = GamesStore(UiGamesHarness(TestScope(), AppConfig()) { null }.context)

    @Composable
    private fun Card(locked: Boolean, dark: Boolean, onOpen: (GamesDestination) -> Unit = {}) {
        AingTheme(dark = dark) {
            Box(Modifier.width(W.dp).padding(16.dp)) {
                BumpSoccerHubCard(GamesHubBumpSoccer(lockReason = { if (locked) LOCK else null }), onOpen, Modifier)
            }
        }
    }

    /** 의미 나무 한 줄씩: 깊이 · 꼬리표 · 글 · 설명 · 꺼짐 · 자리(px). 색은 넣지 않는다. */
    private fun DesktopComposeUiTest.layout(): List<String> {
        val out = mutableListOf<String>()
        fun walk(n: SemanticsNode, depth: Int) {
            val c = n.config
            val text = c.getOrNull(SemanticsProperties.Text)?.joinToString("|") { it.text }
            val desc = c.getOrNull(SemanticsProperties.ContentDescription)?.joinToString("|")
            val tag = c.getOrNull(SemanticsProperties.TestTag)
            val off = c.contains(SemanticsProperties.Disabled)
            val b = n.boundsInRoot
            out += "$depth ${tag ?: "-"} t=${text ?: "-"} d=${desc ?: "-"} off=$off " +
                "[${b.left.roundToInt()},${b.top.roundToInt()},${b.right.roundToInt()},${b.bottom.roundToInt()}]"
            for (child in n.children) walk(child, depth + 1)
        }
        walk(onRoot(useUnmergedTree = true).fetchSemanticsNode(), 0)
        return out
    }

    private fun DesktopComposeUiTest.texts(): List<String> {
        val out = mutableListOf<String>()
        fun walk(n: SemanticsNode) {
            n.config.getOrNull(SemanticsProperties.Text)?.forEach { out += it.text }
            for (child in n.children) walk(child)
        }
        walk(onRoot(useUnmergedTree = true).fetchSemanticsNode())
        return out
    }

    /** ① 재료가 있을 때만 허브에 선다(데스크톱 · Windows 허브는 재료를 넣지 않는다). */
    @Test
    fun hubShowsTheCardOnlyWhenThePhoneWiresIt() = runDesktopComposeUiTest(W, 844) {
        val store = store()
        val facts = GamesHubBoardFactsSnapshot()
        var wired by mutableStateOf(false)
        setContent {
            AingTheme(dark = false) {
                GamesHubScreen(store, facts, art, { now }, {}, {}, {}, Modifier.size(W.dp, 844.dp), bumpSoccer = if (wired) GamesHubBumpSoccer() else null)
            }
        }
        waitForIdle()
        assertEquals(0, onAllNodesWithTag(GamesHubTags.BUMP_SOCCER).fetchSemanticsNodes().size, "재료 없는 허브(데스크톱)에 카드가 섰다")
        wired = true
        waitForIdle()
        assertEquals(1, onAllNodesWithTag(GamesHubTags.BUMP_SOCCER).fetchSemanticsNodes().size, "폰 허브에 박치기 축구 카드가 없다")
    }

    /** ② · ③ 열린 카드는 박치기 축구로 열고, 막힌 카드는 다른 카드의 잠금 꼴 — 칩 '잠김' + 까닭 · 안 눌림. */
    @Test
    fun openCardOpensSoccerAndLockedCardOnlySaysWhy() = runDesktopComposeUiTest(W, CARD_H) {
        var locked by mutableStateOf(false)
        val opened = mutableListOf<GamesDestination>()
        setContent { Card(locked, dark = false) { opened += it } }
        waitForIdle()
        val open = texts()
        assertTrue(BumpSoccerPhoneText.title in open && BumpSoccerPhoneText.cardSubtitle in open, "열린 카드 글: $open")
        assertFalse(GameBlockText.lockedBadge in open, "열린 카드에 '잠김'이 있다: $open")
        onNodeWithTag(GamesHubTags.BUMP_SOCCER).assertIsEnabled().performClick()
        assertEquals(listOf<GamesDestination>(GamesDestination.BumpSoccer), opened)

        locked = true
        waitForIdle()
        val shut = texts()
        assertTrue(GameBlockText.lockedBadge in shut && LOCK in shut, "막힌 카드에 '잠김' · 까닭이 없다: $shut")
        assertTrue(BumpSoccerPhoneText.title in shut && BumpSoccerPhoneText.cardSubtitle in shut, "막힌 카드도 제목 · 부제는 그대로: $shut")
        onNodeWithTag(GamesHubTags.BUMP_SOCCER).assertIsNotEnabled().performClick()
        assertEquals(1, opened.size, "막힌 카드가 열렸다")
    }

    /** ④ 두 모드 구성 같음(열림 · 막힘) — 기준선: 열림과 막힘은 나무가 다르다 · 두 모드 픽셀은 다르다. */
    @Test
    fun twoModesShareOneCardLayout() = runDesktopComposeUiTest(W, CARD_H) {
        var locked by mutableStateOf(false)
        var dark by mutableStateOf(false)
        setContent { Card(locked, dark) }
        val layouts = mutableMapOf<Pair<Boolean, Boolean>, List<String>>()
        for (l in listOf(false, true)) for (d in listOf(false, true)) {
            locked = l
            dark = d
            waitForIdle()
            layouts[l to d] = layout()
        }
        for (l in listOf(false, true)) {
            val a = layouts.getValue(l to false)
            val b = layouts.getValue(l to true)
            assertEquals(a, b, "${if (l) "막힌" else "열린"} 카드: 두 모드 구성이 다르다 — " + a.zip(b).firstOrNull { it.first != it.second })
        }
        assertNotEquals(layouts[false to false], layouts[true to false], "기준선: 열림 · 막힘 나무가 같다 — 비교가 내용을 못 본다")
        assertTrue(layouts.getValue(true to true).any { "off=true" in it && GamesHubTags.BUMP_SOCCER in it }, "막힌 카드가 눌린다")
        assertNull(layouts.getValue(false to true).firstOrNull { "off=true" in it }, "열린 카드에 꺼진 칸이 있다")
    }

    // MARK: 렌더(사람이 본다)

    @Test
    fun rendersCardAndHubInBothModes() {
        val out = DesktopSnapshots.outDir()
        for (locked in listOf(false, true)) {
            val name = if (locked) "locked" else "open"
            val light = DesktopSnapshots.render(W, CARD_H) { Card(locked, dark = false) }
            val dark = DesktopSnapshots.render(W, CARD_H) { Card(locked, dark = true) }
            DesktopSnapshots.writePng(light, File(out, "bump-soccer-card-$name-light.png"))
            DesktopSnapshots.writePng(dark, File(out, "bump-soccer-card-$name-dark.png"))
            assertTrue(light.distinctColors() >= 32, "카드 $name 밝음: 색이 ${light.distinctColors()}개 — 그려지지 않았다")
            assertFalse(SnapshotCompare.diff(light, dark).identical, "카드 $name: 두 모드가 같은 픽셀")
        }
        // 허브 안 자리(다른 대결 카드 아래 · 오늘 내 순위 위) — 긴 화면 한 장.
        for (dark in listOf(false, true)) {
            val store = store()
            val facts = GamesHubBoardFactsSnapshot()
            val hub = DesktopSnapshots.render(W, HUB_H) {
                AingTheme(dark = dark) {
                    GamesHubScreen(store, facts, art, { now }, {}, {}, {}, Modifier.size(W.dp, HUB_H.dp), bumpSoccer = GamesHubBumpSoccer())
                }
            }
            DesktopSnapshots.writePng(hub, File(out, "bump-soccer-hub-${if (dark) "dark" else "light"}.png"))
            assertTrue(hub.distinctColors() >= 64, "허브: 색이 ${hub.distinctColors()}개")
        }
    }
}
