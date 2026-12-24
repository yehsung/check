// 〔B8 · 새 디자인 동작 바뀜 — 대표 #d_4ipI2nzxoLHP · 인계 handoff/behavior-1208.md B8 · GAMES-HUB §1-9〕
//
// 게임 고르기 '진행 중 내 대결' 띠: 상대를 알면 상대 얼굴 32(사진 우선) + '{칸 이름} {상대}과/와 대결 중' · 내 차례면 끝에 '● 내 차례' ·
// 그 칸 딱지도 '내 차례'. 상대를 모르면(판을 아직 안 들었음) 옛 꼴(그 게임 그림 + '대결 중'). 누르면 그 판.
// 옛 띠(상대 없음 · 차례 없음)이면 실패하게 짰다.
package com.yehsung.aingcheck.ui.games.minigame.hub

import androidx.compose.foundation.layout.size
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.runDesktopComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.session.app.AppConfig
import com.yehsung.aingcheck.core.stores.games.GamesBusyGame
import com.yehsung.aingcheck.core.stores.games.GamesContext
import com.yehsung.aingcheck.core.stores.games.GamesDestination
import com.yehsung.aingcheck.core.stores.games.GamesLiveOpponent
import com.yehsung.aingcheck.core.stores.games.GamesStore
import com.yehsung.aingcheck.core.stores.yut.YutStore
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.games.TetrisActionResponse
import com.yehsung.aingcheck.core.wire.games.YutActionResponse
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.testkit.fixtures.RepoFiles
import com.yehsung.aingcheck.ui.games.gomoku.BoardGameRig
import com.yehsung.aingcheck.ui.games.minigame.UiGamesHarness
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.TestScope
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

class PhoneHubLiveBandTest {
    private val facts = GamesHubBoardFactsSnapshot()
    private val minjun = GamesLiveOpponent("민준", "u-minjun", null, "shiba", myTurn = true)

    private fun harness(): UiGamesHarness = UiGamesHarness(TestScope(), AppConfig(duelsEnabled = true)) { null }

    @Test
    fun liveTileCarriesOpponentAndMyTurnBadge() {
        val h = harness()
        h.chess.activeMatchID = "m-chess"
        h.chess.liveOpponent = minjun
        val store = GamesStore(h.context)
        val chess = assertNotNull(phoneHubTiles(store, facts).firstOrNull { it.entry.id == "chess" })
        assertEquals(minjun, chess.opponent, "내 판 칸에 상대가 없다")
        assertTrue(chess.facts.myTurn, "내 차례인데 칸 사실에 차례가 없다")
        assertEquals(GamesHubBadge.MyTurn, chess.state.badge, "내 차례 칸 딱지가 '내 차례'가 아니다")
        h.chess.liveOpponent = minjun.copy(myTurn = false)
        val waiting = assertNotNull(phoneHubTiles(store, facts).firstOrNull { it.entry.id == "chess" })
        assertEquals(GamesHubBadge.InMatch, waiting.state.badge, "상대 차례인데 '대결 중'이 아니다")
        // 남의 칸(내 판 아님)은 상대를 붙이지 않는다.
        assertNull(phoneHubTiles(store, facts).first { it.entry.id == "gomoku" }.opponent)
    }

    /** 스토어가 든 판에서 상대를 읽는다(테트리스 1:1 — 데모 판 픽스처). 차례 없는 게임은 '내 차례'가 없다. */
    @Test
    fun storeBackedDuelGivesTheOpponentFromTheMatch() {
        val h = harness()
        val store = GamesStore(h.context)
        val state = SwiftJson.decode(TetrisActionResponse.serializer(), RepoFiles.readText("Sources/CheckMobileKit/Demo/Fixtures/games/rpc.tetris_state@demo-tetris-playing.json"))
        store.tetris.applyState(requireNotNull(state.state))
        val match = assertNotNull(store.tetris.match, "픽스처로 판이 서지 않았다")
        val rival = assertNotNull(hubLiveOpponent(store, "tetris.duel"), "테트리스 판 상대를 못 읽었다")
        assertEquals(match.opponent.displayName, rival.name)
        assertEquals(match.opponent.id.lowercase(), rival.userID)
        assertFalse(rival.myTurn, "차례 없는 게임에 '내 차례'")
        assertNull(hubLiveOpponent(store, "rummy"), "여럿이에 상대")
    }

    /** 내가 나온 윷 판: 끝날 때까지 '대결 중' 띠에 상대가 서고, 서버가 대신 두니 '내 차례'는 안 붙는다. 다른 게임 입구는 잠긴다. */
    @Test
    fun yutMatchILeftStaysOnTheBandWithoutMyTurn() {
        val mine = assertNotNull(SwiftJson.decode(YutActionResponse.serializer(), RepoFiles.readText("Tests/checkTests/Fixtures/yut-rpc/state_move_mine.json")).state)
        val rig = BoardGameRig(me = "00000000-0000-4000-8000-0000000000e1") {
            respondWith("yut_lobby") { _, _ -> """{"status":"ok","me":{"active_match_id":"${mine.id}"},"invites":[{"id":"27000000-0000-4000-8000-0000000000e1","status":"forming"}]}""" }
        }
        val left = YutStore(rig.host, rig.scope, rig.clock).apply { lobbyPollSeconds = 3_600.0 }
        val store = GamesStore(object : GamesContext by rig.context { override val yut get() = left })
        left.applyState(mine.copy(seats = mine.seats?.map { if (it.seatNo == mine.mySeat) it.copy(away = true, awayReason = "leave") else it }))
        assertNull(left.match, "시험 준비: 나온 판이 열렸다")
        val rival = assertNotNull(hubLiveOpponent(store, "yut"), "나온 판의 상대가 없다")
        assertEquals(mine.seats?.first { it.seatNo != mine.mySeat }?.user?.displayName, rival.name)
        assertFalse(rival.myTurn, "나온 판에 '내 차례'가 붙었다")
        assertTrue(store.hasLiveYutMatch)
        assertEquals(GamesBusyGame.yut, store.gomokuEntryBlock)
        // 서버가 윷놀이를 꺼도 나온 판이 끝날 때까지는 돌아갈 칸이 남는다. 판이 없으면 칸이 숨는다.
        fun yutTile(off: Set<String>) = phoneHubTiles(store, facts, switchedOff = off).firstOrNull { it.entry.id == "yut" }
        rig.scope.launch { left.refreshLobby() }
        rig.testScope.testScheduler.advanceTimeBy(200)
        rig.testScope.testScheduler.runCurrent()
        assertEquals(1, assertNotNull(yutTile(emptySet())).facts.incoming, "기준선: 켜져 있으면 초대를 센다")
        val doorOnly = assertNotNull(yutTile(setOf("yut")), "나온 사이 스위치를 끄자 돌아갈 칸이 사라졌다")
        assertEquals(0, doorOnly.facts.incoming, "꺼졌는데 새 초대를 센다")
        left.reset()
        assertNull(yutTile(setOf("yut")), "꺼진 게임의 칸이 남았다")
        // 견줌: 나온 적 없이 두는 판이면 내 차례다.
        left.applyState(mine)
        assertTrue(assertNotNull(hubLiveOpponent(store, "yut")).myTurn)
        rig.close()
    }

    @OptIn(ExperimentalTestApi::class)
    @Test
    fun bandShowsFaceNameAndMyTurnAndOpensTheMatch() = runDesktopComposeUiTest(390, 900) {
        val h = harness()
        h.chess.activeMatchID = "m-chess"
        h.chess.liveOpponent = minjun
        val store = GamesStore(h.context)
        val opened = mutableListOf<GamesDestination>()
        var tick by mutableStateOf(0)
        setContent {
            AingTheme(dark = false) {
                // 시험 가짜 문은 관찰 상태가 아니다 — 바꿀 때마다 새로 그린다(실제 스토어의 판은 관찰 상태).
                key(tick) { PhoneGamesHub(store, facts, { SwiftDate(1_789_621_500.0) }, { opened += it }, {}, {}, Modifier.size(390.dp, 900.dp)) }
            }
        }
        waitForIdle()
        onNodeWithTag(PhoneGamesHubTags.BAND_FACE, useUnmergedTree = true).assertExists()
        onNodeWithText("민준과 대결 중", useUnmergedTree = true).assertExists()
        // '내 차례' 둘 = 띠 끝 + 체스 칸 딱지.
        assertEquals(2, onAllNodesWithText(GamesHubText.myTurn, useUnmergedTree = true).fetchSemanticsNodes().size, "띠 끝 · 칸 딱지 '내 차례'가 둘이 아니다")
        val said = onNodeWithTag(PhoneGamesHubTags.BAND).fetchSemanticsNode().config[SemanticsProperties.ContentDescription].joinToString()
        assertEquals("1:1 체스, 민준과 대결 중, 내 차례", said)
        onNodeWithTag(PhoneGamesHubTags.BAND).performClick()
        waitForIdle()
        assertEquals(listOf<GamesDestination>(GamesDestination.Chess), opened.toList())

        // 상대 차례: '내 차례' 없음 · 얼굴 · 이름은 그대로.
        h.chess.liveOpponent = minjun.copy(myTurn = false)
        tick++
        waitForIdle()
        onNodeWithText("민준과 대결 중", useUnmergedTree = true).assertExists()
        assertEquals(0, onAllNodesWithText(GamesHubText.myTurn, useUnmergedTree = true).fetchSemanticsNodes().size, "상대 차례인데 '내 차례'")

        // 상대를 모름(서버가 id 만 말함): 옛 꼴 — 그 게임 그림 + '대결 중', 얼굴 없음.
        h.chess.liveOpponent = null
        tick++
        waitForIdle()
        onNodeWithTag(PhoneGamesHubTags.BAND_FACE, useUnmergedTree = true).assertDoesNotExist()
        assertEquals("1:1 체스, 대결 중", onNodeWithTag(PhoneGamesHubTags.BAND).fetchSemanticsNode().config[SemanticsProperties.ContentDescription].joinToString())
    }
}
