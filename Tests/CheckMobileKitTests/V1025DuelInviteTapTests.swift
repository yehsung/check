import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.25 · B06〕 대결 신청 알림을 누르면 그 신청이 살아 있는지 서버에 묻고, 끝났으면 "이미 끝난 신청이에요" 한 줄(결재 #d_yuLrfv05dBWP).
///  · 판정은 새 서버 답 하나로만 — 실패 · 모르는 답이면 말하지 않는다(끝났다고 지어내지 않는다).
///  · 체스 로비는 받은 신청을 하나만 말한다 — 다른 신청이 보이면 '모름'.
///  · 큐브 · 마작(방 초대) · 막혀서 첫 화면에 서는 알림은 묻지 않는다.
@MainActor
@Suite("1.0.25 — 대결 신청 알림: 끝난 신청이면 한 줄", .serialized)
struct V1025DuelInviteTapTests {
    static let me = "a1111111-2222-4333-8444-000000000001"  // PushHarness.userID
    static let target = "00000000-0000-4000-8000-0000000000a1"
    static let other = "00000000-0000-4000-8000-0000000000b2"
    static let peer = "00000000-0000-4000-8000-0000000000c3"

    private static func launched() async -> PushHarness {
        let harness = PushHarness(label: "b06")
        await harness.launchSignedIn()
        harness.model.groupsSync?.deactivate()
        await baseYield(turns: 20)
        return harness
    }

    /// 알림을 누른 것처럼 경로를 고르고, 확인 작업이 끝날 때까지 기다린다.
    private static func tap(_ h: PushHarness, _ game: AingRoute.DuelGame, _ id: String = target) async -> GamesRouteStep? {
        let games = h.model.games
        let step = games.routeStep(for: .duelInvite(game: game, matchID: id))
        _ = await baseWaitUntil(turns: 2000) { games.duelInviteProbe == nil }
        return step
    }

    static func lobbyMe(incoming: [String], active: String? = nil) -> String {
        let rows = incoming.map { #"{"match_id":"\#($0)","stake":5,"expires_at_ms":4102444800000}"# }.joined(separator: ",")
        let activeField = active.map { #","active_match_id":"\#($0)""# } ?? ""
        return #"{"status":"ok","me":{"ruby_balance":100,"incoming":[\#(rows)]\#(activeField)}}"#
    }

    // MARK: 판정(순수)

    @Test("판정: 지금 판이면 playing · 받은 칸에 있으면 live(대소문자 무시) · 없으면 ended · 체스처럼 하나만 말하는 목록에 남의 신청이 보이면 모름 · 빈 id 는 모름")
    func fateRules() {
        #expect(GamesDuelInviteRules.fate(matchID: "M-1", incoming: [], activeID: "m-1", listIsPartial: false) == .playing)
        #expect(GamesDuelInviteRules.fate(matchID: "m-1", incoming: ["M-1"], activeID: nil, listIsPartial: false) == .live)
        #expect(GamesDuelInviteRules.fate(matchID: "m-1", incoming: ["m-2"], activeID: "m-3", listIsPartial: false) == .ended)
        #expect(GamesDuelInviteRules.fate(matchID: "m-1", incoming: [], activeID: nil, listIsPartial: true) == .ended)
        #expect(GamesDuelInviteRules.fate(matchID: "m-1", incoming: ["m-2"], activeID: nil, listIsPartial: true) == nil,
                "체스 로비가 다른 신청 하나만 말했는데 끝났다고 했다")
        #expect(GamesDuelInviteRules.fate(matchID: " ", incoming: [], activeID: nil, listIsPartial: false) == nil)
        #expect(GamesDuelInviteRules.probes(.chess) && GamesDuelInviteRules.probes(.tetris) && GamesDuelInviteRules.probes(.reversi)
                && GamesDuelInviteRules.probes(.crossy) && GamesDuelInviteRules.probes(.alkkagi))
        #expect(!GamesDuelInviteRules.probes(.rummy) && !GamesDuelInviteRules.probes(.mahjong), "방 초대까지 '끝난 신청'으로 묻는다")
        #expect(GamesDuelInviteRules.endedText == "이미 끝난 신청이에요")
    }

    // MARK: 알림 → 한 줄

    @Test("테트리스 · 뒤집기 · 길건너: 받은 칸에 없으면 한 줄 · 살아 있거나 이미 판이면 없음 · 길건너는 가벼운 로비로 묻는다")
    func listGames() async throws {
        let h = await Self.launched()
        defer { h.tearDown() }
        let games = h.model.games
        for (game, rpc, dest) in [(AingRoute.DuelGame.tetris, "tetris_lobby", GamesDestination.tetrisDuel),
                                  (.reversi, "reversi_lobby", .reversi), (.crossy, "crossy_duel_lobby", .crossyDuel)] {
            h.rpc.mutate { $0[rpc] = .json(Self.lobbyMe(incoming: [Self.other])) }
            #expect(await Self.tap(h, game) == .push(dest), "\(game) 화면을 열지 않았다")
            #expect(games.duelInviteNotice == GamesDuelInviteRules.endedText, "\(game): 끝난 신청인데 아무 말이 없다")

            h.rpc.mutate { $0[rpc] = .json(Self.lobbyMe(incoming: [Self.other, Self.target.uppercased()])) }
            _ = await Self.tap(h, game)
            #expect(games.duelInviteNotice == nil, "\(game): 살아 있는 신청인데 끝났다고 했다(앞 한 줄도 새 알림이 지워야 한다)")

            h.rpc.mutate { $0[rpc] = .json(Self.lobbyMe(incoming: [], active: Self.target)) }
            _ = await Self.tap(h, game)
            #expect(games.duelInviteNotice == nil, "\(game): 이미 판이 됐는데 끝났다고 했다")
        }
        let crossy = try #require(h.calls("crossy_duel_lobby").last?.bodyText)
        #expect(crossy.contains("\"p_users\":false"), "알림 확인이 사람 목록까지 무겁게 읽었다: \(crossy)")
    }

    @Test("체스: 받은 신청이 없으면 한 줄 · 그 신청이면 없음 · 다른 신청 하나만 보이면 모름(말하지 않음)")
    func chess() async {
        let h = await Self.launched()
        defer { h.tearDown() }
        let games = h.model.games
        h.rpc.mutate { $0["chess_lobby"] = .json(#"{"status":"ok","me":{"ruby_balance":100}}"#) }
        #expect(await Self.tap(h, .chess) == .push(.chess))
        #expect(games.duelInviteNotice == GamesDuelInviteRules.endedText)

        h.rpc.mutate { $0["chess_lobby"] = .json(#"{"status":"ok","me":{"incoming_match_id":"\#(Self.target)"}}"#) }
        _ = await Self.tap(h, .chess)
        #expect(games.duelInviteNotice == nil)

        h.rpc.mutate { $0["chess_lobby"] = .json(#"{"status":"ok","me":{"incoming_match_id":"\#(Self.other)"}}"#) }
        _ = await Self.tap(h, .chess)
        #expect(games.duelInviteNotice == nil, "체스 로비가 남의 신청 하나만 말했는데 끝났다고 했다")
    }

    @Test("알까기: 스토어 로비를 새로 읽어 받은 칸에 없으면 한 줄 · 있으면 없음")
    func alkkagi() async {
        let h = await Self.launched()
        defer { h.tearDown() }
        let games = h.model.games
        func lobby(_ incoming: [String]) -> String {
            let rows = incoming.map {
                #"{"id":"\#($0)","opponent":{"id":"\#(Self.peer)","display_name":"민수","avatar_url":null,"character_id":"aing","busy":false},"stake":5,"expires_at_ms":4102444800000}"#
            }.joined(separator: ",")
            return #"{"status":"ok","protocol":2,"server_now_ms":1790000000000,"me":{"id":"\#(Self.me)","display_name":"나","avatar_url":null,"character_id":"aing","busy":false},"state":null,"incoming":[\#(rows)],"outgoing":null,"ruby_balance":100,"stakes":[3,5,10],"door_open":true,"record":null,"users":[],"matches":[]}"#
        }
        h.rpc.mutate { $0["alkkagi_lobby"] = .json(lobby([Self.other])) }
        h.clock.advance(1)
        #expect(await Self.tap(h, .alkkagi) == .push(.alkkagi))
        #expect(games.duelInviteNotice == GamesDuelInviteRules.endedText, "알까기: 끝난 신청인데 아무 말이 없다")

        h.rpc.mutate { $0["alkkagi_lobby"] = .json(lobby([Self.target])) }
        h.clock.advance(1)
        _ = await Self.tap(h, .alkkagi)
        #expect(games.duelInviteNotice == nil, "알까기: 살아 있는 신청인데 끝났다고 했다")

        // 들고 있는 목록에 그 신청이 없는데(앞 로비) 새 읽기가 실패 — 낡은 목록으로 끝났다고 하지 않는다.
        h.rpc.mutate { $0["alkkagi_lobby"] = .json(lobby([Self.other])) }
        h.clock.advance(1)
        await h.model.games.alkkagi.refreshLobby()
        h.rpc.mutate { $0["alkkagi_lobby"] = .networkFailure() }
        h.clock.advance(1)
        _ = await Self.tap(h, .alkkagi)
        #expect(games.duelInviteNotice == nil, "알까기: 읽기가 실패했는데 낡은 목록으로 끝났다고 했다")
    }

    @Test("말하지 않는 때: 읽기 실패 · 함수 없음 · status 가 ok 아님 · 방 초대(큐브 · 마작)는 묻지도 않음 · 로그아웃이 한 줄을 지운다")
    func silentCases() async {
        let h = await Self.launched()
        defer { h.tearDown() }
        let games = h.model.games
        h.rpc.mutate { $0["tetris_lobby"] = .networkFailure() }
        _ = await Self.tap(h, .tetris)
        #expect(games.duelInviteNotice == nil, "읽기가 실패했는데 끝났다고 지어냈다")

        h.rpc.mutate { $0["reversi_lobby"] = .missingFunction("reversi_lobby") }
        _ = await Self.tap(h, .reversi)
        #expect(games.duelInviteNotice == nil)

        h.rpc.mutate { $0["crossy_duel_lobby"] = .json(#"{"status":"unauthorized","me":{"incoming":[]}}"#) }
        _ = await Self.tap(h, .crossy)
        #expect(games.duelInviteNotice == nil, "ok 가 아닌 답을 '없음'으로 읽었다")

        let before = h.calls("rummy_lobby").count + h.calls("mahjong_lobby").count
        _ = await Self.tap(h, .rummy)
        _ = await Self.tap(h, .mahjong)
        #expect(games.duelInviteNotice == nil)
        #expect(games.duelInviteProbe == nil)
        #expect(h.calls("rummy_lobby").count + h.calls("mahjong_lobby").count <= before + 2,
                "방 초대 알림이 확인용 로비를 더 불렀다")

        h.rpc.mutate { $0["tetris_lobby"] = .json(Self.lobbyMe(incoming: [])) }
        _ = await Self.tap(h, .tetris)
        #expect(games.duelInviteNotice == GamesDuelInviteRules.endedText)
        games.reset()
        #expect(games.duelInviteNotice == nil, "로그아웃 뒤에도 한 줄이 남았다")
    }

    @Test("자리: 게임 탭이 한 줄을 덮어 그린다 · 막혀서 첫 화면에 서는 알림은 묻지 않는다(routeStep 이 push 일 때만)")
    func wiring() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        func code(_ path: String) throws -> String {
            try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
                .split(separator: "\n", omittingEmptySubsequences: false)
                .map { line in line.range(of: "//").map { String(line[..<$0.lowerBound]) } ?? String(line) }
                .joined(separator: "\n")
        }
        let tab = try code("Sources/CheckMobileKit/Games/GamesTab.swift")
        #expect(tab.contains(".modifier(GamesDuelInviteNoticeOverlay(store: store))"))
        let store = try code("Sources/CheckMobileKit/Games/GamesStore.swift")
        #expect(store.contains("if case .push = step { startDuelInviteProbe(game, matchID: matchID) }"))
    }
}
