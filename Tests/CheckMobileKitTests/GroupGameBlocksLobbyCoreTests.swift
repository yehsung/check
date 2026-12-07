import CheckCore
import Foundation
import Testing

private func lobbyDecode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    return try decoder.decode(T.self, from: Data(json.utf8))
}

/// 〔GGL §6-1 · 공용 코어〕 로비 다섯(오목 · 체스 · 1:1 테트리스 · 1:1 길건너 · 뒤집기)의 사람 값이 서버 `game_blocked` 를 싣고,
/// 정렬이 막힌 사람을 **맨 뒤로** 보내며(빼지 않는다), 신청 판정(`canBeChallenged` 가 있는 곳)이 막힌 사람을 뺀다. 알까기는 정렬만 더했다.
/// 맥 0.4.6 도 이 값을 읽는다 — 화면(흐림 · '이 게임 못 함')은 기기 몫.
@Suite("그룹 게임 잠그기 — 로비 사람 값 · 맨 뒤 정렬(공용 코어)")
struct GroupGameBlocksLobbyCoreTests {
    /// 근무 중 · 가능 · 한가 — 막힘이 없으면 맨 앞에 설 사람. 막혔으면 근무를 안 하는 사람보다도 뒤.
    static let blockedRow = #"{"user_id":"b","id":"b","display_name":"가가","is_working":true,"capable":true,"in_match":false,"game_blocked":true}"#
    static let idleRow = #"{"user_id":"i","id":"i","display_name":"하하","is_working":false,"capable":true,"in_match":false}"#
    static let readyRow = #"{"user_id":"r","id":"r","display_name":"나나","is_working":true,"capable":true,"in_match":false,"game_blocked":false}"#

    private static func rows<T: Decodable>(_ type: T.Type) throws -> [T] {
        try [blockedRow, idleRow, readyRow].map { try lobbyDecode(T.self, $0) }
    }

    @Test("오목 · 체스 — 값을 싣고 맨 뒤로(칸 없음 = 거짓)")
    func gomokuChess() throws {
        let gomoku = GomokuStore.sortedForLobby(try Self.rows(GomokuUserRow.self).compactMap(GomokuStore.user(from:)))
        #expect(gomoku.map(\.id) == ["r", "i", "b"])
        #expect(gomoku.map(\.gameBlocked) == [false, false, true])
        let chess = ChessStore.sortedForLobby(try Self.rows(ChessUserRow.self).compactMap(ChessStore.user(from:)))
        #expect(chess.map(\.id) == ["r", "i", "b"])
        #expect(chess.last?.gameBlocked == true && chess.first?.gameBlocked == false)
    }

    @Test("1:1 테트리스 · 1:1 길건너 · 뒤집기 — 값 · 맨 뒤 · 신청 판정에서 뺌")
    func tetrisCrossyReversi() throws {
        let tetris = TetrisDuelStore.sortedForLobby(try Self.rows(TetrisUserRow.self).compactMap(TetrisDuelStore.user(from:)))
        #expect(tetris.map(\.id) == ["r", "i", "b"])
        #expect(tetris.map(\.canBeChallenged) == [true, true, false], "막힌 사람에게 [신청]이 섰다")
        let crossy = CrossyDuelStore.sortedForLobby(try Self.rows(CrossyDuelUserRow.self).compactMap(CrossyDuelStore.user(from:)))
        #expect(crossy.map(\.id) == ["r", "i", "b"])
        #expect(crossy.map(\.canBeChallenged) == [true, true, false])
        let reversi = ReversiStore.sortedForLobby(try Self.rows(ReversiLobbyUserRow.self).compactMap(ReversiStore.user(from:)))
        #expect(reversi.map(\.id) == ["r", "i", "b"])
        #expect(reversi.map(\.gameBlocked) == [false, false, true])
    }

    @Test("알까기 — 막힌 사람은 대국 중 · 구버전보다도 뒤")
    func alkkagi() {
        let users = [
            AlkkagiLobbyUser(id: "b", displayName: "가가", isWorking: true, isGameBlocked: true),
            AlkkagiLobbyUser(id: "m", displayName: "다다", inMatch: true),
            AlkkagiLobbyUser(id: "o", displayName: "라라", isCapable: false),
            AlkkagiLobbyUser(id: "r", displayName: "나나", isWorking: true),
        ]
        #expect(AlkkagiOnlineStore.sortedForLobby(users).map(\.id) == ["r", "m", "o", "b"])
    }
}
