// 계약: .claude/mobile-design-1207/handoff/ios-to-android-1211.md §6-1(아이폰 c52724b9 · 오목) · 상시 #r_HxsSbcUerv2o(두 모드 구성 하나)
// 〔새 디자인 4단계 · 오목〕 폰 그림(LocalGamesPhoneDesign = true) — 선수 띠(Band 52 · 얼굴 32 · 차례 accentLine) · 시계 글자 · 판 위 결과 덮개(접기 · 알약) ·
// 아래 단추 줄을 두 모드로 그려 기준 그림과 대조한다. Windows 길(거짓)은 gomoku-match-* 옛 기준 그림이 그대로 지킨다.
// 기준 그림 = ui/snapshots/games/gomoku/desktop/phone-gomoku-{match,result-won,result-lost}-{dark,light}.png.
package com.yehsung.aingcheck.ui.games.gomoku

import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.DesktopComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.onAllNodesWithContentDescription
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.runDesktopComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.gomoku.GomokuPhase
import com.yehsung.aingcheck.ui.components.CharacterMood
import com.yehsung.aingcheck.ui.games.GamesFrameTags
import com.yehsung.aingcheck.ui.games.LocalGamesPhoneDesign
import com.yehsung.aingcheck.ui.shop.W4cDesktopSnapshots
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

@OptIn(ExperimentalTestApi::class)
class PhoneGomokuDesignDesktopTest {
    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private val me = BoardGameMe("나검정", "fox", CharacterMood.Working)

    private fun seedResult(rig: BoardGameRig, won: Boolean, opponent: String) {
        rig.gomoku.applyState(
            handGomokuState(
                myColor = "black", moveCount = 9, finished = true, result = if (won) "black_win" else "white_win", endReason = if (won) "five" else "resign",
                stones = (3..7).map { Triple(it, 7, 'b') } + (3..6).map { Triple(it, 8, 'w') }, opponentName = opponent,
            ),
        )
    }

    private fun matchScene(dark: Boolean, meName: String = "나검정"): @Composable () -> Unit {
        val rig = BoardGameRig(me = HAND_ME)
        BoardScenes.seedGomokuMatch(rig)
        return {
            // 앞 장면이 내려가며 관전자 수를 0 으로 되돌린다 — 장면마다 같은 상태 응답을 한 번 더 받는다(BoardScenes.gomokuMatch 와 같다).
            remember { BoardScenes.seedGomokuMatch(rig); 0 }
            phone(dark) { GomokuScreen(rig.games, rig.gomoku, BoardGameMe(meName, "fox", CharacterMood.Working), onLeave = {}, modifier = Modifier.size(W.dp, H.dp)) }
        }
    }

    /**
     * 결과 장면 — 그릴 때마다 **새 스토어**(앞 그림이 내려가며 부른 `gomokuScreenDidDisappear` 가 끝난 판을 로비로 돌린다 — 같은 스토어면 둘째 그림이 로비).
     * 스토어는 컴포지션 밖에서 미리 세워 둔 묶음에서 하나씩 꺼낸다.
     */
    private fun resultScene(dark: Boolean, won: Boolean, opponent: String = "라이벌"): @Composable () -> Unit {
        val pool = ArrayDeque(List(POOL) { BoardGameRig(me = HAND_ME).also { seedResult(it, won, opponent) } })
        return {
            val rig = remember { pool.removeFirst() }
            phone(dark) { GomokuScreen(rig.games, rig.gomoku, me, onLeave = {}, modifier = Modifier.size(W.dp, H.dp)) }
        }
    }

    @Composable
    private fun phone(dark: Boolean, content: @Composable () -> Unit) {
        BoardTestTheme(dark) { CompositionLocalProvider(LocalGamesPhoneDesign provides true, content = content) }
    }

    private fun mode(dark: Boolean) = if (dark) "dark" else "light"

    private fun matchShot(dark: Boolean) = W4cDesktopSnapshots.check(
        "games/gomoku", "phone-gomoku-match-${mode(dark)}", W, H, matchScene(dark), matchScene(dark, meName = "나검정둘"),
    )

    private fun resultShot(dark: Boolean, won: Boolean) = W4cDesktopSnapshots.check(
        "games/gomoku", "phone-gomoku-result-${if (won) "won" else "lost"}-${mode(dark)}", W, H,
        resultScene(dark, won), resultScene(dark, won, opponent = "라이벌둘"),
    )

    @Test fun matchDark() = matchShot(true)
    @Test fun matchLight() = matchShot(false)
    @Test fun resultWonDark() = resultShot(true, won = true)
    @Test fun resultWonLight() = resultShot(false, won = true)
    @Test fun resultLostDark() = resultShot(true, won = false)
    @Test fun resultLostLight() = resultShot(false, won = false)

    private fun DesktopComposeUiTest.settle(rig: BoardGameRig) {
        waitForIdle()
        rig.settle()
        waitForIdle()
    }

    /** 폰 대국: 선수 띠 둘(키 52 이상) · 차례 시계는 글자(옛 초 링 없음). Windows 길(스위치 거짓)은 옛 링 그대로. */
    @Test
    fun phoneMatchUsesBandsAndClockTextWhileWindowsKeepsTheRing() {
        for (isPhone in listOf(true, false)) runDesktopComposeUiTest(420, 1200) {
            val rig = BoardGameRig(me = HAND_ME)
            BoardScenes.seedGomokuMatch(rig)
            setContent {
                BoardTestTheme { CompositionLocalProvider(LocalGamesPhoneDesign provides isPhone) { GomokuScreen(rig.games, rig.gomoku, me, onLeave = {}) } }
            }
            settle(rig)
            BoardScenes.seedGomokuMatch(rig)
            settle(rig)
            if (isPhone) {
                val bands = onAllNodesWithTag(GamesFrameTags.PLAYER_BAND, useUnmergedTree = true).fetchSemanticsNodes()
                assertEquals(2, bands.size, "선수 띠는 상대 · 나 둘")
                bands.forEach { assertTrue(it.size.height >= with(density) { 52.dp.roundToPx() }, "띠 키 ${it.size.height}px < 52dp") }
                onAllNodesWithTag(GamesFrameTags.TURN_CLOCK, useUnmergedTree = true).assertCountEquals(1)
            } else {
                onAllNodesWithTag(GamesFrameTags.PLAYER_BAND, useUnmergedTree = true).assertCountEquals(0)
                onAllNodesWithTag(GamesFrameTags.TURN_CLOCK, useUnmergedTree = true).assertCountEquals(0)
            }
            // 두 길 다 차례 시계는 하나("남은 시간 n초") — 폰은 글자, Windows 는 옛 링(링의 꼬리표는 낭독 덮개에 가려 이름으로 센다).
            onAllNodesWithContentDescription("남은 시간", substring = true, useUnmergedTree = true).assertCountEquals(1)
            rig.close()
        }
    }

    /** 폰 결과: 판 위 덮개 → [접기]면 아래 알약만(판이 보인다) → 알약을 누르면 다시 펼친다. 단추 줄은 [로비로][다시 신청] 그대로 · 루비 칸. */
    @Test
    fun phoneResultFoldsToAPillAndBackWithButtonsInTheBottomBar() = runDesktopComposeUiTest(420, 1200) {
        val rig = BoardGameRig(me = HAND_ME, duelsEnabled = true)
        setContent { BoardTestTheme { CompositionLocalProvider(LocalGamesPhoneDesign provides true) { GomokuScreen(rig.games, rig.gomoku, me, onLeave = {}) } } }
        settle(rig)
        seedResult(rig, won = true, opponent = "라이벌")
        settle(rig)
        assertEquals(GomokuPhase.result, rig.gomoku.phase)
        onNodeWithTag(GamesFrameTags.RESULT_CARD).assertExistsCompat()
        onAllNodesWithTag(GamesFrameTags.RESULT_RUBY, useUnmergedTree = true).assertCountEquals(1)
        onAllNodesWithTag(GomokuScreenTags.backToLobby, useUnmergedTree = true).assertCountEquals(1)
        onAllNodesWithTag(GomokuScreenTags.rematch, useUnmergedTree = true).assertCountEquals(1)
        onAllNodesWithTag(GamesFrameTags.BOTTOM_BAR).assertCountEquals(1)
        onNodeWithTag(GamesFrameTags.RESULT_FOLD).performClick()
        waitForIdle()
        onAllNodesWithTag(GamesFrameTags.RESULT_CARD).assertCountEquals(0)
        onNodeWithTag(GamesFrameTags.RESULT_PILL).performClick()
        waitForIdle()
        onAllNodesWithTag(GamesFrameTags.RESULT_PILL).assertCountEquals(0)
        onAllNodesWithTag(GamesFrameTags.RESULT_CARD).assertCountEquals(1)
        rig.close()
    }

    private fun androidx.compose.ui.test.SemanticsNodeInteraction.assertExistsCompat() { assertExists() }

    /** 스위치를 켜는 곳: 폰 셸만 켜고 Windows 앱(v1 동결)은 어디서도 켜지 않는다(줄 주석은 걷고 잰다). */
    @Test
    fun onlyThePhoneShellTurnsTheNewGameLookOn() {
        val mp = java.io.File(requireNotNull(System.getProperty("aingcheck.mpRoot")))
        fun code(file: java.io.File) = file.readLines().joinToString("\n") { it.substringBefore("//") }
        val shell = code(java.io.File(mp, "androidApp/src/main/kotlin/com/yehsung/aingcheck/android/shell/AingShell.kt"))
        assertTrue("LocalGamesPhoneDesign provides true" in shell, "폰 셸이 새 게임 모양을 켜지 않는다")
        val windows = java.io.File(mp, "desktopApp/src/main").walkTopDown().filter { it.isFile && it.extension == "kt" }.filter { "LocalGamesPhoneDesign" in code(it) }.map { it.name }.toList()
        assertEquals(emptyList(), windows, "Windows 앱이 새 게임 모양 스위치를 건드린다(v1 동결)")
    }

    private companion object {
        const val W = 390
        const val H = 900
        const val POOL = 6
    }
}
