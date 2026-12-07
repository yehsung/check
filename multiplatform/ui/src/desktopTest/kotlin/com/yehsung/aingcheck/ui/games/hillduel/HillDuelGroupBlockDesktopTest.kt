// 계약: .claude/group-game-limit-1207/CONTRACT-GGL.md §4 · §6-1 · §6-2 · 대표 #d_kYCWMB54nmSW(언덕을 게임 잠그기와 같은 판에)
// 〔판 14 · 언덕 합침〕 언덕 입구를 화면으로 잰다 — 게임 탭 1:1 카드(칩 '잠김' + 까닭 · 안 눌림) · 혼자 타일(자물쇠 + 까닭 · 안 눌림) ·
// 1:1 로비 막힌 사람(흐림 · 맨 뒤 · '이 게임 못 함' · [신청] 꺼짐) · 받은 신청 카드(까닭 + [거절]만) · 순위 메뉴에서 막은 언덕 빼기.
// 값 하나만 다른 기준선(막힘 없음)을 같이 잰다. 렌더는 ui/build/hill-ggl-1208 에 두 모드(구성 같음 · 색만 다름).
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
import com.yehsung.aingcheck.core.wire.models.GroupBlockedGame
import com.yehsung.aingcheck.ui.games.gomoku.BoardGameRig
import com.yehsung.aingcheck.ui.games.gomoku.BoardTestTheme
import com.yehsung.aingcheck.ui.games.minigame.MiniGameArt
import com.yehsung.aingcheck.ui.games.minigame.hub.GamesHubBoardFactsSnapshot
import com.yehsung.aingcheck.ui.games.minigame.hub.GamesHubScreen
import com.yehsung.aingcheck.ui.games.minigame.hub.GamesHubTags
import com.yehsung.aingcheck.ui.screens.rankings.RankingsScreenRules
import kotlinx.coroutines.launch
import java.awt.Color
import java.awt.image.BufferedImage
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
        const val REASON = "막기 시험 하나 그룹이 막아 둔 게임이에요"
        const val NOW_MS = 1_900_000_000_000L
    }

    private fun blocks(vararg keys: String) = GameBlocks.of(true, keys.map { GroupBlockedGame(it, listOf("t1"), listOf("막기 시험 하나")) })

    /** 받은 신청 하나(비) · 사람 둘 — 서버 차례로 막힌 '비'가 맨 앞. */
    private val lobbyJson =
        """{"status":"ok","server_now_ms":$NOW_MS,"stakes":[3,5,10],"goal_m":1000,"limit_s":180,"terrain_version":1,"physics_version":1,""" +
            """"me":{"ruby_balance":20,"wins":0,"losses":0,"draws":0,"active_match_id":null,"incoming":[{"match_id":"$INVITE",""" +
            """"from":{"id":"$PEER","display_name":"비"},"stake":3,"expires_at_ms":${NOW_MS + 600_000},"terrain_version":1,"physics_version":1}],"outgoing":null},""" +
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
        }
        val store = assertNotNull(rig.hillDuel)
        store.appBuild = { 10 }
        // 폰 조립(PhoneAppModel)과 같은 문 — 막힘 값 하나를 읽는다.
        store.gameBlockHook = object : GameBlockHook {
            override fun reason(key: String): String? = rig.gameBlocks.reason(key)
            override fun serverRefused() = Unit
        }
        return rig
    }

    // 없으면: 그룹이 언덕을 막아도 1:1 카드 · 혼자 타일이 열려 판을 시작하거나(혼자 판은 서버가 판 표를 안 줄 뿐 — 화면은 들어간다) · 까닭 없이 흐리기만 하다.
    @Test
    fun hubDuelCardAndSoloTileLockWithTheReason() = runDesktopComposeUiTest(420, 3200) {
        val rig = rig()
        var dark by mutableStateOf(false)
        setContent { BoardTestTheme(dark = dark) { GamesHubScreen(rig.games, GamesHubBoardFactsSnapshot(), MiniGameArt.empty, { SwiftDate(1_900_000_000.0) }, {}, {}, {}) } }
        rig.scope.launch { rig.hillDuel!!.refreshDoor(force = true) }
        settle(rig)
        // ★ 기준선: 막힘 없음(스위치 꺼짐과 같은 값) — 판 13 그대로.
        onNodeWithTag(GamesHubTags.HILL_DUEL).performScrollTo()
        assertTrue(clickable(GamesHubTags.HILL_DUEL))
        assertFalse(GameBlockText.lockedBadge in texts(GamesHubTags.HILL_DUEL))
        assertTrue(clickable(GamesHubTags.tile(MiniGameKind.hill)))

        rig.gameBlocks = blocks("hill")
        settle(rig)
        val card = texts(GamesHubTags.HILL_DUEL)
        assertTrue(GameBlockText.lockedBadge in card && REASON in card, "1:1 언덕 카드: 잠김 + 까닭 — $card")
        assertFalse(clickable(GamesHubTags.HILL_DUEL), "1:1 언덕 카드는 눌리지 않는다")
        val tile = texts(GamesHubTags.tile(MiniGameKind.hill))
        assertTrue(REASON in tile, "언덕 타일: 까닭 — $tile")
        assertFalse(clickable(GamesHubTags.tile(MiniGameKind.hill)))
        assertTrue(clickable(GamesHubTags.CHESS), "막지 않은 게임은 그대로")

        for (mode in listOf(true, false)) {
            dark = mode
            settle(rig)
            onNodeWithTag(GamesHubTags.HILL_DUEL).performScrollTo()
            val a = onNodeWithTag(GamesHubTags.HILL_DUEL).captureToImage().toAwtImage()
            onNodeWithTag(GamesHubTags.tile(MiniGameKind.hill)).performScrollTo()
            val b = onNodeWithTag(GamesHubTags.tile(MiniGameKind.hill)).captureToImage().toAwtImage()
            val gap = 16
            val img = BufferedImage(maxOf(a.width, b.width) + gap * 2, a.height + b.height + gap * 3, BufferedImage.TYPE_INT_ARGB)
            val g = img.createGraphics()
            g.color = if (mode) Color(0x11, 0x12, 0x1a) else Color(0xf2, 0xf2, 0xf7)
            g.fillRect(0, 0, img.width, img.height)
            g.drawImage(a, gap, gap, null)
            g.drawImage(b, gap, a.height + gap * 2, null)
            g.dispose()
            ImageIO.write(img, "png", File(out(), "hub-hill-locked-${if (mode) "dark" else "light"}.png"))
        }
        rig.close()
    }

    // 없으면: 그룹이 언덕을 막은 사람에게 [신청]이 켜지거나 맨 앞에 서고 · 내가 막혔는데 받은 신청 카드에 [수락]이 남아 서버 거절만 받는다.
    @Test
    fun lobbyDimsBlockedPeopleAndInviteCardOffersOnlyDecline() = runDesktopComposeUiTest(360, 1500) {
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
        // ★ 기준선: 내가 막히지 않았으면 받은 신청 카드는 그대로([수락] · [거절]).
        onNodeWithTag(HillDuelTags.accept(INVITE)).assertExists()
        onNodeWithTag(HillDuelTags.inviteBlocked(INVITE)).assertDoesNotExist()

        rig.gameBlocks = blocks("hill")
        settle(rig)
        onNodeWithTag(HillDuelTags.accept(INVITE)).assertDoesNotExist()
        onNodeWithTag(HillDuelTags.decline(INVITE)).assertIsEnabled()
        onNodeWithTag(HillDuelTags.inviteBlocked(INVITE)).assertExists()
        onNodeWithText(REASON, useUnmergedTree = true).assertExists()

        for (mode in listOf(true, false)) {
            dark = mode
            settle(rig)
            ImageIO.write(onRoot().captureToImage().toAwtImage(), "png", File(out(), "lobby-hill-blocked-${if (mode) "dark" else "light"}.png"))
        }
        rig.close()
    }

    // 없으면: 고른 그룹이 언덕을 막았는데 미니게임 순위 메뉴에 언덕이 남아 빈 순위(서버 안전판)만 본다.
    @Test
    fun rankingsMenuDropsHillWhenTheChosenGroupBlocksIt() {
        assertTrue(MiniGameKind.hill in RankingsScreenRules.miniGameKinds(isPhone = true, hidden = emptySet()), "기준선: 폰 메뉴에 언덕이 있다")
        val menu = RankingsScreenRules.miniGameKinds(isPhone = true, hidden = setOf(MiniGameKind.hill))
        assertFalse(MiniGameKind.hill in menu)
        assertEquals(MiniGameKind.phoneCases.size - 1, menu.size, "언덕만 빠진다")
        assertEquals(menu.first(), RankingsScreenRules.miniGameKindFallback(MiniGameKind.hill, menu), "보던 언덕이 빠지면 메뉴 첫 게임으로")
    }
}
