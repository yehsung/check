// 원본: Tests/CheckMobileKitTests/GamesHubCatalogTests.swift(같은 커밋 — 같은 표)
//
// 게임 고르기 목록 한 벌(GAMES-HUB §1-2 · §2 · §3-1 · §4). 아이폰 `GamesHubCatalogTests` 와 같은 표를 잰다.
// 안드로이드만: 막힘 키가 core `GameBlockKeys` 에 있고, 전체 이름이 각 게임이 이미 쓰는 제목 글과 같다(새 글자를 지어내지 않는다).
package com.yehsung.aingcheck.ui.games.minigame.hub

import com.yehsung.aingcheck.core.rules.groupgames.GameBlockKeys
import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.stores.alkkagi.AlkkagiNoticeText
import com.yehsung.aingcheck.core.stores.chess.ChessPhoneText
import com.yehsung.aingcheck.core.stores.crossy.CrossyDuelNoticeText
import com.yehsung.aingcheck.core.stores.games.GomokuPhoneText
import com.yehsung.aingcheck.core.stores.hillduel.HillDuelNoticeText
import com.yehsung.aingcheck.core.stores.mahjong.MahjongNoticeText
import com.yehsung.aingcheck.core.stores.reversi.ReversiPhoneText
import com.yehsung.aingcheck.core.stores.rummy.RummyPhoneText
import com.yehsung.aingcheck.core.stores.tetris.TetrisPhoneText
import com.yehsung.aingcheck.core.stores.tug.TugNoticeText
import com.yehsung.aingcheck.core.stores.yut.YutNoticeText
import kotlin.test.Test
import kotlin.test.assertFalse
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

class GamesHubCatalogRulesTest {
    @Test
    fun nineteenTilesFifteenGamesGroupsInScreenOrder() {
        // 〔12-18〕 아잉 탱크 1:1 `tank.duel` 을 더했다(그림은 혼자 탱크와 같은 'tank' — 서로 다른 게임 수는 15 그대로).
        val all = GamesHubCatalog.entries
        assertEquals(19, all.size)
        assertEquals(19, all.map { it.id }.toSet().size)
        assertEquals(15, all.map { it.artKey }.toSet().size)
        assertEquals(listOf(6, 11, 2), GamesHubGroup.entries.map { GamesHubCatalog.entries(it).size })
        assertEquals(all.map { it.group }, all.map { it.group }.sortedBy { it.ordinal }, "무리 차례 혼자 → 1:1 → 여럿이")
        assertEquals(listOf("gomoku", "chess", "tetris.duel", "crossy.duel", "alkkagi", "reversi"), GamesHubCatalog.entries(GamesHubGroup.duel).take(6).map { it.id })
    }

    @Test
    fun tileNamesHaveNoDuelPrefixAndAtMostSevenSyllables() {
        val soloArt = GamesHubCatalog.entries(GamesHubGroup.solo).map { it.artKey }.toSet()
        for (e in GamesHubCatalog.entries) {
            assertTrue("1:1" !in e.tileName, e.id)
            assertTrue(e.tileName.replace(" ", "").length <= 7, "${e.id} ${e.tileName}")
            assertEquals(e.group == GamesHubGroup.duel && e.artKey in soloArt, e.variantBadge, e.id)
        }
        assertEquals("아잉 마작", GamesHubCatalog.entry("mahjong")?.tileName)
    }

    @Test
    fun blockKeysAreServerKeysAndFullNamesAreTheGamesOwnTitles() {
        // 〔GGL v2〕 그룹이 막을 수 있는 키는 함께 하는 판이 있는 열둘 — 혼자뿐인 칸(타이밍 바 · 플래피 · 탱크)의 키는 서버 목록 밖(모르는 키로 무시).
        val keys = GameBlockKeys.ordered.map { it.first }.toSet()
        val soloOnly = setOf("timing_bar", "flappy", "tank")
        for (e in GamesHubCatalog.entries) assertTrue(e.blockKey in keys || e.blockKey in soloOnly, "${e.id} 막힘 키 ${e.blockKey}")
        for (e in GamesHubCatalog.entries.filter { it.group != GamesHubGroup.solo }) assertTrue(e.blockKey in keys, "함께 하는 칸 ${e.id} 의 키 ${e.blockKey} 가 그룹 막힘 목록 밖")
        val titles = mapOf(
            "timing_bar" to MiniGameKind.timingBar.title, "flappy" to MiniGameKind.flappy.title, "tetris" to MiniGameKind.tetris.title,
            "crossy" to MiniGameKind.crossy.title, "hill" to MiniGameKind.hill.title,
            "gomoku" to GomokuPhoneText.title, "chess" to ChessPhoneText.title, "tetris.duel" to TetrisPhoneText.title,
            "crossy.duel" to CrossyDuelNoticeText.gameName, "alkkagi" to AlkkagiNoticeText.gameName, "reversi" to ReversiPhoneText.title,
            "yut" to YutNoticeText.title, "tug" to TugNoticeText.title, "hill.duel" to HillDuelNoticeText.title,
            "rummy" to RummyPhoneText.title, "mahjong" to MahjongNoticeText.gameName,
        )
        for ((id, title) in titles) assertEquals(title, GamesHubCatalog.entry(id)?.fullName, id)
    }

    @Test
    fun tileWidthFormulaMatchesTheTable() {
        val shelf = listOf(Triple(360, 117, 145), Triple(375, 122, 152), Triple(390, 128, 159), Triple(393, 129, 160), Triple(402, 132, 164), Triple(412, 136, 169), Triple(430, 142, 177), Triple(440, 146, 181))
        for ((w, base, large) in shelf) {
            assertEquals(base, GamesHubLayout.shelfTileWidth(w, largeText = false), "$w")
            assertEquals(large, GamesHubLayout.shelfTileWidth(w, largeText = true), "$w")
        }
        assertEquals(116, GamesHubLayout.shelfTileWidth(300, largeText = false))
        assertEquals(148, GamesHubLayout.shelfTileWidth(600, largeText = false))
        val grid = listOf(360 to 101, 375 to 106, 390 to 111, 393 to 112, 402 to 115, 412 to 118, 430 to 124, 440 to 128)
        for ((w, cell) in grid) assertEquals(cell, GamesHubLayout.gridTileWidth(w, largeText = false), "$w")
        for ((w, cell) in listOf(360 to 158, 390 to 173, 430 to 193, 440 to 198)) assertEquals(cell, GamesHubLayout.gridTileWidth(w, largeText = true), "$w")
    }

    @Test
    fun badgePriorityFollowsTheTable() {
        val gomoku = GamesHubCatalog.entry("gomoku")!!
        val rummy = GamesHubCatalog.entry("rummy")!!
        val timing = GamesHubCatalog.entry("timing_bar")!!
        // 〔GGL v2〕 '잠김'(그룹 막힘) 딱지는 없다 — 맨 앞은 다른 판으로 막힘.
        val full = GamesHubTileFacts(busyElsewhere = true, mine = true, myTurn = true, incoming = 2, outgoing = true, wins = 2, losses = 1)
        var f = full.copy(mine = false)
        assertEquals(GamesHubTileState(null, dimmed = true, opens = false), GamesHubTileState.resolve(gomoku, f))
        f = f.copy(busyElsewhere = false, mine = true)
        assertEquals(GamesHubBadge.MyTurn, GamesHubTileState.resolve(gomoku, f).badge)
        f = f.copy(myTurn = false)
        assertEquals(GamesHubBadge.InMatch, GamesHubTileState.resolve(gomoku, f).badge)
        assertEquals(GamesHubBadge.InRoom, GamesHubTileState.resolve(rummy, f).badge)
        f = f.copy(mine = false)
        assertEquals(GamesHubBadge.Incoming(2), GamesHubTileState.resolve(gomoku, f).badge)
        assertEquals(GamesHubBadge.Invites(2), GamesHubTileState.resolve(rummy, f).badge)
        f = f.copy(incoming = 0)
        assertEquals(GamesHubBadge.Outgoing, GamesHubTileState.resolve(gomoku, f).badge)
        f = f.copy(outgoing = false)
        assertEquals(GamesHubBadge.Record(2, 1, 0), GamesHubTileState.resolve(gomoku, f).badge)
        assertEquals(GamesHubBadge.Players("2~4명"), GamesHubTileState.resolve(rummy, f).badge)
        assertNull(GamesHubTileState.resolve(gomoku, GamesHubTileFacts()).badge)
        // 내 판이면 다른 판으로 막힘이 이 칸을 흐리지 않는다(띠와 같은 판).
        assertEquals(GamesHubTileState(GamesHubBadge.InMatch, dimmed = false, opens = true), GamesHubTileState.resolve(gomoku, GamesHubTileFacts(busyElsewhere = true, mine = true)))
        assertEquals("1위 · 692", GamesHubTileState.resolve(timing, GamesHubTileFacts(todayRank = 1, todayScore = 692)).badge?.short)
        assertEquals("34640점", GamesHubTileState.resolve(timing, GamesHubTileFacts(todayScore = 34640)).badge?.short)
        assertNull(GamesHubTileState.resolve(timing, GamesHubTileFacts(incoming = 3)).badge)
    }

    @Test
    fun requestTilesComeFirstOthersKeepTheirPlace() {
        val duel = GamesHubCatalog.entries(GamesHubGroup.duel)
        val facts = mapOf("reversi" to GamesHubTileFacts(incoming = 1), "chess" to GamesHubTileFacts(busyElsewhere = true, incoming = 1), "alkkagi" to GamesHubTileFacts(incoming = 2))
        val ordered = GamesHubTileState.ordered(duel) { GamesHubTileState.resolve(it, facts[it.id] ?: GamesHubTileFacts()) }
        assertEquals(listOf("alkkagi", "reversi", "gomoku", "chess"), ordered.map { it.id }.take(4))
    }

    /** 〔B15 · 동작 바뀜〕 '새 게임' 14일: since 날 = 1일째 · 14일째까지 딱지 · 15일째 없음 · 기록 딱지보다 앞 · 할 일보다 뒤. 딱지가 없던 옛 규칙이면 실패. */
    @Test
    fun newGameBadgeLastsFourteenDaysFromSince() {
        assertEquals(0, GamesHubCatalog.dayNumber("1970-01-01"))
        assertEquals(20_798, GamesHubCatalog.dayNumber("2026-12-11"))
        assertEquals(2, GamesHubCatalog.dayNumber("2000-03-01")!! - GamesHubCatalog.dayNumber("2000-02-28")!!)
        assertNull(GamesHubCatalog.dayNumber("2026-13-01"))
        // 서울 자정(12-11 00:00 KST = 12-10 15:00 UTC) 앞뒤 1초.
        assertEquals(GamesHubCatalog.dayNumber("2026-12-11"), GamesHubCatalog.seoulDay(1_796_914_800.0))
        assertEquals(GamesHubCatalog.dayNumber("2026-12-10"), GamesHubCatalog.seoulDay(1_796_914_799.0))
        assertEquals(14, GamesHubCatalog.newGameDays)
        // 이번 판 새 게임(언덕 · 탱크 · 윷 · 줄다리기 · 1:1 언덕 · 박치기 축구)만 since 가 있고 모두 같은 날(출시 날).
        val fresh = GamesHubCatalog.entries.filter { it.since != null }
        assertEquals(listOf("hill", "tank", "yut", "tug", "hill.duel", "bump_soccer", "tank.duel"), fresh.map { it.id })
        // 12-11 판 여섯은 같은 날 · 〔12-18〕 탱크 1:1 은 제 출시 날(아이폰과 같은 since — 출시 날로 맞춘다).
        assertEquals(1, fresh.dropLast(1).map { it.since }.toSet().size, "12-11 새 게임 since 가 서로 다르다")
        assertEquals(GamesHubCatalog.entry("tank.duel")?.since, "2026-12-18")
        val hill = GamesHubCatalog.entry("hill")!!
        val start = GamesHubCatalog.dayNumber(hill.since!!)!!
        assertFalse(GamesHubCatalog.isNew(hill, start - 1), "since 전날에 새 게임")
        assertTrue(GamesHubCatalog.isNew(hill, start), "since 날에 새 게임이 아니다")
        assertTrue(GamesHubCatalog.isNew(hill, start + 13), "14일째에 새 게임이 아니다")
        assertFalse(GamesHubCatalog.isNew(hill, start + 14), "15일째에도 새 게임")
        assertFalse(GamesHubCatalog.isNew(GamesHubCatalog.entry("gomoku")!!, start), "옛 게임이 새 게임")
        // 차례: 보낸 신청 > 새 게임 > 기록 · 인원.
        assertEquals(GamesHubBadge.NewGame, GamesHubTileState.resolve(hill, GamesHubTileFacts(todayRank = 1, todayScore = 5, isNew = true)).badge)
        assertEquals(GamesHubBadge.NewGame, GamesHubTileState.resolve(GamesHubCatalog.entry("tug")!!, GamesHubTileFacts(wins = 2, isNew = true)).badge)
        assertEquals(GamesHubBadge.Incoming(1), GamesHubTileState.resolve(GamesHubCatalog.entry("yut")!!, GamesHubTileFacts(incoming = 1, isNew = true)).badge)
        assertEquals(GamesHubBadge.Outgoing, GamesHubTileState.resolve(GamesHubCatalog.entry("tug")!!, GamesHubTileFacts(outgoing = true, isNew = true)).badge)
        assertNull(GamesHubTileState.resolve(hill, GamesHubTileFacts(busyElsewhere = true, isNew = true)).badge, "다른 판으로 막힌 칸은 딱지 없음(새 게임보다 앞)")
        assertEquals("새 게임", GamesHubBadge.NewGame.short)
        assertEquals("새 게임", GamesHubBadge.NewGame.spoken)
        assertFalse(GamesHubBadge.NewGame.isTodo, "새 게임이 할 일 색")
        assertEquals("아잉 탱크, 새 게임", GamesHubText.tileSpoken(GamesHubCatalog.entry("tank")!!, GamesHubBadge.NewGame))
    }

    /** 〔B15〕 차례: 받은 신청 · 초대 칸 → '새 게임' 칸 → 나머지 자리 그대로. */
    @Test
    fun newGameTilesComeRightAfterRequestTiles() {
        val duel = GamesHubCatalog.entries(GamesHubGroup.duel)
        val facts = mapOf("reversi" to GamesHubTileFacts(incoming = 1), "tug" to GamesHubTileFacts(isNew = true), "yut" to GamesHubTileFacts(isNew = true))
        val ordered = GamesHubTileState.ordered(duel) { GamesHubTileState.resolve(it, facts[it.id] ?: GamesHubTileFacts()) }
        assertEquals(listOf("reversi", "yut", "tug", "gomoku", "chess"), ordered.map { it.id }.take(5))
        assertEquals(duel.size, ordered.size)
    }

    @Test
    fun wordingFollowsTheTable() {
        assertEquals("받은 신청 3건", GamesHubBadge.Incoming(3).spoken)
        assertEquals("내 전적 2승 2패 1무", GamesHubBadge.Record(2, 2, 1).spoken)
        assertEquals("2승 2패", GamesHubBadge.Record(2, 2, 0).short)
        assertEquals("2~4명이 함께 해요", GamesHubBadge.Players("2~4명").spoken)
        assertEquals("혼자, 게임 6개", GamesHubText.groupSpoken(GamesHubGroup.solo, 6))
        assertEquals("10시간 남음", GamesHubText.prizeRemaining(600))
        assertEquals("59분 남음", GamesHubText.prizeRemaining(59))
        assertEquals("민준과 대결 중", GamesHubText.bandVersus("민준"))
        assertEquals("하나와 대결 중", GamesHubText.bandVersus("하나"))
        assertEquals("아잉 큐브 방에서 기다리는 중", GamesHubText.bandRoom("아잉 큐브"))
        assertEquals("1:1 테트리스, 보낸 신청의 답을 기다리고 있어요", GamesHubText.tileSpoken(GamesHubCatalog.entry("tetris.duel")!!, GamesHubBadge.Outgoing))
    }
}
