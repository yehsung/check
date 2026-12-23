// 원본: 없음 — 12-12 새 게임 셋 내림(대표 #d_gyqkKyZxfxXW "새 게임 셋을 모두 숨기고 내기" — 두 폰에는 세 게임이 보이지 않는다).
//
// 칸을 거둔 뒤 게임 탭이 가지런한지 잰다(폰 조립 그대로 — 허브 목록 MiniGameExposure.phoneVisible · 탱크 · 축구 재료까지 넣은 최악의 조립 · '새 게임' 딱지 날):
//  ① 첫 화면 · 혼자 격자 · 1:1 격자 · 여럿이 격자에 내린 게임 칸이 없다(언덕 혼자 · 1:1 · 박치기 축구 · 탱크 · 윷 · 줄다리기).
//  ② 격자에 빈 칸이 없다 — 칸은 목록 차례로 왼쪽부터 3열을 채우고(혼자 4 = 3 + 1 · 1:1 6 = 3 + 3), 줄 사이 · 칸 사이가 고르다.
//  ③ 밝음 · 어두움의 칸 자리가 같다(구성은 하나 · 색만 다르다).
// 그림: ui/build/aingcheck-snapshots/desktop/takedown-1212-<장면>-<모드>.png(대조 골든 없음 — 출시 확인용 증거. 안드로이드 골든은 GamesSnapshotAndroidTest).
package com.yehsung.aingcheck.ui.games.minigame.hub

import androidx.compose.foundation.layout.size
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.runDesktopComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.groupgames.GamesTakedown
import com.yehsung.aingcheck.core.session.app.AppConfig
import com.yehsung.aingcheck.core.stores.chess.ChessRecord
import com.yehsung.aingcheck.core.stores.games.GamesStore
import com.yehsung.aingcheck.core.stores.gomoku.GomokuRecord
import com.yehsung.aingcheck.core.stores.minigame.MiniGameExposure
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import com.yehsung.aingcheck.ui.games.minigame.UiGamesHarness
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.test.TestScope
import java.io.File
import kotlin.math.abs
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/**
 * 폰 조립에 가까운 게임 탭 스토어 — 시험 하네스(오목 · 체스 · 테트리스)에 뒤집기 · 1:1 길건너 · 알까기 · 큐브 · 마작 스토어(서버 없음)를 더하고
 * 허브 목록을 PhoneAppModel 과 같은 [MiniGameExposure.phoneVisible] 로 둔다. 1:1 언덕 · 축구 1:1 · 윷 · 줄다리기 스토어는 안드로이드 조립처럼 없다.
 */
internal fun phoneLikeHubStore(clock: () -> SwiftDate): GamesStore {
    val h = UiGamesHarness(TestScope(), AppConfig(duelsEnabled = true)) { null }
    val scope = TestScope()
    val ctx = object : com.yehsung.aingcheck.core.stores.games.GamesContext by h.context {
        override val reversi = com.yehsung.aingcheck.core.stores.reversi.ReversiStore(scope)
        override val crossyDuel = com.yehsung.aingcheck.core.stores.crossy.CrossyDuelStore(null, scope, clock)
        override val alkkagi = com.yehsung.aingcheck.core.stores.alkkagi.AlkkagiOnlineStore(scope, null, clock)
        override val rummy = com.yehsung.aingcheck.core.stores.rummy.RummyStore(scope)
        override val mahjong = com.yehsung.aingcheck.core.stores.mahjong.MahjongStore(null, scope, clock)
    }
    return GamesStore(ctx).also { it.miniGames.visibleKinds = MiniGameExposure.phoneVisible } // PhoneAppModel 조립과 같은 값
}

@OptIn(ExperimentalTestApi::class)
class PhoneHubTakedownShotsDesktopTest {
    private val facts = GamesHubBoardFactsSnapshot(gomokuRecord = GomokuRecord(12, 9, 1), chessRecord = ChessRecord(3, 2, 0))

    /** 새 게임 셋의 since(12-11) 뒤 하루 · 서울 12:00 — 내리지 않았다면 '새 게임' 딱지가 붙는 날이다. */
    private val now: SwiftDate = run {
        val start = GamesHubCatalog.dayNumber(GamesHubCatalog.entry("hill")!!.since!!)!!
        SwiftDate((start + 1) * 86_400.0 - 9 * 3600 + 12 * 3600)
    }

    private fun store(): GamesStore = phoneLikeHubStore { now }

    // 〔12-18〕 윷 · 줄다리기는 판 16 에서 다시 열었다(#d_uplcKyndgOiX). 〔판 18〕 언덕도 다시 열었다(#d_I46mw2DgbD4Q) — 내린 칸은 축구 · 혼자 탱크 둘.
    private val down = listOf("bump_soccer", "tank")

    private enum class Scene(val group: GamesHubGroup?) { hub(null), solo(GamesHubGroup.solo), duel(GamesHubGroup.duel), multi(GamesHubGroup.multi) }

    private val tileMatcher = SemanticsMatcher("게임 칸") { it.config.getOrNull(SemanticsProperties.TestTag)?.startsWith("games.hub.tile.") == true }

    /** 장면 하나의 칸 자리(id → 화면 안 사각형). */
    private fun tiles(scene: Scene, dark: Boolean): Map<String, Rect> {
        var out: Map<String, Rect> = emptyMap()
        runDesktopComposeUiTest(W, H) {
            val s = store()
            setContent { AingTheme(dark = dark) { content(s, scene) } }
            waitForIdle()
            out = onAllNodes(tileMatcher, useUnmergedTree = true).fetchSemanticsNodes()
                .associate { it.config[SemanticsProperties.TestTag].removePrefix("games.hub.tile.") to it.boundsInRoot }
        }
        return out
    }

    @androidx.compose.runtime.Composable
    private fun content(s: GamesStore, scene: Scene) {
        val group = scene.group
        if (group == null) {
            PhoneGamesHub(s, facts, { now }, {}, {}, {}, Modifier.size(W.dp, H.dp), bumpSoccer = GamesHubBumpSoccer(), tank = GamesHubTank())
        } else {
            PhoneGamesHubGroupScreen(s, facts, group, { now }, {}, {}, Modifier.size(W.dp, H.dp), bumpSoccer = GamesHubBumpSoccer(), tank = GamesHubTank())
        }
    }

    @Test
    fun hubAndGridsStayTidyInBothModes() {
        assertTrue(down.all { GamesHubCatalog.entry(it)!!.let { e -> GamesTakedown.hidesEntry(e.blockKey, e.group == GamesHubGroup.solo) } }, "시험 전제: 두 칸을 내린 판")
        val expected = mapOf(
            Scene.solo to listOf("hill", "timing_bar", "flappy", "tetris", "crossy"),
            Scene.duel to listOf("gomoku", "chess", "tetris.duel", "crossy.duel", "alkkagi", "reversi"),
            Scene.multi to listOf("rummy", "mahjong"),
        )
        for (scene in Scene.entries) {
            val light = tiles(scene, dark = false)
            val dark = tiles(scene, dark = true)
            assertTrue(light.isNotEmpty(), "$scene: 칸이 없다")
            assertTrue(light.keys.none { it in down }, "$scene: 내린 게임 칸 ${light.keys.filter { it in down }}")
            assertEquals(light, dark, "$scene: 밝음 · 어두움 칸 자리가 다르다")
            val want = expected[scene] ?: continue
            // 차례 = 위에서 아래 · 왼쪽에서 오른쪽(무리 격자는 받은 신청 · 새 게임 칸이 없으면 목록 차례 그대로).
            val order = light.entries.sortedWith(compareBy({ it.value.top.toInt() }, { it.value.left.toInt() })).map { it.key }
            assertEquals(want, order, "$scene: 격자 차례")
            gridIsPacked(scene, want.map { light.getValue(it) })
        }
    }

    /** 3열 격자: 줄마다 왼쪽부터 빈칸 없이 · 줄의 첫 칸은 같은 x · 같은 줄은 같은 y · 칸 사이 간격이 같다. */
    private fun gridIsPacked(scene: Scene, rects: List<Rect>) {
        val cols = GamesHubLayout.gridColumns(largeText = false)
        val rows = rects.chunked(cols)
        val firstRow = rows.first()
        for ((r, row) in rows.withIndex()) {
            for ((c, rect) in row.withIndex()) {
                assertTrue(abs(rect.left - firstRow[c].left) < 1f, "$scene: ${r + 1}줄 ${c + 1}칸이 윗줄 같은 열과 어긋났다($rect vs ${firstRow[c]})")
                assertTrue(abs(rect.top - row.first().top) < 1f, "$scene: ${r + 1}줄 칸 높이가 어긋났다")
            }
        }
        if (firstRow.size > 1) {
            val gaps = firstRow.zipWithNext { a, b -> b.left - a.right }
            assertTrue(gaps.all { abs(it - gaps.first()) < 1f }, "$scene: 칸 사이 간격이 고르지 않다 $gaps")
        }
        if (rows.size > 1) {
            val rowGap = rows[1].first().top - rows[0].first().bottom
            assertTrue(rowGap > 0f && rowGap < 80f, "$scene: 줄 사이가 이상하다($rowGap)")
        }
    }

    /** 출시 확인용 그림(밝음 · 어두움 · 장면 넷) — 대조 없음. */
    @Test
    fun writesTheShots() {
        val out = DesktopSnapshots.outDir()
        for (scene in Scene.entries) for (dark in listOf(false, true)) {
            val s = store()
            val img = DesktopSnapshots.render(W, H, frames = 4) { AingTheme(dark = dark) { content(s, scene) } }
            assertTrue(img.distinctColors() >= 32, "$scene: 그려지지 않았다")
            DesktopSnapshots.writePng(img, File(out, "takedown-1212-${scene.name}-${if (dark) "dark" else "light"}.png"))
        }
    }

    private companion object {
        const val W = 390
        const val H = 844
    }
}
