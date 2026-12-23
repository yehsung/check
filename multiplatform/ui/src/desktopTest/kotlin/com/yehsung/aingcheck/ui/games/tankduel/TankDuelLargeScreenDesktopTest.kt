@file:OptIn(com.yehsung.aingcheck.core.stores.tankduel.TankDuelPreviewOnly::class, ExperimentalTestApi::class)
// 원본 없음 — 12-22 입력 연결 검토 안드로이드 3번(총괄 ⑤): 큰 화면(최소 폭 600 이상 — 태블릿 · 펼친 폴더블)은 세로로 묶지 않아(RummyOrientationDriver)
// 가로로 들 수 있다. 그때 판 캔버스 높이가 폭으로만 정해져 남은 높이를 다 먹고 조작 띠가 0 높이로 눌려 막대 · 지뢰가 화면에 없었다.
//  ① 크기마다(폰 세로 390×844 · 작은 폰 360×640 · 태블릿 가로 1280×800 · 막대 뺀 가로 1280×720 · 태블릿 세로 800×1280 · 펼친 폴더블 673×841)
//     조작 띠 · 이동 막대 · 겨눔 막대 · 지뢰가 화면 안에 다 보이고 제 크기(막대 104 · 지뢰 56)다. 판은 292:248 비율을 지킨다.
//  ② 폰 세로(390×844 · 360×780)는 전과 글자 그대로다 — 판 폭 = 화면 폭 − 32 · 사람 줄 → 판 → 띠 → 아래 줄 자리가 폭이 정한 값.
//  ③ 두 모드(밝음 · 어두움) 구성(꼬리표 · 글 · 자리)이 크기마다 같다. 그림(PNG)은 ui/build/aingcheck-snapshots/desktop/tank-duel-size-*.png — 사람이 본다.
//  ④ 태블릿 가로(1280×800)에서 손가락으로 이동 막대를 끌면 엔진의 내 탱크가 간다(진짜 화면 · 두 스토어 — TouchDuel 틀).
package com.yehsung.aingcheck.ui.games.tankduel

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.DesktopComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.runDesktopComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.lockstep.LockstepPoint
import com.yehsung.aingcheck.core.rules.lockstep.TankDuelSeat
import com.yehsung.aingcheck.core.rules.minigame.tank.TankInput
import com.yehsung.aingcheck.core.rules.minigame.tankduel.TankDuelEngine
import com.yehsung.aingcheck.core.rules.minigame.tankduel.TankDuelHUD
import com.yehsung.aingcheck.core.rules.minigame.tankduel.TankDuelInput
import com.yehsung.aingcheck.core.rules.minigame.tankduel.TankDuelPhase
import com.yehsung.aingcheck.core.stores.tankduel.TankDuelMatch
import com.yehsung.aingcheck.core.stores.tankduel.TankDuelPhoneText
import com.yehsung.aingcheck.core.stores.tankduel.TankDuelPicture
import com.yehsung.aingcheck.core.stores.tankduel.TankDuelScene
import com.yehsung.aingcheck.core.stores.tankduel.TankDuelStore
import com.yehsung.aingcheck.core.stores.tankduel.TankDuelText
import com.yehsung.aingcheck.core.stores.tankduel.stagePreview
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import com.yehsung.aingcheck.ui.components.SnapshotCompare
import com.yehsung.aingcheck.ui.games.bumpsoccer.BumpSoccerDuelView
import com.yehsung.aingcheck.ui.games.tank.TankArt
import kotlinx.coroutines.runBlocking
import com.yehsung.aingcheck.core.stores.tank.TankArtKind
import com.yehsung.aingcheck.ui.games.tank.TankArtResponse
import com.yehsung.aingcheck.ui.games.tank.TankArtValidators
import com.yehsung.aingcheck.ui.games.tank.TankArtSource
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import java.io.File
import kotlin.math.abs
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class TankDuelLargeScreenDesktopTest {
    private companion object {
        const val NOW_MS = 1_789_621_500_000.0
        const val PEER = "bbbbbbbb-0000-4000-8000-000000000002"
        const val MATCH = "dddddddd-0000-4000-8000-0000000000e7"
        /** 이름 · 폭 · 높이(dp). 셸은 상태 · 내비 막대를 비우므로 1280×720 은 막대를 뺀 가로 태블릿 몫이다. */
        val SIZES = listOf(
            Triple("phone-390x844", 390, 844), Triple("phone-360x640", 360, 640), Triple("tablet-land-1280x800", 1280, 800),
            Triple("tablet-land-1280x720", 1280, 720), Triple("tablet-port-800x1280", 800, 1280), Triple("fold-673x841", 673, 841),
        )
    }

    private val art = TankArt(null)

    private fun facts(): TankDuelFacts {
        val s = TankDuelStore(null, CoroutineScope(Dispatchers.Unconfined), clock = { SwiftDate(NOW_MS / 1000) })
        val match = TankDuelMatch(
            id = MATCH, stake = 0, opponentID = PEER, opponentName = "받는사람", opponentPlatform = "mac", seed = 20261218, seat = TankDuelSeat.left,
            meReady = true,
        )
        s.stagePreview(match = match, lobby = null, doorOpen = true, resultUnlocked = false)
        return TankDuelFacts(s, rubyBalance = { 10L })
    }

    /** 판 중 한 장(TankDuelScreenDesktopTest 와 같은 씨앗 · 같은 입력 — 두 탱크가 움직이며 탄이 나는 순간). */
    private fun playingView(): TankDuelView {
        val e = TankDuelEngine(20261218uL)
        for (t in 0 until 3_000) {
            val a = TankDuelInput(move = if (t % 80 < 40) TankInput.up else TankInput.right, aim = 64 + (t % 40), fire = t % 60 == 30)
            val b = TankDuelInput(move = if (t % 70 < 35) TankInput.left else TankInput.down, aim = 192 - (t % 30), fire = t % 60 == 0)
            e.step(a, b)
            if (t > 420 && e.phase == TankDuelPhase.playing && e.shells.count { !it.dead } >= 2) break
        }
        val hud = TankDuelHUD.of(e, 0)
        val picture = TankDuelPicture(e, TankDuelSeat.left, LockstepPoint.zero, hud, null, emptyList(), null)
        return TankDuelView(
            left = TankDuelView.Person(TankDuelPhoneText.nameWithDevice(TankDuelText.me, "android"), isMe = true),
            right = TankDuelView.Person(TankDuelPhoneText.nameWithDevice("받는사람", "mac"), isMe = false, userID = PEER),
            myScore = e.scores[0].toLong(), theirScore = e.scores[1].toLong(),
            scene = TankDuelScene(picture = picture, clockText = hud.clockText),
            controls = TankDuelView.Controls.Sticks(true),
            footer = TankDuelPhoneText.stakeFooter(0),
            cover = BumpSoccerDuelView.Cover.None,
        )
    }

    @Composable
    private fun Screen(w: Int, h: Int, dark: Boolean, f: TankDuelFacts, pictures: TankArt = art) {
        AingTheme(dark = dark) {
            Box(Modifier.size(w.dp, h.dp)) { TankDuelMatchBody(playingView(), f, pictures, live = true, onBack = {}) }
        }
    }

    private fun DesktopComposeUiTest.rect(tag: String): Rect = onNode(hasTestTag(tag), useUnmergedTree = true).fetchSemanticsNode().boundsInRoot

    private fun DesktopComposeUiTest.layout(): List<String> {
        val out = mutableListOf<String>()
        fun walk(n: SemanticsNode, depth: Int) {
            val tag = n.config.getOrNull(SemanticsProperties.TestTag)
            val text = n.config.getOrNull(SemanticsProperties.Text)?.joinToString { it.text }
            val b = n.boundsInRoot
            if (tag != null || text != null) out += "$depth|${tag ?: ""}|${text ?: ""}|${b.left.toInt()},${b.top.toInt()},${b.right.toInt()},${b.bottom.toInt()}"
            n.children.forEach { walk(it, depth + 1) }
        }
        walk(onRoot(useUnmergedTree = true).fetchSemanticsNode(), 0)
        return out
    }

    // MARK: ① ② ③ 크기마다 조작이 다 보인다 · 폰 세로는 그대로 · 두 모드 같은 구성 (+ 그림)

    @Test
    fun everySizeShowsAllControlsAndPhonePortraitKeepsItsLayout() {
        val out = DesktopSnapshots.outDir()
        val problems = mutableListOf<String>()
        for ((name, w, h) in SIZES) {
            // 그림 먼저(단언이 빨개도 사람이 볼 수 있게).
            for (dark in listOf(false, true)) {
                val img = DesktopSnapshots.render(w, h) { Screen(w, h, dark, facts()) }
                DesktopSnapshots.writePng(img, File(out, "tank-duel-size-$name-${if (dark) "dark" else "light"}.png"))
            }
            val trees = listOf(false, true).map { dark ->
                var tree: List<String> = emptyList()
                runDesktopComposeUiTest(w, h) {
                    setContent { Screen(w, h, dark, facts()) }
                    waitForIdle()
                    tree = layout()
                    val px = density.density
                    val root = onRoot(useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
                    fun onScreen(tag: String, sizeDp: Float) {
                        val r = rect(tag)
                        val inside = r.left >= root.left - 0.5f && r.top >= root.top - 0.5f && r.right <= root.right + 0.5f && r.bottom <= root.bottom + 0.5f
                        val sized = abs(r.width - sizeDp * px) < 1f && abs(r.height - sizeDp * px) < 1f
                        if (!inside || !sized) problems += "$name ${if (dark) "어두움" else "밝음"}: $tag 자리 $r (화면 $root · 기대 크기 ${sizeDp}dp)"
                    }
                    onScreen(TankDuelTags.MOVE_STICK, 104f)
                    onScreen(TankDuelTags.AIM_STICK, 104f)
                    onScreen(TankDuelTags.MINE, 56f)
                    val controls = rect(TankDuelTags.CONTROLS)
                    if (controls.height < 131f * px || controls.bottom > root.bottom + 0.5f) problems += "$name: 조작 띠 $controls(높이 132dp 가 아니거나 화면 밖)"
                    val canvas = rect(TankDuelTags.CANVAS)
                    val ratio = canvas.width / canvas.height
                    if (abs(ratio - 292f / 248f) > 0.01f) problems += "$name: 판 비율 ${canvas.width}×${canvas.height}"
                    if (canvas.bottom > controls.top + 0.5f) problems += "$name: 판이 조작 띠를 덮는다 $canvas / $controls"
                    // ② 폰 세로 — 판 폭 = 화면 폭 − 32(좌우 16) · 왼끝 16(폭이 정한다 · 전과 같다).
                    if (name == "phone-390x844") {
                        if (abs(canvas.width - (w - 32) * px) > 0.5f || abs(canvas.left - 16 * px) > 0.5f) problems += "$name: 폰 세로 판 자리가 바뀌었다 $canvas"
                    }
                }
                tree
            }
            if (trees[0] != trees[1]) problems += "$name: 두 모드의 구성이 다르다"
        }
        // 두 모드 픽셀은 다르다(그림이 모드를 따른다 — 같은 그림을 두 번 잰 게 아님).
        val l = DesktopSnapshots.readPng(File(out, "tank-duel-size-tablet-land-1280x800-light.png"))
        val d = DesktopSnapshots.readPng(File(out, "tank-duel-size-tablet-land-1280x800-dark.png"))
        assertFalse(SnapshotCompare.diff(l, d).identical, "밝음 · 어두움 그림이 같은 픽셀")
        assertTrue(problems.isEmpty(), "큰 화면 · 가로에서 조작이 화면 밖이거나 눌렸다:\n" + problems.joinToString("\n"))
    }

    // MARK: ⑤ 대표 확인용 그림은 진짜 탱크 그림(art-v6 · 운영 Storage 와 같은 이름)으로 — 벡터 폴백으로 찍지 않는다
    // 12-22 대표 #d_QIAOJAv0HOA7 "탱크 이미지 왜저래? 캡쳐본의 디자인은 예전 이상한 버전" — 위 ①의 그림은 TankArt(null)(그림을 못 받을 때의
    // 벡터 폴백)로 찍혀 그것이 확인 카드에 올라갔다. 확인용 그림은 이 시험이 만든 tank-duel-art-size-*.png 를 쓴다. 그림이 20장 미만이면 빨강.

    private class FolderArt(private val dir: File) : TankArtSource {
        override suspend fun readCached(kind: TankArtKind): ByteArray? = File(dir, kind.fileName).takeIf { it.isFile }?.readBytes()
        override suspend fun readValidators(kind: TankArtKind): TankArtValidators? = null
        override suspend fun fetch(kind: TankArtKind, validators: TankArtValidators?): TankArtResponse? = null
        override suspend fun writeCache(kind: TankArtKind, bytes: ByteArray, validators: TankArtValidators) = Unit
        override suspend fun clearCache(kind: TankArtKind) = Unit
    }

    private fun realArtDir(): File = System.getenv("CHECK_TANK_ART_DIR")?.let { File(it) }
        ?: File(DesktopSnapshots.mpRoot, "../.claude/minigames-1206/tank/art-v6/sized/3x").canonicalFile.takeIf { it.isDirectory }
        ?: File("/Users/yesung/check/.claude/minigames-1206/tank/art-v6/sized/3x")

    @Test
    fun designReviewShotsUseTheRealTankArt() {
        val real = TankArt(FolderArt(realArtDir()))
        runBlocking { real.prepare() }
        assertTrue(real.installedCount >= 20, "진짜 탱크 그림이 ${real.installedCount}장뿐이다(${realArtDir()}) — 벡터 폴백으로 확인 그림을 찍지 않는다")
        val out = DesktopSnapshots.outDir()
        for ((name, w, h) in SIZES) for (dark in listOf(false, true)) {
            val img = DesktopSnapshots.render(w, h) { Screen(w, h, dark, facts(), real) }
            DesktopSnapshots.writePng(img, File(out, "tank-duel-art-size-$name-${if (dark) "dark" else "light"}.png"))
        }
        val withArt = DesktopSnapshots.readPng(File(out, "tank-duel-art-size-tablet-land-1280x800-light.png"))
        val vector = DesktopSnapshots.readPng(File(out, "tank-duel-size-tablet-land-1280x800-light.png").takeIf { it.isFile } ?: return)
        assertFalse(SnapshotCompare.diff(withArt, vector).identical, "진짜 그림으로 찍었는데 벡터 폴백 그림과 픽셀이 같다")
    }

    // MARK: ④ 태블릿 가로 — 손가락으로 이동 막대를 끌면 탱크가 간다

    @Test
    fun landscapeTabletMoveStickDrivesTheTankWithAFinger() = runDesktopComposeUiTest(1280, 800) {
        val d = TouchDuel(this, 0)
        d.apply(startInMs = 3_000.0)
        d.show(1280, 800)
        d.runUntil(600, "판 열림") { d.phase == TankDuelPhase.playing }
        d.frames(5)
        val stick = d.moveStick.fetchSemanticsNode().boundsInRoot
        val root = onRoot(useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
        assertTrue(stick.height > 100f * density.density && stick.bottom <= root.bottom + 0.5f, "가로 태블릿 — 이동 막대가 화면 안에 제 크기로 없다: $stick (화면 $root)")
        val start = d.mine
        d.moveStick.performTouchInput {
            down(MOVE, center)
            moveBy(MOVE, stickOffset(TankInput.right, width.toFloat()))
        }
        d.frames(45)
        assertTrue(d.mine.x > start.x + 4, "가로 태블릿 — 이동 막대를 오른쪽으로 끌었는데 탱크가 안 갔다: $start → ${d.mine} (걸쇠 ${d.held})")
        val minesBefore = d.confirmed.nextMineId
        d.mineButton.performTouchInput { down(MINE_FINGER, center) }
        d.frames(10)
        d.mineButton.performTouchInput { up(MINE_FINGER) }
        d.frames(5)
        assertTrue(d.confirmed.nextMineId > minesBefore, "가로 태블릿 — 지뢰 단추를 눌렀는데 지뢰가 안 놓였다")
        d.moveStick.performTouchInput { up(MOVE) }
        d.frames(5)
        assertTrue(d.held.isEmpty(), "떼면 코어 걸쇠가 빈다: ${d.held}")
        println("TANK-TABLET 가로 1280×800 이동 막대 $stick · 손가락 오른쪽 45장 $start → ${d.mine} · 지뢰 $minesBefore → ${d.confirmed.nextMineId}")
        d.close()
    }
}
