import Foundation
import Testing
@testable import CheckMobileKit

/// 게임 고르기 목록 한 벌(GAMES-HUB §1-2 · §2 · §3-1 · §4) — 안드로이드 `GamesHubCatalogRulesTest` 와 같은 표. 두 폰이 나눠 쓰는 커밋(HANDOFF §0-2 ②)에서
/// 같이 바뀐다. 목록 짝(id · 차례 · 값)은 안드로이드 `GamesHubCatalogSwiftContractTest` 가 이 기기 원문을 읽어 잰다.
@Suite struct GamesHubCatalogTests {
    @Test("19칸 · 서로 다른 게임 15 · id 하나뿐 · 무리별 6 · 11 · 2 · 무리 차례 혼자 → 1:1 → 여럿이")
    func shape() {
        let all = GamesHubCatalog.entries
        // 〔12-18〕 아잉 탱크 1:1(`tank.duel`)을 더했다 — 혼자 `tank` 칸은 목록에 남고 `GamesTakedown.hiddenSolo` 가 숨긴다.
        #expect(all.count == 19)
        #expect(Set(all.map(\.id)).count == 19)
        #expect(Set(all.map(\.artKey)).count == 15)
        #expect(GamesHubCatalog.entries(in: .solo).count == 6)
        #expect(GamesHubCatalog.entries(in: .duel).count == 11)
        #expect(GamesHubCatalog.entries(in: .multi).count == 2)
        #expect(all.map(\.group) == all.map(\.group).sorted { GamesHubGroup.allCases.firstIndex(of: $0)! < GamesHubGroup.allCases.firstIndex(of: $1)! })
        #expect(GamesHubCatalog.entries(in: .duel).prefix(6).map(\.id) == ["gomoku", "chess", "tetris.duel", "crossy.duel", "alkkagi", "reversi"])
    }

    @Test("칸 이름: '1:1' 앞머리 없음 · 띄어쓰기 빼고 7음절 이하 · 1:1 딱지는 같은 게임이 혼자에도 있을 때만")
    func names() {
        for e in GamesHubCatalog.entries {
            #expect(!e.tileName.contains("1:1"), "\(e.id)")
            #expect(e.tileName.replacingOccurrences(of: " ", with: "").count <= 7, "\(e.id) \(e.tileName)")
            let soloTwin = GamesHubCatalog.entries(in: .solo).contains { $0.artKey == e.artKey }
            #expect(e.variantBadge == (e.group == .duel && soloTwin), "\(e.id)")
        }
        #expect(GamesHubCatalog.entry("mahjong")?.tileName == "아잉 마작")
    }

    @Test("칸 폭 공식 — §1-2 표 · §1-8 격자")
    func widths() {
        let shelf: [(Int, Int, Int)] = [(360, 117, 145), (375, 122, 152), (390, 128, 159), (393, 129, 160), (402, 132, 164), (412, 136, 169), (430, 142, 177), (440, 146, 181)]
        for (w, base, large) in shelf {
            #expect(GamesHubLayout.shelfTileWidth(screenWidth: w, largeText: false) == base, "\(w)")
            #expect(GamesHubLayout.shelfTileWidth(screenWidth: w, largeText: true) == large, "\(w)")
        }
        #expect(GamesHubLayout.shelfTileWidth(screenWidth: 300, largeText: false) == 116)
        #expect(GamesHubLayout.shelfTileWidth(screenWidth: 600, largeText: false) == 148)
        let grid: [(Int, Int)] = [(360, 101), (375, 106), (390, 111), (393, 112), (402, 115), (412, 118), (430, 124), (440, 128)]
        for (w, cell) in grid { #expect(GamesHubLayout.gridTileWidth(screenWidth: w, largeText: false) == cell, "\(w)") }
        for (w, cell) in [(360, 158), (390, 173), (430, 193), (440, 198)] { #expect(GamesHubLayout.gridTileWidth(screenWidth: w, largeText: true) == cell, "\(w)") }
    }

    @Test("딱지 우선순위 — §3-1 표(칸마다 하나)")
    func badgePriority() {
        let gomoku = GamesHubCatalog.entry("gomoku")!
        let rummy = GamesHubCatalog.entry("rummy")!
        let timing = GamesHubCatalog.entry("timing_bar")!
        // 〔GGL v2 · 12-11〕 그룹 잠김 딱지(.locked)는 없앴다 — 같은 그룹 사람끼리만 서버가 막는다(칸은 잠그지 않는다).
        let full = GamesHubTileFacts(busyElsewhere: true, mine: true, myTurn: true, incoming: 2, outgoing: true, wins: 2, losses: 1)
        var f = full; f.mine = false
        #expect(GamesHubTileState.resolve(gomoku, f) == GamesHubTileState(badge: nil, dimmed: true, opens: false))
        f.busyElsewhere = false; f.mine = true
        #expect(GamesHubTileState.resolve(gomoku, f).badge == .myTurn)
        f.myTurn = false
        #expect(GamesHubTileState.resolve(gomoku, f).badge == .inMatch)
        #expect(GamesHubTileState.resolve(rummy, f).badge == .inRoom)
        f.mine = false
        #expect(GamesHubTileState.resolve(gomoku, f).badge == .incoming(2))
        #expect(GamesHubTileState.resolve(rummy, f).badge == .invites(2))
        f.incoming = 0
        #expect(GamesHubTileState.resolve(gomoku, f).badge == .outgoing)
        f.outgoing = false
        #expect(GamesHubTileState.resolve(gomoku, f).badge == .record(wins: 2, losses: 1, draws: 0))
        #expect(GamesHubTileState.resolve(rummy, f).badge == .players("2~4명"))
        #expect(GamesHubTileState.resolve(gomoku, GamesHubTileFacts()).badge == nil)
        // 내 판이면 다른 판으로 막힘이 이 칸을 흐리지 않는다(띠와 같은 판).
        #expect(GamesHubTileState.resolve(gomoku, GamesHubTileFacts(busyElsewhere: true, mine: true)) == GamesHubTileState(badge: .inMatch, dimmed: false, opens: true))
        #expect(GamesHubTileState.resolve(timing, GamesHubTileFacts(todayRank: 1, todayScore: 692)).badge?.short == "1위 · 692")
        #expect(GamesHubTileState.resolve(timing, GamesHubTileFacts(todayScore: 34640)).badge?.short == "34640점")
        #expect(GamesHubTileState.resolve(timing, GamesHubTileFacts(incoming: 3)).badge == nil)
    }

    @Test("할 일 먼저: 받은 신청 · 초대 칸이 무리 맨 앞, 그 밖은 자리 그대로(다른 판으로 막힌 칸 포함)")
    func todoFirst() {
        let duel = GamesHubCatalog.entries(in: .duel)
        let facts: [String: GamesHubTileFacts] = ["reversi": .init(incoming: 1), "chess": .init(busyElsewhere: true, incoming: 1), "alkkagi": .init(incoming: 2)]
        let ordered = GamesHubTileState.ordered(duel) { GamesHubTileState.resolve($0, facts[$0.id] ?? .init()) }
        #expect(Array(ordered.map(\.id).prefix(4)) == ["alkkagi", "reversi", "gomoku", "chess"])
    }

    @Test("〔B15〕 '새 게임' 14일 — since 날 1일째 · 14일째까지 · 15일째 없음 · 기록보다 앞 · 할 일보다 뒤")
    func newGameBadge() {
        #expect(GamesHubCatalog.dayNumber("1970-01-01") == 0)
        #expect(GamesHubCatalog.dayNumber("2026-12-11") == 20_798)
        #expect(GamesHubCatalog.dayNumber("2026-13-01") == nil)
        #expect(GamesHubCatalog.seoulDay(epochSeconds: 1_796_914_800) == GamesHubCatalog.dayNumber("2026-12-11"))
        #expect(GamesHubCatalog.seoulDay(epochSeconds: 1_796_914_799) == GamesHubCatalog.dayNumber("2026-12-10"))
        #expect(GamesHubCatalog.newGameDays == 14)
        let fresh = GamesHubCatalog.entries.filter { $0.since != nil }
        #expect(fresh.map(\.id) == ["hill", "tank", "yut", "tug", "hill.duel", "bump_soccer", "tank.duel"])
        #expect(Set(fresh.filter { $0.id != "tank.duel" }.map(\.since)).count == 1)
        // 〔12-18〕 탱크 1:1 은 따로 낸 날 — 출시하는 날로 맞춘다(인계 파일).
        #expect(GamesHubCatalog.entry("tank.duel")?.since == "2026-12-18")
        let hill = GamesHubCatalog.entry("hill")!
        let start = GamesHubCatalog.dayNumber(hill.since!)!
        #expect(!GamesHubCatalog.isNew(hill, today: start - 1))
        #expect(GamesHubCatalog.isNew(hill, today: start))
        #expect(GamesHubCatalog.isNew(hill, today: start + 13))
        #expect(!GamesHubCatalog.isNew(hill, today: start + 14))
        #expect(!GamesHubCatalog.isNew(GamesHubCatalog.entry("gomoku")!, today: start))
        #expect(GamesHubTileState.resolve(hill, GamesHubTileFacts(todayRank: 1, todayScore: 5, isNew: true)).badge == .newGame)
        #expect(GamesHubTileState.resolve(GamesHubCatalog.entry("tug")!, GamesHubTileFacts(wins: 2, isNew: true)).badge == .newGame)
        #expect(GamesHubTileState.resolve(GamesHubCatalog.entry("yut")!, GamesHubTileFacts(incoming: 1, isNew: true)).badge == .incoming(1))
        #expect(GamesHubTileState.resolve(GamesHubCatalog.entry("tug")!, GamesHubTileFacts(outgoing: true, isNew: true)).badge == .outgoing)
        #expect(GamesHubTileState.resolve(hill, GamesHubTileFacts(busyElsewhere: true, isNew: true)).badge == nil)
        #expect(GamesHubBadge.newGame.short == "새 게임")
        #expect(GamesHubBadge.newGame.spoken == "새 게임")
        #expect(!GamesHubBadge.newGame.isTodo)
        #expect(GamesHubText.tileSpoken(GamesHubCatalog.entry("tank")!, badge: .newGame) == "아잉 탱크, 새 게임")
    }

    @Test("〔B15〕 차례: 받은 신청 · 초대 칸 → '새 게임' 칸 → 나머지 자리 그대로")
    func newGameAfterRequests() {
        let duel = GamesHubCatalog.entries(in: .duel)
        let facts: [String: GamesHubTileFacts] = ["reversi": .init(incoming: 1), "tug": .init(isNew: true), "yut": .init(isNew: true)]
        let ordered = GamesHubTileState.ordered(duel) { GamesHubTileState.resolve($0, facts[$0.id] ?? .init()) }
        #expect(Array(ordered.map(\.id).prefix(5)) == ["reversi", "yut", "tug", "gomoku", "chess"])
        #expect(ordered.count == duel.count)
    }

    @Test("글 — §4 표")
    func wording() {
        #expect(GamesHubBadge.incoming(3).spoken == "받은 신청 3건")
        #expect(GamesHubBadge.record(wins: 2, losses: 2, draws: 1).spoken == "내 전적 2승 2패 1무")
        #expect(GamesHubBadge.record(wins: 2, losses: 2, draws: 0).short == "2승 2패")
        #expect(GamesHubBadge.players("2~4명").spoken == "2~4명이 함께 해요")
        #expect(GamesHubText.groupSpoken(.solo, count: 6) == "혼자, 게임 6개")
        #expect(GamesHubText.prizeRemaining(minutes: 600) == "10시간 남음")
        #expect(GamesHubText.prizeRemaining(minutes: 59) == "59분 남음")
        #expect(GamesHubText.bandVersus("민준") == "민준과 대결 중")
        #expect(GamesHubText.bandVersus("하나") == "하나와 대결 중")
        #expect(GamesHubText.bandRoom("아잉 큐브") == "아잉 큐브 방에서 기다리는 중")
        #expect(GamesHubText.tileSpoken(GamesHubCatalog.entry("tetris.duel")!, badge: .outgoing) == "1:1 테트리스, 보낸 신청의 답을 기다리고 있어요")
    }
}
