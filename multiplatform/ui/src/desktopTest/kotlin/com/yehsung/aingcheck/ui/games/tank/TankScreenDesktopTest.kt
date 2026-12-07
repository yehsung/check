// 원본 없음 — 아잉 탱크 폰 화면(TankPhoneScreen)과 게임 탭 카드(TankHubCard)를 화면으로 잰다.
//
//  ① 네 장면(시작 카드 · 판 · 정지 · 결과) 모두 두 모드(밝음 · 어두움) 구성이 같다(대표 상시 규칙) — 의미 나무의 꼬리표 · 글 · 설명 · 꺼짐 · 자리(px).
//     기준선: 장면끼리는 나무가 다르다(비교가 내용을 본다) · 두 모드 픽셀은 다르다.
//  ② 시작 카드: [처음부터] [N번째 판부터](열린 자리가 있을 때만 둘째) · 누르면 그 판에서 시작. 상금 줄('루비')이 화면 어디에도 없다(§8.4).
//  ③ 조작 띠는 판이 돌 때만 산다(시작 · 결과 · 정지 중에는 막대 · 단추가 판을 켜지 않는다).
//  ④ 게임 탭 카드: 열림 = 누르면 GamesDestination.Tank · 막힘(자리만) = 칩 '잠김' + 까닭 · 안 눌림 · 두 모드 구성 같음.
//  ⑤ 렌더: 주입 그림 있음 · 없음 × 네 장면 × 두 모드 — 한 장씩 모은 판(ui/build/aingcheck-snapshots/desktop/tank-phone-*.png)을 사람이 직접 본다.
//     주입 폴더 = CHECK_TANK_ART_DIR(없으면 .claude/minigames-1206/tank/art-v6/sized/3x).
package com.yehsung.aingcheck.ui.games.tank

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.DesktopComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.runDesktopComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.foundation.platform.KeyValueStore
import com.yehsung.aingcheck.core.rules.minigame.tank.TankStartChoice
import com.yehsung.aingcheck.core.stores.games.GamesDestination
import com.yehsung.aingcheck.core.stores.tank.TankArtKind
import com.yehsung.aingcheck.core.stores.tank.TankPhoneText
import com.yehsung.aingcheck.core.stores.tank.TankPlayModel
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import com.yehsung.aingcheck.ui.components.PixelImage
import com.yehsung.aingcheck.ui.components.SnapshotCompare
import com.yehsung.aingcheck.ui.games.minigame.hub.GamesHubTags
import com.yehsung.aingcheck.ui.games.minigame.hub.GamesHubTank
import com.yehsung.aingcheck.ui.games.minigame.hub.TankHubCard
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.runBlocking
import java.awt.image.BufferedImage
import java.io.File
import javax.imageio.ImageIO
import kotlin.math.roundToInt
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotEquals
import kotlin.test.assertTrue

private class Prefs : KeyValueStore {
    val map = mutableMapOf<String, Any>()
    override fun getString(key: String): String? = map[key] as? String
    override fun putString(key: String, value: String) { map[key] = value }
    override fun getLong(key: String): Long? = map[key] as? Long
    override fun putLong(key: String, value: Long) { map[key] = value }
    override fun getBoolean(key: String): Boolean? = map[key] as? Boolean
    override fun putBoolean(key: String, value: Boolean) { map[key] = value }
    override fun remove(key: String) { map.remove(key) }
}

/** 시험 주입 폴더(파일 `<이름>@3x.png`) — 받지 않고 캐시 자리에서만 읽는다. */
private class FolderTankArtSource(private val dir: File) : TankArtSource {
    override suspend fun readCached(kind: TankArtKind): ByteArray? = File(dir, kind.fileName).takeIf { it.isFile }?.readBytes()
    override suspend fun readValidators(kind: TankArtKind): TankArtValidators? = null
    override suspend fun fetch(kind: TankArtKind, validators: TankArtValidators?): TankArtResponse? = null
    override suspend fun writeCache(kind: TankArtKind, bytes: ByteArray, validators: TankArtValidators) = Unit
    override suspend fun clearCache(kind: TankArtKind) = Unit
}

@OptIn(ExperimentalTestApi::class)
class TankScreenDesktopTest {
    private companion object {
        const val W = 360
        const val H = 780
        const val CARD_H = 140
        const val STEP = 1.0 / 60.0
        val SCENES = listOf("start", "playing", "paused", "result")
    }

    private fun artDir(): File {
        System.getenv("CHECK_TANK_ART_DIR")?.let { return File(it) }
        return File(DesktopSnapshots.mpRoot, "../.claude/minigames-1206/tank/art-v6/sized/3x").canonicalFile.takeIf { it.isDirectory }
            ?: File("/Users/yesung/check/.claude/minigames-1206/tank/art-v6/sized/3x")
    }

    /** 장면 한 벌(같은 씨앗 · 같은 입력 — 결정적). 시작 카드는 열린 자리 6 · 최고 12번째 판. */
    private fun model(scene: String): TankPlayModel {
        val prefs = Prefs()
        prefs.putLong(TankPlayModel.checkpointKey("u1"), 6L)
        prefs.putLong(TankPlayModel.bestKey("u1"), 1_299_100L)
        val m = TankPlayModel(prefs, userID = { "u1" }, seed = { 20261207uL })
        if (scene == "start") return m
        m.start(TankStartChoice.Button.FROM_CHECKPOINT)
        repeat(100) { m.frame(STEP) }
        // 지뢰를 놓고 비켜선 뒤(째깍 중) 오른쪽 위로 겨눠 쏜다 — 포탄이 날아가는 순간.
        m.mineButton()
        m.moveStick(-40.0, -20.0, 52.0)
        repeat(40) { m.frame(STEP) }
        m.moveStickEnd()
        m.aimStick(30.0, -30.0, 52.0)
        repeat(4) { m.frame(STEP) }
        m.aimStickEnd(30.0, -30.0, 52.0)
        repeat(10) { m.frame(STEP) }
        when (scene) {
            "paused" -> m.pause()
            "result" -> m.quit()
        }
        return m
    }

    @Composable
    private fun Scene(m: TankPlayModel, art: TankArt, dark: Boolean) {
        AingTheme(dark = dark) { TankPhoneScreen(m, art, onBack = {}, modifier = Modifier.size(W.dp, H.dp), frameLoop = false) }
    }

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

    /** ① 네 장면 × 두 모드 구성 같음 · ② 상금 줄 없음. */
    @Test
    fun fourScenesShareOneLayoutInBothModesAndShowNoPrizeLine() = runDesktopComposeUiTest(W, H) {
        val art = TankArt()
        var scene by mutableStateOf("start")
        var dark by mutableStateOf(false)
        val models = SCENES.associateWith { model(it) }
        setContent { Scene(models.getValue(scene), art, dark) }
        val trees = mutableMapOf<Pair<String, Boolean>, List<String>>()
        for (s in SCENES) for (d in listOf(false, true)) {
            scene = s
            dark = d
            waitForIdle()
            trees[s to d] = layout()
        }
        for (s in SCENES) {
            val a = trees.getValue(s to false)
            val b = trees.getValue(s to true)
            assertEquals(a, b, "$s: 두 모드 구성이 다르다 — " + a.zip(b).firstOrNull { it.first != it.second })
            assertFalse(a.any { "루비" in it }, "$s: 상금 줄이 있다(탱크는 상금 없음 §8.4): " + a.filter { "루비" in it })
            assertTrue(a.any { TankPhoneText.bestTitle in it }, "$s: 내 기록 줄이 없다")
        }
        for (i in SCENES.indices) for (j in SCENES.indices) if (i < j) {
            assertNotEquals(trees[SCENES[i] to false], trees[SCENES[j] to false], "기준선: ${SCENES[i]} · ${SCENES[j]} 나무가 같다 — 비교가 내용을 못 본다")
        }
        val start = trees.getValue("start" to false)
        assertTrue(start.any { TankTags.FROM_START in it } && start.any { TankTags.FROM_CHECKPOINT in it && "6번째 판부터" in it }, "시작 카드 단추 둘: $start")
        assertTrue(trees.getValue("paused" to false).any { TankTags.RESUME in it }, "정지 카드에 [이어하기]가 없다")
        assertTrue(trees.getValue("result" to false).any { TankTags.RESULT_CARD in it }, "결과 카드가 없다")
    }

    /** ② 카드 단추가 그 판에서 시작 · ③ 조작 띠는 판이 돌 때만 산다. */
    @Test
    fun startButtonsStartThatStageAndControlsAreDeadOffPlay() = runDesktopComposeUiTest(W, H) {
        val art = TankArt()
        val m = model("start")
        setContent { Scene(m, art, dark = false) }
        waitForIdle()
        onNodeWithTag(TankTags.MINE).performClick()
        waitForIdle()
        assertEquals(TankPlayModel.Phase.ready, m.phase, "시작 카드에서 지뢰 단추가 판을 켰다")
        onNodeWithTag(TankTags.FROM_CHECKPOINT).performClick()
        waitForIdle()
        assertEquals(TankPlayModel.Phase.playing, m.phase, "[6번째 판부터]가 판을 켜지 않았다")
        assertEquals(6, m.screen.engine.stage)
        onNodeWithTag(TankTags.PAUSE).performClick()
        waitForIdle()
        assertEquals(TankPlayModel.Phase.paused, m.phase)
        onNodeWithTag(TankTags.QUIT).performClick()
        waitForIdle()
        assertEquals(TankPlayModel.Phase.result, m.phase, "[그만두기]가 결과로 가지 않았다")
        onNodeWithTag(TankTags.FROM_START).performClick()
        waitForIdle()
        assertEquals(1, m.screen.engine.stage, "[처음부터]가 1번째 판이 아니다")
    }

    /** ④ 게임 탭 카드. */
    @Test
    fun hubCardOpensTankAndLockedCardOnlySaysWhy() = runDesktopComposeUiTest(W, CARD_H) {
        var locked by mutableStateOf(false)
        var dark by mutableStateOf(false)
        val opened = mutableListOf<GamesDestination>()
        val reason = "콩이네 그룹이 막아 둔 게임이에요"
        setContent {
            AingTheme(dark = dark) {
                Box(Modifier.width(W.dp).padding(16.dp)) { TankHubCard(GamesHubTank(lockReason = { if (locked) reason else null }), { opened += it }, Modifier) }
            }
        }
        waitForIdle()
        val openTree = layout()
        assertTrue(openTree.any { TankPhoneText.title in it }, "카드 제목이 없다: $openTree")
        assertFalse(openTree.any { "잠김" in it })
        onNodeWithTag(GamesHubTags.TANK).assertIsEnabled().performClick()
        assertEquals(listOf<GamesDestination>(GamesDestination.Tank), opened)
        locked = true
        waitForIdle()
        val lockedLight = layout()
        assertTrue(lockedLight.any { "잠김" in it } && lockedLight.any { reason in it }, "막힌 카드에 '잠김' · 까닭이 없다: $lockedLight")
        onNodeWithTag(GamesHubTags.TANK).assertIsNotEnabled().performClick()
        assertEquals(1, opened.size, "막힌 카드가 열렸다")
        dark = true
        waitForIdle()
        assertEquals(lockedLight, layout(), "막힌 카드: 두 모드 구성이 다르다")
        locked = false
        waitForIdle()
        assertEquals(openTree, layout(), "열린 카드: 두 모드 구성이 다르다")
    }

    // MARK: 렌더(사람이 본다)

    @Test
    fun rendersFourScenesInBothModesWithAndWithoutArt() {
        val out = DesktopSnapshots.outDir()
        val injected = TankArt(FolderTankArtSource(artDir()))
        runBlocking { injected.prepare() }
        println("[탱크 렌더] 주입 그림 ${injected.installedCount}/${TankArtKind.entries.size}장 · ${artDir()}")
        assertTrue(injected.installedCount >= 20, "주입 그림이 ${injected.installedCount}장뿐이다(폴더 ${artDir()})")
        for ((name, art) in listOf("vector" to TankArt(), "art" to injected)) {
            val shots = mutableListOf<PixelImage>()
            for (dark in listOf(true, false)) for (s in SCENES) {
                val m = model(s)
                val img = DesktopSnapshots.render(W, H) { Scene(m, art, dark) }
                assertTrue(img.distinctColors() >= 48, "$name $s ${if (dark) "어두움" else "밝음"}: 색이 ${img.distinctColors()}개 — 그려지지 않았다")
                shots += img
            }
            for (i in SCENES.indices) assertFalse(SnapshotCompare.diff(shots[i], shots[i + SCENES.size]).identical, "$name ${SCENES[i]}: 두 모드가 같은 픽셀")
            writeSheet(shots, File(out, "tank-phone-$name.png"))
        }
    }

    /** 두 줄(위 어두움 · 아래 밝음) × 네 칸(시작 · 판 · 정지 · 결과). */
    private fun writeSheet(shots: List<PixelImage>, file: File) {
        val w = shots[0].width
        val h = shots[0].height
        val gap = 12
        val sheet = BufferedImage(w * 4 + gap * 5, h * 2 + gap * 3, BufferedImage.TYPE_INT_ARGB)
        val g = sheet.createGraphics()
        g.color = java.awt.Color(0x55, 0x55, 0x5E)
        g.fillRect(0, 0, sheet.width, sheet.height)
        g.dispose()
        shots.forEachIndexed { i, img ->
            val x0 = gap + (i % 4) * (w + gap)
            val y0 = gap + (i / 4) * (h + gap)
            sheet.setRGB(x0, y0, img.width, img.height, img.argb, 0, img.width)
        }
        file.parentFile.mkdirs()
        ImageIO.write(sheet, "png", file)
    }
}
