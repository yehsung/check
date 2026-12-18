import Foundation

// 아잉 줄다리기 서버 와이어(tug/SPEC.md §2 · 서버 초안 tug/server/20261201130000_tug.sql §6).
// 앱 디코더는 `.convertFromSnakeCase` · 인코더는 `.convertToSnakeCase`(SupabaseWorkService) — 칸 이름은 그 변환 뒤 이름이다.
// 옵셔널 칸이 많다: 서버가 칸을 더해도 옛 앱이 깨지지 않게(계약 §0-4).

package nonisolated enum TugWire {
    package static let protocolVersion = 2

    package enum RPC: String, CaseIterable, Sendable {
        case lobby = "tug_lobby"
        case challenge = "tug_challenge"
        case cancel = "tug_cancel"
        case respond = "tug_respond"
        case report = "tug_report"
        case state = "tug_state"
        case resign = "tug_resign"
        case ranking = "tug_ranking"

        /// 쓰기 · 판정을 돌리는 조회는 교착을 한 번 다시 보낸다(로비 · 순위는 다음 계기가 다시 읽는다).
        package var retriesDeadlockOnce: Bool { self != .lobby && self != .ranking }
    }

    /// 실시간 초인종 이벤트 이름(서버 `realtime.send(…, 'tug', poke_topic(…), true)` 와 같은 글자).
    package static let broadcastEvent = "tug"
    /// 판 방송 토픽 접두사(서버 `'tug:' || 판 id`).
    package static let frameTopicPrefix = "tug:"
}

/// 서버 상태값. 모르는 값은 `.unknown`.
package nonisolated enum TugRPCStatus: String, Equatable, Hashable, Sendable, Decodable, CaseIterable {
    case ok
    case notSignedIn = "not_signed_in"
    case suspended
    case unsupportedClient = "unsupported_client"
    case invalid
    case blackout
    case targetFocused = "target_focused"
    case targetOutdated = "target_outdated"
    case busy
    case targetBusy = "target_busy"
    case alreadyPending = "already_pending"
    case insufficient
    case notFound = "not_found"
    case notPending = "not_pending"
    case expired
    case notActive = "not_active"
    case stale
    case otherDevice = "other_device"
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
        self = TugRPCStatus(rawValue: raw) ?? .unknown
    }
}

/// 판이 끝난 사유(서버 `end_reason`). 모르는 글자는 `.unknown`.
package nonisolated enum TugEndReason: String, Equatable, Sendable, Decodable {
    /// rounds = 세 판 두 판 승부로 끝남(승 · 패 · 비김 셋 다 — 프로토콜 2).
    case pull, time, resign, noShow = "no_show", abandoned, void, rounds, unknown

    package init(from decoder: any Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = TugEndReason(rawValue: raw) ?? .unknown
    }
}

// MARK: - 로비

package nonisolated struct TugPeerRow: Decodable, Equatable, Sendable {
    package var id: String
    package var displayName: String?
    package var character: String?

    package init(id: String, displayName: String? = nil, character: String? = nil) {
        self.id = id
        self.displayName = displayName
        self.character = character
    }
}

/// 신청 한 건(받은 것은 `from`, 보낸 것은 `to`).
package nonisolated struct TugInviteRow: Decodable, Equatable, Sendable, Identifiable {
    package var matchId: String
    package var from: TugPeerRow?
    package var to: TugPeerRow?
    package var stake: Int
    package var expiresAtMs: Double?

    package var id: String { matchId }
    package var peer: TugPeerRow? { from ?? to }

    package init(matchId: String, from: TugPeerRow? = nil, to: TugPeerRow? = nil, stake: Int, expiresAtMs: Double? = nil) {
        self.matchId = matchId
        self.from = from
        self.to = to
        self.stake = stake
        self.expiresAtMs = expiresAtMs
    }
}

package nonisolated struct TugUserRow: Decodable, Equatable, Sendable, Identifiable {
    package var id: String
    package var displayName: String?
    package var avatarUrl: String?
    package var character: String?
    package var isWorking: Bool?
    package var inMatch: Bool?
    package var capable: Bool?
    package var focusMode: Bool?

    /// 〔GGL §6-1〕 이 사람은 이 게임을 못 한다(그가 든 그룹이 막음 — 켜짐일 때만 · 그룹 이름 없음). **목록에서 빼지 않는다** —
    /// 화면은 흐리게 · '이 게임 못 함'(`GameBlockText.lobbyUserBlocked`) · 신청 단추를 막는다. 칸이 없으면 막지 않음.
    package var gameBlocked: Bool?

    package init(id: String, displayName: String? = nil, avatarUrl: String? = nil, character: String? = nil,
                 isWorking: Bool? = nil, inMatch: Bool? = nil, capable: Bool? = nil, focusMode: Bool? = nil) {
        self.id = id
        self.displayName = displayName
        self.avatarUrl = avatarUrl
        self.character = character
        self.isWorking = isWorking
        self.inMatch = inMatch
        self.capable = capable
        self.focusMode = focusMode
    }

    package var name: String { TugNoticeText.displayName(displayName) }
    package var canBeChallenged: Bool { (capable ?? false) && !(inMatch ?? false) && !(focusMode ?? false) && !(gameBlocked ?? false) }
}

package nonisolated struct TugLobbyMe: Decodable, Equatable, Sendable {
    package var rubyBalance: Int?
    package var wins: Int?
    package var losses: Int?
    package var draws: Int?
    package var activeMatchId: String?
    package var incoming: [TugInviteRow]?
    package var outgoing: TugInviteRow?

    package init(rubyBalance: Int? = nil, wins: Int? = nil, losses: Int? = nil, draws: Int? = nil, activeMatchId: String? = nil,
                 incoming: [TugInviteRow]? = nil, outgoing: TugInviteRow? = nil) {
        self.rubyBalance = rubyBalance
        self.wins = wins
        self.losses = losses
        self.draws = draws
        self.activeMatchId = activeMatchId
        self.incoming = incoming
        self.outgoing = outgoing
    }
}

package nonisolated struct TugLobbyResponse: Decodable, Equatable, Sendable {
    package var status: TugRPCStatus
    package var serverNowMs: Double?
    package var stakes: [Int]?
    package var beats: Int?
    package var line: Int?
    package var durationMs: Int?
    package var me: TugLobbyMe?
    package var users: [TugUserRow]?

    package init(status: TugRPCStatus, serverNowMs: Double? = nil, stakes: [Int]? = nil, beats: Int? = nil, line: Int? = nil,
                 durationMs: Int? = nil, me: TugLobbyMe? = nil, users: [TugUserRow]? = nil) {
        self.status = status
        self.serverNowMs = serverNowMs
        self.stakes = stakes
        self.beats = beats
        self.line = line
        self.durationMs = durationMs
        self.me = me
        self.users = users
    }

    /// 규칙 값이 이 앱의 TugRules 와 같은가(다르면 서버가 규칙을 바꾼 것 — 이 앱으로는 두지 않는다).
    package var rulesMatchApp: Bool {
        (beats ?? TugRules.beats) == TugRules.beats && (line ?? TugRules.line) == TugRules.line
            && (durationMs ?? TugRules.durationMs) == TugRules.durationMs
    }
}

// MARK: - 판

package nonisolated struct TugPlayerPayload: Decodable, Equatable, Sendable {
    package var id: String
    package var displayName: String?
    package var avatarUrl: String?
    package var character: String?
    package var ready: Bool?
    package var seq: Int?
    package var hits: [Int?]?
    package var extras: [Int]?
    package var lastSeenMs: Double?

    package init(id: String, displayName: String? = nil, avatarUrl: String? = nil, character: String? = nil, ready: Bool? = nil,
                 seq: Int? = nil, hits: [Int?]? = nil, extras: [Int]? = nil, lastSeenMs: Double? = nil) {
        self.id = id
        self.displayName = displayName
        self.avatarUrl = avatarUrl
        self.character = character
        self.ready = ready
        self.seq = seq
        self.hits = hits
        self.extras = extras
        self.lastSeenMs = lastSeenMs
    }

    package var name: String { TugNoticeText.displayName(displayName) }
}

package nonisolated struct TugFinalPayload: Decodable, Equatable, Sendable {
    /// 끝난 판 줄 자리 — **내 쪽이 +**.
    package var pos: Int?
    package var decidedBeat: Int?

    package init(pos: Int? = nil, decidedBeat: Int? = nil) {
        self.pos = pos
        self.decidedBeat = decidedBeat
    }
}

package nonisolated struct TugFramesRow: Decodable, Equatable, Sendable {
    package var on: Bool?
    package var topic: String?

    package init(on: Bool? = nil, topic: String? = nil) {
        self.on = on
        self.topic = topic
    }

    /// 열어도 되는 토픽(켜짐 · `tug:` 로 시작하고 뒤가 빈칸이 아님).
    package var activeTopic: String? {
        guard on == true, let topic, topic.hasPrefix(TugWire.frameTopicPrefix), topic.count > TugWire.frameTopicPrefix.count
        else { return nil }
        return topic
    }
}

package nonisolated struct TugStatePayload: Decodable, Equatable, Sendable {
    package var matchId: String
    package var status: String
    package var stake: Int?
    package var serverNowMs: Double?
    package var acceptedAtMs: Double?
    package var readyDeadlineMs: Double?
    package var startAtMs: Double?
    package var endAtMs: Double?
    package var graceEndMs: Double?
    package var finishedAtMs: Double?
    package var beats: Int?
    package var line: Int?
    package var durationMs: Int?
    package var reportMs: Int?
    package var countdownMs: Int?
    package var me: TugPlayerPayload?
    package var opponent: TugPlayerPayload?
    package var result: String?
    package var winner: String?
    package var endReason: TugEndReason?
    package var final: TugFinalPayload?
    package var myDevice: String?
    package var frames: TugFramesRow?
    package var rubyBalance: Int?
    /// 세 판 두 판(프로토콜 2) — 판 수(옛 판 1) · 지금 판 번호(1 부터) · 판 사이 쉼 · 끝난 판들(보는 사람 쪽: me · op · draw) ·
    /// 사유(pull · time) · 결판 박자 · 줄 자리(내 쪽 +).
    package var rounds: Int?
    package var roundNo: Int?
    package var roundBreakMs: Int?
    package var roundResults: [String]?
    package var roundReasons: [String]?
    package var roundBeats: [Int]?
    package var roundPos: [Int]?

    package init(matchId: String, status: String, stake: Int? = nil, serverNowMs: Double? = nil, acceptedAtMs: Double? = nil,
                 readyDeadlineMs: Double? = nil, startAtMs: Double? = nil, endAtMs: Double? = nil, graceEndMs: Double? = nil,
                 finishedAtMs: Double? = nil, beats: Int? = nil, line: Int? = nil, durationMs: Int? = nil, reportMs: Int? = nil,
                 countdownMs: Int? = nil, me: TugPlayerPayload? = nil, opponent: TugPlayerPayload? = nil, result: String? = nil,
                 winner: String? = nil, endReason: TugEndReason? = nil, final: TugFinalPayload? = nil, myDevice: String? = nil,
                 frames: TugFramesRow? = nil, rubyBalance: Int? = nil, rounds: Int? = nil, roundNo: Int? = nil,
                 roundBreakMs: Int? = nil, roundResults: [String]? = nil, roundReasons: [String]? = nil, roundBeats: [Int]? = nil,
                 roundPos: [Int]? = nil) {
        self.matchId = matchId
        self.status = status
        self.stake = stake
        self.serverNowMs = serverNowMs
        self.acceptedAtMs = acceptedAtMs
        self.readyDeadlineMs = readyDeadlineMs
        self.startAtMs = startAtMs
        self.endAtMs = endAtMs
        self.graceEndMs = graceEndMs
        self.finishedAtMs = finishedAtMs
        self.beats = beats
        self.line = line
        self.durationMs = durationMs
        self.reportMs = reportMs
        self.countdownMs = countdownMs
        self.me = me
        self.opponent = opponent
        self.result = result
        self.winner = winner
        self.endReason = endReason
        self.final = final
        self.myDevice = myDevice
        self.frames = frames
        self.rubyBalance = rubyBalance
        self.rounds = rounds
        self.roundNo = roundNo
        self.roundBreakMs = roundBreakMs
        self.roundResults = roundResults
        self.roundReasons = roundReasons
        self.roundBeats = roundBeats
        self.roundPos = roundPos
    }

    package var isPending: Bool { status == "pending" }
    /// 지금 판 번호(옛 판 · 모르면 1).
    package var currentRound: Int { max(1, roundNo ?? 1) }
    /// 끝난 판들(내 쪽) — 모르는 글자는 건너뛴다.
    package var roundOutcomes: [TugOutcome] {
        (roundResults ?? []).compactMap { $0 == "me" ? .win : ($0 == "op" ? .loss : ($0 == "draw" ? .draw : nil)) }
    }
    package var isActive: Bool { status == "active" }
    package var isFinished: Bool { status == "finished" }
    package var isClosedInvite: Bool { ["declined", "cancelled", "expired"].contains(status) }
    package var isOtherDevice: Bool { myDevice == "other" }
}

package nonisolated struct TugActionResponse: Decodable, Equatable, Sendable {
    package var status: TugRPCStatus
    package var matchId: String?
    package var expiresAtMs: Double?
    package var serverNowMs: Double?
    package var stakes: [Int]?
    package var need: Int?
    package var have: Int?
    package var side: String?
    package var accepted: Bool?
    package var matchStatus: String?
    package var state: TugStatePayload?

    package init(status: TugRPCStatus, matchId: String? = nil, expiresAtMs: Double? = nil, serverNowMs: Double? = nil,
                 stakes: [Int]? = nil, need: Int? = nil, have: Int? = nil, side: String? = nil, accepted: Bool? = nil,
                 matchStatus: String? = nil, state: TugStatePayload? = nil) {
        self.status = status
        self.matchId = matchId
        self.expiresAtMs = expiresAtMs
        self.serverNowMs = serverNowMs
        self.stakes = stakes
        self.need = need
        self.have = have
        self.side = side
        self.accepted = accepted
        self.matchStatus = matchStatus
        self.state = state
    }
}

// MARK: - 순위

package nonisolated struct TugRankingRow: Decodable, Equatable, Sendable, Identifiable {
    package var rank: Int
    package var id: String
    package var displayName: String?
    package var avatarUrl: String?
    package var character: String?
    package var wins: Int
    package var losses: Int
    package var draws: Int
    package var points: Int

    package init(rank: Int, id: String, displayName: String? = nil, avatarUrl: String? = nil, character: String? = nil,
                 wins: Int, losses: Int, draws: Int, points: Int) {
        self.rank = rank
        self.id = id
        self.displayName = displayName
        self.avatarUrl = avatarUrl
        self.character = character
        self.wins = wins
        self.losses = losses
        self.draws = draws
        self.points = points
    }

    package var name: String { TugNoticeText.displayName(displayName) }
}

package nonisolated struct TugRankingMe: Decodable, Equatable, Sendable {
    package var rank: Int?
    package var wins: Int?
    package var losses: Int?
    package var draws: Int?
    package var points: Int?
}

package nonisolated struct TugRankingResponse: Decodable, Equatable, Sendable {
    package var status: TugRPCStatus
    package var serverNowMs: Double?
    package var recordSinceMs: Double?
    package var me: TugRankingMe?
    package var rows: [TugRankingRow]?

    package init(status: TugRPCStatus, serverNowMs: Double? = nil, recordSinceMs: Double? = nil, me: TugRankingMe? = nil,
                 rows: [TugRankingRow]? = nil) {
        self.status = status
        self.serverNowMs = serverNowMs
        self.recordSinceMs = recordSinceMs
        self.me = me
        self.rows = rows
    }
}

// MARK: - 요청 몸

package nonisolated struct TugLobbyRequest: Encodable, Equatable, Sendable {
    package var pProtocol = TugWire.protocolVersion
    package var pUsers: Bool
    package init(pUsers: Bool) { self.pUsers = pUsers }
}

package nonisolated struct TugChallengeRequest: Encodable, Equatable, Sendable {
    package var pProtocol = TugWire.protocolVersion
    package var pOpponent: String
    package var pStake: Int
    package init(pOpponent: String, pStake: Int) {
        self.pOpponent = pOpponent
        self.pStake = pStake
    }
}

package nonisolated struct TugMatchRequest: Encodable, Equatable, Sendable {
    package var pProtocol = TugWire.protocolVersion
    package var pMatchId: String
    package init(pMatchId: String) { self.pMatchId = pMatchId }
}

package nonisolated struct TugRespondRequest: Encodable, Equatable, Sendable {
    package var pProtocol = TugWire.protocolVersion
    package var pMatchId: String
    package var pAccept: Bool
    package init(pMatchId: String, pAccept: Bool) {
        self.pMatchId = pMatchId
        self.pAccept = pAccept
    }
}

/// 보고 — 박자 0 부터의 누계 배열(같은 길이). null = 그 박자는 안 누름.
package nonisolated struct TugReportRequest: Encodable, Equatable, Sendable {
    package var pProtocol = TugWire.protocolVersion
    package var pMatchId: String
    package var pSeq: Int
    package var pHits: [Int?]
    package var pExtras: [Int]
    /// 지금 판 번호(프로토콜 2 — 서버는 다른 판의 보고를 쓰지 않는다).
    package var pRound: Int

    package init(pMatchId: String, pSeq: Int, pHits: [Int?], pExtras: [Int], pRound: Int = 1) {
        self.pMatchId = pMatchId
        self.pSeq = pSeq
        self.pHits = pHits
        self.pExtras = pExtras
        self.pRound = pRound
    }

    // 배열 안 null 을 지우지 않고 실어야 한다(합성 인코더는 [Int?] 의 nil 을 null 로 적는다 — 명시적으로 둔다).
    private enum CodingKeys: String, CodingKey { case pProtocol, pMatchId, pSeq, pHits, pExtras, pRound }
    package func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(pProtocol, forKey: .pProtocol)
        try c.encode(pMatchId, forKey: .pMatchId)
        try c.encode(pSeq, forKey: .pSeq)
        var hits = c.nestedUnkeyedContainer(forKey: .pHits)
        for hit in pHits {
            if let hit { try hits.encode(hit) } else { try hits.encodeNil() }
        }
        try c.encode(pExtras, forKey: .pExtras)
        try c.encode(pRound, forKey: .pRound)
    }
}

package nonisolated struct TugRankingRequest: Encodable, Equatable, Sendable {
    package var pProtocol = TugWire.protocolVersion
    package var pScope: String?
    package var pTeamId: String?
    package init(pScope: String? = nil, pTeamId: String? = nil) {
        self.pScope = pScope
        self.pTeamId = pTeamId
    }

    private enum CodingKeys: String, CodingKey { case pProtocol, pScope, pTeamId }
    // 범위 · 그룹은 값이 있을 때만 싣는다(계약 §13-6 F '새 키는 값이 있을 때만').
    package func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(pProtocol, forKey: .pProtocol)
        try c.encodeIfPresent(pScope, forKey: .pScope)
        try c.encodeIfPresent(pTeamId, forKey: .pTeamId)
    }
}

// MARK: - 호출

extension SupabaseWorkService {
    package func tugLobby(accessToken: String, users: Bool) async throws -> TugLobbyResponse {
        try await tugCall(.lobby, body: TugLobbyRequest(pUsers: users), accessToken: accessToken)
    }

    package func tugChallenge(accessToken: String, opponentID: String, stake: Int) async throws -> TugActionResponse {
        try await tugCall(.challenge, body: TugChallengeRequest(pOpponent: opponentID, pStake: stake), accessToken: accessToken)
    }

    package func tugCancel(accessToken: String, matchID: String) async throws -> TugActionResponse {
        try await tugCall(.cancel, body: TugMatchRequest(pMatchId: matchID), accessToken: accessToken)
    }

    package func tugRespond(accessToken: String, matchID: String, accept: Bool) async throws -> TugActionResponse {
        try await tugCall(.respond, body: TugRespondRequest(pMatchId: matchID, pAccept: accept), accessToken: accessToken)
    }

    package func tugReport(accessToken: String, matchID: String, seq: Int, hits: [Int?], extras: [Int],
                           round: Int = 1) async throws -> TugActionResponse {
        try await tugCall(.report, body: TugReportRequest(pMatchId: matchID, pSeq: seq, pHits: hits, pExtras: extras, pRound: round),
                          accessToken: accessToken)
    }

    package func tugState(accessToken: String, matchID: String) async throws -> TugActionResponse {
        try await tugCall(.state, body: TugMatchRequest(pMatchId: matchID), accessToken: accessToken)
    }

    package func tugResign(accessToken: String, matchID: String) async throws -> TugActionResponse {
        try await tugCall(.resign, body: TugMatchRequest(pMatchId: matchID), accessToken: accessToken)
    }

    package func tugRanking(accessToken: String, scope: String? = nil, teamID: String? = nil) async throws -> TugRankingResponse {
        try await tugCall(.ranking, body: TugRankingRequest(pScope: scope, pTeamId: teamID), accessToken: accessToken)
    }

    private func tugCall<Body: Encodable, Response: Decodable>(
        _ rpc: TugWire.RPC, body: Body, accessToken: String
    ) async throws -> Response {
        try await duelRPC(rpc.rawValue, body: body, accessToken: accessToken, retriesDeadlockOnce: rpc.retriesDeadlockOnce)
    }
}
