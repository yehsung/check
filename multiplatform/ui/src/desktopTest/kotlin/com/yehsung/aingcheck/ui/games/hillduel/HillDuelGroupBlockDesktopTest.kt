// 계약: .claude/group-game-limit-1207/CHANGE-1211-같은-그룹끼리만.md §5 · §6(v2) · 대표 #d_HrSigZXx2cNw
// 〔판 14 · GGL v2〕 언덕 입구를 화면으로 잰다 — 게임 탭 1:1 카드 · 혼자 타일은 늘 열림 · 1:1 로비 '이 게임 못 함'(서버가 보는 사람 기준으로 준 값 — 흐림 · 맨 뒤 ·
// [신청] 꺼짐) · 받은 신청 카드는 서버가 수락을 거절한 뒤에만 까닭(그룹 이름) + [거절]만. 렌더는 ui/build/hill-ggl-1208 에 두 모드(구성 같음 · 색만 다름).
package com.yehsung.aingcheck.ui.games.hillduel

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.toAwtImage
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.DesktopComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.runDesktopComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.groupgames.GameBlockText
import com.yehsung.aingcheck.core.rules.groupgames.GameBlocks
import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.stores.games.GameBlockHook
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.ui.games.gomoku.BoardGameRig
import com.yehsung.aingcheck.ui.games.gomoku.BoardTestTheme
import com.yehsung.aingcheck.ui.games.minigame.MiniGameArt
import com.yehsung.aingcheck.ui.games.minigame.hub.GamesHubBoardFactsSnapshot
import com.yehsung.aingcheck.ui.games.minigame.hub.GamesHubScreen
import com.yehsung.aingcheck.ui.games.minigame.hub.GamesHubTags
import kotlinx.coroutines.launch
import java.io.File
import javax.imageio.ImageIO
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertTrue

@OptIn(ExperimentalTestApi::class)
class HillDuelGroupBlockDesktopTest {
    private companion object {
        const val ME = "00000000-0000-4000-8000-0000000000e1"
        const val PEER = "00000000-0000-4000-8000-0000000000e2"
        const val OTHER = "00000000-0000-4000-8000-0000000000e3"
        const val INVITE = "eeeeeeee-0000-4000-8000-000000000001"
        const val REASON = "막기 시험 하나 그룹 사람끼리는 할 수 없는 게임이에요"
        const val NOW_MS = 1_900_000_000_000L
    }

    private val blocks = GameBlocks.of(true, listOf(GameBlocks.Group("막기 시험 하나", listOf("hill"))))

    /** 받은 신청 하나(비) · 사람 둘 — 서버 차례로 막힌 '비'가 맨 앞. */
    private val lobbyJson =
        """{"status":"ok","server_now_ms":$NOW_MS,"stakes":[3,5,10],"goal_m":1000,"limit_s":180,"terrain_version":2,"physics_version":4,""" +
            """"me":{"ruby_balance":20,"wins":0,"losses":0,"draws":0,"active_match_id":null,"incoming":[{"match_id":"$INVITE",""" +
            """"from":{"id":"$PEER","display_name":"비"},"stake":3,"expires_at_ms":${NOW_MS + 600_000},"terrain_version":2,"physics_version":4}],"outgoing":null},""" +
            """"users":[{"id":"$PEER","display_name":"비","capable":true,"is_working":true,"game_blocked":true},""" +
            """{"id":"$OTHER","display_name":"구름빵","capable":true,"is_working":true,"game_blocked":false}]}"""

    private fun DesktopComposeUiTest.texts(tag: String): List<String> =
        onNodeWithTag(tag, useUnmergedTree = false).fetchSemanticsNode().config.getOrNull(SemanticsProperties.Text).orEmpty().map { it.text }

    private fun DesktopComposeUiTest.clickable(tag: String): Boolean {
        val config = onNodeWithTag(tag).fetchSemanticsNode().config
        return config.getOrNull(SemanticsActions.OnClick) != null && config.getOrNull(SemanticsProperties.Disabled) == null
    }

    private fun DesktopComposeUiTest.settle(rig: BoardGameRig) {
        waitForIdle()
        rig.settle()
        waitForIdle()
    }

    private fun out(): File = File(System.getProperty("aingcheck.mpRoot"), "ui/build/hill-ggl-1208").apply { mkdirs() }

    private fun rig(): BoardGameRig {
        lateinit var rig: BoardGameRig
        rig = BoardGameRig(me = ME, withHillDuel = true) {
            respondWith("hill_duel_android_min_build") { _, _ -> "1" }
            respondWith("hill_duel_lobby") { _, _ -> lobbyJson }
            respondWith("hill_duel_respond") { _, _ -> """{"status":"game_blocked"}""" }
        }
        val store = assertNotNull(rig.hillDuel)
        store.appBuild = { 10 }
        // 폰 조립(PhoneAppModel)과 같은 문 — 내 그룹이 언덕을 막았으면 거절 글에 그 그룹 이름.
        store.gameBlockHook = object : GameBlockHook {
            override fun reason(key: String): String? = blocks.blockingGroupNames(key).takeIf { it.isNotEmpty() }?.let { GameBlockText.pairReason(it) }
            override fun serverRefused() = Unit
        }
        return rig
    }

    // 없으면(v1 이 남으면): 그룹이 언덕을 골랐다고 1:1 카드 · 혼자 타일이 잠겨 혼자 판 · 다른 그룹 사람과의 1:1 까지 못 연다.
    @Test
    fun hubDuelCardAndSoloTileStayOpen() = runDesktopComposeUiTest(420, 3200) {
        val rig = rig()
        setContent { BoardTestTheme { GamesHubScreen(rig.games, GamesHubBoardFactsSnapshot(), MiniGameArt.empty, { SwiftDate(1_900_000_000.0) }, {}, {}, {}) } }
        rig.scope.launch { rig.hillDuel!!.refreshDoor(force = true) }
        settle(rig)
        onNodeWithTag(GamesHubTags.HILL_DUEL).performScrollTo()
        assertTrue(clickable(GamesHubTags.HILL_DUEL))
        assertFalse("잠김" in texts(GamesHubTags.HILL_DUEL))
        assertTrue(clickable(GamesHubTags.tile(MiniGameKind.hill)))
        rig.close()
    }

    // 없으면: 서버가 '이 게임 못 함'이라 한 사람에게 [신청]이 켜지거나 맨 앞에 서고 · 서버가 수락을 거절한 카드에 [수락]이 남아 같은 거절만 거듭 받거나 ·
    //   (v1 이 남으면) 내 그룹 막힘만으로 다른 그룹 사람의 신청 카드까지 [거절]만 남는다.
    @Test
    fun lobbyDimsBlockedPeopleAndARefusedInviteOffersOnlyDecline() = runDesktopComposeUiTest(360, 1500) {
        val rig = rig()
        val store = rig.hillDuel!!
        var dark by mutableStateOf(false)
        setContent {
            BoardTestTheme(dark = dark) {
                Box(Modifier.size(360.dp, 1500.dp).testTag("view")) {
                    GamesHillDuelScreen(rig.games, store, ME, 60, MiniGameArt.empty, Modifier.fillMaxSize(), onBack = {}, fixedNow = 1_000.0)
                }
            }
        }
        rig.scope.launch {
            store.refreshDoor(force = true)
            store.loadLobby(users = true)
        }
        settle(rig)
        assertEquals(listOf(OTHER, PEER), store.visibleUsers.map { it.id }, "막힌 사람은 맨 뒤")
        onNodeWithText(GameBlockText.lobbyUserBlocked, useUnmergedTree = true).assertExists()
        onNodeWithTag(HillDuelTags.challenge(PEER)).assertIsNotEnabled()
        onNodeWithTag(HillDuelTags.challenge(OTHER)).assertIsEnabled()
        val top = { tag: String -> onNodeWithTag(tag, useUnmergedTree = true).fetchSemanticsNode().boundsInRoot.top }
        assertTrue(top(HillDuelTags.challenge(OTHER)) < top(HillDuelTags.challenge(PEER)), "막힌 사람 줄이 아래")
        // ★ 기준선: 내 그룹이 언덕을 막았어도 서버가 거절하기 전에는 받은 신청 카드가 그대로([수락] · [거절]).
        onNodeWithTag(HillDuelTags.accept(INVITE)).assertExists()
        onNodeWithTag(HillDuelTags.inviteBlocked(INVITE)).assertDoesNotExist()

        rig.scope.launch { store.respond(INVITE, accept = true) }
        settle(rig)
        onNodeWithTag(HillDuelTags.accept(INVITE)).assertDoesNotExist()
        onNodeWithTag(HillDuelTags.decline(INVITE)).assertIsEnabled()
        onNodeWithTag(HillDuelTags.inviteBlocked(INVITE)).assertExists()
        assertEquals(2, onAllNodesWithText(REASON, useUnmergedTree = true).fetchSemanticsNodes().size, "안내 한 줄 + 그 카드 까닭 한 줄(그룹 이름)")

        for (mode in listOf(true, false)) {
            dark = mode
            settle(rig)
            ImageIO.write(onRoot().captureToImage().toAwtImage(), "png", File(out(), "lobby-hill-refused-${if (mode) "dark" else "light"}.png"))
        }
        rig.close()
    }
}
