// 계약: .claude/group-game-limit-1207/CONTRACT-GGL.md §4 · 인계 §4 "막힌 게임 자리에 자물쇠 + 한 줄 까닭. 눌러도 들어가지 않고 까닭만 보인다."
// 〔판 14 · 그룹 게임 잠그기〕 게임 탭 첫 화면 — 대결 카드 · 미니게임 타일 · 오늘 내 순위 줄.
package com.yehsung.aingcheck.ui.games.minigame

import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.DesktopComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.runDesktopComposeUiTest
import com.yehsung.aingcheck.core.rules.groupgames.GameBlockText
import com.yehsung.aingcheck.core.rules.groupgames.GameBlocks
import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.stores.games.GamesDestination
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.models.GroupBlockedGame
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
    private val reason = "막기 시험 하나 그룹이 막아 둔 게임이에요"

    private fun DesktopComposeUiTest.texts(tag: String): List<String> =
        onNodeWithTag(tag, useUnmergedTree = false).fetchSemanticsNode().config.getOrNull(SemanticsProperties.Text).orEmpty().map { it.text }

    private fun DesktopComposeUiTest.clickable(tag: String): Boolean {
        val config = onNodeWithTag(tag).fetchSemanticsNode().config
        return config.getOrNull(SemanticsActions.OnClick) != null && config.getOrNull(SemanticsProperties.Disabled) == null
    }

    // 없으면: 그룹장이 막은 오목 · 플래피가 그대로 열리거나(컴퓨터 상대는 서버가 못 막는다) · 까닭 없이 흐리기만 해 왜 안 되는지 모른다.
    @Test
    fun blockedCardAndTileShowLockAndReasonAndDoNotOpen() = runDesktopComposeUiTest(420, 3200) {
        val rig = BoardGameRig()
        rig.gameBlocks = GameBlocks.of(
            true,
            listOf("gomoku", "flappy").map { GroupBlockedGame(it, listOf("t1"), listOf("막기 시험 하나")) },
        )
        val opened = mutableListOf<GamesDestination>()
        setContent { BoardTestTheme { GamesHubScreen(rig.games, GamesHubBoardFactsSnapshot(), MiniGameArt.empty, { SwiftDate(1_900_000_000.0) }, { opened += it }, {}, {}) } }
        waitForIdle()

        val gomoku = texts(GamesHubTags.GOMOKU)
        assertTrue(GameBlockText.lockedBadge in gomoku && reason in gomoku, "오목 카드: 잠김 + 까닭 — $gomoku")
        assertFalse(clickable(GamesHubTags.GOMOKU), "오목 카드는 눌리지 않는다")
        val flappy = texts(GamesHubTags.tile(MiniGameKind.flappy))
        assertTrue(reason in flappy, "플래피 타일: 까닭 — $flappy")
        assertFalse(clickable(GamesHubTags.tile(MiniGameKind.flappy)))
        assertFalse(clickable(GamesHubTags.rankRow(MiniGameKind.flappy)), "오늘 내 순위 줄도 열리지 않는다")

        assertFalse(reason in texts(GamesHubTags.CHESS), "막지 않은 체스는 그대로")
        assertTrue(clickable(GamesHubTags.CHESS))
        onNodeWithTag(GamesHubTags.tile(MiniGameKind.timingBar)).performClick()
        waitForIdle()
        assertEquals(listOf<GamesDestination>(GamesDestination.MiniGame(MiniGameKind.timingBar)), opened)

        // 그룹장이 풀면(team_mine 다시 읽기 → 상태 칸) 곧바로 다시 열린다.
        rig.gameBlocks = GameBlocks.none
        waitForIdle()
        assertTrue(clickable(GamesHubTags.GOMOKU))
        assertFalse(GameBlockText.lockedBadge in texts(GamesHubTags.GOMOKU))
        rig.close()
    }
}
