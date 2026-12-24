// 원본: Tests/CheckMobileKitTests/V1026YutScreenTests.swift · Demo/MobileDemoPhone1018Route.swift(yutScene) @ games/yut-tug-ui-ios 0ed434ee0 — Android(판 15)
//
// 윷놀이 새 판 화면(대표 확정 #d_GyLV4nDDYMBE ① ~ ⑥)을 **그려서** 잰다 — 말 고르기 · 던지는 중 · 결과 크게 · 업기 · 잡기 · 끝 여섯 장면을 두 모드로.
// 두 모드는 색만 다르고 읽히는 글은 같다(#r_HxsSbcUerv2o). 그림이 없으면 벡터. CHECK_YUTTUG_ART_DIR 가 있으면 그 그림으로도 그린다(출시 전 확인 캡처).
package com.yehsung.aingcheck.ui.games.yut

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.toComposeImageBitmap
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.click
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.runDesktopComposeUiTest
import com.yehsung.aingcheck.core.rules.yut.YutBoard
import com.yehsung.aingcheck.core.rules.yut.YutCaught
import com.yehsung.aingcheck.core.rules.yut.YutEvent
import com.yehsung.aingcheck.core.rules.yut.YutGameState
import com.yehsung.aingcheck.core.rules.yut.YutMotionMove
import com.yehsung.aingcheck.core.rules.yut.YutPhase
import com.yehsung.aingcheck.core.rules.yut.YutPiece
import com.yehsung.aingcheck.core.rules.yut.YutSetup
import com.yehsung.aingcheck.core.rules.yut.YutThrow
import com.yehsung.aingcheck.core.stores.yut.YutNoticeText
import com.yehsung.aingcheck.core.stores.yut.YutStore
import com.yehsung.aingcheck.core.stores.yut.YutTable
import com.yehsung.aingcheck.core.stores.yuttug.YutTugArtKind
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import com.yehsung.aingcheck.ui.components.PixelImage
import com.yehsung.aingcheck.ui.games.gomoku.BoardGameRig
import com.yehsung.aingcheck.ui.games.minigame.kit.GamesHeaderBar
import com.yehsung.aingcheck.ui.games.yuttug.YutTugArt
import com.yehsung.aingcheck.ui.games.yuttug.YutTugSprites
import com.yehsung.aingcheck.ui.theme.AingTheme
import org.jetbrains.skia.Image
import java.io.File
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

@OptIn(ExperimentalTestApi::class)
class GamesYutMatchDesktopTest {
    private companion object {
        val SCENES = listOf("pick", "pick-capture", "pick-pile", "pick-many", "throw", "landed", "stack", "capture", "won")
    }

    private class Scene(val table: YutTable, val frozen: YutFrozenScene)

    /** 아이폰 데모 `yutScene` 과 같은 판(나 = 0 편 · 연습판). */
    private fun scene(name: String): Scene {
        val home = YutPiece()
        fun at(pos: Int) = YutPiece(pos)
        var g = YutGameState.initial(YutSetup(players = 2, teams = false), 0).copy(
            pieces = listOf(listOf(at(3), home, home, home), listOf(at(5), at(13), at(13), home)),
            turnSeat = 0, turnIndex = 6, lastThrow = YutThrow.gae,
        )
        var event: YutEvent? = null
        var elapsed = 0.0
        var picks = false
        when (name) {
            "pick" -> { g = g.copy(phase = YutPhase.moving, pending = listOf(YutThrow.gae), throwsLeft = 0); picks = true }
            // 갈 곳이 서 있는 말과 겹치는 장면(대표 12-22): 새 말이 상대 말 칸으로 · 업힌 말 칸으로 · 갈 곳 셋. 첫 말이 고른 말이다.
            "pick-capture", "pick-pile", "pick-many" -> {
                val (pieces, pending) = when (name) {
                    "pick-capture" -> listOf(listOf(home, at(2), at(2), home), listOf(at(3), home, home, home)) to listOf(YutThrow.geol)
                    "pick-pile" -> listOf(listOf(at(2), at(4), at(4), home), listOf(at(13), home, home, home)) to listOf(YutThrow.gae)
                    else -> listOf(listOf(at(1), at(1), at(4), home), listOf(at(2), at(9), home, home)) to listOf(YutThrow.mo, YutThrow.geol, YutThrow.do_)
                }
                g = g.copy(pieces = pieces, phase = YutPhase.moving, pending = pending, lastThrow = pending.last(), throwsLeft = 0)
                picks = true
            }
            "throw", "landed" -> {
                g = g.copy(phase = YutPhase.moving, pending = listOf(YutThrow.gae), throwsLeft = 0)
                event = YutEvent.Thrown(YutThrow.gae)
                elapsed = if (name == "throw") 0.62 else 1.75
            }
            "stack" -> {
                g = g.copy(pieces = listOf(listOf(at(18), at(18), home, home), listOf(at(5), at(13), at(13), home)), phase = YutPhase.throwing, pending = emptyList(), throwsLeft = 1, turnSeat = 1)
                event = YutEvent.Moved(YutMotionMove(0, listOf(1), 16, listOf(17, 18), emptyList(), 2))
                elapsed = 0.95
            }
            "capture" -> {
                g = g.copy(pieces = listOf(listOf(at(5), home, home, home), listOf(home, at(13), at(13), home)), phase = YutPhase.throwing, pending = emptyList(), throwsLeft = 1)
                event = YutEvent.Moved(YutMotionMove(0, listOf(0), 3, listOf(4, 5), listOf(YutCaught(1, 0, 5)), null))
                elapsed = 0.96
            }
            "won" -> g = g.copy(
                pieces = listOf(List(4) { at(YutBoard.out) }, listOf(at(9), at(13), at(13), home)), phase = YutPhase.throwing, pending = emptyList(), winnerSide = 0,
            )
        }
        val legal = if (g.winnerSide == null && g.turnSeat == 0 && g.phase == YutPhase.moving) g.legalMoves() else emptyList()
        val table = YutTable(matchID = "ai-demo", isPractice = true, game = g, seatNames = listOf(YutNoticeText.me, "컴퓨터"), mySeat = 0, legal = legal)
        return Scene(table, YutFrozenScene(event, elapsed, picks))
    }

    private fun store(): YutStore {
        val rig = BoardGameRig(me = "00000000-0000-4000-8000-0000000000e1")
        return YutStore(rig.host, rig.scope, rig.clock)
    }

    private fun artFromDisk(): YutTugArt? {
        val dir = System.getenv("CHECK_YUTTUG_ART_DIR")?.let(::File)?.takeIf { it.isDirectory } ?: return null
        val art = YutTugArt()
        for (kind in YutTugArtKind.entries) {
            val file = File(dir, "${kind.cacheStem}.webp").takeIf { it.isFile } ?: continue
            art.installForTesting(kind, Image.makeFromEncoded(file.readBytes()).toComposeImageBitmap())
        }
        return art
    }

    private fun render(name: String, dark: Boolean, art: YutTugArt?): PixelImage {
        val s = scene(name)
        val yut = store()
        return DesktopSnapshots.render(390, 900) {
            AingTheme(dark = dark) {
                Column(Modifier.fillMaxSize().background(AingTheme.colors.background)) {
                    GamesHeaderBar(YutNoticeText.title, subtitle = YutNoticeText.noStake, onBack = {})
                    GamesYutMatchView(yut, s.table, Modifier.fillMaxSize(), art = art?.sprites() ?: YutTugSprites.vector, frozen = s.frozen)
                }
            }
        }
    }

    @Test
    fun scenesStandInBothModesAndArt() {
        val art = artFromDisk()
        val out = DesktopSnapshots.outDir()
        for (name in SCENES) {
            val dark = render(name, true, null)
            val light = render(name, false, null)
            assertFalse(dark.argb.contentEquals(light.argb), "$name: 두 모드가 같은 픽셀")
            assertTrue(dark.distinctColors() >= 40 && light.distinctColors() >= 40, "$name: 판이 그려지지 않았다")
            DesktopSnapshots.writePng(dark, File(out, "yut-new-$name-dark-vector.png"))
            DesktopSnapshots.writePng(light, File(out, "yut-new-$name-light-vector.png"))
            if (art != null) {
                DesktopSnapshots.writePng(render(name, true, art), File(out, "yut-new-$name-dark.png"))
                DesktopSnapshots.writePng(render(name, false, art), File(out, "yut-new-$name-light.png"))
            }
        }
    }

    private fun readTexts(dark: Boolean): List<Int> {
        var counts: List<Int> = emptyList()
        runDesktopComposeUiTest(390, 900) {
            val s = scene("pick")
            val yut = store()
            mainClock.autoAdvance = false
            setContent { AingTheme(dark = dark) { GamesYutMatchView(yut, s.table, Modifier.fillMaxSize()) } }
            repeat(4) { mainClock.advanceTimeByFrame() }
            onNodeWithTag(YutTags.THROW).assertIsDisplayed()
            counts = listOf(YutNoticeText.lastThrowLabel, YutNoticeText.pickPiece, YutNoticeText.myTurnTag, YutNoticeText.leaveGame, "컴퓨터")
                .map { t -> onAllNodesWithText(t, substring = true).fetchSemanticsNodes().size }
        }
        return counts
    }

    @Test
    fun bothModesReadTheSame() {
        val dark = readTexts(true)
        val light = readTexts(false)
        assertTrue(dark.none { it == 0 }, "판 글이 빠졌다: $dark")
        assertEquals(dark, light, "두 모드의 글이 다르다")
    }

    /** 말을 누르면 갈 곳이 잔상으로 서고 줄이 바뀐다 — 잔상 곁에 글자는 없다(대표 #d_aR9QoR8wtsMe). */
    @Test
    fun tappingAPieceShowsWhereItCanGo() = runDesktopComposeUiTest(390, 900) {
        val s = scene("pick")
        val yut = store()
        mainClock.autoAdvance = false
        setContent { AingTheme(dark = true) { GamesYutMatchView(yut, s.table, Modifier.fillMaxSize()) } }
        repeat(4) { mainClock.advanceTimeByFrame() }
        assertEquals(1, onAllNodesWithText(YutNoticeText.pickPiece).fetchSemanticsNodes().size)
        onNodeWithTag(YutTags.token(0, 3)).performTouchInput { click(center) }
        repeat(4) { mainClock.advanceTimeByFrame() }
        onNodeWithTag(YutTags.target(5)).assertIsDisplayed()
        assertEquals(1, onAllNodesWithText(YutNoticeText.pickTarget).fetchSemanticsNodes().size, "고른 뒤 줄이 '갈 곳을 눌러요'가 아니다")
        assertEquals(0, onAllNodesWithText("잡", substring = true).fetchSemanticsNodes().size, "잔상 곁에 글자가 있다")
    }
}
