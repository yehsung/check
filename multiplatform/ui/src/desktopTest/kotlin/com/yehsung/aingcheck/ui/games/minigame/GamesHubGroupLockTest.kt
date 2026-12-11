// 계약: .claude/group-game-limit-1207/CHANGE-1211-같은-그룹끼리만.md §5 '지운다'(게임 탭 칸 자물쇠 · '잠김' 딱지 · 흐림) · 대표 #d_HrSigZXx2cNw
// 〔판 14 · GGL v2〕 게임 탭 첫 화면(옛 판 꼴 — Windows 와 같은 화면)은 그룹 막힘으로 잠그지 않는다: 대결 카드 · 미니게임 타일 · 오늘 내 순위 줄이 늘 열린다.
package com.yehsung.aingcheck.ui.games.minigame

import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.DesktopComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.runDesktopComposeUiTest
import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.stores.games.GamesDestination
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.ui.games.gomoku.BoardGameRig
import com.yehsung.aingcheck.ui.games.gomoku.BoardTestTheme
import com.yehsung.aingcheck.ui.games.minigame.hub.GamesHubBoardFactsSnapshot
import com.yehsung.aingcheck.ui.games.minigame.hub.GamesHubScreen
import com.yehsung.aingcheck.ui.games.minigame.hub.GamesHubTags
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

@OptIn(ExperimentalTestApi::class)
class GamesHubGroupLockTest {
    private fun DesktopComposeUiTest.texts(tag: String): List<String> =
        onNodeWithTag(tag, useUnmergedTree = false).fetchSemanticsNode().config.getOrNull(SemanticsProperties.Text).orEmpty().map { it.text }

    private fun DesktopComposeUiTest.clickable(tag: String): Boolean {
        val config = onNodeWithTag(tag).fetchSemanticsNode().config
        return config.getOrNull(SemanticsActions.OnClick) != null && config.getOrNull(SemanticsProperties.Disabled) == null
    }

    // 없으면(v1 이 남으면): 카드 · 타일 · 순위 줄에 '잠김' · 자물쇠가 남아 혼자 판 · 컴퓨터 상대 · 다른 그룹 사람과의 판까지 막는다.
    @Test
    fun cardsTilesAndRankRowsAlwaysOpen() = runDesktopComposeUiTest(420, 3200) {
        val rig = BoardGameRig()
        val opened = mutableListOf<GamesDestination>()
        setContent { BoardTestTheme { GamesHubScreen(rig.games, GamesHubBoardFactsSnapshot(), MiniGameArt.empty, { SwiftDate(1_900_000_000.0) }, { opened += it }, {}, {}) } }
        waitForIdle()

        assertTrue(clickable(GamesHubTags.GOMOKU))
        assertFalse("잠김" in texts(GamesHubTags.GOMOKU), "옛 '잠김' 딱지가 남았다")
        assertTrue(clickable(GamesHubTags.tile(MiniGameKind.flappy)))
        assertTrue(clickable(GamesHubTags.rankRow(MiniGameKind.flappy)))
        onNodeWithTag(GamesHubTags.tile(MiniGameKind.flappy)).performClick()
        waitForIdle()
        assertEquals(listOf<GamesDestination>(GamesDestination.MiniGame(MiniGameKind.flappy)), opened)
        rig.close()
    }
}
