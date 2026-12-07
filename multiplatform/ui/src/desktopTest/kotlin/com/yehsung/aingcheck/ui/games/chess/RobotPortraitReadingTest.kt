// 〔판 13 · 얼굴 규칙 다듬기〕 로봇 그림 세 곳이 화면 읽기에서 '내 캐릭터'로 읽히지 않는다(아이폰 1.0.24 얼굴 규칙 검토 권장-1 과 같은 말 —
//   `.claude/face-rule-1206/review-ios-1024-result.md` · 대표 #d_Yg6xoX06xiTe "로봇 그림 읽는 말까지 고쳐서 판 13 묶기").
// - 체스 로봇 입구 · 뒤집기 로봇 입구: 그림은 읽지 않는다(줄 제목이 이미 '로봇과 두기' · '로봇과 연습하기').
// - 체스 색 고르기 카드: 그림은 '상대 캐릭터'.
// - Windows 체스 창(robotPortraitReading 을 켜지 않는 조립)은 기능 동결이라 지금 그대로 — 기준선으로 함께 잰다.
package com.yehsung.aingcheck.ui.games.chess

import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.DesktopComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.runDesktopComposeUiTest
import com.yehsung.aingcheck.ui.games.gomoku.BoardGameMe
import com.yehsung.aingcheck.ui.games.gomoku.BoardGameRig
import com.yehsung.aingcheck.ui.games.gomoku.BoardTestTheme
import com.yehsung.aingcheck.ui.games.reversi.ReversiHand
import com.yehsung.aingcheck.ui.games.reversi.ReversiScreen
import com.yehsung.aingcheck.ui.games.reversi.ReversiScreenTags
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

@OptIn(ExperimentalTestApi::class)
class RobotPortraitReadingTest {
    private fun DesktopComposeUiTest.settle(rig: BoardGameRig) {
        waitForIdle()
        rig.settle()
        waitForIdle()
    }

    /** 합쳐진 카드가 실제로 읽어 주는 말(TalkBack 이 듣는 것). */
    private fun DesktopComposeUiTest.spoken(tag: String): String =
        onNodeWithTag(tag).fetchSemanticsNode().config.getOrNull(SemanticsProperties.ContentDescription).orEmpty().joinToString(", ")

    private fun DesktopComposeUiTest.inRobotScreen(who: String): Int = onAllNodes(
        hasContentDescription(who, substring = true) and hasAnyAncestor(hasTestTag(ChessScreenTags.robotScreen)), useUnmergedTree = true,
    ).fetchSemanticsNodes().size

    @Test
    fun androidChessRobotEntryAndColorPickDoNotSayMyCharacter() = runDesktopComposeUiTest(420, 2600) {
        val rig = BoardGameRig(me = null)
        setContent { BoardTestTheme { ChessScreen(rig.games, rig.chess, BoardGameMe.unknown, onLeave = {}, robotPortraitReading = true) } }
        settle(rig)
        assertFalse("내 캐릭터" in spoken(ChessScreenTags.robotEntry), "로봇 입구가 '내 캐릭터'로 읽힌다: ${spoken(ChessScreenTags.robotEntry)}")
        assertFalse("캐릭터" in spoken(ChessScreenTags.robotEntry), "로봇 입구 그림은 읽지 않는다(줄 제목이 이미 로봇): ${spoken(ChessScreenTags.robotEntry)}")
        onNodeWithTag(ChessScreenTags.robotEntry).performClick()
        settle(rig)
        assertEquals(0 to 1, inRobotScreen("내 캐릭터") to inRobotScreen("상대 캐릭터"), "색 고르기 카드의 로봇 그림 = 상대 캐릭터")
        rig.close()
    }

    @Test
    fun windowsChessKeepsTodaysReadingBecauseItIsFrozen() = runDesktopComposeUiTest(420, 2600) {
        val rig = BoardGameRig(me = null)
        setContent { BoardTestTheme { ChessScreen(rig.games, rig.chess, BoardGameMe.unknown, onLeave = {}) } }
        settle(rig)
        assertTrue("내 캐릭터" in spoken(ChessScreenTags.robotEntry), "기준선: 켜지 않은 조립은 지금 그대로")
        onNodeWithTag(ChessScreenTags.robotEntry).performClick()
        settle(rig)
        assertEquals(1 to 0, inRobotScreen("내 캐릭터") to inRobotScreen("상대 캐릭터"))
        rig.close()
    }

    /** 부르는 자리: 안드로이드 체스 목적지가 켜고 Windows 체스 창은 안 켠다(줄 주석은 걷고 잰다). */
    @Test
    fun onlyTheAndroidChessDestinationTurnsItOn() {
        val mp = java.io.File(requireNotNull(System.getProperty("aingcheck.mpRoot")))
        fun code(path: String) = java.io.File(mp, path).readLines().joinToString("\n") { it.substringBefore("//") }
        val android = code("androidApp/src/main/kotlin/com/yehsung/aingcheck/android/screens/games/chess/ChessDestination.kt")
        val windows = code("desktopApp/src/main/kotlin/com/yehsung/aingcheck/desktop/windows/games/chess/ChessWindow.kt")
        assertTrue("robotPortraitReading = true" in android, "안드로이드 체스 목적지가 로봇 그림 읽는 말 고침을 안 켠다")
        assertFalse("robotPortraitReading" in windows, "Windows 체스 창이 고침을 건드린다(기능 동결)")
    }

    @Test
    fun reversiRobotEntryDoesNotSayMyCharacter() = runDesktopComposeUiTest(420, 2600) {
        val rig = BoardGameRig(me = ReversiHand.ME, withReversi = true) {
            respondWith("reversi_lobby") { _, _ -> ReversiHand.lobbyJson() }
            respondWith("reversi_ranking") { _, _ -> ReversiHand.rankingJson() }
        }
        setContent { BoardTestTheme { ReversiScreen(rig.games, BoardGameMe.unknown, onLeave = {}) } }
        settle(rig)
        onNodeWithTag(ReversiScreenTags.aiEntry).performScrollTo()
        val said = spoken(ReversiScreenTags.aiEntry)
        assertFalse("캐릭터" in said, "뒤집기 로봇 입구 그림은 읽지 않는다: $said")
        rig.close()
    }
}
