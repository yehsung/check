// 근거: 모바일 디자인 점검 G14(.claude/mobile-design-1207/handoff/G14-android-gomoku-invite-count.md) · 아이폰 짝 ios-1024 GamesTab.swift:192-193
// "★ badgeCount 가 아니다 — 탭 배지에는 큐브 초대도 들어가고, 이 카드는 오목 신청만 말한다."
// 게임 탭 오목 카드의 '받은 신청 N건'은 오목 신청만 센다 — 다른 게임(아잉 뒤집기) 신청은 그 게임 카드 · 탭 배지 몫이다.
package com.yehsung.aingcheck.ui.games.gomoku

import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.DesktopComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.runDesktopComposeUiTest
import com.yehsung.aingcheck.core.stores.games.GamesText
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.games.GomokuInboxResponse
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.ui.games.minigame.MiniGameArt
import com.yehsung.aingcheck.ui.games.minigame.hub.GamesHubBoardFactsSnapshot
import com.yehsung.aingcheck.ui.games.minigame.hub.GamesHubScreen
import com.yehsung.aingcheck.ui.games.minigame.hub.GamesHubTags
import com.yehsung.aingcheck.ui.games.reversi.ReversiHand
import kotlinx.coroutines.runBlocking
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

@OptIn(ExperimentalTestApi::class)
class GamesHubGomokuCountTest {
    private val now = 1_789_547_568_000L

    private fun inbox(invites: Int): String {
        val rows = (1..invites).joinToString(",") { i ->
            """{"stake":5,"match_id":"aaaaaaaa-0000-4000-8000-00000000010$i","challenger":{"user_id":"bbbbbbbb-0000-4000-8000-00000000010$i",""" +
                """"character":"aing","avatar_url":null,"display_name":"도전자$i"},"invite_expires_ms":${now + 50_000}}"""
        }
        return """{"status":"ok","incoming":[$rows],"outgoing":null,"ruby_balance":100,"last_finished":null,"server_now_ms":$now,"active_match_id":null}"""
    }

    /** 오목 카드가 품은 글자(합쳐진 카드 — 칩 · 한 줄). */
    private fun DesktopComposeUiTest.gomokuCardTexts(): List<String> =
        onNodeWithTag(GamesHubTags.GOMOKU).fetchSemanticsNode().config.getOrNull(SemanticsProperties.Text).orEmpty().map { it.text }

    private fun rig(gomokuInvites: Int): BoardGameRig {
        val rig = BoardGameRig(withReversi = true) {
            respondWith("gomoku_inbox") { _, _ -> inbox(gomokuInvites) }
            respondWith("reversi_lobby") { _, _ -> ReversiHand.lobbyJson() }
            respondWith("reversi_ranking") { _, _ -> ReversiHand.rankingJson() }
        }
        requireNotNull(rig.reversi).applyLobby(ReversiHand.lobby(ReversiHand.lobbyJson()))
        runBlocking { rig.gomoku.applyInbox(SwiftJson.decode(GomokuInboxResponse.serializer(), inbox(gomokuInvites))) }
        rig.settle()
        return rig
    }

    // 없으면: 아잉 뒤집기 신청만 와도 오목 카드가 '받은 신청 2건'이라 말하고, 눌러 들어간 오목 로비엔 신청이 없다.
    @Test
    fun otherGamesInvitesDoNotShowOnTheGomokuCard() = runDesktopComposeUiTest(420, 2600) {
        val rig = rig(gomokuInvites = 0)
        setContent { BoardTestTheme { GamesHubScreen(rig.games, GamesHubBoardFactsSnapshot(), MiniGameArt.empty, { SwiftDate(1_900_000_000.0) }, {}, {}, {}) } }
        waitForIdle()
        assertEquals(2, rig.games.badgeCount, "기준선: 탭 배지는 뒤집기 신청 둘을 센다")
        assertEquals(0, rig.games.gomokuIncomingCount)
        val texts = gomokuCardTexts()
        assertFalse(texts.any { it.startsWith("받은 신청") }, "오목 카드에 받은 신청 칩 · 줄이 없다: $texts")
        rig.close()
    }

    // 없으면: 오목 신청 하나 + 뒤집기 신청 둘이면 오목 카드가 '받은 신청 3건'이라 말한다.
    @Test
    fun gomokuCardCountsOnlyGomokuInvites() = runDesktopComposeUiTest(420, 2600) {
        val rig = rig(gomokuInvites = 1)
        setContent { BoardTestTheme { GamesHubScreen(rig.games, GamesHubBoardFactsSnapshot(), MiniGameArt.empty, { SwiftDate(1_900_000_000.0) }, {}, {}, {}) } }
        waitForIdle()
        assertEquals(3, rig.games.badgeCount, "기준선: 탭 배지는 셋")
        val texts = gomokuCardTexts()
        assertTrue(GamesText.incomingChip(1) in texts, "오목 카드는 오목 신청 하나만: $texts")
        assertFalse(GamesText.incomingChip(3) in texts)
        rig.close()
    }
}
