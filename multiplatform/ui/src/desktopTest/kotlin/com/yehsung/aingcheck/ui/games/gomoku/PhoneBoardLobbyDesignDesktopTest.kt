// 계약: .claude/mobile-design-1207/handoff/ios-to-android-1211.md §6-2(아이폰 4ec2b4415 · 0cade948f 로비 틀) · 상시 #r_HxsSbcUerv2o(두 모드 구성 하나)
// 〔새 디자인 4단계 · 로비 틀〕 오목 · 체스 로비(폰 — LocalGamesPhoneDesign = true): 그림 띠(전적 · 내 루비 딱지) · 받은 신청 줄(얼굴 40 · 작은 [거절][수락]) ·
// 연습 상대 카드(로봇 아잉 40)를 두 모드로 그려 기준 그림과 대조한다. Windows 길(거짓)은 옛 gomoku-lobby-* · chess-lobby-* 기준 그림이 그대로 지킨다.
// 기준 그림 = ui/snapshots/games/{gomoku,chess}/desktop/phone-{gomoku,chess}-lobby-{dark,light}.png.
package com.yehsung.aingcheck.ui.games.gomoku

import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.runDesktopComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.ui.games.GamesLobbyTags
import com.yehsung.aingcheck.ui.games.LocalGamesPhoneDesign
import com.yehsung.aingcheck.ui.shop.W4cDesktopSnapshots
import kotlin.test.BeforeTest
import kotlin.test.Test

@OptIn(ExperimentalTestApi::class)
class PhoneBoardLobbyDesignDesktopTest {
    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    @Composable
    private fun phone(dark: Boolean, content: @Composable () -> Unit) {
        BoardTestTheme(dark) { CompositionLocalProvider(LocalGamesPhoneDesign provides true, content = content) }
    }

    private fun gomokuScene(dark: Boolean, ruby: Int = 100): @Composable () -> Unit {
        // 세션 없는 호스트 — 화면 열기가 조회를 안 낸다(BoardScenes.gomokuLobby 와 같다). 다시 그려도 같은 스토어.
        val rig = BoardGameRig(me = null, duelsEnabled = true)
        BoardScenes.seedGomokuLobby(rig, ruby)
        return { phone(dark) { GomokuScreen(rig.games, rig.gomoku, BoardGameMe.unknown, onLeave = {}, modifier = Modifier.size(W.dp, H.dp)) } }
    }

    private fun mode(dark: Boolean) = if (dark) "dark" else "light"

    private fun chessScene(dark: Boolean, ruby: Int = 100): @Composable () -> Unit {
        val rig = BoardGameRig(me = null, duelsEnabled = true)
        BoardScenes.seedChessLobby(rig, ruby)
        return { phone(dark) { com.yehsung.aingcheck.ui.games.chess.ChessScreen(rig.games, rig.chess, BoardGameMe.unknown, onLeave = {}, modifier = Modifier.size(W.dp, H.dp)) } }
    }

    @Test fun chessLobbyDark() = W4cDesktopSnapshots.check("games/chess", "phone-chess-lobby-${mode(true)}", W, H, chessScene(true), chessScene(true, ruby = 7))
    @Test fun chessLobbyLight() = W4cDesktopSnapshots.check("games/chess", "phone-chess-lobby-${mode(false)}", W, H, chessScene(false), chessScene(false, ruby = 7))

    /** 체스도 폰에서만 띠 · 받은 신청 줄. 로봇 입구는 게임 꼬리표(robotEntry)가 지킨다. */
    @Test
    fun chessLobbyFrameOnlyOnThePhone() {
        for (isPhone in listOf(true, false)) runDesktopComposeUiTest(W, H) {
            val rig = BoardGameRig(me = null, duelsEnabled = true)
            BoardScenes.seedChessLobby(rig)
            setContent { BoardTestTheme { CompositionLocalProvider(LocalGamesPhoneDesign provides isPhone) { com.yehsung.aingcheck.ui.games.chess.ChessScreen(rig.games, rig.chess, BoardGameMe.unknown, onLeave = {}) } } }
            waitForIdle()
            val n = if (isPhone) 1 else 0
            onAllNodesWithTag(GamesLobbyTags.HERO).assertCountEquals(n)
            onAllNodesWithTag(GamesLobbyTags.INVITE_ROW).assertCountEquals(n)
            onAllNodesWithTag(com.yehsung.aingcheck.ui.games.chess.ChessScreenTags.robotEntry).assertCountEquals(1)
        }
    }

    /** 기준선: 그림 띠의 내 루비 딱지 숫자만 바꾼다. */
    @Test fun gomokuLobbyDark() = W4cDesktopSnapshots.check("games/gomoku", "phone-gomoku-lobby-${mode(true)}", W, H, gomokuScene(true), gomokuScene(true, ruby = 7))
    @Test fun gomokuLobbyLight() = W4cDesktopSnapshots.check("games/gomoku", "phone-gomoku-lobby-${mode(false)}", W, H, gomokuScene(false), gomokuScene(false, ruby = 7))

    /** 폰: 띠 · 받은 신청 줄 · 연습 상대 카드. Windows 길(스위치 거짓): 셋 다 없음(옛 두 칸 · 옛 카드). */
    @Test
    fun gomokuLobbyFrameOnlyOnThePhone() {
        for (isPhone in listOf(true, false)) runDesktopComposeUiTest(W, H) {
            val rig = BoardGameRig(me = null, duelsEnabled = true)
            BoardScenes.seedGomokuLobby(rig)
            setContent { BoardTestTheme { CompositionLocalProvider(LocalGamesPhoneDesign provides isPhone) { GomokuScreen(rig.games, rig.gomoku, BoardGameMe.unknown, onLeave = {}) } } }
            waitForIdle()
            val n = if (isPhone) 1 else 0
            onAllNodesWithTag(GamesLobbyTags.HERO).assertCountEquals(n)
            onAllNodesWithTag(GamesLobbyTags.INVITE_ROW).assertCountEquals(n)
            onAllNodesWithTag(GamesLobbyTags.PRACTICE, useUnmergedTree = true).assertCountEquals(0) // 게임 꼬리표(aiEntry)가 바깥에서 이긴다
            onAllNodesWithTag(GomokuScreenTags.aiEntry).assertCountEquals(1)
        }
    }

    private companion object {
        const val W = 390
        const val H = 1500
    }
}
