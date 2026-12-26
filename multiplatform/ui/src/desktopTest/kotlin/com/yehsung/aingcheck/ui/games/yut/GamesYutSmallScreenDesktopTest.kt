@file:OptIn(ExperimentalTestApi::class)
// 원본 없음 — 12-23 아이폰 작은 폰에서 [윷 던지기]가 화면 아래로 잘리고 이모지 · [나가기]는 밀어야 보이던 것. 안드로이드도 같은 화면이라 함께 고쳤다.
// 작은 화면(머리와 시스템 막대를 뺀 높이)에서 밀지 않아도 말판 · 결과 줄 · 단추 · 이모지 · [나가기]가 다 화면 안에 서는지, 큰 화면은 그대로인지,
// 날아오는 윷가락이 결과 줄 앞에 그려지는지를 잰다.
package com.yehsung.aingcheck.ui.games.yut

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.asSkiaBitmap
import androidx.compose.ui.graphics.toPixelMap
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.DesktopComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.runDesktopComposeUiTest
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.yehsung.aingcheck.core.rules.yut.YutEvent
import com.yehsung.aingcheck.core.rules.yut.YutGameState
import com.yehsung.aingcheck.core.rules.yut.YutPhase
import com.yehsung.aingcheck.core.rules.yut.YutSetup
import com.yehsung.aingcheck.core.rules.yut.YutThrow
import com.yehsung.aingcheck.core.stores.yut.YutNoticeText
import com.yehsung.aingcheck.core.stores.yut.YutStore
import com.yehsung.aingcheck.core.stores.yut.YutTable
import com.yehsung.aingcheck.core.wire.games.YutWire
import com.yehsung.aingcheck.ui.components.kit.FitOneLineText
import com.yehsung.aingcheck.ui.games.gomoku.BoardGameRig
import com.yehsung.aingcheck.ui.theme.AingTheme
import java.io.File
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertTrue

class GamesYutSmallScreenDesktopTest {
    private companion object {
        /** 판이 쓰는 높이: 360×640 · 360×780(시스템 막대 · 머리를 뺀 값) · 아이폰 작은 폰과 같은 칸. */
        val SMALL = listOf(360 to 516, 360 to 648, 375 to 593)
    }

    private fun table(practice: Boolean, away: Boolean = false): YutTable {
        val game = YutGameState.initial(YutSetup(players = 2, teams = false), 0).copy(phase = YutPhase.throwing, throwsLeft = 1)
        return YutTable(matchID = "small", isPractice = practice, game = game, seatNames = listOf(YutNoticeText.me, "달토끼"), mySeat = 0, legal = emptyList(), seatAway = listOf(away, false))
    }

    private fun DesktopComposeUiTest.show(practice: Boolean, dark: Boolean, frozen: YutFrozenScene = YutFrozenScene(null, 0.0), away: Boolean = false) {
        val rig = BoardGameRig(me = "00000000-0000-4000-8000-0000000000e1")
        val yut = YutStore(rig.host, rig.scope, rig.clock)
        mainClock.autoAdvance = false
        setContent {
            AingTheme(dark = dark) {
                GamesYutMatchView(yut, table(practice, away), Modifier.fillMaxSize().background(AingTheme.colors.background), frozen = frozen)
            }
        }
        repeat(4) { mainClock.advanceTimeByFrame() }
    }

    /** 잘리지 않은 자리(화면 밖으로 나간 몫까지). */
    private fun DesktopComposeUiTest.whole(tag: String): Rect {
        val node = onNodeWithTag(tag, useUnmergedTree = true).fetchSemanticsNode()
        val p = node.positionInRoot
        return Rect(p.x, p.y, p.x + node.size.width, p.y + node.size.height)
    }

    private fun DesktopComposeUiTest.spots(practice: Boolean): Map<String, Rect> {
        val tags = listOf(YutTags.BOARD, YutTags.THROW, YutTags.LEAVE_MATCH) + if (practice) emptyList() else YutWire.reactionButtons.map { YutTags.react(it.first) }
        return tags.associateWith { whole(it) }
    }

    @Test
    fun everythingStandsInsideASmallScreenWithoutScrolling() {
        for ((w, h) in SMALL) for (practice in listOf(true, false)) {
            val seen = listOf(true, false).map { dark ->
                var spots = emptyMap<String, Rect>()
                runDesktopComposeUiTest(w, h) {
                    show(practice, dark)
                    spots = spots(practice)
                    System.getenv("CHECK_SNAPSHOT_DIR")?.let { dir ->
                        val image = org.jetbrains.skia.Image.makeFromBitmap(onRoot().captureToImage().asSkiaBitmap())
                        val file = File(dir, "yut-small-${w}x$h-${if (practice) "practice" else "online"}-${if (dark) "dark" else "light"}.png")
                        file.parentFile.mkdirs()
                        file.writeBytes(assertNotNull(image.encodeToData()).bytes)
                    }
                }
                spots
            }
            val at = "${w}x$h ${if (practice) "연습" else "1:1"}"
            assertEquals(seen[0], seen[1], "$at: 두 모드의 자리가 다르다")
            for ((tag, r) in seen[0]) assertTrue(r.top >= 0 && r.bottom <= h && r.left >= 0 && r.right <= w, "$at: $tag 이 화면 밖이다 — $r")
            val board = seen[0].getValue(YutTags.BOARD)
            assertTrue(board.width >= if (h < YutFitRule.SLIM_BELOW) 230f else 250f, "$at: 말판이 너무 작다 — ${board.width}")
            val emoji = seen[0].filterKeys { it.startsWith("yut.react.") }.values
            assertTrue(emoji.all { it.width >= 40f && it.height >= 40f }, "$at: 이모지가 눌렸다 — $emoji")
            // [나가기]가 이모지 줄에 있으면 마지막 이모지와 24dp 넘게 떨어진다.
            val leave = seen[0].getValue(YutTags.LEAVE_MATCH)
            for (e in emoji) if (e.top < leave.bottom && leave.top < e.bottom) assertTrue(leave.left - e.right >= 24f, "$at: 이모지와 [나가기]가 붙어 있다 — $e · $leave")
            val buttons = seen[0].filterKeys { it != YutTags.BOARD }.values.toList()
            for (i in buttons.indices) for (j in 0 until i) assertFalse(buttons[i].overlaps(buttons[j]), "$at: 단추가 겹친다 — ${buttons[i]} · ${buttons[j]}")
        }
    }

    /** [돌아왔어요]가 함께 서도 이모지 · [나가기]와 겹치지 않고, 이모지가 눌리지 않는다. */
    @Test
    fun comeBackNeverCrowdsTheEmojisOrLeave() {
        for ((w, h) in SMALL + listOf(320 to 560, 412 to 700, 390 to 900)) runDesktopComposeUiTest(w, h) {
            show(practice = false, dark = true, away = true)
            val back = whole(YutTags.COME_BACK)
            val leave = whole(YutTags.LEAVE_MATCH)
            val faces = YutWire.reactionButtons.map { whole(YutTags.react(it.first)) }
            assertTrue(faces.all { it.width >= 40f }, "${w}x$h: 이모지가 눌렸다 — $faces")
            assertTrue(back.left >= 0 && back.right <= faces.first().left, "${w}x$h: [돌아왔어요]와 이모지가 겹친다")
            for (i in 1 until faces.size) assertTrue(faces[i].left - faces[i - 1].right >= 4f, "${w}x$h: 이모지끼리 붙었다")
            assertTrue(faces.last().right <= w, "${w}x$h: 이모지가 화면 밖이다")
            assertTrue(leave.top >= faces.last().bottom || leave.left - faces.last().right >= 24f, "${w}x$h: 이모지와 [나가기]가 붙었다")
        }
    }

    /** 말 수 줄을 뺀 화면에서도 화면 읽어 주기에는 말 수가 그대로 읽힌다. */
    @Test
    fun pieceCountsAreStillReadAloudOnTheLowestScreen() = runDesktopComposeUiTest(360, 516) {
        show(practice = false, dark = true)
        val counts = YutNoticeText.seatCounts(4, 0, 0)
        assertEquals(0, onAllNodesWithText(counts).fetchSemanticsNodes().size, "말 수 줄이 남아 있다")
        val read = onAllNodes(SemanticsMatcher.expectValue(SemanticsProperties.StateDescription, counts)).fetchSemanticsNodes()
        assertEquals(2, read.size, "자리 카드 둘에서 말 수가 읽히지 않는다")
    }

    /** 끝난 글과 말 수 줄은 작은 말판 · 큰 글자에서도 한 줄에 끝까지 보인다("아쉽게 졌어 / 요" · "판 위 0 · 남"으로 잘리던 것). */
    @Test
    fun resultAndPieceCountsStayWholeOnOneLine() {
        for (scale in listOf(1f, 1.3f, 2f)) {
            for (side in listOf(YutFitRule.BOARD_LEAST_SLIM, YutFitRule.BOARD_LEAST, 328)) for ((winner, title) in listOf(0 to YutNoticeText.youWon, 1 to YutNoticeText.youLost)) runDesktopComposeUiTest(360, 780) {
                val base = table(practice = true)
                scaled(scale) { Box(Modifier.size(side.dp)) { YutResultCard(base.copy(game = base.game.copy(winnerSide = winner))) } }
                assertWhole(title, 1, "말판 $side · 글자 $scale")
            }
            for (w in listOf(320, 360)) runDesktopComposeUiTest(w, 780) {
                val rig = BoardGameRig(me = "00000000-0000-4000-8000-0000000000e1")
                val yut = YutStore(rig.host, rig.scope, rig.clock)
                mainClock.autoAdvance = false
                scaled(scale) { GamesYutMatchView(yut, table(practice = true), Modifier.fillMaxSize(), frozen = YutFrozenScene(null, 0.0)) }
                assertWhole(YutNoticeText.seatCounts(4, 0, 0), 2, "폭 $w · 글자 $scale")
            }
        }
    }

    /** 큰 글자에서 상대가 자리를 비우고 차례여도 이름이 끝까지 보인다(2배에서 이름이 '.'만 남던 것). 카드의 다른 글도 잘리지 않는다. */
    @Test
    fun theOpponentNameStaysWholeWithBigTextAwayAndTurn() {
        for (scale in listOf(1.3f, 2f)) for (w in listOf(320, 360, 412)) for (turn in 0..1) runDesktopComposeUiTest(w, 900) {
            val rig = BoardGameRig(me = "00000000-0000-4000-8000-0000000000e1")
            val yut = YutStore(rig.host, rig.scope, rig.clock)
            val base = table(practice = false)
            mainClock.autoAdvance = false
            scaled(scale) {
                GamesYutMatchView(yut, base.copy(game = base.game.copy(turnSeat = turn), seatAway = listOf(false, true)), Modifier.fillMaxSize(), frozen = YutFrozenScene(null, 0.0))
            }
            repeat(4) { mainClock.advanceTimeByFrame() }
            val at = "폭 $w · 글자 $scale · 차례 $turn"
            assertWhole("달토끼", 1, at)
            assertWhole("자리 비움", 1, at)
            assertWhole(if (turn == 0) YutNoticeText.myTurnTag else YutNoticeText.turnTag, 1, at)
        }
    }

    /** 보통 글자에서는 예전 그대로 한 줄이다 — '자리 비움'이 이름 옆에 선다. */
    @Test
    fun normalTextKeepsTheAwayTagBesideTheName() = runDesktopComposeUiTest(360, 900) {
        val rig = BoardGameRig(me = "00000000-0000-4000-8000-0000000000e1")
        val yut = YutStore(rig.host, rig.scope, rig.clock)
        val base = table(practice = false)
        mainClock.autoAdvance = false
        scaled(1f) {
            GamesYutMatchView(yut, base.copy(game = base.game.copy(turnSeat = 1), seatAway = listOf(false, true)), Modifier.fillMaxSize(), frozen = YutFrozenScene(null, 0.0))
        }
        repeat(4) { mainClock.advanceTimeByFrame() }
        val name = onNodeWithText("달토끼", useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
        val away = onNodeWithText("자리 비움", useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
        assertTrue(away.left >= name.right && away.top < name.bottom && name.top < away.bottom, "이름 옆이 아니다 — $name · $away")
    }

    /** 화면을 연 채 글자 크기를 바꿔도 새 크기로 다시 잰다(앞 크기를 그대로 써서 잘렸다). */
    @Test
    fun changingTheTextSizeWhileOpenMeasuresAgain() = runDesktopComposeUiTest(200, 80) {
        val scale = mutableFloatStateOf(1f)
        setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f, scale.floatValue)) {
                AingTheme(dark = true) { Box(Modifier.size(120.dp, 60.dp)) { FitOneLineText("기다림 4 · 판 위 0", TextStyle(fontSize = 12.sp), minScale = 0.5f) } }
            }
        }
        waitForIdle()
        assertWhole("기다림 4 · 판 위 0", 1, "1배")
        scale.floatValue = 2f
        waitForIdle()
        assertWhole("기다림 4 · 판 위 0", 1, "연 채로 2배")
    }

    private fun DesktopComposeUiTest.scaled(scale: Float, content: @Composable () -> Unit) = setContent {
        CompositionLocalProvider(LocalDensity provides Density(LocalDensity.current.density, scale)) { AingTheme(dark = true) { content() } }
    }

    private fun DesktopComposeUiTest.assertWhole(text: String, count: Int, at: String) {
        val nodes = onAllNodesWithText(text, useUnmergedTree = true).fetchSemanticsNodes()
        assertEquals(count, nodes.size, "$at: '$text' 자리 수")
        for (node in nodes) {
            val laid = mutableListOf<TextLayoutResult>()
            node.config[SemanticsActions.GetTextLayoutResult].action!!.invoke(laid)
            assertEquals(1, laid.single().lineCount, "$at: '$text' 가 두 줄이다")
val line = laid.single()
            // 줄인 글(…)도 잰 폭은 칸 안이라, 줄이지 않은 한 줄의 폭을 칸과 견준다.
            val whole = line.multiParagraph.intrinsics.maxIntrinsicWidth
            assertTrue(whole <= line.layoutInput.constraints.maxWidth + 0.5f, "$at: '$text' 가 잘렸다 — 글 $whole · 칸 ${line.layoutInput.constraints.maxWidth}")
        }
    }

    /** 다 들어가는 화면에서는 말판이 화면 폭 그대로고 [나가기]가 이모지 줄 아래에 있다. */
    @Test
    fun aRoomyScreenStaysAsItWas() = runDesktopComposeUiTest(390, 900) {
        show(practice = false, dark = true)
        val s = spots(practice = false)
        assertEquals(390f - 32f, s.getValue(YutTags.BOARD).width)
        val emoji = s.getValue(YutTags.react(YutWire.reactionButtons.first().first))
        assertTrue(s.getValue(YutTags.LEAVE_MATCH).top >= emoji.bottom)
    }

    /** 아래에서 날아오는 윷가락이 결과 줄 앞에 그려진다(줄 가운데 칸의 픽셀이 가락이 지나갈 때와 지나간 뒤에 다르다). */
    @Test
    fun flyingSticksPassInFrontOfTheResultLine() {
        fun line(elapsed: Double): List<Int> {
            var out = emptyList<Int>()
            runDesktopComposeUiTest(390, 900) {
                show(practice = true, dark = true, frozen = YutFrozenScene(YutEvent.Thrown(YutThrow.gae), elapsed))
                val label = onNodeWithText(YutNoticeText.lastThrowLabel, useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
                val px = onRoot().captureToImage().toPixelMap()
                val y0 = label.top.toInt()
                out = (y0 until y0 + 44).flatMap { y -> (150 until 230).map { x -> px[x, y].hashCode() } }
            }
            return out
        }
        val passing = line(0.15)
        val after = line(1.2)
        val changed = passing.indices.count { passing[it] != after[it] }
        assertTrue(changed > 300, "윷가락이 결과 줄 뒤로 가려진다(바뀐 픽셀 $changed)")
    }

    // MARK: 셈

    private val roomy = YutFitRule.Spaces(14, 4, 6, 16)
    private val tight = YutFitRule.Spaces(8, 0, 4, 8)

    private fun plan(available: Int, width: Int, online: Int? = 40, leave: Int? = 48, share: Boolean = true) =
        YutFitRule.plan(available, width, 250, roomy, tight, listOf(96, 70, 50), online, leave, share)

    @Test
    fun spacesShrinkFirstThenTheBoardThenTheLeaveButtonMovesBeside() {
        assertEquals(YutFitRule.Plan(roomy, 328, false), plan(800, 328))
        // 맨 아래 빈 곳(16)만 넘치면 그대로 둔다: 전부 732, 빈 곳을 빼면 716.
        assertEquals(YutFitRule.Plan(roomy, 328, false), plan(716, 328))
        assertEquals(YutFitRule.Plan(tight, 328, false), plan(715, 328))
        // 빈 곳만 줄여도 들어간다.
        assertEquals(YutFitRule.Plan(tight, 328, false), plan(684, 328))
        // 말판을 조금 줄인다(85% 이상) — [나가기]는 제자리.
        assertEquals(YutFitRule.Plan(tight, 292, false), plan(648, 328))
        // 더 작아져야 하면 [나가기]가 이모지 줄로 가고 말판이 다시 커진다.
        val beside = plan(593, 343)
        assertTrue(beside.leaveBeside && beside.board == 285, "$beside")
        // 한 줄에 안 들어가면(자리 비움 단추가 있을 때) 제자리에 두고 말판만 줄인다.
        assertEquals(YutFitRule.Plan(tight, 250, false), plan(593, 343, share = false))
        // 연습판(이모지 줄 없음)
        assertEquals(YutFitRule.Plan(tight, 285, false), plan(593, 343, online = null))
        // 가장 작은 변 아래로는 안 줄인다.
        assertEquals(250, plan(300, 288).board)
    }
}
