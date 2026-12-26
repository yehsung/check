// 원본 없음 — 새 디자인 게임 고르기(PhoneGamesHub)의 박치기 축구 · 탱크 칸(판 14 로 옮기며 이음 — android-v14-design-order.md §7).
//
//  ① 칸은 폰 조립이 재료(GamesHubBumpSoccer · GamesHubTank)를 넣을 때만 선다(데스크톱 · Windows 는 넣지 않는다). 기준선: 넣으면 선다.
//  ② 자리 · 입구: 탱크 = '혼자' 무리 · GamesDestination.Tank, 박치기 축구 = '1:1' 무리 · GamesDestination.BumpSoccer.
//  ③ 그룹 잠금: 재료의 까닭이 있으면 잠김 딱지 · 흐림 · 안 열림 · 거절 글 = 까닭. 까닭이 없으면 열린다(기준선).
//  ④ 다른 판이 흘러도 막지 않는다(옛 카드와 같은 규칙 — 다른 판 막힘 글이 없다).
//  ⑤ 1:1 서버 문이 닫혀 있으면(스토어 없음) 받은 신청 · 대국 중을 세지 않는다.
//  ⑥ 무리 격자 화면에도 같은 칸이 선다(재료를 넘긴다).
// 〔12-12 새 게임 셋 내림 · 대표 #d_gyqkKyZxfxXW〕 두 칸은 내린 동안(GamesTakedown) 화면에 서지 않는다 — ①~⑤ 는 칸 규칙을 계속 재려고
// 거르개를 비운 목록(`hidden = open`)으로 돈다(다시 열 때 그대로 돌아와야 한다). 화면 · 기본 목록이 거르는지는 아래 내림 시험이 잰다.
package com.yehsung.aingcheck.ui.games.minigame.hub

import com.yehsung.aingcheck.core.foundation.ship.likeTheShippedApp
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.runDesktopComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.groupgames.GamesTakedown
import com.yehsung.aingcheck.core.session.app.AppConfig
import com.yehsung.aingcheck.core.stores.games.GamesDestination
import com.yehsung.aingcheck.core.stores.games.GamesStore
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.ui.games.minigame.UiGamesHarness
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.test.TestScope
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

class PhoneHubSoccerTankTilesTest {
    private val facts = GamesHubBoardFactsSnapshot()
    private fun store(): GamesStore = GamesStore(UiGamesHarness(TestScope(), AppConfig()) { null }.context)
    private fun List<PhoneHubTile>.tile(id: String): PhoneHubTile? = firstOrNull { it.entry.id == id }

    /** 내린 게임 거르개를 비운 목록 — 칸 규칙만 잰다(화면은 늘 GamesTakedown.hidden). */
    private val open = emptySet<String>()

    @Test
    fun tilesStandOnlyWhenThePhoneWiresThem() {
        val store = store()
        val bare = phoneHubTiles(store, facts, hidden = open, hiddenSolo = emptySet())
        assertNull(bare.tile("bump_soccer"), "재료 없는 조립에 박치기 축구 칸이 섰다")
        assertNull(bare.tile("tank"), "재료 없는 조립에 탱크 칸이 섰다")
        val wired = phoneHubTiles(store, facts, GamesHubBumpSoccer(), GamesHubTank(), hidden = open, hiddenSolo = emptySet())
        val soccer = assertNotNull(wired.tile("bump_soccer"), "폰 조립에 박치기 축구 칸이 없다")
        val tank = assertNotNull(wired.tile("tank"), "폰 조립에 탱크 칸이 없다")
        assertEquals(bare.size + 2, wired.size, "두 칸 말고 다른 칸이 바뀌었다")
        assertEquals(GamesDestination.BumpSoccer, soccer.destination)
        assertEquals(GamesHubGroup.duel, soccer.entry.group)
        assertEquals(GamesDestination.Tank, tank.destination)
        assertEquals(GamesHubGroup.solo, tank.entry.group)
    }

    // 〔판 14 · GGL v2〕 없으면(v1 이 남으면): 그룹이 고른 박치기 축구 · 탱크 칸이 잠겨 연습(컴퓨터 상대) · 혼자 판을 못 연다.
    @Test
    fun soccerAndTankTilesAreNeverGroupLocked() {
        val store = store()
        for (id in listOf("bump_soccer", "tank")) {
            val tile = assertNotNull(phoneHubTiles(store, facts, GamesHubBumpSoccer(), GamesHubTank(), hidden = open, hiddenSolo = emptySet()).tile(id))
            assertTrue(tile.state.opens, "$id: 칸이 안 열린다")
            assertFalse(tile.state.dimmed, "$id: 칸이 흐리다")
            assertNull(tile.refusal, "$id: 열린 칸에 거절 글")
        }
    }

    /** 〔B15〕 오늘(서울 날 수)을 주면 since 부터 14일 안인 칸에 '새 게임' · 15일째 없음 · 옛 게임은 늘 없음 · 오늘을 안 주면 따지지 않음. */
    @Test
    fun newGameBadgeFollowsTodayAndSince() {
        val store = store()
        val start = GamesHubCatalog.dayNumber(GamesHubCatalog.entry("tank")!!.since!!)!!
        val inWindow = phoneHubTiles(store, facts, GamesHubBumpSoccer(), GamesHubTank(), today = start + 13, hidden = open, hiddenSolo = emptySet())
        assertEquals(GamesHubBadge.NewGame, assertNotNull(inWindow.tile("tank")).state.badge, "14일째 탱크에 '새 게임'이 없다")
        assertEquals(GamesHubBadge.NewGame, assertNotNull(inWindow.tile("bump_soccer")).state.badge, "14일째 박치기 축구에 '새 게임'이 없다")
        assertNull(assertNotNull(inWindow.tile("timing_bar")).state.badge, "옛 게임에 딱지")
        val solo = GamesHubTileState.ordered(inWindow.filter { it.entry.group == GamesHubGroup.solo }) { it.state }
        val head = solo.takeWhile { it.state.badge == GamesHubBadge.NewGame }.map { it.entry.id }
        assertTrue("tank" in head && solo.drop(head.size).none { it.state.badge == GamesHubBadge.NewGame }, "새 게임 칸이 무리 앞으로 오지 않았다: ${solo.map { it.entry.id }}")
        val after = phoneHubTiles(store, facts, GamesHubBumpSoccer(), GamesHubTank(), today = start + 14, hidden = open, hiddenSolo = emptySet())
        assertNull(assertNotNull(after.tile("tank")).state.badge, "15일째에도 '새 게임'")
        assertNull(assertNotNull(phoneHubTiles(store, facts, GamesHubBumpSoccer(), GamesHubTank(), hidden = open, hiddenSolo = emptySet()).tile("tank")).state.badge, "오늘을 안 줬는데 '새 게임'")
    }

    @Test
    fun otherGamesDoNotBlockAndClosedDuelDoorCountsNothing() {
        val wired = phoneHubTiles(store(), facts, GamesHubBumpSoccer(), GamesHubTank(), hidden = open, hiddenSolo = emptySet())
        for (id in listOf("bump_soccer", "tank")) {
            val t = assertNotNull(wired.tile(id))
            assertFalse(t.facts.busyElsewhere, "$id: 다른 판 막힘을 본다(옛 카드는 막지 않았다)")
            assertNull(t.busyNotice, "$id: 다른 판 막힘 글")
        }
        val soccer = assertNotNull(wired.tile("bump_soccer"))
        assertEquals(0, soccer.facts.incoming, "1:1 문이 닫혔는데 받은 신청을 셌다")
        assertFalse(soccer.facts.mine, "1:1 문이 닫혔는데 대국 중")
    }

    /** 화면(무리 격자)은 늘 GamesTakedown 을 따른다 — 내린 동안은 재료를 넣어도 칸이 없고(아래 내림 시험), 다시 열면 선다. */
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun groupGridShowsTheWiredTiles() = runDesktopComposeUiTest(390, 1_400) {
        val store = store()
        var group by mutableStateOf(GamesHubGroup.solo)
        setContent {
            AingTheme(dark = false) {
                PhoneGamesHubGroupScreen(
                    store, facts, group, { SwiftDate(1_789_621_500.0) }, {}, {}, Modifier.size(390.dp, 1_400.dp),
                    bumpSoccer = GamesHubBumpSoccer(), tank = GamesHubTank(),
                )
            }
        }
        waitForIdle()
        // 칸 꼬리표(games.hub.tile.<id>)가 의미 나무에 남아야 시험 · 기기 시험이 칸을 찾는다(꼬리표가 의미 지우기 뒤에 있으면 0).
        val tankCount = if (GamesTakedown.hidesSolo("tank")) 0 else 1
        val soccerCount = if (GamesTakedown.hides("bump_soccer")) 0 else 1
        assertEquals(tankCount, onAllNodesWithTag(PhoneGamesHubTags.tile("tank"), useUnmergedTree = true).fetchSemanticsNodes().size, "무리 격자 탱크 칸 수")
        group = GamesHubGroup.duel
        waitForIdle()
        assertEquals(soccerCount, onAllNodesWithTag(PhoneGamesHubTags.tile("bump_soccer"), useUnmergedTree = true).fetchSemanticsNodes().size, "1:1 격자 박치기 축구 칸 수")
    }

    /** 〔12-11 내림〕 윷놀이 · 줄다리기 칸은 스토어가 있어도 서지 않는다(GamesTakedown) — '새 게임' 딱지 날에도. 다른 칸은 그대로. */
    @Test
    fun yutAndTugTilesNeverStand() {
        // 두 스토어가 있는 조립(옛 길이면 칸이 선다 — 기준선: store.yut · store.tug 가 있다).
        val h = UiGamesHarness(TestScope(), AppConfig()) { null }
        val scope = TestScope()
        val clock = { SwiftDate(1_797_000_000.0) }
        val ctx = object : com.yehsung.aingcheck.core.stores.games.GamesContext by h.context {
            override val yut = com.yehsung.aingcheck.core.stores.yut.YutStore(null, scope, clock)
            override val tug = com.yehsung.aingcheck.core.stores.tug.TugStore(null, scope, clock)
        }
        val store = GamesStore(ctx)
        assertNotNull(store.yut, "시험 조립: 윷놀이 스토어가 있어야 한다")
        assertNotNull(store.tug, "시험 조립: 줄다리기 스토어가 있어야 한다")
        val tiles = phoneHubTiles(store, facts, GamesHubBumpSoccer(), GamesHubTank(), today = GamesHubCatalog.seoulDay(1_797_000_000.0))
        // 〔12-18 다시 엶 · #d_uplcKyndgOiX〕 판 16 부터 두 칸이 선다(서버 스위치가 끄면 빠진다 — 칸 거르개는 같은 자리).
        assertNotNull(tiles.tile("yut"), "윷놀이 칸이 안 섰다")
        assertNotNull(tiles.tile("tug"), "줄다리기 칸이 안 섰다")
        // 기준선: 거르개를 비워도 같다.
        val unfiltered = phoneHubTiles(store, facts, GamesHubBumpSoccer(), GamesHubTank(), today = GamesHubCatalog.seoulDay(1_797_000_000.0), hidden = open, hiddenSolo = emptySet())
        assertNotNull(unfiltered.tile("yut"))
        assertNotNull(unfiltered.tile("tug"))
    }

    /**
     * 〔12-12 새 게임 셋 내림 · 대표 #d_gyqkKyZxfxXW〕 언덕 드라이브(혼자 · 1:1) · 박치기 축구 · 아잉 탱크 칸은 재료 · 스토어 · 문이 다 있어도 서지 않는다 —
     * '새 게임' 딱지 날(since 12-11)에도 · 무리 머리 개수 · 진행 중 띠에서도. 나머지 칸 차례는 그대로.
     * 없으면(거르개가 셋을 모르면): 탱크 · 축구 재료를 넣은 이 조립에서 칸이 서고 '새 게임'이 무리 앞에 붙는다.
     */
    @Test
    fun theNewThreeNeverStandEvenOnTheirNewGameDays() {
        val day = GamesHubCatalog.dayNumber(GamesHubCatalog.entry("hill")!!.since!!)!! + 3
        // 폰 조립에 가까운 스토어(뒤집기 · 길건너 · 알까기 · 큐브 · 마작까지) — 허브 목록만 넓혀 칸 거르개 하나를 잰다.
        val store = phoneLikeHubStore { SwiftDate((day * 86_400.0)) }.also { it.miniGames.visibleKinds = com.yehsung.aingcheck.core.stores.minigame.MiniGameExposure.visible }
        assertTrue(MiniGameKindHill in store.miniGames.visibleKinds, "시험 조립: 허브 목록에 언덕이 있어야(거르개 하나만 잰다)")
        val tiles = phoneHubTiles(store, facts, GamesHubBumpSoccer(), GamesHubTank(), today = day)
        // 〔판 18 다시 엶 · #d_I46mw2DgbD4Q〕 언덕은 다시 선다(혼자 칸 · '새 게임' 날이면 딱지). 남은 내림은 축구 · 혼자 탱크.
        for (id in listOf("bump_soccer", "tank", "yut", "tug")) assertNull(tiles.tile(id), "$id 칸이 섰다")
        assertEquals(GamesHubBadge.NewGame, assertNotNull(tiles.tile("hill"), "다시 연 언덕 칸이 안 섰다").state.badge, "언덕 '새 게임'")
        assertTrue(tiles.filter { it.state.badge == GamesHubBadge.NewGame }.all { it.entry.id.startsWith("hill") }, "내린 게임 '새 게임' 딱지: ${tiles.filter { it.state.badge == GamesHubBadge.NewGame }.map { it.entry.id }}")
        assertEquals(listOf("timing_bar", "flappy", "tetris", "crossy", "hill"), tiles.filter { it.entry.group == GamesHubGroup.solo }.map { it.entry.id }, "혼자 무리(머리 개수 5)")
        assertEquals(listOf("rummy", "mahjong"), tiles.filter { it.entry.group == GamesHubGroup.multi }.map { it.entry.id })
        assertEquals(listOf("gomoku", "chess", "tetris.duel", "crossy.duel", "alkkagi", "reversi"), tiles.filter { it.entry.group == GamesHubGroup.duel }.map { it.entry.id }, "1:1 무리(머리 개수 6)")
        // 기준선: 거르개를 비우면 같은 날 셋이 서고 '새 게임'이 붙는다.
        val unfiltered = phoneHubTiles(store, facts, GamesHubBumpSoccer(), GamesHubTank(), today = day, hidden = open, hiddenSolo = emptySet())
        for (id in listOf("hill", "bump_soccer", "tank")) {
            assertEquals(GamesHubBadge.NewGame, assertNotNull(unfiltered.tile(id), "기준선 $id").state.badge, "기준선 $id '새 게임'")
        }
    }

    /** 〔12-12 내림〕 게임 고르기가 떠도 탱크 오늘 순위를 받지 않는다(내린 동안) — 칸이 없는데 순위표를 받으러 가지 않는다. */
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun hubSkipsTheTankBoardWhileTankIsDown() = runDesktopComposeUiTest(390, 900) {
        var calls = 0
        val store = store()
        setContent {
            AingTheme(dark = false) {
                PhoneGamesHub(
                    store, facts, { SwiftDate(1_789_621_500.0) }, {}, {}, {}, Modifier.size(390.dp, 900.dp),
                    bumpSoccer = GamesHubBumpSoccer(), tank = GamesHubTank(refresh = { calls += 1 }),
                )
            }
        }
        waitForIdle()
        assertEquals(if (GamesTakedown.hidesSolo("tank")) 0 else 1, calls, "탱크 오늘 순위 받기 횟수")
        assertEquals(0, onAllNodesWithTag(PhoneGamesHubTags.tile("tank"), useUnmergedTree = true).fetchSemanticsNodes().size, "게임 고르기에 tank 칸")
        // 〔판 18〕 언덕은 다시 선다 — 혼자 무리 다섯.
        onAllNodesWithTag(PhoneGamesHubTags.group(GamesHubGroup.solo), useUnmergedTree = true).fetchSemanticsNodes().single().let { head ->
            assertEquals(listOf(GamesHubText.groupSpoken(GamesHubGroup.solo, 5)), head.config[androidx.compose.ui.semantics.SemanticsProperties.ContentDescription], "혼자 무리 머리 개수")
        }
    }

    // 없으면: 내는 앱에서 재료가 없는데도 두 칸을 찾다 꺼지거나 · 거르개를 비우면(서버 스위치만 켜지면) 화면 없는 칸이 선다.
    @Test
    fun theShippedAppHasNeitherTile() {
        assertEquals(1, GamesHubCatalog.entries.count { it.id == "bump_soccer" }, "기준선: 개발판 목록엔 있다")
        val store = store()
        likeTheShippedApp {
            val made = GamesHubCatalog.makeEntries()
            assertEquals(GamesHubCatalog.entries.map { it.id } - "bump_soccer", made.map { it.id }, "축구 한 줄 말고 다른 칸이 바뀌었다")
            val tiles = phoneHubTiles(store, facts, GamesHubBumpSoccer(), GamesHubTank(), hidden = open, hiddenSolo = emptySet())
            assertNull(tiles.tile("bump_soccer"))
            assertNull(tiles.tile("tank"))
            assertNotNull(tiles.tile("gomoku"), "다른 칸까지 사라졌다")
        }
    }

    private companion object {
        val MiniGameKindHill = com.yehsung.aingcheck.core.rules.minigame.MiniGameKind.hill
    }
}
