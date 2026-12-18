@testable import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.25 · 새 게임 셋 내림 · 12-12〕 대표 #d_gyqkKyZxfxXW "새 게임 셋을 모두 숨기고 내기"
/// (두 폰에는 세 게임이 보이지 않는다 · 고친 뒤 다음 판에서 함께 연다 · 출시는 기다리지 않는다).
/// 언덕 드라이브(혼자 `hill` · 1:1 `hill_duel` → 같은 키) · 박치기 축구(`bump_soccer` — 1:1 + 컴퓨터와 연습) · 아잉 탱크(`tank` — 혼자).
/// 스위치 한 곳(`GamesTakedown.hidden`) — 윷 · 줄다리기 내림(`V1025YutTugTakedownTests`)과 같은 자리 + 혼자 게임 자리(순위 칩 · 허브 오늘 순위 ·
/// `games/hill|tank` 링크) + 1:1 자리(문 · 로비 · 깨어남 · 화면 쌓기). 이 묶음은 **내려 둔 동안만** 돈다(목록에서 빼면 저절로 꺼진다).
@MainActor
@Suite("1.0.25 — 새 게임 셋 내림(언덕 · 박치기 축구 · 탱크): 칸 · 무리 개수 · 배지 · 초인종 · 문 · 링크 · 미션 · 막은 게임 글 · 순위 칩 · 그림", .serialized,
       .enabled(if: GamesTakedown.hides(GameBlockKey.hill) && GamesTakedown.hides(GameBlockKey.bumpSoccer) && GamesTakedown.hidesSolo(.tank)))
struct V1025NewThreeTakedownTests {
    private static let soccerMatch = "bbbbbbbb-0000-4000-8000-0000000000bb"
    private static let soccerInvite = "dddddddd-0000-4000-8000-0000000000dd"
    private static let hillInvite = "cccccccc-0000-4000-8000-0000000000cc"

    @Test("목록 — 언덕(혼자 · 1:1) · 축구 · 탱크가 더해졌다 · 판 이름 · 미션 이름도 같은 키 · 남은 게임은 그대로 · 코어 폰 목록은 그대로")
    func rules() {
        // 〔1.0.27〕 윷놀이 · 줄다리기는 다시 열었다(#d_uplcKyndgOiX) — 남은 내림은 언덕 · 축구(탱크는 혼자 판만 — 아래 `hiddenSolo`).
        #expect(GamesTakedown.hidden == ["hill", "bump_soccer"])
        for name in ["hill", "hill_duel", "daily_hill", "daily_hill_duel", "bump_soccer", "daily_bump_soccer"] {
            #expect(GamesTakedown.hides(name), "\(name) 을 못 거른다")
        }
        // 〔12-18〕 탱크는 혼자 판만 내렸다(대표 #d_ykh6WskGW6Vy '경쟁만') — 혼자 미션은 숨고, 키 `tank` · 1:1(`tank_duel`)은 산다(서버 스위치를 따른다).
        #expect(GamesTakedown.hiddenSolo == [.tank])
        #expect(GamesTakedown.hidesMission("tank") && GamesTakedown.hidesMission("daily_tank"), "혼자 탱크 미션을 못 거른다")
        #expect(!GamesTakedown.hides("tank") && !GamesTakedown.hides("tank_duel") && !GamesTakedown.hidesMission("daily_tank_duel"),
                "탱크 1:1 까지 숨긴다")
        for name in ["timing_bar", "flappy", "tetris", "crossy", "tetris_duel", "crossy_duel", "gomoku", "chess", "reversi", "alkkagi",
                     "rummy", "mahjong", "daily_gomoku", "daily_tetris_duel", "all"] {
            #expect(!GamesTakedown.hides(name), "\(name) 까지 숨긴다")
        }
        // 혼자 게임: 아이폰이 부르는 자리만 거른다 — 코어 목록(맥 · 맥 시험이 같이 읽는다)은 그대로라 다시 열 때 그대로 돌아온다.
        #expect(GamesTakedown.shown(MiniGameKind.phoneCases) == [.timingBar, .flappy, .tetris, .crossy])
        #expect(MiniGameKind.phoneCases == [.timingBar, .flappy, .tetris, .crossy, .hill, .tank], "기준선: 코어 폰 목록을 건드렸다")
        // 칸 그림 받기도 같은 한 곳을 따른다(내린 게임 그림은 묻지 않는다 · 남은 게임 그림은 그대로 묻는다).
        let art = GamesHubArtRules.artKeys()
        #expect(!art.contains("hill") && !art.contains("bump_soccer"), "내린 게임 그림을 받는다: \(art)")
        #expect(art.contains("tank"), "탱크 1:1 칸 그림을 안 받는다: \(art)")
        #expect(["timing", "flappy", "tetris", "crossy", "gomoku", "chess", "alkkagi", "reversi", "rummy", "mahjong"].allSatisfy(art.contains),
                "남은 게임 그림까지 뺐다: \(art)")
        // '새 게임' 딱지(B15 — since)를 단 칸은 모두 내린 게임이다 → 남은 칸에 '새 게임' 딱지가 하나도 서지 않는다.
        // 〔12-18 다시 엶 · #d_uplcKyndgOiX〕 윷 · 줄다리기는 1.0.27 에서 다시 선다 — since(12-11) 14일 안이면 '새 게임' 딱지도 단다.
        let fresh = GamesHubCatalog.entries.filter { $0.since != nil }.map(\.id)
        // 〔1.0.27〕 다시 연 윷 · 줄다리기와 새로 내는 탱크 1:1 만 딱지가 설 수 있다(서버 스위치가 켜질 때까지는 칸 자체가 숨는다).
        #expect(GamesHubCatalog.entries.filter { $0.since != nil && !GamesTakedown.hidesEntry($0) }.map(\.id) == ["yut", "tug", "tank.duel"],
                "'새 게임' 딱지를 달 수 있는 남은 칸은 다시 연 윷 · 줄다리기와 탱크 1:1 뿐이다: \(fresh)")
    }

    @Test("막은 게임 글 — 체크 줄 · 읽기만 요약 · 가입 전 한 줄이 언덕 · 축구 이름을 말하지 않는다 · '외 N개'에도 안 센다")
    func blockTexts() {
        #expect(GamesTakedown.shownBlockKeys.map(\.key) == ["tetris", "crossy", "gomoku", "chess", "reversi", "alkkagi", "rummy", "mahjong", "yut", "tug", "tank"],
                "체크 줄: \(GamesTakedown.shownBlockKeys.map(\.key))")
        #expect(GamesTakedown.preJoinLine(["hill"]) == nil, "언덕만 막은 그룹에 줄이 선다")
        #expect(GamesTakedown.preJoinLine(["bump_soccer"]) == nil, "축구만 막은 그룹에 줄이 선다")
        #expect(GamesTakedown.preJoinLine(["hill", "bump_soccer"]) == nil)
        // 〔12-18 다시 엶 · #d_uplcKyndgOiX〕 윷 · 줄다리기 이름은 다시 말한다.
        #expect(GamesTakedown.preJoinLine(["hill", "bump_soccer", "yut", "tug"]) == "아잉 윷놀이·아잉 줄다리기는 이 그룹 사람끼리 할 수 없어요")
        #expect(GamesTakedown.preJoinLine(["gomoku", "hill", "bump_soccer", "chess"]) == "오목·체스는 이 그룹 사람끼리 할 수 없어요")
        #expect(GamesTakedown.preJoinLine(["tetris", "crossy", "gomoku", "chess", "hill", "bump_soccer"])
                == "테트리스·길건너 아잉이·오목 외 1개는 이 그룹 사람끼리 할 수 없어요", "내린 게임을 '외 N개'에 센다")
        #expect(GamesTakedown.preJoinLine(["all"]) == "이 그룹 사람끼리는 모든 게임을 함께 할 수 없어요", "'모두 막기'까지 지웠다")
        // 기준선: 코어 글자 함수(맥이 같이 쓴다)는 그대로 이름을 말한다 — 아이폰이 부르는 자리에서만 거른다.
        #expect(GameBlockText.preJoinLine(["hill"]) == "언덕 드라이브는 이 그룹 사람끼리 할 수 없어요")
        #expect(GameBlockText.preJoinLine(["bump_soccer"]) == "박치기 축구는 이 그룹 사람끼리 할 수 없어요")
        // 읽기만 요약
        #expect(GameBlockText.settingsSummary(GamesTakedown.namedBlockKeys(["hill", "bump_soccer"])) == GameBlockText.settingsNone)
        #expect(GameBlockText.settingsSummary(GamesTakedown.namedBlockKeys(["bump_soccer", "gomoku", "hill"])) == "오목")
        #expect(GameBlockText.settingsSummary(GamesTakedown.namedBlockKeys(["all"])) == GameBlockText.settingsAllOn)
    }

    @Test("자리 — 칸 · 무리 개수 · 진행 띠 · 배지 · 다른 입구 · 초인종: 스토어에 받은 신청 · 진행 판이 들어 있어도 아무 데도 안 선다")
    func hubBadgeAndRealtime() async throws {
        let harness = GamesHarness(label: "new3-takedown")
        let model = harness.model
        let games = model.games
        // 초인종을 잇지 않는다(신호 · 다시 붙기가 문 · 로비를 읽지 않는다). 스토어 자체 · 게임 코드는 그대로다.
        #expect(model.realtime.hillDuel == nil && model.realtime.bumpSoccer == nil, "내린 게임의 초인종이 이어져 있다")
        #expect(model.context.hillDuel === model.hillDuel && model.context.bumpSoccer === model.bumpSoccer)
        #expect(model.realtime.gomoku === model.gomoku, "기준선: 남은 게임 초인종까지 끊었다")

        let before = games.badgeCount
        let nowMs = Double(harness.serverNowMs)
        // 언덕 1:1 — 문이 열렸고 받은 신청 한 장 · 진행 판 id 가 든 낡은 로비.
        model.hillDuel.doorOpen = true
        model.hillDuel.lobby = try hdpDecode(HillDuelLobbyResponse.self, hdpLobbyJSON(
            nowMs: nowMs, users: false, incoming: [(id: Self.hillInvite, from: hdpPeer, name: "구름빵", expires: nowMs + 60_000)], active: hdpMatch))
        // 박치기 축구 1:1 — 같은 꼴.
        model.bumpSoccer.doorOpen = true
        model.bumpSoccer.lobby = BumpSoccerDuelLobbyResponse(
            status: .ok, serverNowMs: nowMs, stakes: [0],
            me: BumpSoccerDuelLobbyMe(activeMatchId: Self.soccerMatch,
                                      incoming: [BumpSoccerDuelInviteRow(matchId: Self.soccerInvite, from: BumpSoccerDuelPeerRow(id: hdpPeer, displayName: "구름빵"),
                                                                         stake: 0, expiresAtMs: nowMs + 60_000)]))
        #expect(model.hillDuel.visibleInvites.count == 1 && model.bumpSoccer.visibleInvites.count == 1, "기준선: 시험 로비에 받은 신청이 있어야 잰다")
        #expect(model.hillDuel.lobby?.me?.activeMatchId != nil && model.bumpSoccer.lobby?.me?.activeMatchId != nil, "기준선: 진행 판 id 가 있어야 잰다")

        #expect(games.badgeCount == before, "내린 게임 신청이 탭 배지에 섞였다(\(before) → \(games.badgeCount))")
        #expect(!games.hasLiveHillDuelMatch && !games.hasLiveBumpSoccerMatch, "내린 게임 판이 진행 중 띠 · 입구 막기에 선다")
        for block in [games.gomokuEntryBlock, games.chessEntryBlock, games.tetrisEntryBlock, games.reversiEntryBlock, games.crossyDuelEntryBlock,
                      games.alkkagiEntryBlock, games.rummyEntryBlock, games.mahjongEntryBlock] {
            #expect(block == nil, "내린 게임 판이 다른 입구를 막는다: \(String(describing: block))")
        }

        let tiles = games.hubTiles
        let ids = tiles.map(\.id)
        for gone in ["hill", "tank", "hill.duel", "bump_soccer"] { #expect(!ids.contains(gone), "내린 게임 칸이 섰다: \(gone) · \(ids)") }
        // 무리 머리 개수 · 줄 차례(빈 자리 없이 목록 차례 그대로).
        #expect(tiles.filter { $0.entry.group == .solo }.map(\.id) == ["timing_bar", "flappy", "tetris", "crossy"])
        #expect(tiles.filter { $0.entry.group == .duel }.map(\.id) == ["gomoku", "chess", "tetris.duel", "crossy.duel", "alkkagi", "reversi", "yut", "tug"])
        #expect(tiles.filter { $0.entry.group == .multi }.map(\.id) == ["rummy", "mahjong"])
        #expect(games.hubLiveTile(tiles) == nil, "내린 게임 판이 진행 중 띠에 선다")
        #expect(tiles.filter { !["yut", "tug"].contains($0.id) }.allSatisfy { $0.state.badge != .newGame }, "남은 칸에 '새 게임' 딱지가 섰다")
        // '새 게임' 14일 안(12-14 서울 = 4일째)으로 시계를 옮겨도 남은 칸에 딱지가 없다(기준선: 그날 언덕 칸이면 딱지 — `GamesHubCatalog.isNew`).
        let target = try #require(ISO8601DateFormatter().date(from: "2026-12-13T15:30:00Z"))
        harness.clock.advance(target.timeIntervalSince(harness.clock.now))
        let today = GamesHubCatalog.seoulDay(epochSeconds: model.context.clock.now().timeIntervalSince1970)
        #expect(GamesHubCatalog.isNew(try #require(GamesHubCatalog.entry("hill")), today: today), "기준선: 시계가 '새 게임' 14일 안으로 안 갔다")
        // 〔12-18〕 다시 연 윷 · 줄다리기(since 12-11)는 그날 '새 게임'이 선다 — 그 둘 말고는 없다.
        #expect(Set(games.hubTiles.filter { $0.state.badge == .newGame || $0.facts.isNew }.map(\.id)) == ["yut", "tug"],
                "14일 안 날짜에 '새 게임' 칸: \(games.hubTiles.filter { $0.facts.isNew }.map(\.id))")

        model.hillDuel.lobby = nil
        model.bumpSoccer.lobby = nil
        await harness.tearDown()
    }

    @Test("문 · 로비 · 깨어남 · 화면 쌓기 — 로그인한 앱이 게임 탭을 열고 돌아와도 내린 1:1 문 · 로비를 묻지 않고 혼자 표도 안 받는다 · 불러도 화면을 안 쌓는다")
    func noRequestsNoScreens() async throws {
        let harness = GamesHarness(label: "new3-quiet")
        let model = harness.model
        let nowMs = Double(harness.serverNowMs)
        // 불리면 답할 수 있게 걸어 둔다(걸려 있어야 '안 불렀다'가 뜻이 있다).
        harness.server.setDefault(HillDuelWire.iosDoorRPC, json: "1")
        harness.server.setDefault(HillDuelWire.doorRPC, json: "1")
        harness.server.setDefault("hill_duel_lobby") { _ in .json(hdpLobbyJSON(nowMs: nowMs, users: false)) }
        harness.server.setDefault(BumpSoccerDuelWire.iosDoorRPC, json: "1")
        harness.server.setDefault(BumpSoccerDuelWire.doorRPC, json: "1")
        await harness.signIn()
        model.games.hubDidAppear()
        model.sceneDidBecomeActive()
        // 기준선: 게임 탭이 실제로 조회를 냈다(혼자 표 넷).
        #expect(await baseWaitUntil { harness.server.requests("minigame_board").count >= 4 }, "기준선: 허브가 혼자 표를 안 읽었다")
        await harness.barrier()
        let boards = harness.server.requests("minigame_board").map(\.bodyText)
        #expect(!boards.contains { $0.contains("\"hill\"") || $0.contains("\"tank\"") }, "내린 혼자 게임 표를 받는다: \(boards)")
        for rpc in [HillDuelWire.iosDoorRPC, HillDuelWire.doorRPC, "hill_duel_lobby", BumpSoccerDuelWire.iosDoorRPC, BumpSoccerDuelWire.doorRPC,
                    "bump_soccer_lobby", "hill_duel_state", "bump_soccer_state"] {
            #expect(harness.server.requests(rpc).isEmpty, "내린 게임을 묻는다: \(rpc) \(harness.server.requests(rpc).count)번")
        }

        // 화면 쌓기: 수락 · 판 시작 · 대기방이 코어 문을 불러도 쌓지 않는다(기준선: 알까기는 쌓는다).
        let router = model.context.router
        router.selectedTab = .me
        model.hillDuel.presentWindow?()
        model.bumpSoccer.presentWindow?()
        #expect(router.selectedTab == .me && router.path(for: .games).isEmpty, "내린 게임 화면을 쌓았다")
        model.context.alkkagi.presentWindow?()
        #expect(router.selectedTab == .games && router.path(for: .games).count == 1, "기준선: 알까기 문이 화면을 안 쌓았다 — 이 시험이 아무것도 못 잰다")
        router.popToRoot(.games)

        // 링크: games/hill · games/tank 는 게임 고르기 첫 화면에 선다(기준선: games/crossy 는 그 화면).
        #expect(model.games.routeStep(for: .miniGame(.hill)) == .popToRoot)
        #expect(model.games.routeStep(for: .miniGame(.tank)) == .popToRoot)
        #expect(model.games.routeStep(for: .miniGame(.crossy)) == .push(.miniGame(.crossy)))
        #expect(AingRoute(path: "games/hill") == .miniGame(.hill) && AingRoute(path: "games/tank") == .miniGame(.tank),
                "기준선: 링크 글자는 그대로 읽는다(받아서 첫 화면에 세운다)")
        await harness.tearDown()
    }

    @Test("방 · 규칙 글 — 같은 계정 맥이 연 내린 게임 방이 '시작됨' · 참가로 와도 판을 받지 않는다 · 다른 로비 '내 방' 한 줄 · 체스 규칙 '한 사람 한 판'이 내린 게임 이름을 말하지 않는다")
    func duelRoomsAndRuleText() async throws {
        let harness = GamesHarness(label: "new3-rooms")
        let model = harness.model
        await harness.signIn()
        let rooms = model.context.duelRooms
        // 기준선: 남은 게임(아잉 뒤집기) 방 판은 받는다 — 판 state 를 묻는다.
        rooms.onRoomStarted?(.reversi, "aaaaaaaa-0000-4000-8000-0000000000aa")
        #expect(await baseWaitUntil { !harness.server.requests("reversi_state").isEmpty }, "기준선: 방 판 받기 고리가 안 돈다 — 이 시험이 아무것도 못 잰다")
        // 방은 계정에 하나 — 같은 계정 맥이 연 언덕 1:1 · 축구 방이 폰 방 숨에 '시작됨'으로 온다(참가 갈래도 같은 고리).
        rooms.onRoomStarted?(.hillDuel, Self.hillInvite)
        rooms.onJoined?(.hillDuel, Self.hillInvite)
        rooms.onRoomStarted?(.bumpSoccer, Self.soccerMatch)
        rooms.onJoined?(.bumpSoccer, Self.soccerMatch)
        await harness.barrier()
        await harness.barrier()
        for rpc in ["hill_duel_state", "hill_duel_lobby", "bump_soccer_state", "bump_soccer_lobby", HillDuelWire.iosDoorRPC, BumpSoccerDuelWire.iosDoorRPC] {
            #expect(harness.server.requests(rpc).isEmpty, "내린 게임 방 판을 받는다: \(rpc) \(harness.server.requests(rpc).count)번")
        }
        #expect(model.hillDuel.match == nil && model.bumpSoccer.match == nil, "내린 게임 판을 들었다")
        await harness.tearDown()

        // 다른 게임 로비 '기다리는 방' 절의 '내 방' 한 줄 — 내린 게임은 이름 없이(줄 · [방 닫기]는 그대로).
        #expect(GamesDuelRoomsRules.otherGameRoomLine(.hillDuel) == GamesDuelRoomsRules.otherHiddenGameRoom)
        #expect(GamesDuelRoomsRules.otherGameRoomLine(.bumpSoccer) == GamesDuelRoomsRules.otherHiddenGameRoom)
        #expect(GamesDuelRoomsRules.otherGameRoomLine(.chess) == DuelRoomText.otherGameRoom(.chess), "기준선: 남은 게임은 이름을 말한다")
        #expect(GamesDuelRoomsRules.otherGameRoomLine(.crossyDuel) == DuelRoomText.otherGameRoom(.crossyDuel), "1:1 길건너(crossy_duel)까지 숨긴다")
        #expect(DuelRoomText.otherGameRoom(.hillDuel).contains("언덕") && DuelRoomText.otherGameRoom(.bumpSoccer).contains("축구"),
                "기준선: 코어 글자(맥이 같이 쓴다)는 이름을 말한다")
        for game in DuelRoomGame.allCases {
            let line = GamesDuelRoomsRules.otherGameRoomLine(game)
            #expect(!line.contains("언덕") && !line.contains("축구"), "내 방 한 줄이 내린 게임 이름을 말한다: \(line)")
        }

        // 체스 규칙 시트 '한 사람 한 판' — 남은 열을 말하고 조사는 마지막 이름(아잉 줄다리기 → '는')을 따른다(12-18 윷 · 줄 다시 엶).
        let oneMatch = try #require(ChessPhoneRuleLine.all().first { $0.title == "한 사람 한 판" }?.detail)
        // 〔12-18〕 아잉 탱크 1:1 은 내림이 아니라 스위치를 따르므로 이름이 남는다(맨 뒤 — 조사는 '탱크'를 따라 '는').
        #expect(oneMatch.hasPrefix("체스·오목·1:1 테트리스·아잉 큐브·아잉 뒤집기·1:1 길건너·1:1 알까기·아잉 마작·아잉 윷놀이·아잉 줄다리기·아잉 탱크는 한 번에 한 판만 할 수 있어요."),
                "규칙 줄: \(oneMatch)")
        for name in ["언덕", "축구"] { #expect(!oneMatch.contains(name), "규칙 줄이 내린 게임(\(name))을 말한다: \(oneMatch)") }
        #expect(ChessPhoneText.topicParticle("아잉 마작") == "은" && ChessPhoneText.topicParticle("아잉 박치기 축구") == "는",
                "기준선: 조사가 받침을 따르지 않는다")

        // 소스: 절이 거른 한 줄을 그린다 · 앱 조립이 방 판 받기 앞에서 거른다(iOS 층은 맥 스위트가 못 그린다).
        func code(_ path: String) throws -> String {
            try IntegrationContractTests.code("Sources/CheckMobileKit/" + path).filter { !$0.isWhitespace }
        }
        let section = try code("Games/GamesDuelRooms.swift")
        #expect(section.contains("Text(GamesDuelRoomsRules.otherGameRoomLine(otherGame))") && !section.contains("Text(DuelRoomText.otherGameRoom("),
                "'내 방' 한 줄이 거르지 않은 코어 글자를 그린다")
        let app = try code("App/MobileAppModel.swift")
        #expect(app.contains("game,matchIDinguard!GamesTakedown.hides(game.rawValue)else{return}Task{@MainActorin"),
                "방 판 받기 고리가 내린 게임을 거르지 않는다")
    }

    @Test("일일 미션 — 축구 · 언덕(혼자 · 1:1) · 탱크 줄은 그리지 않고 받을 수 · 루비에서도 뺀다 · 그것뿐이면 절째 없다")
    func dailyMissions() async throws {
        typealias M = MeDailyMissionStoreTests
        let harness = await RankMeHarness(label: "me-daily-new3") { M.quietResponder($0) }
        defer { harness.tearDown() }
        let store = harness.me
        let hidden = [
            M.DailyDef(key: "daily_bump_soccer", game: "bump_soccer", title: "박치기 축구 한 판 하기", sort: 140),
            M.DailyDef(key: "daily_hill", game: "hill", title: "언덕 드라이브 한 판 하기", sort: 150),
            M.DailyDef(key: "daily_hill_duel", game: "hill_duel", title: "1:1 언덕 드라이브 한 판 하기", sort: 160),
            M.DailyDef(key: "daily_tank", game: "tank", title: "아잉 탱크 한 판 하기", sort: 170),
        ]
        func daily(_ defs: [M.DailyDef]) -> String {
            let rows = defs.map { M.dailyRow($0, done: true, claimed: false) }
            return #"{"kst_day":"2026-09-17","reset_at_ms":\#(M.resetMs),"missions":[\#(rows.joined(separator: ","))],"claimable_count":\#(defs.count),"claimable_ruby":\#(defs.count * 5)}"#
        }

        harness.enqueue("achievements_status", .json(M.status(dailyJSON: daily([M.dailyDefs[1]] + hidden))))
        await store.loadAchievements()
        let rows = try #require(store.dailyMissionRows)
        #expect(rows.map(\.key) == ["daily_flappy"], "내린 게임 줄을 그린다: \(rows.map(\.key))")
        #expect(store.dailyMissionClaimableCount == 1 && store.dailyMissionClaimableRuby == 5, "내린 게임 줄을 받을 수 · 루비에 센다")

        harness.enqueue("achievements_status", .json(M.status(dailyJSON: daily(hidden))))
        await store.loadAchievements()
        #expect(store.dailyMissionRows == nil, "내린 게임 줄만 남았는데 절이 선다")
        #expect(store.dailyMissionSection == .hidden && store.dailyMissionClaimableCount == 0)
    }

    @Test("소스 — 게임 탭 당기기 · 순위 탭 게임 칩 · 허브 오늘 순위 · 상금 줄 실패 · 초인종 자리가 한 곳을 지난다(iOS 층은 맥 스위트가 못 그린다)")
    func sources() throws {
        func code(_ path: String) throws -> String {
            try IntegrationContractTests.code("Sources/CheckMobileKit/" + path).filter { !$0.isWhitespace }
        }
        let tab = try code("Games/GamesTab.swift")
        #expect(tab.contains("forkindinGamesTakedown.shown(MiniGameKind.phoneCases){awaitstore.miniGames.loadBoard(kind,withWinner:false)}"),
                "당기면 내린 혼자 게임 표를 받는다")
        #expect(tab.contains("if!GamesTakedown.hides(GameBlockKey.hill){awaitstore.hillDuel.refreshDoor(force:true)"), "당기면 내린 언덕 1:1 문을 묻는다")
        #expect(tab.contains("if!GamesTakedown.hides(GameBlockKey.bumpSoccer){awaitstore.bumpSoccer.refreshDoor(force:true)"), "당기면 내린 축구 문을 묻는다")
        let chips = try code("Rankings/RankingsBoardSections.swift")
        #expect(chips.contains("ForEach(GamesTakedown.shown(MiniGameKind.phoneCases)){kindin"), "순위 탭 게임 칩이 내린 게임을 그린다")
        #expect(!chips.contains("ForEach(MiniGameKind.phoneCases)"))
        let hub = try code("Games/GamesMiniGameHub.swift")
        #expect(hub.contains("forkindinGamesTakedown.shown(MiniGameKind.phoneCases){loadLocalBest(kind)"), "허브가 내린 혼자 게임 표를 받는다")
        let tiles = try code("Games/GamesHubTiles.swift")
        #expect(tiles.contains("GamesTakedown.shown(MiniGameKind.phoneCases).contains{(miniGames.boards[$0]??GamesMiniGameBoard()).placeholder==.failed}"))
        let app = try code("App/MobileAppModel.swift")
        #expect(app.contains("realtime.hillDuel=GamesTakedown.hides(GameBlockKey.hill)?nil:hillDuel"))
        #expect(app.contains("realtime.bumpSoccer=GamesTakedown.hides(GameBlockKey.bumpSoccer)?nil:bumpSoccer"))
    }

    @Test("막은 게임 '모두 막기' 끄기 — 맥에서 막아 둔 내린 게임 키(언덕 · 축구 · 윷 · 줄다리기)는 남고 보이는 줄만 빈다 · 내린 키만 막은 그룹은 [저장]이 안 켜진다")
    func allOffKeepsTakenDownKeys() throws {
        // 체스 + 언덕 + 축구를 막은 그룹: 켰다 끄면 체스만 빠지고 내린 둘은 남는다(줄이 없어 되살릴 길이 없으니 지우면 안 된다).
        #expect(GamesTakedown.keptWhenAllOff(["chess", "hill", "bump_soccer"]) == GameBlockKey.normalized(["hill", "bump_soccer"]))
        // 내린 키만 막은 그룹: 켰다 끈 값이 저장 값과 같다 → [저장]이 꺼져 있다(화면은 normalized(current) == saved 로 가른다).
        let onlyHidden = GameBlockKey.normalized(["hill", "bump_soccer"])
        #expect(GameBlockKey.normalized(GamesTakedown.keptWhenAllOff(onlyHidden)) == onlyHidden)
        // 보이는 게임만 막은 그룹: 끄면 빈다(그전과 같다).
        #expect(GamesTakedown.keptWhenAllOff(["gomoku", "chess"]).isEmpty)
        // 모두 막기만 저장된 그룹: 끄면 빈다.
        #expect(GamesTakedown.keptWhenAllOff([GameBlockKey.all]).isEmpty)
        // 화면이 이 한 곳을 지난다(iOS 층은 맥 스위트가 못 그린다).
        let view = try IntegrationContractTests.code("Sources/CheckMobileKit/Groups/GroupHomeViews.swift").filter { !$0.isWhitespace }
        #expect(view.contains("draft=on?[GameBlockKey.all]:GamesTakedown.keptWhenAllOff(saved)"), "'모두 막기'를 끄면 막아 둔 내린 게임 키까지 지운다")
        #expect(!view.contains("draft=on?[GameBlockKey.all]:[]"))
    }
}
