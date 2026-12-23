// 〔판 15 · 게임 끄고 켜기 — 계약 .claude/game-switch-1212/devices/TODO-android.md §5〕 쉬는 중인 게임의 끝난 판은 [다시] 없이 [로비로]만.
package com.yehsung.aingcheck.ui.games

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.runDesktopComposeUiTest
import com.yehsung.aingcheck.ui.games.gomoku.BoardTestTheme
import kotlin.test.Test

@OptIn(ExperimentalTestApi::class)
class GamesNewRoundsGateDesktopTest {
    // 없으면: 서버가 끈 게임의 결과 화면에 [다시]가 남아 눌러도 서버가 game_off 로 거절한다(돌던 판만 끝까지 — 새 판은 안 연다).
    @Test
    fun offGameResultShowsOnlyBackToLobby() = runDesktopComposeUiTest(420, 300) {
        var off by mutableStateOf(false)
        setContent { BoardTestTheme { GamesNewRoundsGate(off) { GamesResultActions(againTitle = "다시", onLobby = {}) } } }
        onAllNodesWithTag(GamesFrameTags.AGAIN).assertCountEquals(1)
        onAllNodesWithTag(GamesFrameTags.LOBBY).assertCountEquals(1)
        off = true
        waitForIdle()
        onAllNodesWithTag(GamesFrameTags.AGAIN).assertCountEquals(0)
        onAllNodesWithTag(GamesFrameTags.LOBBY).assertCountEquals(1)
    }
}
