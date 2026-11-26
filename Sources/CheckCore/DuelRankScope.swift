// 대결 순위 범위(계약 §3-9 `*_ranking(…, p_scope text default null, p_team_id uuid default null)` · §2-1 rank__visible · RK-01 · RK-02).
//
// ── 본문 ──
// 지금 순위 본문은 여덟 게임 모두 `{p_protocol}` 한 키다. 범위를 싣는 새 본문은 `p_scope`(group · global)와 `p_team_id` 를
// **값이 있을 때만** 더한다 — legacy(둘 다 nil)면 지금 본문과 글자까지 같다(게임마다 옛 함수를 그대로 부른다).
// PostgREST 는 본문의 키 집합으로 함수를 고르므로, 서버 새 함수는 두 인자에 기본값을 두고 옛 한 인자 판을 **같은 이름으로 바꿔 끼워야**
// 한다(겹쳐 두면 `{p_protocol}` 이 두 판에 다 맞아 PGRST203). 서버 초안 몫.
//
// ── 응답 ──
// 계약 §13-6 H: 순위 응답 모양은 **바뀌지 않는다**. group 모드에서 내가 '전체 순위 공개'를 안 켰으면 scope global 은 빈 목록이고,
// `need_opt_in` 은 서버가 주지 않는다 — 클라가 자기 스위치(`my_account.rank.duel.global`)로 판단한다(`DuelGroupState.needsRankOptIn`).
// 그래도 서버가 훗날 `need_opt_in` 을 실으면 받아 준다(더하기만): `DuelScopedRanking` 이 게임 응답 타입을 그대로 디코드한 뒤
// 같은 JSON 에서 `need_opt_in` 만 더 읽는다. 키는 두 디코더에서 다 맞는다(운영 디코더는 `.convertFromSnakeCase`
// 라 `needOptIn` 으로 바뀌어 온다 — DuelRooms 0.3.83 사고와 같은 자리).
import Foundation

/// 순위 조회 범위 한 벌. `legacy`(둘 다 nil) = 지금 본문. 범위 낱말은 공용 층 `RankScope`(group · global) 그대로다.
package nonisolated struct DuelRankQuery: Equatable, Sendable {
    package var scope: RankScope?
    /// 그룹 하나만 볼 때(`p_team_id`). scope 가 group 일 때만 뜻이 있다 — nil 이면 내 그룹 전부.
    package var teamID: String?

    package init(scope: RankScope? = nil, teamID: String? = nil) {
        self.scope = scope
        self.teamID = scope == .group ? teamID : nil
    }

    package static let legacy = DuelRankQuery()
    package static func group(teamID: String? = nil) -> DuelRankQuery { DuelRankQuery(scope: .group, teamID: teamID) }
    package static let global = DuelRankQuery(scope: .global)

    package var isLegacy: Bool { scope == nil && teamID == nil }
}

/// 범위를 싣는 순위 본문. `{p_protocol[, p_scope][, p_team_id]}` — nil 인 키는 싣지 않는다.
package nonisolated struct DuelRankingRequest: Encodable, Equatable, Sendable {
    package let protocolVersion: Int
    package let query: DuelRankQuery

    package init(protocolVersion: Int, query: DuelRankQuery) {
        self.protocolVersion = protocolVersion
        self.query = query
    }

    private enum CodingKeys: String, CodingKey {
        case protocolVersion = "p_protocol", scope = "p_scope", teamID = "p_team_id"
    }

    package func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(protocolVersion, forKey: .protocolVersion)
        try c.encodeIfPresent(query.scope?.rawValue, forKey: .scope)
        try c.encodeIfPresent(query.teamID?.lowercased(), forKey: .teamID)
    }
}

/// 게임 순위 응답 + `need_opt_in`. `Base` 는 게임마다 지금 쓰는 응답 타입 그대로다.
package nonisolated struct DuelScopedRanking<Base: Decodable & Sendable>: Decodable, Sendable {
    package var base: Base
    /// 참 = 내가 그 판 '전체 순위 공개'를 안 켜서 남의 줄이 없다(빈 목록 + '켜면 보여요'). nil = 옛 서버 · legacy.
    package var needOptIn: Bool?

    package init(base: Base, needOptIn: Bool? = nil) {
        self.base = base
        self.needOptIn = needOptIn
    }

    package init(from decoder: any Decoder) throws {
        base = try Base(from: decoder)
        let c = try? decoder.container(keyedBy: DuelLooseKey.self)
        needOptIn = c.flatMap { container in
            for name in ["need_opt_in", "needOptIn"] {
                let key = DuelLooseKey(stringValue: name)
                if container.contains(key) { return (try? container.decodeIfPresent(Bool.self, forKey: key)) ?? nil }
            }
            return nil
        }
    }
}

/// 이름만 있는 열쇠(두 디코더 규약을 함께 찾을 때).
package nonisolated struct DuelLooseKey: CodingKey {
    package let stringValue: String
    package var intValue: Int? { nil }
    package init(stringValue: String) { self.stringValue = stringValue }
    package init?(intValue: Int) { nil }
}

// MARK: - 게임별 순위 부르기(범위 있음)

extension SupabaseWorkService {
    /// 범위를 실은 순위 한 번. legacy 는 부르지 마라 — 게임마다 옛 함수(지금 본문)를 그대로 쓴다(아래 일곱 함수가 가른다).
    package func duelScopedRanking<Base: Decodable & Sendable>(
        _ rpc: String, protocolVersion: Int, query: DuelRankQuery, accessToken: String
    ) async throws -> DuelScopedRanking<Base> {
        try await duelRPC(rpc, body: DuelRankingRequest(protocolVersion: protocolVersion, query: query),
                          accessToken: accessToken)
    }

    package func gomokuRanking(query: DuelRankQuery, accessToken: String) async throws
        -> DuelScopedRanking<GomokuRankingResponse> {
        if query.isLegacy { return DuelScopedRanking(base: try await gomokuRanking(accessToken: accessToken)) }
        return try await duelScopedRanking("gomoku_ranking", protocolVersion: GomokuWire.protocolVersion,
                                           query: query, accessToken: accessToken)
    }

    package func chessRanking(query: DuelRankQuery, accessToken: String) async throws
        -> DuelScopedRanking<ChessRankingResponse> {
        if query.isLegacy { return DuelScopedRanking(base: try await chessRanking(accessToken: accessToken)) }
        return try await duelScopedRanking("chess_ranking", protocolVersion: ChessWire.protocolVersion,
                                           query: query, accessToken: accessToken)
    }

    package func tetrisRanking(query: DuelRankQuery, accessToken: String) async throws
        -> DuelScopedRanking<TetrisRankingResponse> {
        if query.isLegacy { return DuelScopedRanking(base: try await tetrisRanking(accessToken: accessToken)) }
        return try await duelScopedRanking("tetris_ranking", protocolVersion: TetrisWire.protocolVersion,
                                           query: query, accessToken: accessToken)
    }

    package func reversiRanking(query: DuelRankQuery, accessToken: String) async throws
        -> DuelScopedRanking<ReversiRankingResponse> {
        if query.isLegacy { return DuelScopedRanking(base: try await reversiRanking(accessToken: accessToken)) }
        return try await duelScopedRanking(ReversiWire.RPC.ranking.rawValue, protocolVersion: ReversiWire.protocolVersion,
                                           query: query, accessToken: accessToken)
    }

    package func crossyDuelRanking(query: DuelRankQuery, accessToken: String) async throws
        -> DuelScopedRanking<CrossyDuelRankingResponse> {
        if query.isLegacy { return DuelScopedRanking(base: try await crossyDuelRanking(accessToken: accessToken)) }
        return try await duelScopedRanking(CrossyDuelWire.RPC.ranking, protocolVersion: CrossyDuelWire.protocolVersion,
                                           query: query, accessToken: accessToken)
    }

    package func rummyRanking(query: DuelRankQuery, accessToken: String) async throws
        -> DuelScopedRanking<RummyRanking> {
        if query.isLegacy { return DuelScopedRanking(base: try await rummyRanking(accessToken: accessToken)) }
        return try await duelScopedRanking(RummyWire.RPC.ranking, protocolVersion: RummyWire.protocolVersion,
                                           query: query, accessToken: accessToken)
    }

    package func mahjongRanking(query: DuelRankQuery, accessToken: String) async throws
        -> DuelScopedRanking<MahjongRankingResponse> {
        if query.isLegacy { return DuelScopedRanking(base: try await mahjongRanking(accessToken: accessToken)) }
        return try await duelScopedRanking(MahjongWire.RPC.ranking.rawValue, protocolVersion: MahjongWire.protocolVersion,
                                           query: query, accessToken: accessToken)
    }
}
