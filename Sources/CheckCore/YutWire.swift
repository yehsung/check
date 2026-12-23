import Foundation

// 아잉 윷놀이 서버 와이어(YUT/SPEC.md §3.2 · 서버 초안 yut/server/20261201120000_yut.sql §6 · §7).
// 앱 디코더는 `.convertFromSnakeCase` · 인코더는 `.convertToSnakeCase`(SupabaseWorkService) — 칸 이름은 그 변환 뒤 이름이다.
// 옵셔널 칸이 많다: 방(forming) · 판(active) · 끝난 판이 같은 state 모양을 쓰고, 서버가 칸을 더해도 옛 앱이 깨지지 않게(계약 §0-4).

package nonisolated enum YutWire {
    package static let protocolVersion = 1

    package enum RPC: String, CaseIterable, Sendable {
        case lobby = "yut_lobby"
        case create = "yut_create"
        case invite = "yut_invite"
        case join = "yut_join"
        case decline = "yut_decline"
        case leave = "yut_leave"
        case start = "yut_start"
        case state = "yut_state"
        case throwSticks = "yut_throw"
        case move = "yut_move"
        case back = "yut_back"
        case react = "yut_react"
        case ranking = "yut_ranking"

        /// 쓰기 · 판정을 돌리는 조회는 교착을 한 번 다시 보낸다(로비 · 순위는 다음 계기가 다시 읽는다).
        package var retriesDeadlockOnce: Bool { self != .lobby && self != .ranking }
    }

    /// 실시간 초인종 이벤트 이름(서버 `realtime.send(…, 'yut', poke_topic(…), true)` 와 같은 글자).
    package static let broadcastEvent = "yut"
    /// 반응 글쇠(서버 yut_reaction_keys 와 같은 순서).
    package static let reactionKeys = ["joy", "heart", "sad", "angry", "sleepy", "surprised"]
    /// 글쇠마다 보이는 이모지(단추 · 말풍선이 같은 것을 쓴다). 단추는 앞의 넷만 낸다.
    package static let reactionFaces = ["joy": "😄", "heart": "❤️", "sad": "😢", "angry": "😠", "sleepy": "😴", "surprised": "😮"]
    package static let reactionButtons: [(key: String, face: String)] = reactionKeys.prefix(4).map { ($0, reactionFaces[$0] ?? "") }
}

/// 서버 상태값. 모르는 값은 `.unknown`(서버가 값을 더해도 디코드가 통째로 실패하지 않게).
package nonisolated enum YutRPCStatus: String, Equatable, Hashable, Sendable, Decodable, CaseIterable {
    case ok
    case unauthorized
    case suspended
    case unsupportedClient = "unsupported_client"
    case outdated
    case invalid
    case notFound = "not_found"
    case notHost = "not_host"
    case roomClosed = "room_closed"
    case roomFull = "room_full"
    case alreadyInRoom = "already_in_room"
    case alreadyInvited = "already_invited"
    case tooManyInvites = "too_many_invites"
    case busy
    case targetBusy = "target_busy"
    case targetOutdated = "target_outdated"
    case targetFocused = "target_focused"
    case blackout
    case notInvited = "not_invited"
    case notEnoughPlayers = "not_enough_players"
    case seatsDropped = "seats_dropped"
    case notActive = "not_active"
    case notYourTurn = "not_your_turn"
    case stale
    case illegal
    case tooFast = "too_fast"
    /// 〔GGL v2 §6〕 나와 이 사람이 함께 든 그룹이 이 게임을 막았다(같은 그룹 사람끼리 — 보는 사람 기준 · 그룹 이름은 응답에 없다). 켜짐일 때만 온다.
    /// 기존 문(정지 · 옛 판 · 잘못된 값 · 시간 · 집중 · 상대 옛 판) 뒤, `busy` 앞. 글은 `GameBlockText` — 받으면 `team_mine` 을 다시 읽는다.
    case gameBlocked = "game_blocked"
    /// 〔GGL v1 이름 — v2 서버는 보내지 않는다〕 옛 서버가 보내도 `game_blocked` 와 같은 글(`GameBlockText.targetBlocked`).
    case targetGameBlocked = "target_game_blocked"
    /// 〔게임 스위치 12-12〕 서버가 이 게임을 껐다(계약 CONTRACT-game-switch §4 — 새 판 시작만 막는다 · 거절 · 취소 · 판 중은 그대로).
    /// 그룹 막기(`game_blocked`)보다 먼저 온다. 글은 `GameSwitchText.off` — 받으면 `GameBlockHook` 이 스위치를 다시 읽게 한다.
    case gameOff = "game_off"
    case unknown

    package init(from decoder: any Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = YutRPCStatus(rawValue: raw) ?? .unknown
    }
}

/// 사람 한 줄(서버 person__card — 그룹 밖이면 별명 · 캐릭터만, 나머지는 null). 로비 사람 목록은 근무 · 대국 · 문 칸이 더 붙는다.
package nonisolated struct YutPerson: Decodable, Equatable, Hashable, Sendable {
    package var userId: String?
    package var displayName: String?
    package var character: String?
    package var avatarUrl: String?
    package var statusMessage: String?
    package var focusMode: Bool?
    package var center: String?
    package var badge: String?
    package var isWorking: Bool?
    package var inMatch: Bool?
    package var capable: Bool?

    /// 〔GGL §6-1〕 이 사람은 이 게임을 못 한다(그가 든 그룹이 막음 — 켜짐일 때만 · 그룹 이름 없음). **목록에서 빼지 않는다** —
    /// 화면은 흐리게 · '이 게임 못 함'(`GameBlockText.lobbyUserBlocked`) · 신청 단추를 막는다. 칸이 없으면 막지 않음.
    package var gameBlocked: Bool?

    /// 방장이 [부르기]를 누를 수 있나 — 업데이트가 필요하지 않고(칸 없음 = 됨) · 대결 중이 아니고 · 이 게임을 못 하는 사람이 아님
    /// (안드로이드 판 14 `YutPerson.canBeInvited` 와 같은 판정 — 칸이 없으면 막지 않는다).
    package var canBeInvited: Bool { capable != false && inMatch != true && gameBlocked != true }

    package init(userId: String?, displayName: String?, character: String? = nil, avatarUrl: String? = nil,
                 isWorking: Bool? = nil, inMatch: Bool? = nil, capable: Bool? = nil, focusMode: Bool? = nil) {
        self.userId = userId
        self.displayName = displayName
        self.character = character
        self.avatarUrl = avatarUrl
        self.isWorking = isWorking
        self.inMatch = inMatch
        self.capable = capable
        self.focusMode = focusMode
    }

    package var name: String { (displayName?.isEmpty == false ? displayName : nil) ?? YutNoticeText.someone }
}

package nonisolated struct YutRoomMember: Decodable, Equatable, Hashable, Sendable {
    package var user: YutPerson?
    package var state: String
    package var isHost: Bool?

    package init(user: YutPerson?, state: String, isHost: Bool? = nil) {
        self.user = user
        self.state = state
        self.isHost = isHost
    }
}

/// 방 한 줄(로비의 받은 초대 · 공개 방 · 내 방).
package nonisolated struct YutRoom: Decodable, Equatable, Hashable, Sendable, Identifiable {
    package var id: String
    package var status: String
    package var isPublic: Bool?
    package var seatsMax: Int?
    package var teams: Bool?
    package var host: YutPerson?
    package var joinedCount: Int?
    package var createdAtMs: Double?
    package var expiresAtMs: Double?
    package var members: [YutRoomMember]?

    package init(id: String, status: String = "forming", isPublic: Bool? = nil, seatsMax: Int? = nil, teams: Bool? = nil,
                 host: YutPerson? = nil, joinedCount: Int? = nil, expiresAtMs: Double? = nil, members: [YutRoomMember]? = nil) {
        self.id = id
        self.status = status
        self.isPublic = isPublic
        self.seatsMax = seatsMax
        self.teams = teams
        self.host = host
        self.joinedCount = joinedCount
        self.expiresAtMs = expiresAtMs
        self.members = members
    }
}

package nonisolated struct YutSeatRow: Decodable, Equatable, Hashable, Sendable {
    package var seatNo: Int
    package var side: Int
    package var user: YutPerson?
    package var away: Bool?
    package var awayReason: String?
    package var timeoutStreak: Int?
    package var finalRank: Int?
    package var isWinner: Bool?

    package init(seatNo: Int, side: Int, user: YutPerson?, away: Bool? = false, finalRank: Int? = nil, isWinner: Bool? = nil) {
        self.seatNo = seatNo
        self.side = side
        self.user = user
        self.away = away
        self.finalRank = finalRank
        self.isWinner = isWinner
    }
}

package nonisolated struct YutWirePiece: Decodable, Equatable, Hashable, Sendable {
    package var pos: Int
    package var prev: Int?
}

/// 서버 legal 한 줄 · move 응답(yut__legal 모양).
package nonisolated struct YutWireMove: Decodable, Equatable, Hashable, Sendable {
    package var result: Int
    package var piece: Int
    package var from: Int?
    package var to: Int
    package var toPrev: Int?
    package var group: [Int]?
    package var captures: [YutCapturedPiece]?
    package var stacks: [Int]?
    package var side: Int?
    package var auto: Bool?

    package init(result: Int, piece: Int, from: Int? = nil, to: Int, toPrev: Int? = -1, group: [Int]? = nil,
                 captures: [YutCapturedPiece]? = nil, stacks: [Int]? = nil) {
        self.result = result
        self.piece = piece
        self.from = from
        self.to = to
        self.toPrev = toPrev
        self.group = group
        self.captures = captures
        self.stacks = stacks
    }

    package var throwValue: YutThrow? { YutThrow(rawValue: result) }
}

/// 공개 사건(throw · move · turn · away · back · start · end). pub 칸은 종류마다 다르다 — 아는 칸만 옵셔널로 읽는다.
package nonisolated struct YutEventPub: Decodable, Equatable, Hashable, Sendable {
    package var result: Int?
    package var roll: Int?
    package var auto: Bool?
    package var piece: Int?
    package var from: Int?
    package var to: Int?
    package var group: [Int]?
    package var captures: [YutCapturedPiece]?
    package var side: Int?
    package var winnerSide: Int?
    package var reason: String?
}

package nonisolated struct YutEvent: Decodable, Equatable, Hashable, Sendable {
    package var seq: Int
    package var kind: String
    package var seatNo: Int?
    package var pub: YutEventPub?
    package var atMs: Double?
}

package nonisolated struct YutReaction: Decodable, Equatable, Hashable, Sendable {
    package var seatNo: Int?
    package var key: String
    package var atMs: Double?
}

/// 방 · 판 state(yut__state). forming 이면 members 가, active · finished 면 seats · pieces 가 찬다.
package nonisolated struct YutMatchState: Decodable, Equatable, Sendable, Identifiable {
    package var id: String
    package var status: String
    package var isPublic: Bool?
    package var seatsMax: Int?
    package var teams: Bool?
    package var host: YutPerson?
    package var createdAtMs: Double?
    package var expiresAtMs: Double?
    package var startedAtMs: Double?
    package var finishedAtMs: Double?
    package var seq: Int
    package var players: Int?
    package var sides: Int?
    package var teamPlay: Bool?
    package var piecesPerSide: Int?
    package var phase: String?
    package var turnSeat: Int?
    package var turnIndex: Int?
    package var pending: [Int]?
    package var throwsLeft: Int?
    package var lastThrow: Int?
    package var decisionStartedAtMs: Double?
    package var dueAtMs: Double?
    package var decisionMs: Double?
    package var winnerSide: Int?
    package var endReason: String?
    package var mySeat: Int?
    package var mySide: Int?
    package var members: [YutRoomMember]?
    package var seats: [YutSeatRow]?
    package var pieces: [[YutWirePiece]]?
    package var legal: [YutWireMove]?
    package var events: [YutEvent]?
    package var reactions: [YutReaction]?

    package init(id: String, status: String, seq: Int = 0) {
        self.id = id
        self.status = status
        self.seq = seq
    }

    package var isForming: Bool { status == "forming" }
    package var isActive: Bool { status == "active" }
    package var isFinished: Bool { status == "finished" }
    package var isClosedRoom: Bool { status == "cancelled" || status == "expired" }
    package var isMyTurn: Bool { isActive && mySeat != nil && mySeat == turnSeat }
    package var isVoid: Bool { isFinished && (endReason == "void" || endReason == "limit") }

    /// 서버 판을 앱 규칙 모양으로 옮긴다(말판 그리기 · 화면 문구용). 방 단계면 nil.
    package var gameState: YutGameState? {
        guard let players, let pieces, !pieces.isEmpty else { return nil }
        let setup = YutSetup(players: players, teams: teamPlay ?? false, piecesPerSide: piecesPerSide ?? YutRules.piecesPerSide)
        var state = YutGameState(setup: setup, firstSeat: turnSeat ?? 0)
        for side in pieces.indices where side < state.pieces.count {
            for j in pieces[side].indices where j < state.pieces[side].count {
                state.pieces[side][j] = YutPiece(pos: pieces[side][j].pos, prev: pieces[side][j].prev ?? -1)
            }
        }
        state.turnSeat = turnSeat ?? 0
        state.turnIndex = turnIndex ?? 0
        state.pending = (pending ?? []).compactMap(YutThrow.init(rawValue:))
        state.throwsLeft = throwsLeft ?? 0
        state.lastThrow = lastThrow.flatMap(YutThrow.init(rawValue:))
        state.winnerSide = winnerSide
        switch (status, phase) {
        case ("active", "move"): state.phase = .moving
        case ("active", _): state.phase = .throwing
        default: state.phase = .finished
        }
        return state
    }

    package func seat(_ no: Int) -> YutSeatRow? { seats?.first { $0.seatNo == no } }

    package var turnPlayer: YutPerson? { turnSeat.flatMap { seat($0)?.user } }
}

package nonisolated struct YutRecord: Decodable, Equatable, Hashable, Sendable {
    package var games: Int
    package var wins: Int
    /// 순위 응답의 내 등수(보이는 줄끼리 매김). 로비 전적 · 아직 판이 없거나 전체 순위를 안 켰으면 nil.
    package var rank: Int?

    package init(games: Int, wins: Int, rank: Int? = nil) {
        self.games = games
        self.wins = wins
        self.rank = rank
    }
}

package nonisolated struct YutLobbyMe: Decodable, Equatable, Sendable {
    package var record: YutRecord?
    package var room: YutRoom?
    package var activeMatchId: String?
}

package nonisolated struct YutLobbyResponse: Decodable, Equatable, Sendable {
    package var status: YutRPCStatus
    package var serverNowMs: Double?
    package var roomTtlSeconds: Int?
    package var maxInvites: Int?
    package var decisionMs: Double?
    package var piecesPerSide: Int?
    package var me: YutLobbyMe?
    package var invites: [YutRoom]?
    package var publicRooms: [YutRoom]?
    package var users: [YutPerson]?

    package init(status: YutRPCStatus, me: YutLobbyMe? = nil, invites: [YutRoom]? = nil, publicRooms: [YutRoom]? = nil,
                 users: [YutPerson]? = nil) {
        self.status = status
        self.me = me
        self.invites = invites
        self.publicRooms = publicRooms
        self.users = users
    }
}

/// 쓰기 · state 응답 봉투.
package nonisolated struct YutActionResponse: Decodable, Equatable, Sendable {
    package var status: YutRPCStatus
    package var serverNowMs: Double?
    package var matchId: String?
    package var result: Int?
    package var move: YutWireMove?
    package var dropped: [String]?
    package var state: YutMatchState?

    package init(status: YutRPCStatus, state: YutMatchState? = nil, matchId: String? = nil, result: Int? = nil) {
        self.status = status
        self.state = state
        self.matchId = matchId
        self.result = result
    }
}

package nonisolated struct YutRankRow: Decodable, Equatable, Hashable, Sendable {
    package var rank: Int
    package var user: YutPerson?
    package var wins: Int
    package var games: Int
    package var isMe: Bool?
}

package nonisolated struct YutRankingResponse: Decodable, Equatable, Sendable {
    package var status: YutRPCStatus
    package var rows: [YutRankRow]?
    package var me: YutRecord?
}

// MARK: - 요청 본문(인자 이름 = SQL 인자 이름, `.convertToSnakeCase` 뒤)

package nonisolated struct YutProtocolRequest: Encodable, Equatable, Sendable {
    package var pProtocol = YutWire.protocolVersion
    package init() {}
}

/// 방은 1:1(2자리)만 — 대표 #d_Z2rb2dQABrTX. 자리 수 · 편 인자는 서버에 없다.
package nonisolated struct YutCreateRequest: Encodable, Equatable, Sendable {
    package var pProtocol = YutWire.protocolVersion
    package var pPublic: Bool
}

package nonisolated struct YutMatchRequest: Encodable, Equatable, Sendable {
    package var pProtocol = YutWire.protocolVersion
    package var pMatchId: String
}

package nonisolated struct YutInviteRequest: Encodable, Equatable, Sendable {
    package var pProtocol = YutWire.protocolVersion
    package var pMatchId: String
    package var pUserId: String
}

package nonisolated struct YutStateRequest: Encodable, Equatable, Sendable {
    package var pProtocol = YutWire.protocolVersion
    package var pMatchId: String
    package var pSinceSeq: Int
}

package nonisolated struct YutThrowRequest: Encodable, Equatable, Sendable {
    package var pProtocol = YutWire.protocolVersion
    package var pMatchId: String
    package var pSeq: Int
}

package nonisolated struct YutMoveRequest: Encodable, Equatable, Sendable {
    package var pProtocol = YutWire.protocolVersion
    package var pMatchId: String
    package var pSeq: Int
    package var pResult: Int
    package var pPiece: Int
}

package nonisolated struct YutReactRequest: Encodable, Equatable, Sendable {
    package var pProtocol = YutWire.protocolVersion
    package var pMatchId: String
    package var pKey: String
}

/// 계약 판 1 §13-6 G 서명 `(p_protocol, p_scope, p_team_id)`. 범위 · 그룹은 값이 있을 때만 싣는다(§13-6 F) —
/// 비우면 서버가 legacy 규칙(켜기 전) · 'group'(켠 뒤)으로 답한다.
package nonisolated struct YutRankingRequest: Encodable, Equatable, Sendable {
    package var pProtocol = YutWire.protocolVersion
    package var pScope: String?
    package var pTeamId: String?

    package init(scope: String? = nil, teamID: String? = nil) {
        pScope = scope
        pTeamId = teamID
    }
}

// MARK: - 서비스 호출(몸통은 공용 duelRPC 하나)

extension SupabaseWorkService {
    package func yutLobby(accessToken: String) async throws -> YutLobbyResponse {
        try await yutCall(.lobby, body: YutProtocolRequest(), accessToken: accessToken)
    }

    package func yutCreate(accessToken: String, isPublic: Bool) async throws -> YutActionResponse {
        try await yutCall(.create, body: YutCreateRequest(pPublic: isPublic), accessToken: accessToken)
    }

    package func yutInvite(accessToken: String, matchID: String, userID: String) async throws -> YutActionResponse {
        try await yutCall(.invite, body: YutInviteRequest(pMatchId: matchID, pUserId: userID), accessToken: accessToken)
    }

    package func yutJoin(accessToken: String, matchID: String) async throws -> YutActionResponse {
        try await yutCall(.join, body: YutMatchRequest(pMatchId: matchID), accessToken: accessToken)
    }

    package func yutDecline(accessToken: String, matchID: String) async throws -> YutActionResponse {
        try await yutCall(.decline, body: YutMatchRequest(pMatchId: matchID), accessToken: accessToken)
    }

    /// forming 이면 방에서 나가기(방장이면 방 닫기) · active 면 **자리 비움**(Y-15, 기권 아님).
    package func yutLeave(accessToken: String, matchID: String) async throws -> YutActionResponse {
        try await yutCall(.leave, body: YutMatchRequest(pMatchId: matchID), accessToken: accessToken)
    }

    package func yutStart(accessToken: String, matchID: String) async throws -> YutActionResponse {
        try await yutCall(.start, body: YutMatchRequest(pMatchId: matchID), accessToken: accessToken)
    }

    /// 상태(멤버 · 자리 주인 전용). 마감이 지났으면 서버가 따라잡기로 판을 민다.
    package func yutState(accessToken: String, matchID: String, sinceSeq: Int = 0) async throws -> YutActionResponse {
        try await yutCall(.state, body: YutStateRequest(pMatchId: matchID, pSinceSeq: sinceSeq), accessToken: accessToken)
    }

    package func yutThrow(accessToken: String, matchID: String, seq: Int) async throws -> YutActionResponse {
        try await yutCall(.throwSticks, body: YutThrowRequest(pMatchId: matchID, pSeq: seq), accessToken: accessToken)
    }

    package func yutMove(accessToken: String, matchID: String, seq: Int, result: Int, piece: Int) async throws -> YutActionResponse {
        try await yutCall(.move, body: YutMoveRequest(pMatchId: matchID, pSeq: seq, pResult: result, pPiece: piece),
                          accessToken: accessToken)
    }

    package func yutBack(accessToken: String, matchID: String) async throws -> YutActionResponse {
        try await yutCall(.back, body: YutMatchRequest(pMatchId: matchID), accessToken: accessToken)
    }

    package func yutReact(accessToken: String, matchID: String, key: String) async throws -> YutActionResponse {
        try await yutCall(.react, body: YutReactRequest(pMatchId: matchID, pKey: key), accessToken: accessToken)
    }

    package func yutRanking(accessToken: String, scope: String? = nil, teamID: String? = nil) async throws -> YutRankingResponse {
        try await yutCall(.ranking, body: YutRankingRequest(scope: scope, teamID: teamID), accessToken: accessToken)
    }

    private func yutCall<Body: Encodable, Response: Decodable>(
        _ rpc: YutWire.RPC, body: Body, accessToken: String
    ) async throws -> Response {
        try await duelRPC(rpc.rawValue, body: body, accessToken: accessToken, retriesDeadlockOnce: rpc.retriesDeadlockOnce)
    }
}
