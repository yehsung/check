import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

private func rowDecode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    return try decoder.decode(T.self, from: Data(json.utf8))
}

/// 〔1.0.25 · GGL §6-1〕 대기방 여덟 — 이 게임을 못 하는 사람(`game_blocked`): 빼지 않고 맨 뒤 · 흐리게 · '이 게임 못 함' · 신청 꺼짐.
/// 안드로이드 판 14(986bdb90 `LobbyGameBlockedTest`)와 같은 판정 · 같은 글. 흐림(0.55)은 화면이라 맥 스위트가 못 그린다 — 판정과 글까지 잰다.
@MainActor
@Suite("1.0.25 — 대기방의 '이 게임 못 함'", .serialized)
struct V1025GameBlocksLobbyPhoneTests {
    static let word = GameBlockText.lobbyUserBlocked
    /// 근무 중 · 가능 · 한가 — 막힘만 다른 두 사람.
    static func row(_ id: String, blocked: Bool?) -> String {
        let flag = blocked.map { #","game_blocked":\#($0)"# } ?? ""
        return #"{"user_id":"\#(id)","id":"\#(id)","display_name":"\#(id)","is_working":true,"capable":true,"in_match":false\#(flag)}"#
    }

    @Test("오목 · 체스 · 1:1 테트리스 · 뒤집기 — 신청 판정에서 빼고 글은 '이 게임 못 함'(칸 없음 = 그대로)")
    func challengeGates() async throws {
        let h = PushHarness(label: "ggl-lobby")
        await h.launchSignedIn()
        defer { h.tearDown() }
        let g = h.model.games
        for blocked in [true, false, nil] as [Bool?] {
            let shouldOpen = blocked != true
            let gomoku = try #require(GomokuStore.user(from: try rowDecode(GomokuUserRow.self, Self.row("a", blocked: blocked))))
            #expect(GomokuPhoneChallengeGate.isEnabled(user: gomoku, store: g.context.gomoku) == shouldOpen, "오목 \(String(describing: blocked))")
            #expect((GomokuPhoneText.opponentStatus(for: gomoku, liveMatches: []) == Self.word) == !shouldOpen)

            let chess = try #require(ChessStore.user(from: try rowDecode(ChessUserRow.self, Self.row("a", blocked: blocked))))
            #expect(GamesChessChallengeGate.isEnabled(user: chess, store: g.chess, blockedBy: nil) == shouldOpen, "체스")
            #expect((ChessPhoneText.opponentRow(for: chess).buttonTitle == Self.word) == !shouldOpen)

            let tetris = try #require(TetrisDuelStore.user(from: try rowDecode(TetrisUserRow.self, Self.row("a", blocked: blocked))))
            #expect(GamesTetrisDuelChallengeGate.isEnabled(user: tetris, store: g.tetris, blockedBy: nil) == shouldOpen, "테트리스")
            #expect((TetrisPhoneText.opponentRow(for: tetris).buttonTitle == Self.word) == !shouldOpen)
            #expect((TetrisPhoneText.opponentRow(for: tetris).buttonTitle == TetrisPhoneText.challenge) == tetris.canBeChallenged,
                    "버튼 [신청]과 코어 canBeChallenged 가 갈렸다")

            let reversi = try #require(ReversiStore.user(from: try rowDecode(ReversiLobbyUserRow.self, Self.row("a", blocked: blocked))))
            #expect(GamesReversiChallengeGate.isEnabled(user: reversi, store: g.reversi, blockedBy: nil) == shouldOpen, "뒤집기")
            #expect((ReversiPhoneText.opponentRow(for: reversi).buttonTitle == Self.word) == !shouldOpen)
        }
    }

    @Test("뒤집기 — 까닭 서열 맨 앞 · 아래 풀이 한 줄(그 까닭이 목록에 있을 때만)")
    func reversiLegend() throws {
        let blocked = try #require(ReversiStore.user(from: try rowDecode(ReversiLobbyUserRow.self,
            #"{"id":"b","display_name":"b","is_working":true,"capable":false,"in_match":true,"game_blocked":true}"#)))
        #expect(ReversiPhoneText.locks(for: blocked).first == .gameBlocked)
        let row = ReversiPhoneText.opponentRow(for: blocked)
        #expect(row.buttonTitle == Self.word && row.subtitle.contains(ReversiPhoneText.needsUpdateButton), "다른 까닭은 부제 꼬리로")
        let legends = ReversiPhoneText.lockLegends(users: [blocked])
        #expect(legends.first == "이 게임 못 함 · 지금은 이 게임을 함께 할 수 없는 사람이에요")
        let free = try #require(ReversiStore.user(from: try rowDecode(ReversiLobbyUserRow.self, Self.row("f", blocked: false))))
        #expect(ReversiPhoneText.lockLegends(users: [free]).isEmpty, "막힌 사람이 없는데 풀이 줄이 섰다")
    }

    @Test("1:1 길건너 · 알까기 — 부제 '이 게임 못 함' · 단추 꺼짐(다른 까닭보다 앞)")
    func crossyAlkkagi() throws {
        let crossy = try #require(CrossyDuelStore.user(from: try rowDecode(CrossyDuelUserRow.self,
            #"{"id":"c","display_name":"c","is_working":true,"capable":true,"in_match":true,"game_blocked":true}"#)))
        #expect(CrossyDuelPhoneText.userStatus(crossy) == (Self.word, false))
        let crossyFree = try #require(CrossyDuelStore.user(from: try rowDecode(CrossyDuelUserRow.self, Self.row("f", blocked: false))))
        #expect(CrossyDuelPhoneText.userStatus(crossyFree).canChallenge, "기준선")
        let alkkagi = AlkkagiLobbyUser(id: "a", displayName: "a", isWorking: true, isFocused: true, isGameBlocked: true)
        #expect(AlkkagiPhoneText.userStatus(alkkagi) == (Self.word, false))
        #expect(AlkkagiPhoneText.userStatus(AlkkagiLobbyUser(id: "f", displayName: "f", isWorking: true)).canChallenge, "기준선")
    }

    @Test("큐브 — 바쁜 사람 무리의 맨 뒤 · 부제 '이 게임 못 함' · [초대] 꺼짐")
    func rummy() throws {
        let busy = #"{"id":"00000000-0000-0000-0000-00000000000B","display_name":"바쁨","capable":true,"in_match":true}"#
        let blocked = #"{"id":"00000000-0000-0000-0000-00000000000A","display_name":"막힘","capable":true,"in_match":false,"game_blocked":true}"#
        let ready = #"{"id":"00000000-0000-0000-0000-00000000000C","display_name":"한가","capable":true,"in_match":false,"game_blocked":false}"#
        let users = try [blocked, busy, ready].map { try rowDecode(RummyLobbyUser.self, $0) }
        let people = GamesRummyLobbyPlan.people(users)
        #expect(people.ready.map(\.displayName) == ["한가"])
        #expect(people.busy.map(\.displayName) == ["바쁨", "막힘"], "막힌 사람은 바쁜 무리 맨 뒤")
        #expect(GamesRummyLobbyPlan.statusText(users[0]) == Self.word)
        let action = GamesRummyLobbyPlan.personAction(user: users[0], room: nil, amHost: false, isWorking: false, calling: [], blockedBy: nil)
        #expect(action == .invite(enabled: false))
        #expect(GamesRummyLobbyPlan.personAction(user: users[2], room: nil, amHost: false, isWorking: false, calling: [], blockedBy: nil)
                == .invite(enabled: true), "기준선")
    }

    @Test("마작 — 못 하는 사람은 맨 뒤(나머지 차례 그대로) · 차단 거울은 그대로 거름")
    func mahjongOrder() throws {
        let ids = (1...4).map { UUID(uuidString: "00000000-0000-0000-0000-00000000000\($0)")! }
        let users = try [true, false, nil, false].enumerated().map { index, blocked -> MahjongLobbyUser in
            let flag = blocked.map { #","game_blocked":\#($0)"# } ?? ""
            return try rowDecode(MahjongLobbyUser.self, #"{"id":"\#(ids[index].uuidString)","display_name":"\#(index)"\#(flag)}"#)
        }
        #expect(MahjongStore.visibleOrder(users, hidden: []).map(\.id) == [ids[1], ids[2], ids[3], ids[0]])
        #expect(MahjongStore.visibleOrder(users, hidden: [ids[2]]).map(\.id) == [ids[1], ids[3], ids[0]])
    }
}
