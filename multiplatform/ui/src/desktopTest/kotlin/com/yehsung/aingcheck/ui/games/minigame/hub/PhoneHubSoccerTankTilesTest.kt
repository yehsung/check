// 원본 없음 — 새 디자인 게임 고르기(PhoneGamesHub)의 박치기 축구 · 탱크 칸(판 14 로 옮기며 이음 — android-v14-design-order.md §7).
//
//  ① 칸은 폰 조립이 재료(GamesHubBumpSoccer · GamesHubTank)를 넣을 때만 선다(데스크톱 · Windows 는 넣지 않는다). 기준선: 넣으면 선다.
//  ② 자리 · 입구: 탱크 = '혼자' 무리 · GamesDestination.Tank, 박치기 축구 = '1:1' 무리 · GamesDestination.BumpSoccer.
//  ③ 그룹 잠금: 재료의 까닭이 있으면 잠김 딱지 · 흐림 · 안 열림 · 거절 글 = 까닭. 까닭이 없으면 열린다(기준선).
//  ④ 다른 판이 흘러도 막지 않는다(옛 카드와 같은 규칙 — 다른 판 막힘 글이 없다).
//  ⑤ 1:1 서버 문이 닫혀 있으면(스토어 없음) 받은 신청 · 대국 중을 세지 않는다.
//  ⑥ 무리 격자 화면에도 같은 칸이 선다(재료를 넘긴다).
package com.yehsung.aingcheck.ui.games.minigame.hub

import androidx.compose.foundation.layout.size
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.runDesktopComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.groupgames.GameBlockText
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
    private val lock = GameBlockText.reason(listOf("콩이네"))
    private val facts = GamesHubBoardFactsSnapshot()
    private fun store(): GamesStore = GamesStore(UiGamesHarness(TestScope(), AppConfig()) { null }.context)
    private fun List<PhoneHubTile>.tile(id: String): PhoneHubTile? = firstOrNull { it.entry.id == id }

    @Test
    fun tilesStandOnlyWhenThePhoneWiresThem() {
        val store = store()
        val bare = phoneHubTiles(store, facts)
        assertNull(bare.tile("bump_soccer"), "재료 없는 조립에 박치기 축구 칸이 섰다")
        assertNull(bare.tile("tank"), "재료 없는 조립에 탱크 칸이 섰다")
        val wired = phoneHubTiles(store, facts, GamesHubBumpSoccer(), GamesHubTank())
        val soccer = assertNotNull(wired.tile("bump_soccer"), "폰 조립에 박치기 축구 칸이 없다")
        val tank = assertNotNull(wired.tile("tank"), "폰 조립에 탱크 칸이 없다")
        assertEquals(bare.size + 2, wired.size, "두 칸 말고 다른 칸이 바뀌었다")
        assertEquals(GamesDestination.BumpSoccer, soccer.destination)
        assertEquals(GamesHubGroup.duel, soccer.entry.group)
        assertEquals(GamesDestination.Tank, tank.destination)
        assertEquals(GamesHubGroup.solo, tank.entry.group)
    }

    @Test
    fun groupLockShutsTheTileAndSaysWhy() {
        val store = store()
        var locked = false
        val soccer = GamesHubBumpSoccer(lockReason = { if (locked) lock else null })
        val tank = GamesHubTank(lockReason = { if (locked) lock else null })
        for (id in listOf("bump_soccer", "tank")) {
            locked = false
            val open = assertNotNull(phoneHubTiles(store, facts, soccer, tank).tile(id))
            assertTrue(open.state.opens, "$id: 까닭 없는 칸이 안 열린다")
            assertNull(open.refusal, "$id: 열린 칸에 거절 글")
            locked = true
            val shut = assertNotNull(phoneHubTiles(store, facts, soccer, tank).tile(id))
            assertEquals(GamesHubBadge.Locked, shut.state.badge, "$id: 잠김 딱지가 없다")
            assertTrue(shut.state.dimmed, "$id: 잠긴 칸이 흐리지 않다")
            assertFalse(shut.state.opens, "$id: 잠긴 칸이 열린다")
            assertEquals(lock, shut.refusal, "$id: 거절 글이 잠금 까닭이 아니다")
        }
    }

    /** 〔B15〕 오늘(서울 날 수)을 주면 since 부터 14일 안인 칸에 '새 게임' · 15일째 없음 · 옛 게임은 늘 없음 · 오늘을 안 주면 따지지 않음. */
    @Test
    fun newGameBadgeFollowsTodayAndSince() {
        val store = store()
        val start = GamesHubCatalog.dayNumber(GamesHubCatalog.entry("tank")!!.since!!)!!
        val inWindow = phoneHubTiles(store, facts, GamesHubBumpSoccer(), GamesHubTank(), today = start + 13)
        assertEquals(GamesHubBadge.NewGame, assertNotNull(inWindow.tile("tank")).state.badge, "14일째 탱크에 '새 게임'이 없다")
        assertEquals(GamesHubBadge.NewGame, assertNotNull(inWindow.tile("bump_soccer")).state.badge, "14일째 박치기 축구에 '새 게임'이 없다")
        assertNull(assertNotNull(inWindow.tile("timing_bar")).state.badge, "옛 게임에 딱지")
        val solo = GamesHubTileState.ordered(inWindow.filter { it.entry.group == GamesHubGroup.solo }) { it.state }
        val head = solo.takeWhile { it.state.badge == GamesHubBadge.NewGame }.map { it.entry.id }
        assertTrue("tank" in head && solo.drop(head.size).none { it.state.badge == GamesHubBadge.NewGame }, "새 게임 칸이 무리 앞으로 오지 않았다: ${solo.map { it.entry.id }}")
        val after = phoneHubTiles(store, facts, GamesHubBumpSoccer(), GamesHubTank(), today = start + 14)
        assertNull(assertNotNull(after.tile("tank")).state.badge, "15일째에도 '새 게임'")
        assertNull(assertNotNull(phoneHubTiles(store, facts, GamesHubBumpSoccer(), GamesHubTank()).tile("tank")).state.badge, "오늘을 안 줬는데 '새 게임'")
    }

    @Test
    fun otherGamesDoNotBlockAndClosedDuelDoorCountsNothing() {
        val wired = phoneHubTiles(store(), facts, GamesHubBumpSoccer(), GamesHubTank())
        for (id in listOf("bump_soccer", "tank")) {
            val t = assertNotNull(wired.tile(id))
            assertFalse(t.facts.busyElsewhere, "$id: 다른 판 막힘을 본다(옛 카드는 막지 않았다)")
            assertNull(t.busyNotice, "$id: 다른 판 막힘 글")
        }
        val soccer = assertNotNull(wired.tile("bump_soccer"))
        assertEquals(0, soccer.facts.incoming, "1:1 문이 닫혔는데 받은 신청을 셌다")
        assertFalse(soccer.facts.mine, "1:1 문이 닫혔는데 대국 중")
    }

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
        assertEquals(1, onAllNodesWithTag(PhoneGamesHubTags.tile("tank"), useUnmergedTree = true).fetchSemanticsNodes().size, "무리 격자에 탱크 칸이 없다")
        group = GamesHubGroup.duel
        waitForIdle()
        assertEquals(1, onAllNodesWithTag(PhoneGamesHubTags.tile("bump_soccer"), useUnmergedTree = true).fetchSemanticsNodes().size, "1:1 격자에 박치기 축구 칸이 없다")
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
        assertNull(tiles.tile("yut"), "윷놀이 칸이 섰다")
        assertNull(tiles.tile("tug"), "줄다리기 칸이 섰다")
        assertNotNull(tiles.tile("tank"))
        assertNotNull(tiles.tile("bump_soccer"))
    }
}
