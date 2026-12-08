// 원본 없음 — 안드로이드 박치기 축구 연습 화면(12-07 까다로운 검토 review-android)을 **화면으로** 잰다.
//
//  ① 두 모드(밝음 · 어두움) 구성이 같다(대표 상시 규칙: 색 · 질감만 다르고 요소 · 위치 · 순서 · 글은 같다) — 의미 나무의 꼬리표 · 글 · 설명 ·
//     꺼짐 · 자리(px)를 장면 여섯(로비 · 잠긴 로비 · 판 · 정지 · 3-2-1 · 결과)마다 두 모드로 뽑아 같아야 한다. 기준선: 장면끼리는 달라야 한다.
//  ② 판 캔버스 안은 시안 색 고정 — 판 · 3-2-1 · 결과에서 두 모드 캔버스 픽셀이 같다. 기준선: 정지 가림막(모드 색)은 두 모드가 다르다.
//  ③ 골대 앞 조각 차례(12-07 K5 · 맥 4a04683c): 기둥은 몸 앞, 공은 기둥 앞(늘 보인다) — 기둥 자리 한 점의 색으로 잰다.
//  ④ 누른 채 단추가 꺼지면(정지) 눌린 모양이 남지 않는다 — 이어하기 뒤 단추 픽셀이 누르기 전과 같다(대조: 누른 동안은 다르다).
//  ⑤ 로비에 같은 글이 두 번 나오지 않는다(한 글 줄이 다른 글 줄 안에 통째로 들어 있으면 반복 — '1:1' 옆 '1:1 대결은 곧 열려요' ·
//     맨 위 규칙 줄과 하는 법 셋째 줄). 기준선: 판정기가 그 두 옛 꼴을 반복으로 잡는다.
//  렌더 PNG 는 ui/build/aingcheck-snapshots/desktop/bump-soccer-*.png 에 남긴다(사람이 직접 본다 — 골든 대조는 아직 두지 않는다).
package com.yehsung.aingcheck.ui.games.bumpsoccer

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.PixelMap
import androidx.compose.ui.graphics.toPixelMap
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.DesktopComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.runDesktopComposeUiTest
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerBackdrop
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerPracticeLevel
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerButton
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerLock
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerPose
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerPracticeModel
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerPracticeText
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import com.yehsung.aingcheck.ui.components.PixelImage
import com.yehsung.aingcheck.ui.components.SnapshotCompare
import com.yehsung.aingcheck.ui.games.minigame.canvasFont
import com.yehsung.aingcheck.ui.theme.AingTheme
import java.io.File
import kotlin.math.roundToInt
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotEquals
import kotlin.test.assertTrue

@OptIn(ExperimentalTestApi::class)
class BumpSoccerScreenDesktopTest {
    private companion object {
        const val W = 390
        const val H = 844
        const val SEED: ULong = 20_261_207uL
        const val F60 = 16_666_667L
    }

    enum class Shot { lobby, locked, playing, paused, countdown, result }

    /** 장면 하나의 모델(같은 장면은 늘 같은 판 — 씨앗 · 입력 고정). 프레임 시계는 돌리지 않는다(시험이 판을 민다). */
    private fun model(shot: Shot): BumpSoccerPracticeModel {
        val m = BumpSoccerPracticeModel(null) { SEED }
        when (shot) {
            Shot.lobby -> Unit
            Shot.locked -> m.lockReason = { BumpSoccerLock.text(listOf("콩이네")) }
            Shot.result -> {
                m.start(BumpSoccerPracticeLevel.hard)
                var guard = 0
                while (m.phase != BumpSoccerPracticeModel.Phase.finished && guard++ < 20_000) m.advance(F60)
                assertEquals(BumpSoccerPracticeModel.Phase.finished, m.phase, "결과 장면이 끝나지 않았다")
                m.unlockResult()
            }
            Shot.playing, Shot.paused, Shot.countdown -> {
                m.start(BumpSoccerPracticeLevel.normal)
                for (f in 0 until 330) {
                    m.setButton(BumpSoccerButton.right, f in 90..200)
                    if (f == 150 || f == 260) m.setButton(BumpSoccerButton.kick, true)
                    if (f == 175) m.setButton(BumpSoccerButton.jump, true)
                    m.advance(F60)
                }
                m.setButton(BumpSoccerButton.right, false)
                if (shot != Shot.playing) m.pause()
                if (shot == Shot.countdown) {
                    m.resume()
                    repeat(20) { m.advance(F60) }
                    assertEquals(BumpSoccerPracticeModel.Phase.countdown, m.phase)
                }
            }
        }
        return m
    }

    @Composable
    private fun Screen(model: BumpSoccerPracticeModel, dark: Boolean) {
        AingTheme(dark = dark) {
            Box(Modifier.size(W.dp, H.dp)) {
                val art = remember { BumpSoccerArt() }
                BumpSoccerScreen(model, art, null, onBack = {}, frameLoop = false)
            }
        }
    }

    /** 의미 나무 한 줄씩: 깊이 · 꼬리표 · 글 · 설명 · 꺼짐 · 자리(px). 색은 넣지 않는다(두 모드가 달라도 되는 것). */
    private fun DesktopComposeUiTest.layout(): List<String> {
        val out = mutableListOf<String>()
        fun walk(n: SemanticsNode, depth: Int) {
            val c = n.config
            val text = c.getOrNull(SemanticsProperties.Text)?.joinToString("|") { it.text }
            val desc = c.getOrNull(SemanticsProperties.ContentDescription)?.joinToString("|")
            val tag = c.getOrNull(SemanticsProperties.TestTag)
            val off = c.contains(SemanticsProperties.Disabled)
            val b = n.boundsInRoot
            out += "$depth ${tag ?: "-"} t=${text ?: "-"} d=${desc ?: "-"} off=$off " +
                "[${b.left.roundToInt()},${b.top.roundToInt()},${b.right.roundToInt()},${b.bottom.roundToInt()}]"
            for (child in n.children) walk(child, depth + 1)
        }
        walk(onRoot(useUnmergedTree = true).fetchSemanticsNode(), 0)
        return out
    }

    /** 화면의 글 줄(의미 나무 Text) — 하는 법 줄머리 '· ' 는 떼고 잰다. */
    private fun DesktopComposeUiTest.texts(): List<String> {
        val out = mutableListOf<String>()
        fun walk(n: SemanticsNode) {
            n.config.getOrNull(SemanticsProperties.Text)?.forEach { out += it.text.removePrefix("· ").trim() }
            for (child in n.children) walk(child)
        }
        walk(onRoot(useUnmergedTree = true).fetchSemanticsNode())
        return out.filter { it.isNotEmpty() }
    }

    /** 반복 짝: 같은 글 두 줄, 또는 한 줄이 다른 줄 안에 통째로 들어 있다. */
    private fun repeats(lines: List<String>): List<Pair<String, String>> {
        val out = mutableListOf<Pair<String, String>>()
        for (i in lines.indices) for (j in lines.indices) {
            if (i == j) continue
            if ((lines[i] == lines[j] && i < j) || (lines[i] != lines[j] && lines[j].contains(lines[i]))) out += lines[i] to lines[j]
        }
        return out
    }

    @Test
    fun lobbySaysEachLineOnce() = runDesktopComposeUiTest(W, H) {
        // 기준선: 판정기가 옛 꼴 둘을 잡는다.
        assertEquals(listOf("1:1" to "1:1 대결은 곧 열려요"), repeats(listOf("1:1", "1:1 대결은 곧 열려요", "컴퓨터와 연습")))
        assertEquals(1, repeats(listOf(BumpSoccerPracticeText.lobbyRules, "하는 법", BumpSoccerPracticeText.lobbyRules)).size)
        val models = listOf(Shot.lobby, Shot.locked).associateWith { model(it) }
        var shot by mutableStateOf(Shot.lobby)
        setContent { Screen(models.getValue(shot), dark = false) }
        for (s in models.keys) {
            shot = s
            waitForIdle()
            val lines = texts()
            assertTrue(lines.size >= 12, "$s: 글 줄을 ${lines.size}개만 읽었다 — $lines")
            assertEquals(1, lines.count { it == BumpSoccerPracticeText.lobbyRules }, "$s: 규칙 한 줄은 맨 위에 한 번 — $lines")
            assertEquals(emptyList(), repeats(lines), "$s: 로비에 같은 글이 두 번 — $lines")
        }
    }

    private fun same(a: PixelMap, b: PixelMap): Boolean {
        if (a.width != b.width || a.height != b.height) return false
        for (y in 0 until a.height) for (x in 0 until a.width) if (a[x, y] != b[x, y]) return false
        return true
    }

    /**
     * 캔버스 캡처 비교 — 둥근 모서리(18dp) 밖은 바탕(모드 색)이 비치므로 네 귀퉁이 정사각형은 뺀다. 둘레 1px 도 뺀다: 판은 292:302 를
     * 한 배율로 맞춰 가운데 두므로(맥 · 아이폰 그리기와 같은 셈) 칸 px 이 그 비에 딱 안 떨어지면 양옆에 0.1px 남짓 바탕이 섞인다
     * (12-07 검토 실측 — 358×370 칸에서 다른 픽셀 664 = 왼 · 오른 끝 줄 332줄씩). 다른 픽셀 수 · 둘레 상자를 돌려준다.
     */
    private fun diffInsideCorners(a: PixelMap, b: PixelMap, corner: Int): String? {
        if (a.width != b.width || a.height != b.height) return "크기 ${a.width}x${a.height} ≠ ${b.width}x${b.height}"
        var n = 0
        var x0 = Int.MAX_VALUE
        var y0 = Int.MAX_VALUE
        var x1 = -1
        var y1 = -1
        for (y in 0 until a.height) for (x in 0 until a.width) {
            val inCorner = (x < corner || x >= a.width - corner) && (y < corner || y >= a.height - corner)
            val onEdge = x == 0 || y == 0 || x == a.width - 1 || y == a.height - 1
            if (!inCorner && !onEdge && a[x, y] != b[x, y]) {
                n += 1
                x0 = minOf(x0, x); y0 = minOf(y0, y); x1 = maxOf(x1, x); y1 = maxOf(y1, y)
            }
        }
        return if (n == 0) null else "다른 픽셀 $n · 상자 [$x0,$y0 ~ $x1,$y1] / ${a.width}x${a.height}"
    }

    private fun sameInsideCorners(a: PixelMap, b: PixelMap, corner: Int): Boolean = diffInsideCorners(a, b, corner) == null

    @Test
    fun twoModesShareOneLayout() = runDesktopComposeUiTest(W, H) {
        var shot by mutableStateOf(Shot.lobby)
        var dark by mutableStateOf(false)
        val models = Shot.entries.associateWith { model(it) }
        setContent { Screen(models.getValue(shot), dark) }
        val layouts = mutableMapOf<Pair<Shot, Boolean>, List<String>>()
        for (s in Shot.entries) for (d in listOf(false, true)) {
            shot = s
            dark = d
            waitForIdle()
            layouts[s to d] = layout()
        }
        val diffs = Shot.entries.filter { layouts[it to false] != layouts[it to true] }.map { s ->
            val a = layouts.getValue(s to false)
            val b = layouts.getValue(s to true)
            "$s: 밝음 ${a.size}줄 · 어두움 ${b.size}줄 — " + a.zip(b).firstOrNull { it.first != it.second }?.let { "${it.first} ≠ ${it.second}" }
        }
        assertTrue(diffs.isEmpty(), "두 모드 구성이 다르다:\n" + diffs.joinToString("\n"))
        // 기준선: 장면이 바뀌면 나무가 바뀐다(비교가 내용을 본다 — 잠금 줄 하나 · 정지 가림막 하나).
        assertNotEquals(layouts[Shot.lobby to false], layouts[Shot.locked to false])
        assertNotEquals(layouts[Shot.playing to false], layouts[Shot.paused to false])
        assertTrue(layouts.getValue(Shot.locked to false).any { "bumpSoccer.lock" in it }, "잠긴 로비에 자물쇠 줄이 없다")
        assertTrue(layouts.getValue(Shot.paused to true).any { "bumpSoccer.resume" in it }, "정지에 [이어하기]가 없다")

        // ② 판 캔버스 안은 두 모드가 같은 픽셀.
        for (s in listOf(Shot.playing, Shot.countdown, Shot.result)) {
            shot = s
            dark = false
            waitForIdle()
            val light = onNodeWithTag(BumpSoccerTags.CANVAS).captureToImage().toPixelMap()
            dark = true
            waitForIdle()
            val night = onNodeWithTag(BumpSoccerTags.CANVAS).captureToImage().toPixelMap()
            val corner = (BumpSoccerLayout.canvasRadius.value * density.density).toInt() + 1
            val diff = diffInsideCorners(light, night, corner)
            assertTrue(diff == null, "$s: 판 캔버스가 모드에 따라 달라졌다(판 안은 시안 색 고정) — $diff")
        }
        // 기준선: 정지 가림막은 모드 색 — 같은 자리 캡처가 두 모드에서 다르다.
        shot = Shot.paused
        dark = false
        waitForIdle()
        val pausedLight = onNodeWithTag(BumpSoccerTags.CANVAS).captureToImage().toPixelMap()
        dark = true
        waitForIdle()
        val pausedDark = onNodeWithTag(BumpSoccerTags.CANVAS).captureToImage().toPixelMap()
        val corner = (BumpSoccerLayout.canvasRadius.value * density.density).toInt() + 1
        assertFalse(sameInsideCorners(pausedLight, pausedDark, corner), "정지 가림막이 두 모드에서 같다 — 캡처가 내용을 못 본다")
    }

    /** ④ ◀ 를 누른 채 [일시정지] → [이어하기] → 3-2-1 뒤: 단추가 누르기 전 모양으로 돌아와 있다. */
    @Test
    fun heldButtonDoesNotStayPressedAcrossPause() = runDesktopComposeUiTest(W, H) {
        val m = model(Shot.playing)
        setContent { Screen(m, false) }
        waitForIdle()
        val tag = BumpSoccerTags.button(BumpSoccerButton.left)
        val idle = onNodeWithTag(tag).captureToImage().toPixelMap()
        onNodeWithTag(tag).performTouchInput { down(center) }
        waitForIdle()
        val pressed = onNodeWithTag(tag).captureToImage().toPixelMap()
        assertFalse(same(idle, pressed), "대조: 누른 동안 단추 모양이 바뀌어야 한다")
        // 누름이 정말 모델에 닿았나(골 연출 중이면 몸이 안 움직이니 움직일 때까지 — 최대 4초).
        val x0 = m.run!!.game.bodyL.x
        var moved = false
        var frames = 0
        while (!moved && frames++ < 240) {
            m.advance(F60)
            moved = m.run!!.game.bodyL.x < x0
        }
        assertTrue(moved, "누른 ◀ 가 몸을 왼쪽으로 옮기지 않았다")
        m.pause()
        waitForIdle()
        m.resume()
        var guard = 0
        while (m.phase != BumpSoccerPracticeModel.Phase.playing && guard++ < 400) m.advance(F60)
        waitForIdle()
        val after = onNodeWithTag(tag).captureToImage().toPixelMap()
        assertTrue(same(idle, after), "정지 전에 누른 ◀ 가 이어하기 뒤에도 눌린 모양으로 남았다")
        onNodeWithTag(tag).performTouchInput { up() }
    }

    // MARK: ③ 골대 앞 조각 차례(벡터)

    private fun paint(scene: BumpSoccerScene): PixelImage = DesktopSnapshots.render(292, 302) {
        val measurer = rememberTextMeasurer()
        val font = canvasFont()
        AingTheme(dark = false) {
            Canvas(Modifier.fillMaxSize()) {
                with(BumpSoccerPainter) { paintSoccer(scene, BumpSoccerSprites.vector, BumpSoccerPlayers.vector, BumpSoccerPainter.Pen(measurer, font)) }
            }
        }
    }

    /** 논리 판 (x, y) 한 점의 색(DesktopSnapshots 밀도 2 — 판 292 = 584px). */
    private fun PixelImage.at(x: Float, y: Float): Triple<Int, Int, Int> {
        val c = argb[(y * 2).toInt() * width + (x * 2).toInt()]
        return Triple((c shr 16) and 0xFF, (c shr 8) and 0xFF, c and 0xFF)
    }

    @Test
    fun goalFrontPiecesSitBetweenBodyAndBall() {
        // 기둥 점선 x=24 · 'on' 칸 y 241~244(205 부터 3 켬 · 3 끔). 그 안의 한 점 (24, 242.5).
        val px = 24f
        val py = 242.5f
        val groundY = 272.0
        // 공이 기둥 위: 공 가운데 오각형(진한 남색)이 보여야 한다 — 기둥(흰 0.55)이 위에 그려지면 밝아진다.
        val ballScene = BumpSoccerScene(BumpSoccerBackdrop.dusk, BumpSoccerPose(px.toDouble(), groundY - py, 120.0, 18.0, 200.0, 18.0))
        // 몸이 기둥 위(왼쪽 아잉 가운데 y 240): 기둥이 몸 앞이면 연보라 위에 흰 점선이 섞여 초록 값이 오른다.
        val bodyScene = BumpSoccerScene(BumpSoccerBackdrop.dusk, BumpSoccerPose(146.0, 150.0, px.toDouble(), groundY - 240.0, 200.0, 18.0))
        // 기준선: 같은 몸을 기둥에서 떨어진 x=60 에 두면 같은 자리(몸 안 같은 점)는 연보라 그대로.
        val bodyAway = BumpSoccerScene(BumpSoccerBackdrop.dusk, BumpSoccerPose(146.0, 150.0, 60.0, groundY - 240.0, 200.0, 18.0))
        val shots = mapOf("ball-on-post" to ballScene, "body-on-post" to bodyScene, "body-away" to bodyAway).mapValues { paint(it.value) }
        val out = DesktopSnapshots.outDir()
        for ((name, image) in shots) DesktopSnapshots.writePng(image, File(out, "bump-soccer-k5-$name.png"))

        val ball = shots.getValue("ball-on-post").at(px, py)
        assertTrue(ball.first < 130, "공 가운데가 기둥에 가렸다(공은 늘 앞) — $ball")
        val body = shots.getValue("body-on-post").at(px, py)
        val bare = shots.getValue("body-away").at(60f, py)
        assertTrue(bare.second < 185, "기준선: 기둥 없는 몸 한 점은 연보라(초록 ${bare.second})")
        assertTrue(body.second > bare.second + 25, "기둥이 몸 뒤에 그려졌다(몸 앞이어야 한다) — 기둥 자리 $body · 몸만 $bare")
    }

    // MARK: 렌더(사람이 본다)

    @Test
    fun rendersEveryShotInBothModes() {
        val out = DesktopSnapshots.outDir()
        for (shot in Shot.entries) {
            val lightModel = model(shot)
            val darkModel = model(shot)
            val light = DesktopSnapshots.render(W, H) { Screen(lightModel, false) }
            val dark = DesktopSnapshots.render(W, H) { Screen(darkModel, true) }
            DesktopSnapshots.writePng(light, File(out, "bump-soccer-$shot-light.png"))
            DesktopSnapshots.writePng(dark, File(out, "bump-soccer-$shot-dark.png"))
            assertTrue(light.distinctColors() >= 64, "$shot 밝음: 색이 ${light.distinctColors()}개 — 그려지지 않았다")
            assertFalse(SnapshotCompare.diff(light, dark).identical, "$shot: 두 모드가 같은 픽셀 — 모드가 안 먹었다")
        }
    }
}
