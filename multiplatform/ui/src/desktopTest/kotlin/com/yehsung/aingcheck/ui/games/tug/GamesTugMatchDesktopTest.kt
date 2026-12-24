// 원본: Tests/CheckMobileKitTests/V1026TugScreenTests.swift @ games/yut-tug-ui-ios 0ed434ee0(장면 · 두 모드) — Android(판 15)
//
// 줄다리기 새 판 화면(대표 확정 #d_GyLV4nDDYMBE ⑦)을 **그려서** 잰다 — 판 중 · 판 사이 쉼 · 끝 세 장면을 두 모드로. 두 모드는 색만 다르고
// 읽히는 글(구성)은 같다(#r_HxsSbcUerv2o). 그림이 없으면 벡터로 선다. 서버 그림 폴더(CHECK_YUTTUG_ART_DIR)가 있으면 그 그림으로도 그린다(출시 전 확인 캡처).
package com.yehsung.aingcheck.ui.games.tug

import com.yehsung.aingcheck.ui.games.duel.DuelLeaveTags
import androidx.compose.ui.test.click
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.toComposeImageBitmap
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.runDesktopComposeUiTest
import androidx.compose.ui.test.assertIsDisplayed
import com.yehsung.aingcheck.core.stores.tug.TugNoticeText
import com.yehsung.aingcheck.core.stores.tug.TugScreen
import com.yehsung.aingcheck.core.stores.tug.TugStore
import com.yehsung.aingcheck.core.stores.yuttug.YutTugArtKind
import com.yehsung.aingcheck.core.wire.games.TugStatePayload
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import com.yehsung.aingcheck.ui.components.PixelImage
import com.yehsung.aingcheck.ui.games.gomoku.BoardGameRig
import com.yehsung.aingcheck.ui.games.minigame.kit.GamesHeaderBar
import com.yehsung.aingcheck.ui.games.yuttug.YutTugArt
import com.yehsung.aingcheck.ui.theme.AingTheme
import org.jetbrains.skia.Image
import java.io.File
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

@OptIn(ExperimentalTestApi::class)
class GamesTugMatchDesktopTest {
    private companion object {
        const val ME = "00000000-0000-4000-8000-0000000000e1"
        const val PEER = "00000000-0000-4000-8000-0000000000d2"
        val SCENES = listOf("playing", "break", "won")
        val TEXTS = listOf(TugNoticeText.resign, TugNoticeText.roundOf(2, 3), "솜사탕", TugNoticeText.me)
    }

    /** 아이폰 데모 `tugStateJSON` 과 같은 판(세 판 중 2판 · 내가 1판 이김). */
    private fun stateJson(scene: String, nowMs: Double): String {
        val me = listOf(0, 30, null, 80, -20, 0, 140, 10, 0, 40, -60, 0, 20, null, 0, 10, 0)
        val them = listOf(60, null, 90, 150, null, 30, 0, null, 120, 80, null, 40, 0, 160, null, 90)
        fun arr(a: List<Int?>) = "[" + a.joinToString(",") { it?.toString() ?: "null" } + "]"
        fun zeros(n: Int) = "[" + List(n) { "0" }.joinToString(",") + "]"
        var status = "active"
        var start = nowMs - 8_700
        var round = 2
        var results = """["me"]"""
        var tail = """"result": null, "winner": null, "end_reason": null, "final": null"""
        var meHits = me
        var opHits = them
        when (scene) {
            "break" -> { start = nowMs + 2_400; meHits = emptyList(); opHits = emptyList() }
            "won" -> {
                status = "finished"; start = nowMs - 30_000; round = 3; results = """["me","op","me"]"""
                tail = """"result": "challenger_win", "winner": "$ME", "end_reason": "rounds", "final": {"pos": 15, "decided_beat": 12}"""
            }
        }
        return """
        {"match_id": "aaaaaaaa-0000-4000-8000-00000000d0d0", "status": "$status", "stake": 5,
         "server_now_ms": ${nowMs.toLong()}, "accepted_at_ms": ${(start - 5000).toLong()}, "start_at_ms": ${start.toLong()},
         "beats": 41, "line": 15, "duration_ms": 20000, "report_ms": 1000, "countdown_ms": 3000,
         "rounds": 3, "round_no": $round, "round_break_ms": 4000, "round_results": $results,
         "me": {"id": "$ME", "display_name": "나", "ready": true, "seq": 9, "hits": ${arr(meHits)}, "extras": ${zeros(meHits.size)}},
         "opponent": {"id": "$PEER", "display_name": "솜사탕", "ready": true, "seq": 9, "hits": ${arr(opHits)}, "extras": ${zeros(opHits.size)}},
         $tail, "my_device": null, "frames": null, "ruby_balance": 120}
        """.trimIndent()
    }

    private fun store(scene: String, rig: BoardGameRig = BoardGameRig(me = ME)): TugStore {
        val tug = TugStore(rig.host, rig.scope, rig.clock)
        tug.loopStepSeconds = 3_600.0
        tug.outgoingPollSeconds = 3_600.0
        tug.lobbyPollSeconds = 3_600.0
        tug.makeFrameChannel = { null }
        val nowMs = rig.clock().timeIntervalSince1970 * 1000
        tug.applyState(SwiftJson.decode(TugStatePayload.serializer(), stateJson(scene, nowMs)))
        val frozen = tug.uptime()
        tug.uptime = { frozen }
        return tug
    }

    /** 서버 그림 폴더(받은 그림 그대로 — 캡처용). 없으면 null(벡터). */
    private fun artFromDisk(): YutTugArt? {
        val dir = System.getenv("CHECK_YUTTUG_ART_DIR")?.let(::File)?.takeIf { it.isDirectory } ?: return null
        val art = YutTugArt()
        for (kind in YutTugArtKind.entries) {
            val file = File(dir, "${kind.cacheStem}.webp").takeIf { it.isFile } ?: continue
            art.installForTesting(kind, Image.makeFromEncoded(file.readBytes()).toComposeImageBitmap())
        }
        return art
    }

    private fun render(scene: String, dark: Boolean, art: YutTugArt?): PixelImage {
        val tug = store(scene)
        return DesktopSnapshots.render(390, 780) {
            AingTheme(dark = dark) {
                Column(Modifier.fillMaxSize().background(AingTheme.colors.background)) {
                    GamesHeaderBar(TugNoticeText.title, subtitle = TugNoticeText.stake(5), onBack = {})
                    GamesTugMatchView(tug, 60, Modifier.weight(1f), art = art?.sprites() ?: com.yehsung.aingcheck.ui.games.yuttug.YutTugSprites.vector)
                }
            }
        }
    }

    @Test
    fun scenesStandInBothModesAndArt() {
        val art = artFromDisk()
        val out = DesktopSnapshots.outDir()
        for (scene in SCENES) {
            val dark = render(scene, true, null)
            val light = render(scene, false, null)
            assertFalse(dark.argb.contentEquals(light.argb), "$scene: 두 모드가 같은 픽셀")
            assertTrue(dark.distinctColors() >= 40 && light.distinctColors() >= 40, "$scene: 판이 그려지지 않았다")
            DesktopSnapshots.writePng(dark, File(out, "tug-new-$scene-dark-vector.png"))
            DesktopSnapshots.writePng(light, File(out, "tug-new-$scene-light-vector.png"))
            if (art != null) {
                DesktopSnapshots.writePng(render(scene, true, art), File(out, "tug-new-$scene-dark.png"))
                DesktopSnapshots.writePng(render(scene, false, art), File(out, "tug-new-$scene-light.png"))
            }
        }
    }

    /** 세 장면이 코어 스냅숏 그대로 선다(판 중 · 쉼 · 끝). */
    @Test
    fun scenesAreTheCoreScreens() {
        assertEquals(TugScreen.playing, store("playing").let { it.snapshot(it.uptime()).screen })
        val pause = store("break").let { it.snapshot(it.uptime()) }
        assertEquals(TugScreen.countdown, pause.screen)
        assertTrue(pause.isRoundBreak)
        val playing = store("playing").let { it.snapshot(it.uptime()) }
        assertTrue(playing.beatGrades.isNotEmpty() && playing.myLastLabel != null, "판 중 힘 글 · 박자 점이 비었다")
        assertEquals(TugScreen.finished, store("won").let { it.snapshot(it.uptime()).screen })
    }

    /** 두 모드는 같은 글을 둔다 — 판 중 글 묶음이 같다(#r_HxsSbcUerv2o). */
    private fun readTexts(dark: Boolean): List<Int> {
        var counts: List<Int> = emptyList()
        runDesktopComposeUiTest(390, 780) {
            val tug = store("playing")
            // 판 중엔 프레임 루프가 늘 돈다 — 시계를 멈추고 몇 장만 넘긴다(waitForIdle 은 끝나지 않는다).
            mainClock.autoAdvance = false
            setContent { AingTheme(dark = dark) { GamesTugMatchView(tug, 60, Modifier.fillMaxSize()) } }
            repeat(4) { mainClock.advanceTimeByFrame() }
            onNodeWithTag(TugTags.PULL).assertIsDisplayed()
            onNodeWithTag(TugTags.FIELD).assertIsDisplayed()
            counts = TEXTS.map { t -> onAllNodesWithText(t, substring = true).fetchSemanticsNodes().size }
        }
        return counts
    }

    /** 〔판 22〕 [기권]을 확인했는데 서버에 못 닿으면 까닭 한 줄이 떴다가 4초 뒤 걷힌다(전에는 아무 일도 안 일어난 것처럼 보였다). */
    @Test
    fun resignThatCannotReachTheServerSaysWhy() = runDesktopComposeUiTest(390, 780) {
        val rig = BoardGameRig(me = ME)
        val tug = store("playing", rig)
        mainClock.autoAdvance = false
        setContent { AingTheme(dark = true) { GamesTugMatchView(tug, 60, Modifier.fillMaxSize()) } }
        repeat(4) { mainClock.advanceTimeByFrame() }
        onNodeWithTag(DuelLeaveTags.RESIGN_FAILED, useUnmergedTree = true).assertDoesNotExist()
        onNodeWithTag(TugTags.RESIGN).performTouchInput { click(center) }
        repeat(40) { mainClock.advanceTimeByFrame() }
        onNodeWithText(TugNoticeText.confirmResign, useUnmergedTree = true).performTouchInput { click(center) }
        mainClock.advanceTimeByFrame()
        runOnUiThread { rig.testScope.testScheduler.runCurrent() }
        repeat(4) { mainClock.advanceTimeByFrame() }
        assertEquals(1, rig.server.count("tug_resign"), "기권이 서버로 안 갔다")
        onNodeWithTag(DuelLeaveTags.RESIGN_FAILED, useUnmergedTree = true).assertIsDisplayed()
        assertFalse(tug.match!!.isFinished)
        mainClock.advanceTimeBy(4_200)
        onNodeWithTag(DuelLeaveTags.RESIGN_FAILED, useUnmergedTree = true).assertDoesNotExist()
    }

    @Test
    fun bothModesReadTheSame() {
        val dark = readTexts(true)
        val light = readTexts(false)
        assertTrue(dark.none { it == 0 }, "판 중 글이 빠졌다: ${TEXTS.zip(dark)}")
        assertEquals(dark, light, "두 모드의 글이 다르다")
    }
}
