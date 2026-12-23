@file:OptIn(com.yehsung.aingcheck.core.stores.tankduel.TankDuelPreviewOnly::class)
// 원본: 아이폰 GamesTankDuelStage · GamesTankDuelScreen 렌더 시험(맥 스위트 ImageRenderer) — Android
//
// 아잉 탱크 1:1 화면(12-18 · #d_n2D4WxXkAbNo):
//  ① 화면 모델 — 준비 · 느린 연결 · 판 · 결과마다 덮개 · 조작 띠 · 결과 단추가 맞다.
//  ② 두 모드는 구성이 같다(꼬리표 · 글 차례가 같고 픽셀은 다르다 — 상시 규칙 #r_HxsSbcUerv2o).
//  ③ 렌더 — 로비 · 준비 · 판 · 결과 × 두 모드(기본 벡터 = 운영 모습 · CHECK_TANK_ART_DIR 이면 점토 그림) — 한 장씩(ui/build/aingcheck-snapshots/desktop/tank-duel-*.png)을 사람이 본다.
//  ④ 막대 — 준비 중(키를 안 듣는 단계) 이동 막대 누름은 코어에 안 들어가고, 놓음은 언제나 들어간다.
package com.yehsung.aingcheck.ui.games.tankduel

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.DesktopComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.runDesktopComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.lockstep.LockstepPoint
import com.yehsung.aingcheck.core.rules.lockstep.TankDuelSeat
import com.yehsung.aingcheck.core.rules.minigame.tank.TankInput
import com.yehsung.aingcheck.core.rules.minigame.tankduel.TankDuelEngine
import com.yehsung.aingcheck.core.rules.minigame.tankduel.TankDuelHUD
import com.yehsung.aingcheck.core.rules.minigame.tankduel.TankDuelInput
import com.yehsung.aingcheck.core.rules.minigame.tankduel.TankDuelOutcome
import com.yehsung.aingcheck.core.stores.tank.TankArtKind
import com.yehsung.aingcheck.core.stores.tankduel.TankDuelEndReason
import com.yehsung.aingcheck.core.stores.tankduel.TankDuelMatch
import com.yehsung.aingcheck.core.stores.tankduel.TankDuelPhoneText
import com.yehsung.aingcheck.core.stores.tankduel.TankDuelPicture
import com.yehsung.aingcheck.core.stores.tankduel.TankDuelScene
import com.yehsung.aingcheck.core.stores.tankduel.TankDuelStore
import com.yehsung.aingcheck.core.stores.tankduel.TankDuelText
import com.yehsung.aingcheck.core.stores.tankduel.stagePreview
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.games.TankDuelInviteRow
import com.yehsung.aingcheck.core.wire.games.TankDuelLobbyMe
import com.yehsung.aingcheck.core.wire.games.TankDuelLobbyResponse
import com.yehsung.aingcheck.core.wire.games.TankDuelPeerRow
import com.yehsung.aingcheck.core.wire.games.TankDuelSlowLink
import com.yehsung.aingcheck.core.wire.games.TankDuelStatus
import com.yehsung.aingcheck.core.wire.games.TankDuelUserRow
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import com.yehsung.aingcheck.ui.components.PixelImage
import com.yehsung.aingcheck.ui.components.SnapshotCompare
import com.yehsung.aingcheck.ui.games.bumpsoccer.BumpSoccerDuelView
import com.yehsung.aingcheck.ui.games.tank.TankArt
import com.yehsung.aingcheck.ui.games.tank.TankArtResponse
import com.yehsung.aingcheck.ui.games.tank.TankArtSource
import com.yehsung.aingcheck.ui.games.tank.TankArtValidators
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.runBlocking
import java.io.File
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertIs
import kotlin.test.assertNotNull
import kotlin.test.assertTrue

/** 시험 주입 폴더(파일 `<이름>@3x.png`) — 받지 않고 캐시 자리에서만 읽는다(혼자 판 탱크 렌더와 같은 점토 그림). */
private class FolderArt(private val dir: File) : TankArtSource {
    override suspend fun readCached(kind: TankArtKind): ByteArray? = File(dir, kind.fileName).takeIf { it.isFile }?.readBytes()
    override suspend fun readValidators(kind: TankArtKind): TankArtValidators? = null
    override suspend fun fetch(kind: TankArtKind, validators: TankArtValidators?): TankArtResponse? = null
    override suspend fun writeCache(kind: TankArtKind, bytes: ByteArray, validators: TankArtValidators) = Unit
    override suspend fun clearCache(kind: TankArtKind) = Unit
}

@OptIn(ExperimentalTestApi::class)
class TankDuelScreenDesktopTest {
    private companion object {
        const val W = 390
        const val H = 844
        const val NOW_MS = 1_789_621_500_000.0
        const val PEER = "bbbbbbbb-0000-4000-8000-000000000002"
        const val MATCH = "dddddddd-0000-4000-8000-0000000000e7"
    }

    enum class Shot { lobby, waiting, playing, result }

    /** 점토 그림 폴더(`CHECK_TANK_ART_DIR` — 없으면 운영과 같은 벡터 폴백). 점토 그림은 운영 Storage 에 아직 없다(12-18) —
     *  기본 렌더는 사용자가 실제로 보는 모습(벡터)이고, 폴더를 주면 그림을 올린 뒤의 모습이다. */
    private fun artDir(): File? = System.getenv("CHECK_TANK_ART_DIR")?.takeIf { it.isNotBlank() }?.let(::File)

    private val art: TankArt by lazy {
        val dir = artDir()
        if (dir == null) TankArt(null) else TankArt(FolderArt(dir)).also { runBlocking { it.prepare() } }
    }

    private fun store(): TankDuelStore = TankDuelStore(null, CoroutineScope(Dispatchers.Unconfined), clock = { SwiftDate(NOW_MS / 1000) })

    private fun lobby(): TankDuelLobbyResponse = TankDuelLobbyResponse(
        status = TankDuelStatus.ok, serverNowMs = NOW_MS, stakes = listOf(0),
        me = TankDuelLobbyMe(
            rubyBalance = 10, wins = 4, losses = 2, draws = 1,
            incoming = listOf(TankDuelInviteRow("eeeeeeee-0000-4000-8000-000000000081", from = TankDuelPeerRow(PEER, "구름빵", platform = "ios"), stake = 0, expiresAtMs = NOW_MS + 42_000)),
        ),
        users = listOf(
            TankDuelUserRow("u1", "받는사람", isWorking = true, capable = true, platform = "mac"),
            TankDuelUserRow("u2", "콩이", capable = true, inMatch = true, platform = "android"),
            TankDuelUserRow("u3", "옛날폰", capable = false),
        ),
    )

    private fun baseMatch() = TankDuelMatch(
        id = MATCH, stake = 0, opponentID = PEER, opponentName = "받는사람", opponentPlatform = "mac", seed = 20261218, seat = TankDuelSeat.left,
    )

    private fun facts(shot: Shot): TankDuelFacts {
        val s = store()
        val match = when (shot) {
            Shot.lobby -> null
            Shot.waiting, Shot.playing -> baseMatch().copy(meReady = true)
            Shot.result -> baseMatch().copy(
                isFinished = true, outcome = TankDuelOutcome.win, endReason = TankDuelEndReason.target, scoreL = 5, scoreR = 3,
                rubyDelta = 0, meReady = true, opponentReady = true, startAtServerMs = NOW_MS - 80_000,
            )
        }
        s.stagePreview(match = match, lobby = lobby(), doorOpen = true, resultUnlocked = shot == Shot.result)
        return TankDuelFacts(s, rubyBalance = { 10L })
    }

    /** 판 중 한 장(세션 없이 손으로 — 같은 씨앗 · 같은 입력이라 결정적). 두 탱크가 움직이며 쏘아 탄이 날고 있는 순간. */
    private fun playingView(): TankDuelView {
        val e = TankDuelEngine(20261218uL)
        // 판이 흐르고(점수 뒤 다시 서기 아님) 두 탄 이상이 날고 있는 첫 걸음에서 멈춘다(같은 씨앗 · 같은 입력이라 늘 같은 장면).
        for (t in 0 until 3_000) {
            val a = TankDuelInput(move = if (t % 80 < 40) TankInput.up else TankInput.right, aim = 64 + (t % 40), fire = t % 60 == 30)
            val b = TankDuelInput(move = if (t % 70 < 35) TankInput.left else TankInput.down, aim = 192 - (t % 30), fire = t % 60 == 0)
            e.step(a, b)
            if (t > 420 && e.phase == com.yehsung.aingcheck.core.rules.minigame.tankduel.TankDuelPhase.playing && e.shells.count { !it.dead } >= 2) break
        }
        val hud = TankDuelHUD.of(e, 0)
        val picture = TankDuelPicture(e, TankDuelSeat.left, LockstepPoint.zero, hud, null, emptyList(), null)
        return TankDuelView(
            left = TankDuelView.Person(TankDuelPhoneText.nameWithDevice(TankDuelText.me, "android"), isMe = true),
            right = TankDuelView.Person(TankDuelPhoneText.nameWithDevice("받는사람", "mac"), isMe = false, userID = PEER),
            myScore = e.scores[0].toLong(), theirScore = e.scores[1].toLong(),
            scene = TankDuelScene(picture = picture, clockText = hud.clockText),
            controls = TankDuelView.Controls.Sticks(true),
            footer = null,
            cover = BumpSoccerDuelView.Cover.None,
        )
    }

    @Composable
    private fun Screen(shot: Shot, f: TankDuelFacts, dark: Boolean) {
        AingTheme(dark = dark) {
            Box(Modifier.size(W.dp, H.dp)) {
                if (shot == Shot.playing) {
                    TankDuelMatchBody(playingView(), f, art, live = true, onBack = {})
                } else {
                    TankDuelPhoneScreen(f, art, onBack = {}, frameLoop = false)
                }
            }
        }
    }

    // MARK: ① 화면 모델

    @Test
    fun viewModelCoversEachStage() {
        val now = NOW_MS / 1000
        val waiting = assertNotNull(TankDuelView.of(facts(Shot.waiting).store, now))
        assertIs<BumpSoccerDuelView.Cover.Waiting>(waiting.cover, "준비 기다림은 '곧 시작해요' 덮개")
        assertEquals(TankDuelView.Controls.Sticks(false), waiting.controls, "준비 중 막대는 흐리다(키를 안 듣는다)")
        assertEquals(0L, waiting.myScore)

        val slowFacts = facts(Shot.waiting)
        slowFacts.store.stagePreview(match = baseMatch().copy(meReady = true, slowLink = TankDuelSlowLink(rttMs = 666, deadlineMs = NOW_MS + 15_000)), slowAnswer = true)
        val slow = assertNotNull(TankDuelView.of(slowFacts.store, now))
        val cover = assertIs<BumpSoccerDuelView.Cover.Slow>(slow.cover)
        assertEquals(TankDuelText.slowMineContinued, cover.answered)
        assertEquals(TankDuelPhoneText.slow, slow.left.trouble, "느린 연결이면 내 이름 밑 '연결 느림'")

        val result = assertNotNull(TankDuelView.of(facts(Shot.result).store, now))
        val controls = assertIs<TankDuelView.Controls.Result>(result.controls)
        assertEquals(TankDuelText.backToLobby, controls.secondary)
        assertEquals(5L, result.myScore)
        assertEquals(3L, result.theirScore)
        val card = assertNotNull(result.scene.result, "끝난 판은 결과 카드")
        assertEquals(TankDuelOutcome.win, card.outcome)
        assertNull(TankDuelView.of(facts(Shot.lobby).store, now), "판이 없으면 로비")
    }

    // MARK: ② · ③ 두 모드 · 렌더

    @Test
    fun bothModesShareOneLayoutAndRender() {
        artDir()?.let { assertTrue(art.installedCount >= 20, "주입 그림이 ${art.installedCount}장뿐이다(폴더 $it)") }
        for (shot in Shot.entries) {
            val trees = listOf(false, true).map { dark ->
                var tree: List<String> = emptyList()
                runDesktopComposeUiTest(W, H) {
                    setContent { Screen(shot, facts(shot), dark) }
                    waitForIdle()
                    tree = layout()
                }
                tree
            }
            assertEquals(trees[0], trees[1], "$shot: 두 모드의 구성(꼬리표 · 글 차례)이 다르다")
            assertTrue(trees[0].isNotEmpty(), "$shot: 아무것도 안 그렸다")
        }
        val out = DesktopSnapshots.outDir()
        for (shot in Shot.entries) {
            val light = DesktopSnapshots.render(W, H) { Screen(shot, facts(shot), false) }
            val dark = DesktopSnapshots.render(W, H) { Screen(shot, facts(shot), true) }
            assertFalse(SnapshotCompare.diff(light, dark).identical, "$shot: 두 모드가 같은 픽셀")
            assertTrue(light.distinctColors() >= 48, "$shot 밝음: 색이 ${light.distinctColors()}개 — 그려지지 않았다")
            DesktopSnapshots.writePng(light, File(out, "tank-duel-$shot-light.png"))
            DesktopSnapshots.writePng(dark, File(out, "tank-duel-$shot-dark.png"))
        }
    }

    @Test
    fun playingScreenHasPeopleBoardSticksInIPhoneOrder() = runDesktopComposeUiTest(W, H) {
        setContent { Screen(Shot.playing, facts(Shot.playing), dark = true) }
        waitForIdle()
        val tags = onAllTags()
        for (tag in listOf(TankDuelTags.PEOPLE_ROW, TankDuelTags.CANVAS, TankDuelTags.CONTROLS, TankDuelTags.MOVE_STICK, TankDuelTags.MINE, TankDuelTags.AIM_STICK)) {
            assertTrue(tag in tags, "$tag 가 없다: $tags")
        }
        val people = onNodeWithTagTop(TankDuelTags.PEOPLE_ROW)
        val canvas = onNodeWithTagTop(TankDuelTags.CANVAS)
        val controls = onNodeWithTagTop(TankDuelTags.CONTROLS)
        assertTrue(people < canvas && canvas < controls, "차례: 사람 줄 → 판 → 막대 띠 ($people · $canvas · $controls)")
    }

    // MARK: ④ 막대

    @Test
    fun movesHeldBeforeKeysAreTakenAreNotSentButReleaseAlwaysIs() {
        val f = facts(Shot.waiting)
        f.setMoves(TankInput.up)
        assertEquals(TankInput.up, f.heldMoves, "쥔 비트는 화면이 기억한다(3-2-1 첫 장에 다시 건넨다)")
        f.setMoves(0)
        assertEquals(0, f.heldMoves)
        f.setMoves(TankInput.left)
        f.releaseMoves()
        assertEquals(0, f.heldMoves, "앱 내림 · 초점 잃음은 쥔 막대를 놓는다")
    }

    // MARK: 도구

    private fun DesktopComposeUiTest.onNodeWithTagTop(tag: String): Float =
        onNode(androidx.compose.ui.test.hasTestTag(tag), useUnmergedTree = true).fetchSemanticsNode().boundsInRoot.top

    private fun DesktopComposeUiTest.onAllTags(): List<String> {
        val out = mutableListOf<String>()
        fun walk(n: SemanticsNode) {
            n.config.getOrNull(SemanticsProperties.TestTag)?.let { out += it }
            n.children.forEach { walk(it) }
        }
        walk(onRoot(useUnmergedTree = true).fetchSemanticsNode())
        return out
    }

    /** 구성(꼬리표 · 글 · 깊이) — 두 모드가 같아야 한다. */
    private fun DesktopComposeUiTest.layout(): List<String> {
        val out = mutableListOf<String>()
        fun walk(n: SemanticsNode, depth: Int) {
            val tag = n.config.getOrNull(SemanticsProperties.TestTag)
            val text = n.config.getOrNull(SemanticsProperties.Text)?.joinToString { it.text }
            val desc = n.config.getOrNull(SemanticsProperties.ContentDescription)?.joinToString()
            if (tag != null || text != null || desc != null) out += "$depth|${tag ?: ""}|${text ?: ""}|${desc ?: ""}"
            n.children.forEach { walk(it, depth + 1) }
        }
        walk(onRoot(useUnmergedTree = true).fetchSemanticsNode(), 0)
        return out
    }

    private fun assertNull(v: Any?, message: String) = kotlin.test.assertNull(v, message)
}
