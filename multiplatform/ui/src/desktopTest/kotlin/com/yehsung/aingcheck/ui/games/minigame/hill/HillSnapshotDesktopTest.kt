// 원본: Sources/check/MiniGameHill.swift @ wt-hill-1206 d47f80cb(HillGameView 장면 구성) · 설계서 SPEC-v0.1 §5.3(폰 페달 줄) · 시안 mock/phone.png
//
// 언덕 드라이브 폰 스냅숏 — 캔버스 셋(시작 · 달리는 중 · 결과) × 밝음 · 어두움 + 폰 화면 통째(페달 줄 포함) 둘.
// 골든: ui/snapshots/games/minigame/desktop/hill-<장면>-<테마>.png. CrossySnapshotDesktopTest 와 같은 셋을 잰다:
// ① 세 번 새로 그려 같다 ② 골든과 같다(기록 기계는 픽셀 그대로, 다른 기계는 굵은 대조) ③ 다른 기준선과는 다르다(비교가 내용을 본다).
package com.yehsung.aingcheck.ui.games.minigame.hill

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.ExperimentalComposeUiApi
import androidx.compose.ui.ImageComposeScene
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.rules.minigame.hill.HillGame
import com.yehsung.aingcheck.core.session.app.AppConfig
import com.yehsung.aingcheck.core.stores.games.GamesStore
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import com.yehsung.aingcheck.ui.components.PixelImage
import com.yehsung.aingcheck.ui.components.SnapshotCompare
import com.yehsung.aingcheck.ui.components.SnapshotPolicy
import com.yehsung.aingcheck.ui.games.minigame.GamesCanvasColors
import com.yehsung.aingcheck.ui.games.minigame.GamesMiniGameScreen
import com.yehsung.aingcheck.ui.games.minigame.MiniGameArt
import com.yehsung.aingcheck.ui.games.minigame.UiFixtures
import com.yehsung.aingcheck.ui.games.minigame.UiGamesHarness
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.awaitCancellation
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.test.TestScope
import org.jetbrains.skia.Bitmap
import java.io.File
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue
import kotlin.test.fail

class HillSnapshotDesktopTest {
    private val art by lazy {
        MiniGameArt(DesktopSnapshots.repoImage(MiniGameArt.FLAPPY_SIDE_SOURCE), DesktopSnapshots.repoImage(MiniGameArt.FLAPPY_NEGATIVE_SOURCE))
    }

    /** 오늘 코스(2026-12-06) 시작 전. */
    private fun ready(seed: ULong = SEED): HillGame = HillGame(seed)

    /** 가속만 [frames] 프레임(60Hz) — 엔진만 민다(시계 · 코루틴 없음). */
    private fun driving(frames: Int = 240): HillGame = HillGame(SEED).also { g ->
        g.setControls(gas = true, brake = false)
        repeat(frames) { g.advance(HillGame.units(16_666_667L)) }
    }

    /** 달리다 [그만두기] — 결과 카드. */
    private fun result(): HillGame = driving().also { it.interrupt() }

    private fun canvasScene(game: HillGame, best: Long, bestAtStart: Long, dark: Boolean, art: MiniGameArt = this.art): @Composable () -> Unit = {
        AingTheme(dark = dark) {
            val shape = RoundedCornerShape(14.dp)
            Box(Modifier.fillMaxSize().background(AingTheme.colors.background)) {
                Box(Modifier.fillMaxSize().clip(shape).background(GamesCanvasColors.panel).border(1.dp, AingTheme.colors.separator, shape)) {
                    HillCanvas(game, best, bestAtStart, null, reduceMotion = true, art = art, modifier = Modifier.fillMaxSize())
                }
            }
        }
    }

    /** 폰 화면 통째(머리 · 캔버스 · 페달 줄 · 순위). 화면이 사라지면 판이 끝나므로 그릴 때마다 새로 만든다. */
    private fun phoneStore(drive: Boolean): GamesStore {
        val scope = TestScope()
        val h = UiGamesHarness(scope, AppConfig()) { r -> UiFixtures.miniGameRoute(r) { 1 } }
        runBlocking { h.signIn() }
        val store = GamesStore(h.context)
        store.miniGames.phonePauseRules = true
        store.miniGames.pauseSleep = { awaitCancellation() }
        store.miniGames.openScreen(MiniGameKind.hill)
        scope.testScheduler.advanceUntilIdle()
        val c = requireNotNull(store.miniGames.controller)
        // 화면 장면은 코스를 고정한다(허브의 주입 시계는 데모 날짜 — 그대로 쓰면 시험 날에 따라 안 바뀌지만 장면 이름과 맞춘다).
        c.hillCourseSeed = { SEED }
        if (drive) {
            val g = driving(180)
            c.replaceForTesting(hill = g)
        }
        scope.testScheduler.runCurrent()
        return store
    }

    private fun phoneScene(dark: Boolean, drive: Boolean): @Composable () -> Unit = {
        val store = remember { phoneStore(drive) }
        AingTheme(dark = dark) {
            GamesMiniGameScreen(store, MiniGameKind.hill, 60, art, null, Modifier.size(PHONE_W.dp, PHONE_H.dp), reduceMotion = true, isPhone = true)
        }
    }

    // 기준선: 시작은 다른 날 코스(코스 줄 글자 · 땅 모양) · 달리는 중은 같은 판에 아잉 그림만 뺀 것(차 안 — 한 군데) · 결과는 같은 판에 시작 때 최고만 다른 것(부제 한 줄).
    @Test fun start() = both("start", { d -> canvasScene(ready(), 0L, 0L, d) }, { d -> canvasScene(ready(SEED + 1u), 0L, 0L, d) }, oneSpot = false)

    @Test fun running() = driving().let { g -> both("running", { d -> canvasScene(g, 120L, 120L, d) }, { d -> canvasScene(g, 120L, 120L, d, MiniGameArt.empty) }) }

    @Test fun resultCard() = result().let { g -> both("result", { d -> canvasScene(g, g.score.toLong(), 0L, d) }, { d -> canvasScene(g, 9_000L, 9_000L, d) }) }

    /** 폰 화면: 시작 전(페달 둘 · 시작 카드)과 달리는 중(머리 [일시정지] · HUD). 기준선은 서로 — 화면 전체가 바뀐다(한 군데 검사 없음). */
    @Test fun phoneReadyLight() = check("hill-phone-ready-light", 1f, PHONE_W, PHONE_H, phoneScene(false, drive = false), phoneScene(false, drive = true), oneSpot = false)
    @Test fun phoneRunningDark() = check("hill-phone-running-dark", 1f, PHONE_W, PHONE_H, phoneScene(true, drive = true), phoneScene(true, drive = false), oneSpot = false)

    /** 장면이 정말 그 장면인가(운전수가 조용히 다른 판을 내면 스냅숏이 엉뚱한 것을 굳힌다). */
    @Test
    fun scenesAreWhatTheyClaim() {
        assertEquals(HillGame.Phase.Ready, ready().phase)
        val d = driving()
        assertEquals(HillGame.Phase.Running, d.phase, "달리는 장면이 4초 안에 끝났다")
        assertTrue(d.score >= 10, "달리는 장면이 거의 안 갔다(${d.score} m)")
        val r = result()
        assertEquals(HillGame.Phase.Result, r.phase)
        assertEquals(d.score, r.score, "그만두기는 그때 거리 그대로다")
    }

    private fun both(name: String, scene: (Boolean) -> @Composable () -> Unit, other: (Boolean) -> @Composable () -> Unit, oneSpot: Boolean = true) {
        val failures = mutableListOf<String>()
        for (dark in listOf(false, true)) {
            val id = "hill-$name-${if (dark) "dark" else "light"}"
            try {
                check(id, 1f, W, H, scene(dark), other(dark), oneSpot)
            } catch (e: AssertionError) {
                failures += e.message ?: id
            }
        }
        if (failures.isNotEmpty()) fail(failures.joinToString("\n"))
    }

    @OptIn(ExperimentalComposeUiApi::class)
    private fun render(density: Float, width: Int, height: Int, content: @Composable () -> Unit): PixelImage {
        val w = (width * density).toInt()
        val h = (height * density).toInt()
        val scene = ImageComposeScene(width = w, height = h, density = Density(density), content = content)
        try {
            var image: org.jetbrains.skia.Image? = null
            for (i in 0 until 3) {
                image?.close()
                image = scene.render(i * 16_666_667L)
            }
            val bitmap = Bitmap.makeFromImage(requireNotNull(image))
            val pixels = IntArray(w * h)
            for (y in 0 until h) for (x in 0 until w) pixels[y * w + x] = bitmap.getColor(x, y)
            bitmap.close()
            image.close()
            return PixelImage(w, h, pixels)
        } finally {
            scene.close()
        }
    }

    private fun check(name: String, density: Float, width: Int, height: Int, scene: @Composable () -> Unit, other: @Composable () -> Unit, oneSpot: Boolean) {
        val renders = List(3) { render(density, width, height, scene) }
        val out = DesktopSnapshots.outDir()
        for (i in 1..2) {
            val d = SnapshotCompare.diff(renders[0], renders[i])
            if (!d.identical) {
                DesktopSnapshots.writePng(renders[i], File(out, "$name-render${i + 1}.png"))
                fail("$name: 1장과 ${i + 1}장이 다르다($d) — 렌더가 굳지 않았다")
            }
        }
        val actual = renders[0]
        DesktopSnapshots.writePng(actual, File(out, "games-$name.png"))
        assertTrue(actual.distinctColors() >= 64, "$name: 색이 ${actual.distinctColors()}개뿐 — 장면이 그려지지 않았다")
        val golden = DesktopSnapshots.golden("games/minigame", name)
        if (DesktopSnapshots.recording()) {
            DesktopSnapshots.writePng(actual, golden)
            fail("$name: 골든을 기록했다(${golden.path}) — 기록 실행은 실패로 끝난다. 기록 변수 없이 다시 돌려 대조한다.")
        }
        assertTrue(golden.isFile, "$name: 골든이 없다(${golden.path}) — 이 맥에서 ${SnapshotCompare.RECORD_ENV}=1 로 기록한다")
        val expected = DesktopSnapshots.readPng(golden)
        val exact = SnapshotPolicy.isRecordingHost(System.getProperty("os.name"), System.getProperty("os.arch"))
        val diff = SnapshotCompare.diff(expected, actual)
        val coarse = SnapshotCompare.coarse(expected, actual)
        println("AINGCHECK-SNAPSHOT desktop $name mode=${if (exact) "exact" else "coarse"} ${actual.width}x${actual.height} diff=$diff coarse=$coarse")
        val ok = if (exact) diff.identical else coarse.withinTolerance
        if (!ok) {
            DesktopSnapshots.writePng(actual, File(out, "$name-actual.png"))
            SnapshotCompare.diffImage(expected, actual)?.let { DesktopSnapshots.writePng(it, File(out, "$name-diff.png")) }
            fail("$name: 골든과 다르다(${if (exact) "픽셀 그대로" else "굵은 대조"} — $diff · $coarse)")
        }
        val baseline = render(density, width, height, other)
        assertEquals(actual.width to actual.height, baseline.width to baseline.height, "$name: 기준선 크기가 다르다")
        val negative = SnapshotCompare.diff(actual, baseline)
        println("AINGCHECK-SNAPSHOT-NEGATIVE desktop $name diff=$negative")
        assertFalse(negative.identical, "$name: 다른 장면인데 같은 픽셀 — 비교가 내용을 못 본다")
        if (oneSpot) assertTrue(negative.differingPixels in 1 until actual.argb.size / 10, "$name: 기준선 차이 ${negative.differingPixels}px — 한 군데만 달라야 한다")
    }

    private companion object {
        const val SEED: ULong = 20_261_206uL
        const val W = 360
        const val H = 420
        const val PHONE_W = 390
        const val PHONE_H = 844
    }
}
