import Foundation

// 아잉 언덕 드라이브 1:1 유령 경주(내부 이름 hill_duel) 서버 와이어 — 정본 계약
// `.claude/minigames-1206/hill/server/CONTRACT-hill-duel.md`(v1, 서버 초안 `20261206125522_hill_duel.sql`, 운영 미적용).
// 앱 디코더는 `.convertFromSnakeCase` · 인코더는 `.convertToSnakeCase`(SupabaseWorkService) — 칸 이름은 그 변환 뒤 이름이다.
//
// 규약(길건너 · 줄다리기 와이어 그대로):
//  ① status 만 필수, 나머지는 전부 Optional — 서버가 칸을 더해도 옛 앱이 깨지지 않게.
//  ② 모르는 status · end_reason 은 `.unknown` 으로 접는다(문구는 `HillDuelNoticeText` 한 곳).
//  ③ 시각은 전부 epoch 밀리초(Double). 판정 시각은 서버 시계다 — 기기 시계 보정은 스토어 몫.
//  ④ 요청 본문에 `p_protocol` 을 언제나 싣는다(PostgREST 는 본문의 키 집합으로 함수를 고른다).
//  ⑤ 판 규칙 값(씨앗 · 결승 · 판 길이 · 판 번호)은 서버가 판 행에 굳힌 값을 쓴다 — 앱 상수로 판정하지 않는다(계약 §2).

package nonisolated enum HillDuelWire {
    package static let protocolVersion = 1

    package enum RPC: String, CaseIterable, Sendable {
        case lobby = "hill_duel_lobby"
        case challenge = "hill_duel_challenge"
        case cancel = "hill_duel_cancel"
        case respond = "hill_duel_respond"
        case report = "hill_duel_report"
        case state = "hill_duel_state"
        case resign = "hill_duel_resign"
        case ranking = "hill_duel_ranking"

        /// 쓰기 · 판정을 돌리는 조회는 교착(40P01)을 한 번 다시 보낸다(로비 · 순위는 다음 계기가 다시 읽는다).
        package var retriesDeadlockOnce: Bool { self != .lobby && self != .ranking }
    }

    /// 맥 문(서버 `hill_duel_min_build()` — PUBLIC 실행 상수). 이 앱 build 가 이 값 이상이어야 입구가 선다(능력 협상).
    package static let doorRPC = "hill_duel_min_build"
    /// 아이폰 문(서버 `hill_duel_ios_min_build()` — 계약 §11 '문 넷' 중 하나 · PUBLIC 실행 상수). 폰은 맥 문이 아니라 이 문을 읽는다
    /// (`HillDuelStore.doorRPCName` — 폰 앱 모델이 바꿔 끼운다). 아이폰 build 가 이 값 이상이어야 게임 탭 카드 · 받은 신청 · 배지가 선다.
    package static let iosDoorRPC = "hill_duel_ios_min_build"

    /// 실시간 초인종 이벤트 이름(서버 `realtime.send(…, 'hill_duel', poke_topic(…), true)` 와 같은 글자).
    package static let broadcastEvent = "hill_duel"
    /// 판 방송 토픽 접두사(서버 `'hill_duel:' || 판 id`).
    package static let frameTopicPrefix = "hill_duel:"
    /// 대기방 게임 id(`duel_room_open('hill_duel', …)`).
    package static let roomGame = "hill_duel"

    /// 이 앱 엔진의 판 번호(신청 · 수락 인자). 서버 · 상대와 다르면 `version_mismatch`.
    package static var terrainVersion: Int { HillTerrain.hillTerrainVersion }
    package static var physicsVersion: Int { HillCar.hillPhysicsVersion }
}

/// 서버 상태값(계약 §3 표). 모르는 값은 `.unknown`.
package nonisolated enum HillDuelRPCStatus: String, Equatable, Hashable, Sendable, Decodable, CaseIterable {
    case ok
    case notSignedIn = "not_signed_in"
    case suspended
    case unsupportedClient = "unsupported_client"
    case versionMismatch = "version_mismatch"
    case invalid
    case blackout
    case targetFocused = "target_focused"
    case targetOutdated = "target_outdated"
    case busy
    case targetBusy = "target_busy"
    case alreadyPending = "already_pending"
    case insufficient
    case notPending = "not_pending"
    case expired
    case notActive = "not_active"
    case stale
    case otherDevice = "other_device"
    case notFound = "not_found"
    /// 〔GGL v2 §6〕 나와 이 사람이 함께 든 그룹이 이 게임(키 `hill`)을 막았다(같은 그룹 사람끼리 — 보는 사람 기준 · 그룹 이름은 응답에 없다). 켜짐일 때만 온다.
    /// 신청(`hill_duel_challenge`) · 수락(`hill_duel_respond`)에서. 글은 `GameBlockText` — 받으면 `team_mine` 을 다시 읽는다(스토어 `gameBlockHook`).
    case gameBlocked = "game_blocked"
    /// 〔GGL v1 이름 — v2 서버는 보내지 않는다〕 옛 서버가 보내도 `game_blocked` 와 같은 글(`GameBlockText.targetBlocked`).
    case targetGameBlocked = "target_game_blocked"
    /// 〔게임 스위치 12-12〕 서버가 이 게임을 껐다(계약 CONTRACT-game-switch §4 — 새 판 시작만 막는다 · 거절 · 취소 · 판 중은 그대로).
    /// 그룹 막기(`game_blocked`)보다 먼저 온다. 글은 `GameSwitchText.off` — 받으면 `GameBlockHook` 이 스위치를 다시 읽게 한다.
    case gameOff = "game_off"
    case unknown

    package init(from decoder: any Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = HillDuelRPCStatus(rawValue: raw) ?? .unknown
    }
}

/// 판이 끝난 사유(서버 `end_reason`). 모르는 글자는 `.unknown`.
package nonisolated enum HillDuelEndReason: String, Equatable, Sendable, Decodable {
    case goal, time, fuel, resign, disconnect, noShow = "no_show", abandoned, void, unknown

    package init(from decoder: any Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = HillDuelEndReason(rawValue: raw) ?? .unknown
    }

    /// 전적 · 루비가 움직이지 않는 끝(무효 · 둘 다 안 옴).
    package var isVoidLike: Bool { self == .noShow || self == .void }
}

// MARK: - 로비

package nonisolated struct HillDuelPeerRow: Decodable, Equatable, Sendable {
    package var id: String
    package var displayName: String?
    package var avatarUrl: String?
    package var character: String?

    package init(id: String, displayName: String? = nil, avatarUrl: String? = nil, character: String? = nil) {
        self.id = id
        self.displayName = displayName
        self.avatarUrl = avatarUrl
        self.character = character
    }

    package var name: String { HillDuelNoticeText.displayName(displayName) }
}

/// 신청 한 건(받은 것은 `from`, 보낸 것은 `to`). 판 번호 둘은 **신청한 앱의 엔진 값**이다.
package nonisolated struct HillDuelInviteRow: Decodable, Equatable, Sendable, Identifiable {
    package var matchId: String
    package var from: HillDuelPeerRow?
    package var to: HillDuelPeerRow?
    package var stake: Int
    package var expiresAtMs: Double?
    package var terrainVersion: Int?
    package var physicsVersion: Int?

    package var id: String { matchId }
    package var peer: HillDuelPeerRow? { from ?? to }

    package init(matchId: String, from: HillDuelPeerRow? = nil, to: HillDuelPeerRow? = nil, stake: Int, expiresAtMs: Double? = nil,
                 terrainVersion: Int? = nil, physicsVersion: Int? = nil) {
        self.matchId = matchId
        self.from = from
        self.to = to
        self.stake = stake
        self.expiresAtMs = expiresAtMs
        self.terrainVersion = terrainVersion
        self.physicsVersion = physicsVersion
    }

    /// 이 앱 엔진으로 받을 수 있는 신청인가(판 번호가 비었으면 서버 지금 값 = 이 앱 값으로 본다 — 서버가 수락 때 다시 잰다).
    package var matchesThisApp: Bool {
        (terrainVersion ?? HillDuelWire.terrainVersion) == HillDuelWire.terrainVersion
            && (physicsVersion ?? HillDuelWire.physicsVersion) == HillDuelWire.physicsVersion
    }
}

package nonisolated struct HillDuelUserRow: Decodable, Equatable, Sendable, Identifiable {
    package var id: String
    package var displayName: String?
    package var avatarUrl: String?
    package var character: String?
    package var isWorking: Bool?
    package var inMatch: Bool?
    package var capable: Bool?
    package var focusMode: Bool?
    /// 〔GGL §6-1〕 이 사람은 이 게임을 못 한다(그가 든 그룹이 막음 — 서버 `game__lobby_mark` · 켜짐일 때만 · 그룹 이름 없음).
    /// **목록에서 빼지 않는다** — 스토어가 맨 뒤로 보내고(`HillDuelStore.visibleUsers`) 화면은 흐리게 · '이 게임 못 함' · 신청 꺼짐. 칸이 없으면 막지 않음.
    package var gameBlocked: Bool?

    package init(id: String, displayName: String? = nil, avatarUrl: String? = nil, character: String? = nil,
                 isWorking: Bool? = nil, inMatch: Bool? = nil, capable: Bool? = nil, focusMode: Bool? = nil,
                 gameBlocked: Bool? = nil) {
        self.id = id
        self.displayName = displayName
        self.avatarUrl = avatarUrl
        self.character = character
        self.isWorking = isWorking
        self.inMatch = inMatch
        self.capable = capable
        self.focusMode = focusMode
        self.gameBlocked = gameBlocked
    }

    package var name: String { HillDuelNoticeText.displayName(displayName) }
    /// 〔GGL〕 이 게임을 못 하는 사람인가(칸이 없으면 거짓 — 스위치 꺼짐 · 옛 서버).
    package var isGameBlocked: Bool { gameBlocked ?? false }
    /// 서버 `capable` 이 nil 이면 못 하는 사람으로 읽는다(옛 서버 · 빠진 칸). 〔GGL〕 이 게임을 못 하는 사람도 뺀다.
    package var canBeChallenged: Bool { (capable ?? false) && !(inMatch ?? false) && !(focusMode ?? false) && !isGameBlocked }
}

extension HillDuelUserRow {
    private enum CodingKeys: String, CodingKey {
        case id, displayName, avatarUrl, character, isWorking, inMatch, capable, focusMode, gameBlocked
    }

    /// 〔GGL〕 `game_blocked` 는 너그럽게 읽는다 — 칸이 없거나 이상한 값이어도 그 칸만 버린다(사람 줄 · 로비 전체를 버리지 않게).
    /// 다른 칸은 전과 같다(`id` 는 꼭 · 나머지는 있으면).
    package init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(id: try c.decode(String.self, forKey: .id),
                  displayName: try c.decodeIfPresent(String.self, forKey: .displayName),
                  avatarUrl: try c.decodeIfPresent(String.self, forKey: .avatarUrl),
                  character: try c.decodeIfPresent(String.self, forKey: .character),
                  isWorking: try c.decodeIfPresent(Bool.self, forKey: .isWorking),
                  inMatch: try c.decodeIfPresent(Bool.self, forKey: .inMatch),
                  capable: try c.decodeIfPresent(Bool.self, forKey: .capable),
                  focusMode: try c.decodeIfPresent(Bool.self, forKey: .focusMode),
                  gameBlocked: (try? c.decodeIfPresent(Bool.self, forKey: .gameBlocked)) ?? nil)
    }
}

package nonisolated struct HillDuelLobbyMe: Decodable, Equatable, Sendable {
    package var rubyBalance: Int?
    package var wins: Int?
    package var losses: Int?
    package var draws: Int?
    package var activeMatchId: String?
    package var incoming: [HillDuelInviteRow]?
    package var outgoing: HillDuelInviteRow?

    package init(rubyBalance: Int? = nil, wins: Int? = nil, losses: Int? = nil, draws: Int? = nil, activeMatchId: String? = nil,
                 incoming: [HillDuelInviteRow]? = nil, outgoing: HillDuelInviteRow? = nil) {
        self.rubyBalance = rubyBalance
        self.wins = wins
        self.losses = losses
        self.draws = draws
        self.activeMatchId = activeMatchId
        self.incoming = incoming
        self.outgoing = outgoing
    }
}

package nonisolated struct HillDuelLobbyResponse: Decodable, Equatable, Sendable {
    package var status: HillDuelRPCStatus
    package var serverNowMs: Double?
    package var stakes: [Int]?
    package var goalM: Int?
    package var limitS: Int?
    package var terrainVersion: Int?
    package var physicsVersion: Int?
    package var me: HillDuelLobbyMe?
    package var users: [HillDuelUserRow]?

    package init(status: HillDuelRPCStatus, serverNowMs: Double? = nil, stakes: [Int]? = nil, goalM: Int? = nil, limitS: Int? = nil,
                 terrainVersion: Int? = nil, physicsVersion: Int? = nil, me: HillDuelLobbyMe? = nil, users: [HillDuelUserRow]? = nil) {
        self.status = status
        self.serverNowMs = serverNowMs
        self.stakes = stakes
        self.goalM = goalM
        self.limitS = limitS
        self.terrainVersion = terrainVersion
        self.physicsVersion = physicsVersion
        self.me = me
        self.users = users
    }

    /// 서버 지금 판 번호가 이 앱 엔진과 같은가(다르면 신청 · 수락 단추가 "업데이트 필요" — 계약 §6-7).
    package var versionsMatchApp: Bool {
        (terrainVersion ?? HillDuelWire.terrainVersion) == HillDuelWire.terrainVersion
            && (physicsVersion ?? HillDuelWire.physicsVersion) == HillDuelWire.physicsVersion
    }
}

// MARK: - 판

package nonisolated struct HillDuelPlayerPayload: Decodable, Equatable, Sendable {
    package var id: String
    package var displayName: String?
    package var avatarUrl: String?
    package var character: String?
    package var ready: Bool?
    package var seq: Int?
    package var distM: Int?
    package var goalAtMs: Double?
    package var outAtMs: Double?
    package var lastSeenMs: Double?

    package init(id: String, displayName: String? = nil, avatarUrl: String? = nil, character: String? = nil, ready: Bool? = nil,
                 seq: Int? = nil, distM: Int? = nil, goalAtMs: Double? = nil, outAtMs: Double? = nil, lastSeenMs: Double? = nil) {
        self.id = id
        self.displayName = displayName
        self.avatarUrl = avatarUrl
        self.character = character
        self.ready = ready
        self.seq = seq
        self.distM = distM
        self.goalAtMs = goalAtMs
        self.outAtMs = outAtMs
        self.lastSeenMs = lastSeenMs
    }

    package var name: String { HillDuelNoticeText.displayName(displayName) }
}

/// 끝난 판의 굳은 거리(내 관점). 결과 카드는 이것만 쓴다.
package nonisolated struct HillDuelFinalPayload: Decodable, Equatable, Sendable {
    package var meM: Int?
    package var opponentM: Int?

    package init(meM: Int? = nil, opponentM: Int? = nil) {
        self.meM = meM
        self.opponentM = opponentM
    }
}

package nonisolated struct HillDuelFramesRow: Decodable, Equatable, Sendable {
    package var on: Bool?
    package var topic: String?

    package init(on: Bool? = nil, topic: String? = nil) {
        self.on = on
        self.topic = topic
    }

    /// 열어도 되는 토픽(켜짐 · `hill_duel:` 로 시작하고 뒤가 빈칸이 아님).
    package var activeTopic: String? {
        guard on == true, let topic, HillDuelFrameWire.isFrameTopic(topic) else { return nil }
        return topic
    }
}

package nonisolated struct HillDuelStatePayload: Decodable, Equatable, Sendable {
    package var matchId: String
    package var status: String
    package var stake: Int?
    package var seed: UInt64?
    package var terrainVersion: Int?
    package var physicsVersion: Int?
    package var goalM: Int?
    package var limitS: Int?
    package var serverNowMs: Double?
    package var acceptedAtMs: Double?
    package var readyDeadlineMs: Double?
    package var startAtMs: Double?
    package var endAtMs: Double?
    package var graceEndMs: Double?
    package var finishedAtMs: Double?
    package var reportMs: Int?
    package var checkpointMs: Int?
    package var silenceMs: Int?
    package var countdownMs: Int?
    package var frameMs: Int?
    package var me: HillDuelPlayerPayload?
    package var opponent: HillDuelPlayerPayload?
    package var result: String?
    package var winner: String?
    package var endReason: HillDuelEndReason?
    package var final: HillDuelFinalPayload?
    package var myDevice: String?
    package var frames: HillDuelFramesRow?
    package var rubyBalance: Int?

    package init(matchId: String, status: String, stake: Int? = nil, seed: UInt64? = nil, terrainVersion: Int? = nil,
                 physicsVersion: Int? = nil, goalM: Int? = nil, limitS: Int? = nil, serverNowMs: Double? = nil,
                 acceptedAtMs: Double? = nil, readyDeadlineMs: Double? = nil, startAtMs: Double? = nil, endAtMs: Double? = nil,
                 graceEndMs: Double? = nil, finishedAtMs: Double? = nil, reportMs: Int? = nil, checkpointMs: Int? = nil,
                 silenceMs: Int? = nil, countdownMs: Int? = nil, frameMs: Int? = nil, me: HillDuelPlayerPayload? = nil,
                 opponent: HillDuelPlayerPayload? = nil, result: String? = nil, winner: String? = nil,
                 endReason: HillDuelEndReason? = nil, final: HillDuelFinalPayload? = nil, myDevice: String? = nil,
                 frames: HillDuelFramesRow? = nil, rubyBalance: Int? = nil) {
        self.matchId = matchId
        self.status = status
        self.stake = stake
        self.seed = seed
        self.terrainVersion = terrainVersion
        self.physicsVersion = physicsVersion
        self.goalM = goalM
        self.limitS = limitS
        self.serverNowMs = serverNowMs
        self.acceptedAtMs = acceptedAtMs
        self.readyDeadlineMs = readyDeadlineMs
        self.startAtMs = startAtMs
        self.endAtMs = endAtMs
        self.graceEndMs = graceEndMs
        self.finishedAtMs = finishedAtMs
        self.reportMs = reportMs
        self.checkpointMs = checkpointMs
        self.silenceMs = silenceMs
        self.countdownMs = countdownMs
        self.frameMs = frameMs
        self.me = me
        self.opponent = opponent
        self.result = result
        self.winner = winner
        self.endReason = endReason
        self.final = final
        self.myDevice = myDevice
        self.frames = frames
        self.rubyBalance = rubyBalance
    }

    package var isPending: Bool { status == "pending" }
    package var isActive: Bool { status == "active" }
    package var isFinished: Bool { status == "finished" }
    package var isClosedInvite: Bool { ["declined", "cancelled", "expired"].contains(status) }
    package var isOtherDevice: Bool { myDevice == "other" }
}

package nonisolated struct HillDuelActionResponse: Decodable, Equatable, Sendable {
    package var status: HillDuelRPCStatus
    package var matchId: String?
    package var expiresAtMs: Double?
    package var serverNowMs: Double?
    package var stakes: [Int]?
    package var need: Int?
    package var have: Int?
    package var side: String?
    package var accepted: Bool?
    package var matchStatus: String?
    /// `version_mismatch` 일 때 서버(신청) · 판 행(수락) 판 번호.
    package var terrainVersion: Int?
    package var physicsVersion: Int?
    package var state: HillDuelStatePayload?

    package init(status: HillDuelRPCStatus, matchId: String? = nil, expiresAtMs: Double? = nil, serverNowMs: Double? = nil,
                 stakes: [Int]? = nil, need: Int? = nil, have: Int? = nil, side: String? = nil, accepted: Bool? = nil,
                 matchStatus: String? = nil, terrainVersion: Int? = nil, physicsVersion: Int? = nil,
                 state: HillDuelStatePayload? = nil) {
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
        self.terrainVersion = terrainVersion
        self.physicsVersion = physicsVersion
        self.state = state
    }
}

// MARK: - 순위

package nonisolated struct HillDuelRankingRow: Decodable, Equatable, Sendable, Identifiable {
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

    package var name: String { HillDuelNoticeText.displayName(displayName) }
}

package nonisolated struct HillDuelRankingMe: Decodable, Equatable, Sendable {
    package var rank: Int?
    package var wins: Int?
    package var losses: Int?
    package var draws: Int?
    package var points: Int?
}

package nonisolated struct HillDuelRankingResponse: Decodable, Equatable, Sendable {
    package var status: HillDuelRPCStatus
    package var serverNowMs: Double?
    package var recordSinceMs: Double?
    package var me: HillDuelRankingMe?
    package var rows: [HillDuelRankingRow]?
    /// 〔GGL §6〕 그룹 범위 순위에서 **그 그룹이 언덕을 막았다** — 서버가 `rows=[]` + `blocked:true` 를 준다(켜짐일 때만 · 전체 순위 · 내 기록은 그대로).
    /// 칸이 없으면 막지 않음(스위치 꺼짐 · 옛 서버).
    package var blocked: Bool?

    package init(status: HillDuelRPCStatus, serverNowMs: Double? = nil, recordSinceMs: Double? = nil, me: HillDuelRankingMe? = nil,
                 rows: [HillDuelRankingRow]? = nil, blocked: Bool? = nil) {
        self.status = status
        self.serverNowMs = serverNowMs
        self.recordSinceMs = recordSinceMs
        self.me = me
        self.rows = rows
        self.blocked = blocked
    }
}

// MARK: - 요청 몸

package nonisolated struct HillDuelLobbyRequest: Encodable, Equatable, Sendable {
    package var pProtocol = HillDuelWire.protocolVersion
    package var pUsers: Bool
    package init(pUsers: Bool) { self.pUsers = pUsers }
}

package nonisolated struct HillDuelChallengeRequest: Encodable, Equatable, Sendable {
    package var pProtocol = HillDuelWire.protocolVersion
    package var pOpponent: String
    package var pStake: Int
    package var pTerrainVersion: Int
    package var pPhysicsVersion: Int
    package init(pOpponent: String, pStake: Int, pTerrainVersion: Int = HillDuelWire.terrainVersion,
                 pPhysicsVersion: Int = HillDuelWire.physicsVersion) {
        self.pOpponent = pOpponent
        self.pStake = pStake
        self.pTerrainVersion = pTerrainVersion
        self.pPhysicsVersion = pPhysicsVersion
    }
}

package nonisolated struct HillDuelMatchRequest: Encodable, Equatable, Sendable {
    package var pProtocol = HillDuelWire.protocolVersion
    package var pMatchId: String
    package init(pMatchId: String) { self.pMatchId = pMatchId }
}

package nonisolated struct HillDuelRespondRequest: Encodable, Equatable, Sendable {
    package var pProtocol = HillDuelWire.protocolVersion
    package var pMatchId: String
    package var pAccept: Bool
    package var pTerrainVersion: Int
    package var pPhysicsVersion: Int
    package init(pMatchId: String, pAccept: Bool, pTerrainVersion: Int = HillDuelWire.terrainVersion,
                 pPhysicsVersion: Int = HillDuelWire.physicsVersion) {
        self.pMatchId = pMatchId
        self.pAccept = pAccept
        self.pTerrainVersion = pTerrainVersion
        self.pPhysicsVersion = pPhysicsVersion
    }
}

/// 보고 — 엔진 누적 거리(정수 m, 줄지 않음) + seq. `p_out` = 연료가 떨어져 내 판이 끝났다(계약 §4.5).
package nonisolated struct HillDuelReportRequest: Encodable, Equatable, Sendable {
    package var pProtocol = HillDuelWire.protocolVersion
    package var pMatchId: String
    package var pSeq: Int
    package var pDistM: Int
    package var pOut: Bool

    package init(pMatchId: String, pSeq: Int, pDistM: Int, pOut: Bool) {
        self.pMatchId = pMatchId
        self.pSeq = pSeq
        self.pDistM = pDistM
        self.pOut = pOut
    }
}

package nonisolated struct HillDuelRankingRequest: Encodable, Equatable, Sendable {
    package var pProtocol = HillDuelWire.protocolVersion
    package var pScope: String?
    package var pTeamId: String?
    package init(pScope: String? = nil, pTeamId: String? = nil) {
        self.pScope = pScope
        self.pTeamId = pTeamId
    }

    private enum CodingKeys: String, CodingKey { case pProtocol, pScope, pTeamId }
    // 범위 · 그룹은 값이 있을 때만 싣는다(새 키는 값이 있을 때만).
    package func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(pProtocol, forKey: .pProtocol)
        try c.encodeIfPresent(pScope, forKey: .pScope)
        try c.encodeIfPresent(pTeamId, forKey: .pTeamId)
    }
}

/// 문 상수 부르기 — 빈 몸(인자 없는 함수).
package nonisolated struct HillDuelDoorRequest: Encodable, Equatable, Sendable {
    package init() {}
}

// MARK: - 호출

extension SupabaseWorkService {
    package func hillDuelLobby(accessToken: String, users: Bool) async throws -> HillDuelLobbyResponse {
        try await hillDuelCall(.lobby, body: HillDuelLobbyRequest(pUsers: users), accessToken: accessToken)
    }

    package func hillDuelChallenge(accessToken: String, opponentID: String, stake: Int) async throws -> HillDuelActionResponse {
        try await hillDuelCall(.challenge, body: HillDuelChallengeRequest(pOpponent: opponentID, pStake: stake), accessToken: accessToken)
    }

    package func hillDuelCancel(accessToken: String, matchID: String) async throws -> HillDuelActionResponse {
        try await hillDuelCall(.cancel, body: HillDuelMatchRequest(pMatchId: matchID), accessToken: accessToken)
    }

    package func hillDuelRespond(accessToken: String, matchID: String, accept: Bool) async throws -> HillDuelActionResponse {
        try await hillDuelCall(.respond, body: HillDuelRespondRequest(pMatchId: matchID, pAccept: accept), accessToken: accessToken)
    }

    package func hillDuelReport(accessToken: String, matchID: String, seq: Int, distM: Int, out: Bool) async throws
        -> HillDuelActionResponse
    {
        try await hillDuelCall(.report, body: HillDuelReportRequest(pMatchId: matchID, pSeq: seq, pDistM: distM, pOut: out),
                               accessToken: accessToken)
    }

    package func hillDuelState(accessToken: String, matchID: String) async throws -> HillDuelActionResponse {
        try await hillDuelCall(.state, body: HillDuelMatchRequest(pMatchId: matchID), accessToken: accessToken)
    }

    package func hillDuelResign(accessToken: String, matchID: String) async throws -> HillDuelActionResponse {
        try await hillDuelCall(.resign, body: HillDuelMatchRequest(pMatchId: matchID), accessToken: accessToken)
    }

    package func hillDuelRanking(accessToken: String, scope: String? = nil, teamID: String? = nil) async throws
        -> HillDuelRankingResponse
    {
        try await hillDuelCall(.ranking, body: HillDuelRankingRequest(pScope: scope, pTeamId: teamID), accessToken: accessToken)
    }

    /// 서버 문(정수 하나 — 기본은 맥 문, 폰은 `HillDuelWire.iosDoorRPC`). 닫혀 있으면 2147483647.
    package func hillDuelMinBuild(accessToken: String, rpc: String = HillDuelWire.doorRPC) async throws -> Int {
        try await duelRPC(rpc, body: HillDuelDoorRequest(), accessToken: accessToken)
    }

    private func hillDuelCall<Body: Encodable, Response: Decodable>(
        _ rpc: HillDuelWire.RPC, body: Body, accessToken: String
    ) async throws -> Response {
        try await duelRPC(rpc.rawValue, body: body, accessToken: accessToken, retriesDeadlockOnce: rpc.retriesDeadlockOnce)
    }
}
