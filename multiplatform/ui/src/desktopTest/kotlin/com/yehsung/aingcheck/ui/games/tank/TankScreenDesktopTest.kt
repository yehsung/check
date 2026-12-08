// 원본 없음 — 아잉 탱크 폰 화면(TankPhoneScreen)과 게임 탭 카드(TankHubCard)를 화면으로 잰다.
//
//  ① 네 장면(시작 카드 · 판 · 정지 · 결과) 모두 두 모드(밝음 · 어두움) 구성이 같다(대표 상시 규칙) — 의미 나무의 꼬리표 · 글 · 설명 · 꺼짐 · 자리(px).
//     기준선: 장면끼리는 나무가 다르다(비교가 내용을 본다) · 두 모드 픽셀은 다르다.
//  ② 시작 카드: [처음부터] [N번째 판부터](열린 자리가 있을 때만 둘째) · 누르면 그 판에서 시작. 상금 줄('루비')이 화면 어디에도 없다(§8.4).
//  ③ 조작 띠는 판이 돌 때만 산다(시작 · 결과 · 정지 중에는 막대 · 단추가 판을 켜지 않는다).
//  ④ 게임 탭 카드: 열림 = 누르면 GamesDestination.Tank · 막힘(자리만) = 칩 '잠김' + 까닭 · 안 눌림 · 두 모드 구성 같음.
//  ⑥ 글 · 배치는 아이폰(ios-tank-1206 a81c8074 — 12-08): 차례(머리 줄 · 캔버스 · 조작 띠 · 오늘 순위) · 카드 자리(논리 232×158 표) ·
//     카드 글(톡 해서 시작 · 톡 해서 다시 · 지금은 할 수 없어요) · 정지 카드(일시정지 · 이어하기 · 그만두기) · 막대 이름(이동 · 겨눔 · 지뢰) ·
//     아래 순위 글(실패 · 빈 순위 · 행 점수 '13번째 판 · 1:23.4' · 머리 줄 '오늘 N위').
//  ⑤ 렌더: 주입 그림 있음 · 없음 × 다섯 장면 × 두 모드 — 한 장씩 모은 판(ui/build/aingcheck-snapshots/desktop/tank-phone-*.png)을 사람이 직접 본다.
//     주입 폴더 = CHECK_TANK_ART_DIR(없으면 .claude/minigames-1206/tank/art-v6/sized/3x).
package com.yehsung.aingcheck.ui.games.tank

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.ui.text.rememberTextMeasurer
import com.yehsung.aingcheck.core.rules.minigame.tank.TankConst
import com.yehsung.aingcheck.core.rules.minigame.tank.TankEngine
import com.yehsung.aingcheck.core.rules.minigame.tank.TankScreen
import androidx.compose.foundation.background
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
import com.yehsung.aingcheck.core.stores.games.GamesMiniGameText
import com.yehsung.aingcheck.core.stores.tank.TankBoardModel
import com.yehsung.aingcheck.core.wire.models.MiniGameBoardEntry
import com.yehsung.aingcheck.core.wire.models.MiniGameBoardScope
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
        val SCENES = listOf("fresh", "start", "playing", "paused", "result")
    }

    private fun artDir(): File {
        System.getenv("CHECK_TANK_ART_DIR")?.let { return File(it) }
        return File(DesktopSnapshots.mpRoot, "../.claude/minigames-1206/tank/art-v6/sized/3x").canonicalFile.takeIf { it.isDirectory }
            ?: File("/Users/yesung/check/.claude/minigames-1206/tank/art-v6/sized/3x")
    }

    /** 장면 한 벌(같은 씨앗 · 같은 입력 — 결정적). 시작 카드는 열린 자리 6 · 최고 12번째 판. */
    private fun model(scene: String, lock: String? = null): TankPlayModel {
        val prefs = Prefs()
        if (scene != "fresh") {
            prefs.putLong(TankPlayModel.checkpointKey("u1"), 6L)
            prefs.putLong(TankPlayModel.bestKey("u1"), 1_299_100L)
        }
        val m = TankPlayModel(prefs, userID = { "u1" }, seed = { 20261207uL }, lockReason = { lock })
        if (scene == "start" || scene == "fresh") return m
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
    private fun Scene(m: TankPlayModel, art: TankArt, dark: Boolean, board: TankBoardModel? = null, me: String? = null) {
        AingTheme(dark = dark) { TankPhoneScreen(m, art, onBack = {}, modifier = Modifier.size(W.dp, H.dp), frameLoop = false, board = board, myUserID = me) }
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
            assertTrue(a.any { "오늘 순위" in it } && a.any { "최고 " in it }, "$s: 머리 줄 · 오늘 순위가 없다")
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

    // MARK: 글 · 배치 = 아이폰(⑥)

    private fun DesktopComposeUiTest.bounds(tag: String) = onNodeWithTag(tag, useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
    private fun DesktopComposeUiTest.texts(): List<String> = layout()

    /** ⑥ 차례 · 카드 자리 · 카드 글(열린 자리 없음 = 단추 하나 '톡 해서 시작' → 결과 '톡 해서 다시') · 막대 이름 · 정지 카드. */
    @Test
    fun orderCardPlaceAndTextsFollowIPhone() = runDesktopComposeUiTest(W, H) {
        val art = TankArt()
        val m = model("fresh")
        setContent { Scene(m, art, dark = false) }
        waitForIdle()
        // 차례: 머리 줄 → 캔버스 → 조작 띠 → 오늘 순위.
        val header = bounds(TankTags.HEADER)
        val canvas = bounds(TankTags.CANVAS)
        val controls = bounds(TankTags.CONTROLS)
        val records = bounds(TankTags.RECORDS)
        assertTrue(header.bottom <= canvas.top && canvas.bottom <= controls.top && controls.bottom <= records.top, "차례가 아이폰과 다르다: $header $canvas $controls $records")
        // 카드 자리: 논리 (30, cardY) 232×158 × (캔버스 폭 ÷ 292).
        val k = canvas.width / 292f
        val card = bounds(TankTags.START_CARD)
        val want = listOf(30f, TankLayout.cardY, 232f, 158f).map { it * k }
        val got = listOf(card.left - canvas.left, card.top - canvas.top, card.width, card.height)
        for (i in want.indices) assertTrue(kotlin.math.abs(want[i] - got[i]) <= 1.5f, "카드 자리가 아이폰 표와 다르다: 원함 $want · 실제 $got")
        var t = texts()
        assertTrue(t.any { TankTags.FROM_START in it && "d=톡 해서 시작" in it }, "열린 자리 없는 시작 카드 단추가 '톡 해서 시작'이 아니다: " + t.filter { "tank." in it })
        // 시작 카드 그림 = 아이폰 'scope' 꼴 겨눔 고리(12-08 — 전에는 Material 'target').
        assertTrue(t.any { " ${TankTags.CARD_SCOPE} " in it }, "시작 카드에 겨눔 고리가 없다: " + t.filter { "tank.startCard" in it })
        assertFalse(t.any { TankTags.FROM_CHECKPOINT in it }, "열린 자리 없는데 둘째 단추가 있다")
        assertFalse(t.any { "내 기록" in it || "하는 법" in it || "놓을 수 있어요" in it }, "아이폰에 없는 줄이 있다")
        for (word in listOf("t=이동", "t=겨눔", "t=지뢰", "t=오늘 순위", "t=최고 깬 판 없음")) assertTrue(t.any { word in it }, "'$word' 가 없다")
        assertTrue(t.any { "t=" + GamesMiniGameText.emptyBoard in it }, "빈 순위 글이 아이폰과 다르다")
        // 판 톡(단추 밖) = 시작 → 머리 [일시정지] → 정지 카드(아이폰 공용 정지 글).
        onNodeWithTag(TankTags.FROM_START).performClick()
        waitForIdle()
        assertEquals(TankPlayModel.Phase.playing, m.phase)
        t = texts()
        assertTrue(t.any { " ${TankTags.PAUSE} " in it && "d=일시정지" in it }, "머리 [일시정지]가 없다")
        // 아이폰 툴바처럼 아이콘만 — 글자 '일시정지' 는 화면에 없고(접근성 이름만) 단추 폭은 손가락 자리 하나다(12-08).
        assertTrue(t.any { " ${TankTags.PAUSE} t=- d=일시정지 " in it }, "머리 [일시정지]에 글자가 붙어 있다: " + t.filter { TankTags.PAUSE in it })
        assertFalse(t.any { "t=일시정지" in it }, "판이 도는데 '일시정지' 글자가 보인다(아이폰은 아이콘만)")
        assertTrue(bounds(TankTags.PAUSE).width <= 48f * density.density + 0.5f, "머리 [일시정지] 폭이 알약이다: ${bounds(TankTags.PAUSE)}")
        onNodeWithTag(TankTags.PAUSE).performClick()
        waitForIdle()
        t = texts()
        for (word in listOf("t=일시정지", "t=그만두면 여기까지 깬 판이 기록돼요", "d=이어하기", "d=그만두기")) assertTrue(t.any { word in it }, "정지 카드에 '$word' 가 없다")
        assertFalse(t.any { " ${TankTags.PAUSE} " in it }, "정지 카드가 떠 있는데 머리 [일시정지]가 남았다")
        onNodeWithTag(TankTags.QUIT).performClick()
        waitForIdle()
        t = texts()
        assertTrue(t.any { TankTags.FROM_START in it && "d=톡 해서 다시" in it }, "결과 카드 단추가 '톡 해서 다시'가 아니다")
        assertFalse(t.any { " ${TankTags.CARD_SCOPE} " in it }, "결과 카드에 시작 카드 겨눔 고리가 있다(결과는 깃발)")
    }

    /** ⑥ 막힌 카드: 까닭 한 줄 + '지금은 할 수 없어요'(안 눌림). */
    @Test
    fun blockedCardSaysWhyAndCannotStart() = runDesktopComposeUiTest(W, H) {
        val reason = "콩이네 그룹이 막아 둔 게임이에요"
        val m = model("start", lock = reason)
        setContent { Scene(m, TankArt(), dark = true) }
        waitForIdle()
        val t = texts()
        assertTrue(t.any { "t=$reason" in it } && t.any { TankTags.FROM_START in it && "d=지금은 할 수 없어요" in it && "off=true" in it }, "막힌 카드: " + t.filter { "tank." in it })
        assertFalse(t.any { TankTags.FROM_CHECKPOINT in it }, "막혔는데 [N번째 판부터]가 있다")
    }

    /** ⑥ 아래 순위: 실패 글 · 행 점수(탱크 글) · 머리 줄 '오늘 N위' · 최고. */
    @Test
    fun rankingsUseIPhoneTextsAndTankScores() = runDesktopComposeUiTest(W, 1400) {
        val s13 = 13L * 100_000 + (99_999 - 834)
        var fail by mutableStateOf(true)
        val board = TankBoardModel(
            fetchToday = {
                if (fail) throw IllegalStateException("망")
                listOf(MiniGameBoardEntry("a", "민트별", null, s13, null, 2), MiniGameBoardEntry("u1", "나", null, 600_000L + 99_999 - 412, null, 1))
            },
            fetchWinner = { null },
            fetchAllTime = { throw com.yehsung.aingcheck.core.wire.SupabaseWorkServiceError.DatabaseSchemaMissing },
        )
        val m = model("fresh")
        setContent { Scene(m, TankArt(), dark = false, board = board, me = "u1") }
        waitForIdle()
        var t = texts()
        assertTrue(t.any { "t=" + GamesMiniGameText.failedCaption in it }, "실패 글이 아이폰과 다르다: " + t.takeLast(12))
        assertFalse(t.any { "오늘 기록 없음" in it }, "실패인데 머리 줄에 '오늘 기록 없음'")
        fail = false
        runBlocking { board.loadToday() }
        waitForIdle()
        t = texts()
        assertTrue(t.any { "t=13번째 판 · 1:23.4" in it }, "행 점수가 탱크 글이 아니다: " + t.takeLast(16))
        assertTrue(t.any { "오늘 2위" in it }, "머리 줄 '오늘 2위'가 없다")
        assertTrue(t.any { "t=최고 6번째 판 · 0:41.2" in it }, "머리 줄 최고가 서버 최고를 안 따른다")
        assertFalse(t.any { "루비" in it || "명부터 지급" in it }, "상금 · 정족수 줄이 있다(§8.4)")
        runBlocking { board.select(MiniGameBoardScope.allTime) }
        waitForIdle()
        assertTrue(texts().any { "t=" + GamesMiniGameText.allTimeUnavailableCaption in it }, "역대 '준비 중' 글이 없다")
    }

    // MARK: 렌더(사람이 본다)

    /** 〔판 14 · 탱크 합침〕 그룹이 탱크를 막았을 때 게임 탭 카드(자물쇠 · '잠김' · 까닭 · 흐림) — 두 모드는 색만 다르다. */
    @Test
    fun rendersLockedHubCardInBothModes() {
        val out = DesktopSnapshots.outDir()
        val reason = "구름 그룹이 막아 둔 게임이에요"
        val imgs = listOf(false, true).map { dark ->
            DesktopSnapshots.render(W, CARD_H) {
                AingTheme(dark = dark) {
                    Box(Modifier.width(W.dp).background(AingTheme.colors.background).padding(16.dp)) {
                        TankHubCard(GamesHubTank(lockReason = { reason }), {}, Modifier)
                    }
                }
            }
        }
        DesktopSnapshots.writePng(imgs[0], File(out, "tank-card-locked-light.png"))
        DesktopSnapshots.writePng(imgs[1], File(out, "tank-card-locked-dark.png"))
        assertFalse(SnapshotCompare.diff(imgs[0], imgs[1]).identical, "잠긴 카드: 두 모드가 같은 픽셀")
    }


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

    /**
     * 막대 벽(12-08 그림): 세로 막대가 있는 3번째 판을 주입 그림으로 그린다 — 끝 · 가운데 조각, 세로는 시계 방향 90°, 아래 · 오른쪽 끝은 거울.
     * 판(tank-phone-bars.png, 왼쪽 어두움 · 오른쪽 밝음)은 사람이 본다. 세로 막대 가운데 칸(x 1, y 4)은 바닥 색이 아니어야 한다.
     */
    @Test
    fun barsTurnAndMirrorOnStageThree() {
        val injected = TankArt(FolderTankArtSource(artDir()))
        runBlocking { injected.prepare() }
        assertTrue(injected[TankArtKind.barSolidMid] != null && injected[TankArtKind.barSolidEnd] != null, "막대 그림 두 장이 없다(${artDir()})")
        val bh = (W * TankCanvasGeometry.LOGICAL_H / TankCanvasGeometry.LOGICAL_W).roundToInt()
        val shots = listOf(true, false).map { dark ->
            val e = TankEngine(3uL, startStage = 3)
            e.start()
            repeat(TankConst.introTicks) { e.tick(0) }
            val screen = TankScreen.of(e)
            DesktopSnapshots.render(W, bh) {
                val measurer = rememberTextMeasurer()
                Canvas(Modifier.fillMaxSize()) { TankPainter(screen, TankPalette(dark), { injected[it] }, measurer, null).draw(this) }
            }
        }
        assertFalse(SnapshotCompare.diff(shots[0], shots[1]).identical, "두 모드가 같은 픽셀")
        for (img in shots) assertTrue(img.distinctColors() >= 48, "막대 판이 그려지지 않았다: 색 ${img.distinctColors()}")
        writeSheet(shots, File(DesktopSnapshots.outDir(), "tank-phone-bars.png"), cols = 2)
    }

    /** 두 줄(위 어두움 · 아래 밝음) × 다섯 칸(처음 · 시작 · 판 · 정지 · 결과). */
    private fun writeSheet(shots: List<PixelImage>, file: File, cols: Int = SCENES.size) {
        val w = shots[0].width
        val h = shots[0].height
        val gap = 12
        val rows = (shots.size + cols - 1) / cols
        val sheet = BufferedImage(w * cols + gap * (cols + 1), h * rows + gap * (rows + 1), BufferedImage.TYPE_INT_ARGB)
        val g = sheet.createGraphics()
        g.color = java.awt.Color(0x55, 0x55, 0x5E)
        g.fillRect(0, 0, sheet.width, sheet.height)
        g.dispose()
        shots.forEachIndexed { i, img ->
            val x0 = gap + (i % cols) * (w + gap)
            val y0 = gap + (i / cols) * (h + gap)
            sheet.setRGB(x0, y0, img.width, img.height, img.argb, 0, img.width)
        }
        file.parentFile.mkdirs()
        ImageIO.write(sheet, "png", file)
    }
}
