@testable import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔새 디자인 1단계 · 게임 고르기(아이폰)〕 정본: `.claude/mobile-design-1207/spec/GAMES-HUB.md` §1 · §3 · §7-1 · §7-3.
/// 옛 카드 여덟 · 미니게임 타일이 공용 목록(`GamesHubCatalog`) 칸으로 바뀌었다. **판단은 옛 카드와 같은 스토어 값**(…EntryBlock ·
/// 받은 신청 · 전적 · 그룹 잠그기)을 그대로 읽고 자리만 옮겼는지 — 칸마다 같은 화면으로 가고, 잠긴 칸 · 막힌 칸이 까닭을 말하는지 잰다.
/// 화면(`GamesHubViews.swift`)은 `#if os(iOS)` 라 맥 스위트가 못 그린다 — 배선은 소스 계약으로 잰다.
@MainActor
@Suite("새 디자인 1단계 — 게임 고르기: 칸 목록 · 입구 · 잠김 · 막힘 · 점수 글자 · 상금 시계 · 그림 · 화면 배선", .serialized)
struct V1025DesignGamesHubTests {
    private static func launched(blocked: [String] = []) async -> PushHarness {
        let harness = PushHarness(label: "design-games-hub")
        harness.rpc.mutate {
            $0["app_bootstrap"] = .json(V1025GameBlocksPhoneTests.boot(switchOn: true))
            $0["team_mine"] = .json(V1025GameBlocksPhoneTests.teamMine(blocked))
            $0["minigame_board"] = .json("[]")
        }
        await harness.launchSignedIn()
        harness.model.groupsSync?.deactivate()
        await harness.model.session.refreshBootstrap()?.value
        await harness.model.session.refreshProfile()
        await baseYield(turns: 20)
        return harness
    }

    /// 칸 → 옛 카드가 열던 화면(입구가 바뀌면 안 된다).
    private static let destinations: [String: GamesDestination] = [
        "timing_bar": .miniGame(.timingBar), "flappy": .miniGame(.flappy), "tetris": .miniGame(.tetris), "crossy": .miniGame(.crossy),
        "hill": .miniGame(.hill), "tank": .miniGame(.tank),
        "gomoku": .gomoku, "chess": .chess, "tetris.duel": .tetrisDuel, "crossy.duel": .crossyDuel, "alkkagi": .alkkagi,
        "reversi": .reversi, "yut": .yut, "tug": .tug, "hill.duel": .hillDuel, "bump_soccer": .bumpSoccer, "tank.duel": .tankDuel,
        "rummy": .rummy, "mahjong": .mahjong,
    ]

    @Test("칸 목록 — 목록 차례 그대로 · 칸마다 옛 카드와 같은 화면 · 1:1 언덕은 서버 문이 열렸을 때만 · 혼자는 폰 게임만")
    func tilesAndEntrances() async {
        let h = await Self.launched()
        defer { h.tearDown() }
        let games = h.model.games
        let tiles = games.hubTiles
        // 〔12-11 내림〕 내린 게임(`GamesTakedown` — 윷놀이 · 줄다리기)은 칸이 서지 않는다.
        let expected = GamesHubCatalog.entries.filter { !GamesTakedown.hidesEntry($0) }.map(\.id)
            .filter { $0 != "hill.duel" || games.showsHillDuelCard }
            .filter { $0 != "tank.duel" || games.showsTankDuelCard }
        #expect(tiles.map(\.id) == expected)
        #expect(Self.destinations.count == GamesHubCatalog.entries.count, "목록에 칸이 늘었다 — 입구 표를 같이 늘려라")
        for tile in tiles {
            #expect(tile.destination == Self.destinations[tile.id], "\(tile.id) 칸이 엉뚱한 화면으로 간다: \(tile.destination)")
        }
        for kind in MiniGameKind.phoneCases {
            // 〔12-12 내림〕 내린 혼자 게임(언덕 · 탱크)은 칸이 없고, 나머지는 있다.
            #expect(tiles.contains { $0.destination == .miniGame(kind) } == !GamesTakedown.hidesSolo(kind), "폰 미니게임 \(kind) 칸이 스위치와 갈렸다")
        }
        #expect(!games.showsHillDuelCard ? !tiles.contains { $0.id == "hill.duel" } : true, "문이 닫혔는데 1:1 언덕 칸이 섰다")
        #expect(tiles.contains { $0.id == "bump_soccer" } == !GamesTakedown.hides(GameBlockKey.bumpSoccer),
                "박치기 축구 칸은 늘 선다(연습은 서버 없이 돈다) — 〔12-12〕 내린 동안만 없다")
        // 아무 판도 없고 막힌 게임도 없으면 모든 칸이 열리고 띠가 없다.
        #expect(tiles.allSatisfy { $0.state.opens && $0.refusal == nil })
        #expect(games.hubLiveTile(tiles) == nil)
    }

    @Test("그룹 막기(GGL v2) — 내 그룹이 막은 게임 칸도 자물쇠 · 흐림 · 잠김 딱지 없이 열림(같은 그룹 사람끼리만 서버가 막는다)")
    func groupBlockedTilesStayOpen() async {
        let h = await Self.launched(blocked: ["gomoku", "chess"])
        defer { h.tearDown() }
        let tiles = Dictionary(uniqueKeysWithValues: h.model.games.hubTiles.map { ($0.id, $0) })
        for id in ["gomoku", "chess"] {
            let tile = tiles[id]
            #expect(tile?.state.opens == true && tile?.state.dimmed == false, "\(id) 칸을 잠갔다")
            #expect(tile?.refusal == nil, "\(id) 칸에 까닭이 섰다")
        }
        #expect(tiles["gomoku"]?.spoken.contains("잠김") == false)
    }

    @Test("막힘 차례 — 다른 판으로만 막히면 두 줄 안내 · 내 판이면 막힘 아님 · 열린 칸은 토스트 없음")
    func refusalOrder() {
        let entry = GamesHubCatalog.entry("chess")!
        let notice = ChessPhoneText.entryBlockNotice(playing: .gomoku, blocked: .chess)
        #expect(notice?.contains("\n") == true, "다른 판 안내가 두 줄(왜 + 언제 풀리는지)이 아니다")
        let busy = PhoneHubTile(entry: entry, destination: .chess, facts: GamesHubTileFacts(busyElsewhere: true), busyNotice: notice)
        #expect(busy.refusal == notice && busy.state.dimmed && busy.badgeShort == nil)
        // 내 판이 이 칸이면 다른 판 막힘이 아니다(띠와 같은 판).
        let mine = PhoneHubTile(entry: entry, destination: .chess, facts: GamesHubTileFacts(busyElsewhere: true, mine: true), busyNotice: notice)
        #expect(mine.refusal == nil && mine.badgeShort == GamesHubText.inMatch)
    }

    @Test("점수 글자 — 언덕 'm' · 탱크 'N번째 판 · 시간'은 게임 글자 그대로, 'N점' 게임은 목록 글 그대로")
    func soloScoreText() {
        func tile(_ id: String, _ kind: MiniGameKind, rank: Int?, score: Int) -> PhoneHubTile {
            PhoneHubTile(entry: GamesHubCatalog.entry(id)!, destination: .miniGame(kind), facts: GamesHubTileFacts(todayRank: rank, todayScore: score))
        }
        #expect(tile("hill", .hill, rank: 2, score: 1985).badgeShort == "2위 · 1,985 m")
        #expect(tile("hill", .hill, rank: nil, score: 1985).badgeShort == "1,985 m")
        #expect(tile("hill", .hill, rank: 2, score: 1985).spoken == "아잉 언덕 드라이브, 오늘 최고 1,985 m, 2위")
        let tankScore = TankConst.score(clearedStage: 13, groupTicks: 834 * 6)
        let tankText = MiniGameKind.tank.scoreText(tankScore)
        #expect(!tankText.hasSuffix("점") && tile("tank", .tank, rank: 1, score: tankScore).badgeShort == "1위 · " + tankText)
        #expect(tile("flappy", .flappy, rank: 1, score: 692).badgeShort == "1위 · 692")
        #expect(tile("flappy", .flappy, rank: nil, score: 692).badgeShort == "692점")
        #expect(tile("flappy", .flappy, rank: 3, score: 692).spoken == "플래피 아잉, 오늘 최고 692점, 3위")
        #expect(tile("flappy", .flappy, rank: nil, score: 0).badgeShort == "0점")
    }

    @Test("띠 — 사람 판(1:1 · 여럿이)만 · 혼자 판은 띠에 안 선다")
    func liveBand() async {
        let h = await Self.launched()
        defer { h.tearDown() }
        let solo = PhoneHubTile(entry: GamesHubCatalog.entry("flappy")!, destination: .miniGame(.flappy), facts: GamesHubTileFacts(mine: true))
        let duel = PhoneHubTile(entry: GamesHubCatalog.entry("reversi")!, destination: .reversi, facts: GamesHubTileFacts(mine: true))
        #expect(h.model.games.hubLiveTile([solo]) == nil)
        #expect(h.model.games.hubLiveTile([solo, duel])?.id == "reversi")
    }

    @Test("B8 · 동작 바뀜: 띠에 상대 얼굴 · '{상대}과 대결 중' · '● 내 차례' — 차례를 아는 게임은 칸 딱지도 '내 차례' · 상대를 모르면 · 여럿이는 옛 꼴")
    func liveBandOpponent() async throws {
        // 순수: 띠 글 · 읽는 말 · 딱지.
        let chess = GamesHubCatalog.entry("chess")!
        let rival = GamesLiveOpponent(name: "민준", userID: "u-minjun", avatarURL: nil, characterID: "shiba", myTurn: true)
        let mineTurn = PhoneHubTile(entry: chess, destination: .chess, facts: GamesHubTileFacts(mine: true, myTurn: true), opponent: rival)
        #expect(mineTurn.bandRival == rival && mineTurn.bandDetail == "민준과 대결 중" && mineTurn.bandMyTurn)
        #expect(mineTurn.bandSpoken == chess.fullName + ", 민준과 대결 중, 내 차례")
        #expect(mineTurn.state.badge == .myTurn, "내 차례인데 칸 딱지가 '대결 중'이다")
        var theirTurn = rival
        theirTurn.myTurn = false
        let waiting = PhoneHubTile(entry: chess, destination: .chess, facts: GamesHubTileFacts(mine: true), opponent: theirTurn)
        #expect(!waiting.bandMyTurn && waiting.bandSpoken == chess.fullName + ", 민준과 대결 중" && waiting.state.badge == .inMatch)
        let unknown = PhoneHubTile(entry: chess, destination: .chess, facts: GamesHubTileFacts(mine: true))
        #expect(unknown.bandRival == nil && unknown.bandDetail == GamesHubText.inMatch && !unknown.bandMyTurn, "상대를 모르면 옛 꼴이어야 한다")
        let multi = PhoneHubTile(entry: GamesHubCatalog.entry("mahjong")!, destination: .mahjong, facts: GamesHubTileFacts(mine: true), opponent: rival)
        #expect(multi.bandRival == nil && multi.bandDetail == GamesHubText.inRoom, "여럿이 띠에 상대 얼굴이 섰다")

        // 스토어에서 상대 읽기(판정 없음): 뒤집기 — 내 차례 · 상대 차례 · AI 판.
        let h = await Self.launched()
        defer { h.tearDown() }
        let games = h.model.games
        let foe = ReversiUser(id: "A0000000-0000-4000-8000-0000000000B2", displayName: "민준", isWorking: true, inMatch: true)
        func reversiMatch(turn: ReversiColor, isAI: Bool = false) -> ReversiMatchState {
            ReversiMatchState(
                id: isAI ? "ai-test" : "a0000000-0000-4000-8000-0000000000f1", isAI: isAI, status: .active, stake: isAI ? 0 : 5,
                myColor: .black, opponent: isAI ? .reversiAI : foe, board: .start, moveCount: 0, turn: turn, deadline: nil, plies: [],
                autoStones: [], counts: nil, score: nil, result: nil, endReason: nil, myAutoStreak: 0, opponentAutoStreak: 0, autoAbandonStreak: 3)
        }
        games.reversi.match = reversiMatch(turn: .black)
        let mine = try #require(games.hubTiles.first { $0.id == "reversi" })
        #expect(mine.opponent?.name == "민준" && mine.opponent?.userID == foe.id.lowercased() && mine.opponent?.myTurn == true)
        #expect(mine.state.badge == .myTurn && games.hubLiveTile(games.hubTiles)?.bandSpoken.hasSuffix("민준과 대결 중, 내 차례") == true)
        games.reversi.match = reversiMatch(turn: .white)
        #expect(games.hubTiles.first { $0.id == "reversi" }?.state.badge == .inMatch, "상대 차례인데 '내 차례'")
        games.reversi.match = reversiMatch(turn: .black, isAI: true)
        #expect(games.hubLiveOpponent("reversi") == nil, "AI 판을 사람 상대로 띠에 세웠다")
        games.reversi.match = nil
        // 차례를 모르는 게임(언덕 1:1)은 상대만 — 내 차례는 늘 거짓.
        games.hillDuel.match = HillDuelMatch(id: "h1", opponentID: "B0000000-0000-4000-8000-000000000001", opponentName: "다나", opponentCharacter: "squirrel")
        let hill = try #require(games.hubLiveOpponent("hill.duel"))
        #expect(hill.name == "다나" && hill.userID == "b0000000-0000-4000-8000-000000000001" && hill.characterID == "squirrel" && !hill.myTurn)
        games.hillDuel.match = nil
        #expect(games.hubLiveOpponent("hill.duel") == nil && games.hubLiveOpponent("mahjong") == nil)

        // 화면: 띠가 상대 얼굴(사진 우선 PersonAvatar) · 점 · 읽는 말을 쓴다.
        let views = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesHubViews.swift")
        let band = try GamesChessSpectateTests.block(of: "private struct GamesHubLiveBand: View", in: views)
        #expect(band.contains("if let rival = tile.bandRival") && band.contains("PersonAvatar(name: rival.name"))
        #expect(band.contains("trailingDot: myTurn") && band.contains(".accessibilityLabel(tile.bandSpoken)"))
    }

    // 〔12-12 내림〕 since 를 단 칸(언덕 · 탱크 · 언덕 1:1 · 축구 · 윷 · 줄다리기)이 모두 내려가 잴 칸이 없다 — 내린 동안 '새 게임'이 하나도 안 서는 것은
    // `V1025NewThreeTakedownTests.hubBadgeAndRealtime` 이 12-14 날짜로 잰다. 언덕 · 탱크를 다시 열면 이 시험이 다시 돈다.
    @Test("〔B15〕 '새 게임' 딱지 — 앱 시계의 서울 날로 since 부터 14일(1일째 … 14일째) · 15일째 없음 · 무리 안 앞줄 · 옛 게임은 없음",
          .enabled(if: !GamesTakedown.hides(GameBlockKey.hill) && !GamesTakedown.hides("tank")))
    func newGameBadgeFollowsSeoulDay() async throws {
        let h = await Self.launched()
        defer { h.tearDown() }
        let games = h.model.games
        func badges() -> [String: GamesHubBadge?] { Dictionary(uniqueKeysWithValues: games.hubTiles.map { ($0.id, $0.state.badge) }) }
        func move(to iso: String) throws {
            let target = try #require(ISO8601DateFormatter().date(from: iso))
            h.clock.advance(target.timeIntervalSince(h.clock.now))
        }
        // 데모 시계(9월) — since 전이라 딱지 없음(기준선).
        #expect(!badges().values.contains(.newGame), "출시 전 날짜에 '새 게임'이 섰다")

        try move(to: "2026-12-13T15:30:00Z")   // 12-14 00:30 서울 = 4일째
        let fresh = badges()
        let news = GamesHubCatalog.entries.filter { $0.since != nil }.map(\.id).filter { fresh[$0] != nil }
        #expect(!news.isEmpty && news.allSatisfy { fresh[$0] == .newGame }, "새 게임 칸에 '새 게임'이 없다: \(fresh)")
        #expect(fresh["tetris"] != .newGame && fresh["gomoku"] != .newGame && fresh["chess"] != .newGame, "옛 게임에 '새 게임'")
        let solo = GamesHubTileState.ordered(games.hubTiles.filter { $0.entry.group == .solo }, state: \.state).map(\.id)
        // 〔1.0.28〕 혼자 탱크는 내렸다(1:1 만) — 혼자 무리의 새 게임은 언덕 하나다. 서 있는 새 게임이 앞줄에 온다.
        let newSolo = solo.filter { ["hill", "tank"].contains($0) }
        #expect(!newSolo.isEmpty && Array(solo.prefix(newSolo.count)) == newSolo, "혼자 무리 앞줄이 새 게임이 아니다: \(solo)")

        try move(to: "2026-12-24T14:59:00Z")   // 12-24 23:59 서울 = 14일째(마지막 날)
        #expect(badges()["hill"] == .newGame, "14일째에 딱지가 사라졌다")
        try move(to: "2026-12-24T15:00:00Z")   // 12-25 00:00 서울 = 15일째
        #expect(!badges().values.contains(.newGame), "15일째에도 '새 게임'이 남았다")

        // 기록 딱지와 겹치면 '새 게임'만(§3-1 7번 — 공용 규칙).
        let hill = try #require(GamesHubCatalog.entry("hill"))
        let both = GamesHubTileState.resolve(hill, GamesHubTileFacts(todayRank: 2, todayScore: 900, isNew: true))
        #expect(both.badge == .newGame)
        #expect(try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesHubTiles.swift")
            .contains("GamesHubCatalog.seoulDay(epochSeconds: context.clock.now().timeIntervalSince1970)"), "딱지가 앱 시계가 아닌 날로 센다")
    }

    @Test("순위표 실패 — 하나라도 못 받으면 상금 자리가 실패 한 줄 · 받으면 상금 그대로(기준선)")
    func boardsFailed() async {
        let h = await Self.launched()
        defer { h.tearDown() }
        let games = h.model.games
        await games.miniGames.loadBoard(.flappy, withWinner: false)
        #expect(!games.hubBoardsFailed, "빈 순위표(받음)를 실패로 읽었다")
        h.rpc.mutate { $0["minigame_board"] = .json(#"{"message":"boom"}"#, status: 500) }
        await games.miniGames.loadBoard(.flappy, withWinner: false)
        #expect(games.hubBoardsFailed, "순위표를 못 받았는데 상금 줄이 그대로다")
    }

    @Test("상금 시계 — 서울 자정까지 남은 분 · 읽는 말")
    func prizeClock() throws {
        let midnight = try #require(ISO8601DateFormatter().date(from: "2026-12-10T15:00:00Z"))   // 12-11 00:00 서울
        #expect(GamesHubClock.prizeMinutesLeft(midnight) == 1_440)
        #expect(GamesHubClock.prizeMinutesLeft(midnight.addingTimeInterval(-60)) == 1)
        #expect(GamesHubClock.prizeMinutesLeft(midnight.addingTimeInterval(-90 * 60 - 30)) == 90)
        #expect(GamesHubClock.prizes == "20·10·5")
        #expect(GamesHubClock.prizeSpoken(minutesLeft: 600) == "자정에 1·2·3등에게 루비 20·10·5, 10시간 남음")
        #expect(GamesHubClock.prizeSpoken(minutesLeft: 59) == "자정에 1·2·3등에게 루비 20·10·5, 59분 남음")
    }

    @Test("그림 — 목록 그림 이름 열다섯이 모두 앱 안에 있다(`hub-<artKey>.webp`)")
    func bundledArt() {
        let names = MobileArtNames.hubArt
        #expect(names.count == 15)
        for name in names {
            #expect(MobileArtNames.url(name, ext: "webp") != nil, "\(name).webp 가 번들에 없다 — 칸이 단색만 칠한다")
        }
        #expect(Set(GamesHubCatalog.entries.map { MobileArtNames.hub($0.artKey) }) == Set(names))
    }

    @Test("화면 배선(소스) — 게임 탭 뿌리 = 게임 고르기 · 무리 격자 길 · 머리 길 (가) · 칸은 막히면 토스트 · 줄 넘김 규칙 · 모드 분기 없음")
    func viewWiring() throws {
        let tab = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesTab.swift")
        #expect(tab.contains("GamesHubScreen(store: store)") && tab.contains(".tabRootHeaderChrome()")
                && tab.contains(".navigationTitle(GamesText.tabTitle)"), "게임 탭 뿌리가 새 게임 고르기가 아니다")
        #expect(tab.contains("case .group(let group):") && tab.contains("GamesHubGroupScreen(store: store, group: group)"), "무리 격자 길이 없다")
        #expect(tab.contains(".refreshable {"), "당겨서 새로고침이 빠졌다")
        for gone in ["gomokuCard", "duelCard(", "todayRanks", "GamesTileArt", "GamesToolbarRubyPill"] {
            #expect(!tab.contains(gone), "옛 카드 조각이 남았다: \(gone)")
        }
        let hub = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesHubViews.swift")
        #expect(hub.contains("let tiles = store.hubTiles") && hub.contains("GamesHubTileState.ordered("), "화면이 공용 칸 목록 · 차례를 안 쓴다")
        #expect(hub.contains("if let refusal { onRefused(refusal) } else { onOpen() }"), "막힌 칸이 열리거나 까닭 없이 죽는다")
        #expect(hub.contains("router.push(GamesDestination.group(group), on: .games)"), "무리 머리가 격자로 안 간다")
        #expect(hub.contains(".scrollTargetBehavior(.viewAligned(limitBehavior: .never))") && hub.contains(".contentMargins(.horizontal, side, for: .scrollContent)")
                && hub.contains(".scrollDisabled(fits)"), "줄 넘김 규칙(§1-4)이 빠졌다")
        #expect(hub.contains("RubyHeaderPill(balance: store.rubyBalance, hint: GamesText.rubyPillHint) { router.open(.shop) }"), "루비 알약이 상점으로 안 간다")
        #expect(hub.contains(".accessibilityIdentifier(GamesHubTags.tile(tile.entry.id))") && hub.contains(".accessibilityLabel(tile.spoken)"))
        #expect(hub.contains("Text(GamesText.recordLoadFailed)"), "순위표 실패 한 줄이 상금 자리에 없다")
        let header = try IntegrationContractTests.code("Sources/CheckMobileKit/Components/ScreenHeader.swift")
        #expect(header.contains("toolbar(.hidden, for: .navigationBar)") && header.contains("MobileTheme.background.ignoresSafeArea(edges: .top)"),
                "머리 길 (가)(막대 숨김 + 위 바탕 띠)가 빠졌다")
        // 상시 규칙 #r_HxsSbcUerv2o — 두 모드는 색만 다르다. 새 화면 · 부품에 모드 분기가 없어야 한다.
        for code in [hub, header, try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesHubTiles.swift")] {
            #expect(!code.contains("colorScheme"), "게임 고르기에 모드 분기가 들어왔다")
        }
    }
}

/// 〔새 디자인 1단계 · 탭 막대(아이폰)〕 COMPONENTS C13 아이폰(정함): 시스템 TabView + tint 그대로 · 기호 선꼴/채움꼴 · '나' 칸 링(대표-12 ①) · 배지 라벤더(대표-05).
@MainActor
@Suite("새 디자인 1단계 — 탭 막대: 선꼴/채움꼴 · '나' 링 · 배지 색")
struct V1025DesignTabBarTests {
    @Test("기호 — 고른 칸 채움꼴 · 안 고른 칸 선꼴(이름에서 `.fill` 만 뗀다)")
    func symbols() {
        #expect(MobileTabSymbol.name(.now, selected: true) == "clock.fill")
        #expect(MobileTabSymbol.name(.now, selected: false) == "clock")
        #expect(MobileTabSymbol.name(.games, selected: false) == "gamecontroller")
        #expect(MobileTabSymbol.name(.messages, selected: false) == "bubble.left.and.bubble.right")
        for tab in AingTab.allCases {
            #expect(MobileTabSymbol.name(tab, selected: true) == tab.systemImage)
            #expect(!MobileTabSymbol.name(tab, selected: false).hasSuffix(".fill"))
        }
    }

    @Test("배선(소스) — 칸마다 고름으로 기호를 갈아 끼움 · '나' 링 = 고름 라벤더 → 근무 중 민트 → 얇은 테 · 배지 라벤더")
    func wiring() throws {
        let root = try IntegrationContractTests.code("Sources/CheckMobileKit/App/MobileRootView.swift")
        for tab in ["now", "messages", "rankings", "games"] {
            #expect(root.contains(".tabItem { tabLabel(.\(tab), selected: router.tabBarSelection) }"), "\(tab) 칸 기호가 고름을 안 본다")
        }
        #expect(root.contains(".tabItem { meLabel(selected: router.tabBarSelection == .me) }") && root.contains("selected: selected,"))
        #expect(root.contains(".environment(\\.symbolVariants, .none)"), "시스템이 채움꼴을 덮어쓴다")
        let icon = try IntegrationContractTests.code("Sources/CheckMobileKit/Components/CharacterTabIcon.swift")
        #expect(icon.contains("if selected { return (MobileTheme.uiColor(MobileThemePalette.accent), ringWidth) }")
                && icon.contains("if mood.ring == .working { return (MobileTheme.uiColor(MobileThemePalette.workingDot), ringWidth) }")
                && icon.contains("return (MobileTheme.uiColor(MobileThemePalette.stroke), MobileTheme.hairline)"), "'나' 링 규칙(대표-12 ①)이 아니다")
        #expect(!icon.contains("pendingDot") && !icon.contains("offWorkDot"), "끊김 · 안 함 링이 남았다")
        #expect(icon.contains("|\\(selected ? \"s\" : \"-\")|"), "고름이 캐시 열쇠에 없다 — 골라도 링이 안 바뀐다")
        let appearance = try IntegrationContractTests.code("Sources/CheckMobileKit/Theme/MobileTabBarAppearance.swift")
        #expect(appearance.contains("let fill = MobileTheme.uiColor(MobileThemePalette.badge)") && appearance.contains("state.badgeBackgroundColor = fill"))
        #expect(try IntegrationContractTests.code("Sources/CheckMobileKit/Theme/MobileAppModel+Appearance.swift").contains("MobileTabBarAppearance.install()"))
        #expect(root.components(separatedBy: "colorScheme ==").count - 1 == 1,
                "탭 막대에 새 모드 분기가 들어왔다(그림 굳히기 `isDark` 하나만 있어야 한다)")
    }
}
