// 언덕 묘기 코스(12-18 · #d_PZX2vbgQZGea) 안드로이드 폰 화면 — 디자인 확인 카드에 올릴 장면(어두운 · 밝은).
// 장면은 맥 · 아이폰과 같은 contract/hill-stunt/hill-stunt-scenes.json(같은 걸음 → 같은 장). 폰 화면 통째(머리 · 판 · 페달 · 순위).
// PNG 는 AINGCHECK_HILL_STUNT_RENDER_DIR(없으면 ui/build/aingcheck-snapshots/desktop/hill-stunt).
package com.yehsung.aingcheck.ui.games.minigame.hill

import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.ImageComposeScene
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.rules.minigame.hill.HillGame
import com.yehsung.aingcheck.core.rules.minigame.hill.HillStuntText
import com.yehsung.aingcheck.core.rules.minigame.hill.HillTerrain
import com.yehsung.aingcheck.core.session.app.AppConfig
import com.yehsung.aingcheck.core.stores.games.GamesStore
import com.yehsung.aingcheck.core.stores.games.HillCoffeePop
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import com.yehsung.aingcheck.ui.components.PixelImage
import com.yehsung.aingcheck.ui.games.minigame.GamesMiniGameScreen
import com.yehsung.aingcheck.ui.games.minigame.MiniGameArt
import com.yehsung.aingcheck.ui.games.minigame.UiFixtures
import com.yehsung.aingcheck.ui.games.minigame.UiGamesHarness
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.awaitCancellation
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.test.TestScope
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.long
import org.jetbrains.skia.Bitmap
import java.io.File
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class HillStuntSceneDesktopTest {
    private val art by lazy {
        MiniGameArt(DesktopSnapshots.repoImage(MiniGameArt.FLAPPY_SIDE_SOURCE), DesktopSnapshots.repoImage(MiniGameArt.FLAPPY_NEGATIVE_SOURCE))
    }

    private class Scene(val name: String, val game: HillGame, val lastFlip: HillGame.Event?)

    private fun scenes(): List<Scene> {
        val mpRoot = File(requireNotNull(System.getProperty("aingcheck.mpRoot")) { "aingcheck.mpRoot 가 없다 — Gradle 시험 작업으로 돌린다" })
        val doc = Json.parseToJsonElement(File(mpRoot.parentFile, "contract/hill-stunt/hill-stunt-scenes.json").readText()).jsonObject
        return doc.getValue("scenes").jsonArray.map { el ->
            val s = el.jsonObject
            val game = HillGame(s.getValue("seed").jsonPrimitive.content.toULong(), course = HillGame.Course.stunt)
            val startN = s["startN"]?.jsonPrimitive?.takeIf { it.content != "null" }?.long
            if (startN != null) game.startForTesting(startN * HillTerrain.node) else game.action()
            val inputs = s.getValue("inputs").jsonArray.map { it.jsonPrimitive.long.toInt() }
            var lastFlip: HillGame.Event? = null
            var seen = game.eventCount
            var i = 0
            while (i + 1 < inputs.size) {
                repeat(inputs[i + 1]) {
                    if (game.phase == HillGame.Phase.Running) game.setControls(gas = inputs[i] and 1 != 0, brake = inputs[i] and 2 != 0)
                    game.step()
                    for (e in game.events(seen)) if (e.kind is HillGame.Event.Kind.Flip) lastFlip = e
                    seen = game.eventCount
                }
                i += 2
            }
            Scene(s.getValue("name").jsonPrimitive.content, game, lastFlip)
        }
    }

    private fun phoneStore(scene: Scene): GamesStore {
        val scope = TestScope()
        val h = UiGamesHarness(scope, AppConfig()) { r -> UiFixtures.miniGameRoute(r) { 1 } }
        runBlocking { h.signIn() }
        val store = GamesStore(h.context)
        store.miniGames.phonePauseRules = true
        store.miniGames.pauseSleep = { awaitCancellation() }
        store.miniGames.openScreen(MiniGameKind.hill)
        scope.testScheduler.advanceUntilIdle()
        val c = requireNotNull(store.miniGames.controller)
        c.hillCourseSeed = { 20_261_218uL }
        if (scene.name != "start") {
            val pop = scene.lastFlip?.let { HillCoffeePop(it.seq, it.tick, HillStuntText.pop(it.kind) ?: "", HillCoffeePop.Tint.fuel) }
            c.replaceForTesting(hill = scene.game, hillPop = pop)
        }
        scope.testScheduler.runCurrent()
        return store
    }

    private fun render(content: @Composable () -> Unit): PixelImage {
        val density = 2f
        val w = (W * density).toInt()
        val h = (H * density).toInt()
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

    @Test
    fun stuntScenesBothModes() {
        val all = listOf(Scene("start", HillGame(20_261_218uL, course = HillGame.Course.stunt), null)) + scenes()
        assertEquals(listOf("start", "kicker", "bridge", "valley", "pit", "boost", "loop", "flip", "kickerRun", "kickerLip", "kickerAir", "fall", "resultFall"), all.map { it.name })
        val fall = all.first { it.name == "fall" }
        assertEquals("으악, 떨어졌어요", HillStuntText.endBubble(fall.game))
        val dir = System.getenv("AINGCHECK_HILL_STUNT_RENDER_DIR")?.let { File(it) } ?: File(DesktopSnapshots.outDir(), "hill-stunt")
        dir.mkdirs()
        for (dark in listOf(true, false)) {
            for (scene in all) {
                val image = render {
                    val store = remember { phoneStore(scene) }
                    AingTheme(dark = dark) {
                        GamesMiniGameScreen(store, MiniGameKind.hill, 60, art, null, Modifier.size(W.dp, H.dp), reduceMotion = true, isPhone = true)
                    }
                }
                assertTrue(image.distinctColors() >= 64, "${scene.name}: 장면이 그려지지 않았다")
                DesktopSnapshots.writePng(image, File(dir, "android-${if (dark) "dark" else "light"}-${scene.name}.png"))
            }
        }
    }

    /** 머리가 닿아 끝나면 화면은 닿은 순간에 멈추고 앞의 팝은 비킨다 — 엔진은 그대로 구른다. 새 판 · 커피로 끝난 판에는 멈춘 자세가 없다. */
    @Test
    fun frameHoldsWhereTheHeadTouched() {
        for (day in 1..12) {
            val g = HillGame((20_261_200 + day).toULong(), HillGame.Mode.Solo, HillGame.Course.stunt)
            g.action()
            g.setControls(gas = true, brake = false)
            while (g.phase == HillGame.Phase.Running) {
                assertTrue(g.headTouchPose == null && HillCoffeePop(1, g.tick).isVisible(g))
                g.step()
            }
            assertEquals(HillGame.EndReason.crashed, g.endReason)
            assertEquals(g.pose, g.headTouchPose, "12월 ${day}일")
            assertTrue(!HillCoffeePop(1, g.tick).isVisible(g), "끝 글이 팝에 가린다")
            val held = HillFrame(g)
            val (x, y) = held.world(-0.25f, 0.80f)
            val gap = y - (g.terrain.ground((x.toDouble() * HillFrame.Q).toLong()) / HillFrame.Q).toFloat()
            assertTrue(gap > 0f && gap < 0.75f, "12월 ${day}일: 머리 가운데가 땅에서 $gap m")
            val end = g.pose
            while (g.phase != HillGame.Phase.Result) {
                g.step()
                val f = HillFrame(g)
                assertTrue(
                    f.cx == held.cx && f.cy == held.cy && f.angle == held.angle && f.camX == held.camX && f.camY == held.camY && f.ppm == held.ppm,
                    "끝난 뒤 차가 땅으로 가라앉는다",
                )
            }
            assertTrue(g.pose != end, "엔진은 그대로 구른다")
            g.action()
            assertTrue(g.headTouchPose == null, "새 판이 앞 판 자세로 그려진다")
        }
        val idle = HillGame(20_261_225uL, HillGame.Mode.Solo, HillGame.Course.stunt)
        idle.action()
        while (idle.phase != HillGame.Phase.Result) idle.step()
        assertTrue(idle.endReason == HillGame.EndReason.outOfCoffee && idle.headTouchPose == null)
    }

    companion object {
        const val W = 390
        const val H = 844
    }
}
