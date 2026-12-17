import Foundation

// 아잉 탱크 1:1(서버 이름 tank_duel) 서버 와이어 — 정본 계약 `.claude/minigames-1206/soccer/server/CONTRACT-bump-soccer.md`
// (v1 12-07 초안 · 서버 초안 `20261206125530_tank_duel.sql`, 운영 미적용 · 문 넷 닫힘).
// 앱 디코더는 `.convertFromSnakeCase` · 인코더는 `.convertToSnakeCase`(SupabaseWorkService) — 칸 이름은 그 변환 뒤 이름이다.
//
// 규약(길건너 · 줄다리기 · 언덕 1:1 와이어 그대로):
//  ① status 만 필수, 나머지는 전부 Optional — 서버가 칸을 더해도 옛 앱이 깨지지 않게.
//  ② 모르는 status · end_reason 은 `.unknown` 으로 접는다(문구는 `TankDuelText` 한 곳).
//  ③ 시각은 전부 epoch 밀리초. 판정 시각은 서버 시계다 — 기기 시계 보정은 스토어 몫.
//  ④ 요청 본문에 `p_protocol` 을 언제나 싣는다(PostgREST 는 본문의 키 집합으로 함수를 고른다).
//  ⑤ 판 규칙 값(씨앗 · 자리 · 규칙 · D/De/W/Hz)은 서버가 판 행에 굳힌 값을 쓴다 — 앱 상수로 판정하지 않는다(계약 §2).

package nonisolated enum TankDuelWire {
    package static let protocolVersion = 1

    package enum RPC: String, CaseIterable, Sendable {
        case lobby = "tank_duel_lobby"
        case challenge = "tank_duel_challenge"
        case cancel = "tank_duel_cancel"
        case respond = "tank_duel_respond"
        case report = "tank_duel_report"
        case state = "tank_duel_state"
        case resign = "tank_duel_resign"
        case ranking = "tank_duel_ranking"

        /// 쓰기 · 판정을 돌리는 조회는 교착(40P01)을 한 번 다시 보낸다(로비 · 순위는 다음 계기가 다시 읽는다).
        package var retriesDeadlockOnce: Bool { self != .lobby && self != .ranking }
    }

    /// 맥 문(서버 `tank_duel_min_build()` — PUBLIC 실행 상수). 이 앱 build 가 이 값 이상이어야 1:1 칸이 선다(능력 협상).
    package static let doorRPC = "tank_duel_min_build"
    /// 아이폰 문(서버 `tank_duel_ios_min_build()` — 계약 §11 문 넷). 폰 앱 모델이 `TankDuelStore.doorRPCName` 에 끼운다
    /// (언덕 `HillDuelWire.iosDoorRPC` 와 같은 꼴 — 코어 기본은 맥 문이라 끼우지 않으면 폰이 맥 build 숫자로 문을 연다).
    package static let iosDoorRPC = "tank_duel_ios_min_build"
    /// 실시간 초인종 이벤트 이름(서버 `realtime.send({v,m,s}, 'tank_duel', poke_topic(…), true)` 와 같은 글자).
    package static let broadcastEvent = "tank_duel"
    /// 대기방 게임 id(`duel_room_open('tank_duel', …)`).
    package static let roomGame = "tank_duel"
    /// 보고 · 신청의 기기 이름(`p_platform`).
    package static let platform = "mac"
    /// 아이폰 앱의 기기 이름(`p_platform` — 계약 §4). 폰 앱 모델이 `TankDuelStore.platformName` 에 끼운다.
    package static let iosPlatform = "ios"

    /// 이 앱 엔진 · 통신 판 번호(신청 · 수락 인자). 서버 · 상대와 다르면 `update_required` / `target_outdated`.
    package static var engineVersion: Int { Int(TankDuelLockstep.engineVersion) }
    package static var netProtocol: Int { Int(TankDuelLockstep.netProtocol) }
}

/// 서버 상태값(계약 §3 표). 모르는 값은 `.unknown`.
package nonisolated enum TankDuelStatus: String, Equatable, Hashable, Sendable, Decodable, CaseIterable {
    case ok
    case notSignedIn = "not_signed_in"
    case suspended
    case unsupportedClient = "unsupported_client"
    case updateRequired = "update_required"
    case targetOutdated = "target_outdated"
    case invalid
    case blackout
    case targetFocused = "target_focused"
    case disputeHold = "dispute_hold"
    case pairHold = "pair_hold"
    /// 내가 든 그룹이 탱크를 막아 둠(그룹 게임 막기 스위치 켜짐 — 계약 §14).
    case gameBlocked = "game_blocked"
    /// 상대가 든 그룹이 막아 둠(상대 문구에 그룹 이름을 넣지 않는다).
    case targetGameBlocked = "target_game_blocked"
    case serverBusy = "server_busy"
    case busy
    case targetBusy = "target_busy"
    case alreadyPending = "already_pending"
    case insufficient
    case notPending = "not_pending"
    case expired
    case notActive = "not_active"
    case stale
    case otherDevice = "other_device"
    /// 기권하려는데 내 최종 보고가 이미 서버에 있음 — 서버가 기권을 받지 않고 state 를 그대로 돌려준다(12-07 K4 · 계약 §4.7 · §6-9).
    /// 앱은 함께 온 state(`me.final_sent`)로 결과 기다림에 들어간다. 문구 없음.
    case finalSent = "final_sent"
    case notFound = "not_found"
    /// 〔게임 스위치 12-12〕 서버가 이 게임을 껐다(계약 CONTRACT-game-switch §4 — 새 판 시작만 막는다 · 거절 · 취소 · 판 중은 그대로).
    /// 그룹 막기(`game_blocked`)보다 먼저 온다. 글은 `GameSwitchText.off` — 받으면 `GameBlockHook` 이 스위치를 다시 읽게 한다.
    case gameOff = "game_off"
    case unknown

    package init(from decoder: any Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = TankDuelStatus(rawValue: raw) ?? .unknown
    }
}

// MARK: - 로비

package nonisolated struct TankDuelPeerRow: Decodable, Equatable, Sendable {
    package var id: String
    package var displayName: String?
    package var avatarUrl: String?
    package var character: String?
    package var platform: String?

    package init(id: String, displayName: String? = nil, avatarUrl: String? = nil, character: String? = nil, platform: String? = nil) {
        self.id = id
        self.displayName = displayName
        self.avatarUrl = avatarUrl
        self.character = character
        self.platform = platform
    }

    package var name: String { TankDuelText.displayName(displayName) }
}

/// 신청 한 건(받은 것은 `from`, 보낸 것은 `to`). 판 번호 둘은 **신청한 앱의 값**이다.
package nonisolated struct TankDuelInviteRow: Decodable, Equatable, Sendable, Identifiable {
    package var matchId: String
    package var from: TankDuelPeerRow?
    package var to: TankDuelPeerRow?
    package var stake: Int
    package var expiresAtMs: Double?
    package var engineVersion: Int?
    package var netProtocol: Int?

    package var id: String { matchId }
    package var peer: TankDuelPeerRow? { from ?? to }

    package init(matchId: String, from: TankDuelPeerRow? = nil, to: TankDuelPeerRow? = nil, stake: Int,
                 expiresAtMs: Double? = nil, engineVersion: Int? = nil, netProtocol: Int? = nil) {
        self.matchId = matchId
        self.from = from
        self.to = to
        self.stake = stake
        self.expiresAtMs = expiresAtMs
        self.engineVersion = engineVersion
        self.netProtocol = netProtocol
    }

    /// 이 앱으로 받을 수 있는 신청인가(판 번호가 비었으면 서버 지금 값 = 이 앱 값으로 본다 — 서버가 수락 때 다시 잰다).
    package var matchesThisApp: Bool {
        (engineVersion ?? TankDuelWire.engineVersion) == TankDuelWire.engineVersion
            && (netProtocol ?? TankDuelWire.netProtocol) == TankDuelWire.netProtocol
    }
}

package nonisolated struct TankDuelUserRow: Decodable, Equatable, Sendable, Identifiable {
    package var id: String
    package var displayName: String?
    package var avatarUrl: String?
    package var character: String?
    package var isWorking: Bool?
    package var inMatch: Bool?
    package var capable: Bool?
    package var platform: String?
    package var focusMode: Bool?
    /// 그룹 게임 막기 스위치가 켜졌을 때만 온다 — 참이면 그 사람은 탱크를 못 한다(그룹 이름 없음 · 계약 §4.1).
    package var gameBlocked: Bool?

    package init(id: String, displayName: String? = nil, avatarUrl: String? = nil, character: String? = nil,
                 isWorking: Bool? = nil, inMatch: Bool? = nil, capable: Bool? = nil, platform: String? = nil,
                 focusMode: Bool? = nil, gameBlocked: Bool? = nil) {
        self.id = id
        self.displayName = displayName
        self.avatarUrl = avatarUrl
        self.character = character
        self.isWorking = isWorking
        self.inMatch = inMatch
        self.capable = capable
        self.platform = platform
        self.focusMode = focusMode
        self.gameBlocked = gameBlocked
    }

    package var name: String { TankDuelText.displayName(displayName) }
    /// 〔GGL〕 이 게임을 못 하는 사람인가(칸이 없으면 거짓 — 스위치 꺼짐 · 옛 서버).
    package var isGameBlocked: Bool { gameBlocked ?? false }
    /// 서버 `capable` 이 nil 이면 못 하는 사람으로 읽는다(옛 서버 · 빠진 칸). 〔GGL〕 이 게임을 못 하는 사람도 뺀다.
    package var canBeChallenged: Bool {
        (capable ?? false) && !(inMatch ?? false) && !(focusMode ?? false) && !isGameBlocked
    }
}

extension TankDuelUserRow {
    private enum CodingKeys: String, CodingKey {
        case id, displayName, avatarUrl, character, isWorking, inMatch, capable, platform, focusMode, gameBlocked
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
                  platform: try c.decodeIfPresent(String.self, forKey: .platform),
                  focusMode: try c.decodeIfPresent(Bool.self, forKey: .focusMode),
                  gameBlocked: (try? c.decodeIfPresent(Bool.self, forKey: .gameBlocked)) ?? nil)
    }
}

package nonisolated struct TankDuelWireRules: Decodable, Equatable, Sendable {
    package var tickHz: Int64?
    package var regulationTicks: Int64?
    package var overtimeTicks: Int64?
    package var targetScore: Int64?
    package var startIntroTicks: Int64?
    package var pointTicks: Int64?
    package var respawnTicks: Int64?
    package var overtimeIntroTicks: Int64?
    package var turretStep: Int64?
    package var shellBounces: Int64?
    package var fireCool: Int64?
    package var maxShells: Int64?
    package var capSeconds: Int64?

    package init(tickHz: Int64? = nil, regulationTicks: Int64? = nil, overtimeTicks: Int64? = nil, targetScore: Int64? = nil,
                 startIntroTicks: Int64? = nil, pointTicks: Int64? = nil, respawnTicks: Int64? = nil, overtimeIntroTicks: Int64? = nil,
                 turretStep: Int64? = nil, shellBounces: Int64? = nil, fireCool: Int64? = nil, maxShells: Int64? = nil,
                 capSeconds: Int64? = nil) {
        self.tickHz = tickHz
        self.regulationTicks = regulationTicks
        self.overtimeTicks = overtimeTicks
        self.targetScore = targetScore
        self.startIntroTicks = startIntroTicks
        self.pointTicks = pointTicks
        self.respawnTicks = respawnTicks
        self.overtimeIntroTicks = overtimeIntroTicks
        self.turretStep = turretStep
        self.shellBounces = shellBounces
        self.fireCool = fireCool
        self.maxShells = maxShells
        self.capSeconds = capSeconds
    }

    /// 계약 §2 의 지금 값(시험 · 견본용 — 서버 초안 · 골든 rules-standard 와 같다).
    package static let standard = TankDuelWireRules(tickHz: 60, regulationTicks: 5_400, overtimeTicks: 1_800, targetScore: 5,
                                                    startIntroTicks: 180, pointTicks: 45, respawnTicks: 45, overtimeIntroTicks: 90,
                                                    turretStep: 6, shellBounces: 3, fireCool: 60, maxShells: 5, capSeconds: 235)

    /// 판 행 → 엔진 규칙(틀리면 nil — 준비를 거절하고 '업데이트' 안내).
    package var engineRules: TankDuelRules? {
        guard (tickHz ?? TankDuelLockstep.tickHz) == TankDuelLockstep.tickHz else { return nil }
        return TankDuelLockstep.rules(targetScore: targetScore, regulationTicks: regulationTicks, overtimeTicks: overtimeTicks,
                                      startIntroTicks: startIntroTicks, pointTicks: pointTicks, respawnTicks: respawnTicks,
                                      overtimeIntroTicks: overtimeIntroTicks, turretStep: turretStep, shellBounces: shellBounces,
                                      fireCool: fireCool, maxShells: maxShells)
    }
}

/// 로비의 내 칸.
package nonisolated struct TankDuelLobbyMe: Decodable, Equatable, Sendable {
    package var rubyBalance: Int?
    package var wins: Int?
    package var losses: Int?
    package var draws: Int?
    package var activeMatchId: String?
    package var incoming: [TankDuelInviteRow]?
    package var outgoing: TankDuelInviteRow?
    package var disputeHold: Bool?

    package init(rubyBalance: Int? = nil, wins: Int? = nil, losses: Int? = nil, draws: Int? = nil, activeMatchId: String? = nil,
                 incoming: [TankDuelInviteRow]? = nil, outgoing: TankDuelInviteRow? = nil, disputeHold: Bool? = nil) {
        self.rubyBalance = rubyBalance
        self.wins = wins
        self.losses = losses
        self.draws = draws
        self.activeMatchId = activeMatchId
        self.incoming = incoming
        self.outgoing = outgoing
        self.disputeHold = disputeHold
    }
}

package nonisolated struct TankDuelLobbyResponse: Decodable, Equatable, Sendable {
    package var status: TankDuelStatus
    package var serverNowMs: Double?
    package var stakes: [Int]?
    package var engineVersion: Int?
    package var netProtocol: Int?
    package var rules: TankDuelWireRules?
    package var me: TankDuelLobbyMe?
    package var users: [TankDuelUserRow]?

    package init(status: TankDuelStatus, serverNowMs: Double? = nil, stakes: [Int]? = nil, engineVersion: Int? = nil,
                 netProtocol: Int? = nil, rules: TankDuelWireRules? = nil, me: TankDuelLobbyMe? = nil,
                 users: [TankDuelUserRow]? = nil) {
        self.status = status
        self.serverNowMs = serverNowMs
        self.stakes = stakes
        self.engineVersion = engineVersion
        self.netProtocol = netProtocol
        self.rules = rules
        self.me = me
        self.users = users
    }

    /// 서버 지금 판 번호가 이 앱과 같은가(다르면 신청 · 수락 단추가 '업데이트 필요' — 계약 §6-8).
    package var versionsMatchApp: Bool {
        (engineVersion ?? TankDuelWire.engineVersion) == TankDuelWire.engineVersion
            && (netProtocol ?? TankDuelWire.netProtocol) == TankDuelWire.netProtocol
    }
}

// MARK: - 판

package nonisolated struct TankDuelNet: Decodable, Equatable, Sendable {
    package var inputDelay: Int64?
    package var edgeDelay: Int64?
    package var rollbackMax: Int64?
    package var sendHz: Int64?
    package var heartbeatMs: Int64?
    package var reportFloorMs: Int64?
    package var finalGraceMs: Int64?
    package var awayBudgetMs: Int64?
    package var stallMs: Int64?
    package var slowLinkRttMs: Int64?

    package init(inputDelay: Int64? = nil, edgeDelay: Int64? = nil, rollbackMax: Int64? = nil, sendHz: Int64? = nil,
                 heartbeatMs: Int64? = nil, reportFloorMs: Int64? = nil, finalGraceMs: Int64? = nil, awayBudgetMs: Int64? = nil,
                 stallMs: Int64? = nil, slowLinkRttMs: Int64? = nil) {
        self.inputDelay = inputDelay
        self.edgeDelay = edgeDelay
        self.rollbackMax = rollbackMax
        self.sendHz = sendHz
        self.heartbeatMs = heartbeatMs
        self.reportFloorMs = reportFloorMs
        self.finalGraceMs = finalGraceMs
        self.awayBudgetMs = awayBudgetMs
        self.stallMs = stallMs
        self.slowLinkRttMs = slowLinkRttMs
    }

    /// 판 행 → 되감기 설정(없거나 범위 밖이면 nil).
    package var lockstepConfig: LockstepConfig? {
        TankDuelLockstep.config(inputDelay: inputDelay, edgeDelay: edgeDelay, rollbackMax: rollbackMax, sendHz: sendHz)
    }
}

package nonisolated struct TankDuelSlowLink: Decodable, Equatable, Sendable {
    package var rttMs: Int64?
    package var deadlineMs: Double?
    /// nil · "ok" · "no".
    package var me: String?
    package var opponent: String?

    package init(rttMs: Int64? = nil, deadlineMs: Double? = nil, me: String? = nil, opponent: String? = nil) {
        self.rttMs = rttMs
        self.deadlineMs = deadlineMs
        self.me = me
        self.opponent = opponent
    }
}

package nonisolated struct TankDuelPlayer: Decodable, Equatable, Sendable {
    package var id: String
    package var displayName: String?
    package var avatarUrl: String?
    package var character: String?
    package var platform: String?
    package var ready: Bool?
    package var seq: Int?
    package var awayMs: Int64?
    package var awayLeftMs: Int64?
    package var finalSent: Bool?

    package init(id: String, displayName: String? = nil, avatarUrl: String? = nil, character: String? = nil, platform: String? = nil,
                 ready: Bool? = nil, seq: Int? = nil, awayMs: Int64? = nil, awayLeftMs: Int64? = nil, finalSent: Bool? = nil) {
        self.id = id
        self.displayName = displayName
        self.avatarUrl = avatarUrl
        self.character = character
        self.platform = platform
        self.ready = ready
        self.seq = seq
        self.awayMs = awayMs
        self.awayLeftMs = awayLeftMs
        self.finalSent = finalSent
    }

    package var name: String { TankDuelText.displayName(displayName) }
}

package nonisolated struct TankDuelFrames: Decodable, Equatable, Sendable {
    package var on: Bool?
    package var topic: String?
    package var event: String?
    package var sendHz: Int64?

    package init(on: Bool? = nil, topic: String? = nil, event: String? = nil, sendHz: Int64? = nil) {
        self.on = on
        self.topic = topic
        self.event = event
        self.sendHz = sendHz
    }

    /// 열어도 되는 토픽(켜짐 · `ls:tank_duel:<uuid 소문자>` 그대로 · 이벤트 `in`).
    package var activeTopic: String? {
        guard on == true, let topic, LockstepTopic.isValid(topic, game: TankDuelLockstep.game),
              (event ?? LockstepWireFrame.event) == LockstepWireFrame.event else { return nil }
        return topic
    }
}

package nonisolated struct TankDuelServerState: Decodable, Equatable, Sendable {
    package var matchId: String
    package var status: String
    package var stake: Int?
    package var mode: String?
    package var seed: Int64?
    package var leftUser: String?
    package var mySeat: String?
    package var engineVersion: Int?
    package var netProtocol: Int?
    package var rules: TankDuelWireRules?
    package var net: TankDuelNet?
    package var serverNowMs: Double?
    package var acceptedAtMs: Double?
    package var readyDeadlineMs: Double?
    package var startAtMs: Double?
    package var capAtMs: Double?
    package var finishedAtMs: Double?
    package var countdownMs: Int?
    package var slowLink: TankDuelSlowLink?
    package var slowLinkOk: Bool?
    package var me: TankDuelPlayer?
    package var opponent: TankDuelPlayer?
    package var result: String?
    package var winner: String?
    package var endReason: String?
    package var endNote: String?
    package var scoreL: Int64?
    package var scoreR: Int64?
    package var myDevice: String?
    package var frames: TankDuelFrames?
    package var rubyBalance: Int?

    package init(matchId: String, status: String, stake: Int? = nil, mode: String? = nil, seed: Int64? = nil, leftUser: String? = nil,
                 mySeat: String? = nil, engineVersion: Int? = nil, netProtocol: Int? = nil, rules: TankDuelWireRules? = nil,
                 net: TankDuelNet? = nil, serverNowMs: Double? = nil, acceptedAtMs: Double? = nil,
                 readyDeadlineMs: Double? = nil, startAtMs: Double? = nil, capAtMs: Double? = nil, finishedAtMs: Double? = nil,
                 countdownMs: Int? = nil, slowLink: TankDuelSlowLink? = nil, slowLinkOk: Bool? = nil,
                 me: TankDuelPlayer? = nil, opponent: TankDuelPlayer? = nil, result: String? = nil, winner: String? = nil,
                 endReason: String? = nil, endNote: String? = nil, scoreL: Int64? = nil, scoreR: Int64? = nil,
                 myDevice: String? = nil, frames: TankDuelFrames? = nil, rubyBalance: Int? = nil) {
        self.matchId = matchId
        self.status = status
        self.stake = stake
        self.mode = mode
        self.seed = seed
        self.leftUser = leftUser
        self.mySeat = mySeat
        self.engineVersion = engineVersion
        self.netProtocol = netProtocol
        self.rules = rules
        self.net = net
        self.serverNowMs = serverNowMs
        self.acceptedAtMs = acceptedAtMs
        self.readyDeadlineMs = readyDeadlineMs
        self.startAtMs = startAtMs
        self.capAtMs = capAtMs
        self.finishedAtMs = finishedAtMs
        self.countdownMs = countdownMs
        self.slowLink = slowLink
        self.slowLinkOk = slowLinkOk
        self.me = me
        self.opponent = opponent
        self.result = result
        self.winner = winner
        self.endReason = endReason
        self.endNote = endNote
        self.scoreL = scoreL
        self.scoreR = scoreR
        self.myDevice = myDevice
        self.frames = frames
        self.rubyBalance = rubyBalance
    }

    package var isPending: Bool { status == "pending" }
    package var isActive: Bool { status == "active" }
    package var isFinished: Bool { status == "finished" }
    package var isClosedInvite: Bool { ["declined", "cancelled", "expired"].contains(status) }
    package var isOtherDevice: Bool { myDevice == "other" }

    /// 내 엔진 자리. 서버 `my_seat`(L/R)가 정본, 없으면 `left_user` 와 내 id.
    package func seat(myID: String?) -> TankDuelSeat? {
        switch mySeat {
        case "L": return TankDuelSeat(side: 0)
        case "R": return TankDuelSeat(side: 1)
        default:
            guard let leftUser, let myID else { return nil }
            return TankDuelSeat(leftUser: leftUser, me: myID)
        }
    }

    /// 판 판 번호가 이 앱과 같은가.
    package var versionsMatchApp: Bool {
        (engineVersion ?? TankDuelWire.engineVersion) == TankDuelWire.engineVersion
            && (netProtocol ?? TankDuelWire.netProtocol) == TankDuelWire.netProtocol
    }
}

package nonisolated struct TankDuelActionResponse: Decodable, Equatable, Sendable {
    package var status: TankDuelStatus
    package var matchId: String?
    package var expiresAtMs: Double?
    package var serverNowMs: Double?
    package var stakes: [Int]?
    package var need: Int?
    package var have: Int?
    package var side: String?
    package var accepted: Bool?
    package var matchStatus: String?
    package var engineVersion: Int?
    package var netProtocol: Int?
    package var state: TankDuelServerState?

    package init(status: TankDuelStatus, matchId: String? = nil, expiresAtMs: Double? = nil, serverNowMs: Double? = nil,
                 stakes: [Int]? = nil, need: Int? = nil, have: Int? = nil, side: String? = nil, accepted: Bool? = nil,
                 matchStatus: String? = nil, engineVersion: Int? = nil, netProtocol: Int? = nil, state: TankDuelServerState? = nil) {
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
        self.engineVersion = engineVersion
        self.netProtocol = netProtocol
        self.state = state
    }
}

// MARK: - 순위

package nonisolated struct TankDuelRankingRow: Decodable, Equatable, Sendable, Identifiable {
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

    package var name: String { TankDuelText.displayName(displayName) }
}

package nonisolated struct TankDuelRankingMe: Decodable, Equatable, Sendable {
    package var rank: Int?
    package var wins: Int?
    package var losses: Int?
    package var draws: Int?
    package var points: Int?

    package init(rank: Int? = nil, wins: Int? = nil, losses: Int? = nil, draws: Int? = nil, points: Int? = nil) {
        self.rank = rank
        self.wins = wins
        self.losses = losses
        self.draws = draws
        self.points = points
    }
}

package nonisolated struct TankDuelRankingResponse: Decodable, Equatable, Sendable {
    package var status: TankDuelStatus
    package var serverNowMs: Double?
    package var recordSinceMs: Double?
    package var me: TankDuelRankingMe?
    package var rows: [TankDuelRankingRow]?
    /// 그룹 범위에서 그 그룹이 탱크를 막아 뒀다(계약 §4.8 — `rows=[]`).
    package var blocked: Bool?

    package init(status: TankDuelStatus, serverNowMs: Double? = nil, recordSinceMs: Double? = nil, me: TankDuelRankingMe? = nil,
                 rows: [TankDuelRankingRow]? = nil, blocked: Bool? = nil) {
        self.status = status
        self.serverNowMs = serverNowMs
        self.recordSinceMs = recordSinceMs
        self.me = me
        self.rows = rows
        self.blocked = blocked
    }
}

// MARK: - 요청 몸

package nonisolated struct TankDuelLobbyRequest: Encodable, Equatable, Sendable {
    package var pProtocol = TankDuelWire.protocolVersion
    package var pUsers: Bool
    package init(pUsers: Bool) { self.pUsers = pUsers }
}

package nonisolated struct TankDuelChallengeRequest: Encodable, Equatable, Sendable {
    package var pProtocol = TankDuelWire.protocolVersion
    package var pOpponent: String
    package var pStake: Int
    package var pEngineVersion = TankDuelWire.engineVersion
    package var pNetProtocol = TankDuelWire.netProtocol
    package var pPlatform = TankDuelWire.platform
    package init(pOpponent: String, pStake: Int, pPlatform: String = TankDuelWire.platform) {
        self.pOpponent = pOpponent
        self.pStake = pStake
        self.pPlatform = pPlatform
    }
}

package nonisolated struct TankDuelMatchRequest: Encodable, Equatable, Sendable {
    package var pProtocol = TankDuelWire.protocolVersion
    package var pMatchId: String
    package init(pMatchId: String) { self.pMatchId = pMatchId }
}

package nonisolated struct TankDuelRespondRequest: Encodable, Equatable, Sendable {
    package var pProtocol = TankDuelWire.protocolVersion
    package var pMatchId: String
    package var pAccept: Bool
    package var pEngineVersion = TankDuelWire.engineVersion
    package var pNetProtocol = TankDuelWire.netProtocol
    package var pPlatform = TankDuelWire.platform
    package init(pMatchId: String, pAccept: Bool, pPlatform: String = TankDuelWire.platform) {
        self.pMatchId = pMatchId
        self.pAccept = pAccept
        self.pPlatform = pPlatform
    }
}

package nonisolated struct TankDuelResignRequest: Encodable, Equatable, Sendable {
    package var pProtocol = TankDuelWire.protocolVersion
    package var pMatchId: String
    /// nil 또는 `lost_state`(앱이 판 도중 다시 켜져 판 상태를 잃음).
    package var pReason: String?
    package init(pMatchId: String, pReason: String? = nil) {
        self.pMatchId = pMatchId
        self.pReason = pReason
    }

    private enum CodingKeys: String, CodingKey { case pProtocol, pMatchId, pReason }
    // 사유는 값이 있을 때만 싣는다(없으면 서버 기본값 null).
    package func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(pProtocol, forKey: .pProtocol)
        try c.encode(pMatchId, forKey: .pMatchId)
        try c.encodeIfPresent(pReason, forKey: .pReason)
    }
}

/// 보고 종류(계약 §4.5).
package nonisolated enum TankDuelReportKind: String, Equatable, Sendable, CaseIterable {
    case ready, beat, away, final
    case slowOK = "slow_ok"
    case slowNo = "slow_no"
}

/// 마지막 판 채널 닫힘(`p_rt_close` — 500바이트 이하). 서버 쪽 닫힘이면 `server: true`.
package nonisolated struct TankDuelRTClose: Encodable, Equatable, Sendable {
    package var code: Int?
    package var atMs: Int64?
    package var reason: String?
    package var server: Bool?

    package init(code: Int? = nil, atMs: Int64? = nil, reason: String? = nil, server: Bool? = nil) {
        self.code = code
        self.atMs = atMs
        self.reason = reason.map { String($0.prefix(120)) }
        self.server = server
    }

    private enum CodingKeys: String, CodingKey { case code, atMs, reason, server }
    package func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        if server == true {
            try c.encode(true, forKey: .server)
            return
        }
        if let code { try c.encode(code, forKey: .code) } else { try c.encodeNil(forKey: .code) }
        try c.encodeIfPresent(atMs, forKey: .atMs)
        try c.encodeIfPresent(reason, forKey: .reason)
    }
}

/// 최종 보고 `p_final`(소문자 16진 · 늦음 둘은 없으면 null).
package nonisolated struct TankDuelFinalBody: Encodable, Equatable, Sendable {
    package var winnerSide: String
    package var scores: [Int64]
    package var endTick: Int64
    package var fp: String
    package var chain: String
    package var reason: String
    package var lateP50: Int64?
    package var lateP95: Int64?

    package init(_ report: TankDuelReport) {
        winnerSide = report.winnerSide
        scores = [report.scoreL, report.scoreR]
        endTick = report.endTick
        fp = report.fingerprint
        chain = report.chain
        reason = report.reason
        lateP50 = report.lateP50
        lateP95 = report.lateP95
    }

    private enum CodingKeys: String, CodingKey { case winnerSide, scores, endTick, fp, chain, reason, lateP50, lateP95 }
    package func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(winnerSide, forKey: .winnerSide)
        try c.encode(scores, forKey: .scores)
        try c.encode(endTick, forKey: .endTick)
        try c.encode(fp, forKey: .fp)
        try c.encode(chain, forKey: .chain)
        try c.encode(reason, forKey: .reason)
        if let lateP50 { try c.encode(lateP50, forKey: .lateP50) } else { try c.encodeNil(forKey: .lateP50) }
        if let lateP95 { try c.encode(lateP95, forKey: .lateP95) } else { try c.encodeNil(forKey: .lateP95) }
    }
}

/// 보고 한 건(계약 §4.5). 종류마다 실을 칸이 다르다 — 빈 칸은 싣지 않는다(서버 기본값 null).
package nonisolated struct TankDuelReportRequest: Encodable, Equatable, Sendable {
    package var pProtocol = TankDuelWire.protocolVersion
    package var pMatchId: String
    package var pSeq: Int
    package var pKind: TankDuelReportKind
    package var pRttMs: Int64?
    package var pPlatform: String?
    package var pConfTick: Int64?
    package var pScoreL: Int64?
    package var pScoreR: Int64?
    package var pChkTick: Int64?
    package var pChain: String?
    package var pFlag: String?
    package var pRtClose: TankDuelRTClose?
    package var pFinal: TankDuelFinalBody?

    package init(pMatchId: String, pSeq: Int, pKind: TankDuelReportKind, pRttMs: Int64? = nil, pPlatform: String? = nil,
                 beat: TankDuelBeat? = nil, pRtClose: TankDuelRTClose? = nil, pFinal: TankDuelFinalBody? = nil) {
        self.pMatchId = pMatchId
        self.pSeq = pSeq
        self.pKind = pKind
        self.pRttMs = pRttMs.map { min(max($0, 0), 60_000) }
        self.pPlatform = pPlatform
        if let beat {
            pConfTick = beat.confirmedTick
            pScoreL = beat.scoreL
            pScoreR = beat.scoreR
            pChkTick = beat.checkpointTick
            pChain = beat.chain
            pFlag = beat.flag
        }
        self.pRtClose = pRtClose
        self.pFinal = pFinal
    }

    private enum CodingKeys: String, CodingKey {
        case pProtocol, pMatchId, pSeq, pKind, pRttMs, pPlatform, pConfTick, pScoreL, pScoreR, pChkTick, pChain, pFlag, pRtClose, pFinal
    }

    package func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(pProtocol, forKey: .pProtocol)
        try c.encode(pMatchId, forKey: .pMatchId)
        try c.encode(pSeq, forKey: .pSeq)
        try c.encode(pKind.rawValue, forKey: .pKind)
        try c.encodeIfPresent(pRttMs, forKey: .pRttMs)
        try c.encodeIfPresent(pPlatform, forKey: .pPlatform)
        try c.encodeIfPresent(pConfTick, forKey: .pConfTick)
        try c.encodeIfPresent(pScoreL, forKey: .pScoreL)
        try c.encodeIfPresent(pScoreR, forKey: .pScoreR)
        try c.encodeIfPresent(pChkTick, forKey: .pChkTick)
        try c.encodeIfPresent(pChain, forKey: .pChain)
        try c.encodeIfPresent(pFlag, forKey: .pFlag)
        try c.encodeIfPresent(pRtClose, forKey: .pRtClose)
        try c.encodeIfPresent(pFinal, forKey: .pFinal)
    }
}

package nonisolated struct TankDuelRankingRequest: Encodable, Equatable, Sendable {
    package var pProtocol = TankDuelWire.protocolVersion
    package var pScope: String?
    package var pTeamId: String?
    package init(pScope: String? = nil, pTeamId: String? = nil) {
        self.pScope = pScope
        self.pTeamId = pTeamId
    }

    private enum CodingKeys: String, CodingKey { case pProtocol, pScope, pTeamId }
    package func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(pProtocol, forKey: .pProtocol)
        try c.encodeIfPresent(pScope, forKey: .pScope)
        try c.encodeIfPresent(pTeamId, forKey: .pTeamId)
    }
}

/// 문 상수 부르기 — 빈 몸(인자 없는 함수).
package nonisolated struct TankDuelDoorRequest: Encodable, Equatable, Sendable {
    package init() {}
}

// MARK: - 호출

extension SupabaseWorkService {
    package func tankDuelLobby(accessToken: String, users: Bool) async throws -> TankDuelLobbyResponse {
        try await tankDuelCall(.lobby, body: TankDuelLobbyRequest(pUsers: users), accessToken: accessToken)
    }

    package func tankDuelChallenge(accessToken: String, opponentID: String, stake: Int,
                                     platform: String = TankDuelWire.platform) async throws -> TankDuelActionResponse {
        try await tankDuelCall(.challenge, body: TankDuelChallengeRequest(pOpponent: opponentID, pStake: stake, pPlatform: platform),
                                 accessToken: accessToken)
    }

    package func tankDuelCancel(accessToken: String, matchID: String) async throws -> TankDuelActionResponse {
        try await tankDuelCall(.cancel, body: TankDuelMatchRequest(pMatchId: matchID), accessToken: accessToken)
    }

    package func tankDuelRespond(accessToken: String, matchID: String, accept: Bool,
                                   platform: String = TankDuelWire.platform) async throws -> TankDuelActionResponse {
        try await tankDuelCall(.respond, body: TankDuelRespondRequest(pMatchId: matchID, pAccept: accept, pPlatform: platform),
                                 accessToken: accessToken)
    }

    package func tankDuelReport(accessToken: String, request: TankDuelReportRequest) async throws -> TankDuelActionResponse {
        try await tankDuelCall(.report, body: request, accessToken: accessToken)
    }

    package func tankDuelState(accessToken: String, matchID: String) async throws -> TankDuelActionResponse {
        try await tankDuelCall(.state, body: TankDuelMatchRequest(pMatchId: matchID), accessToken: accessToken)
    }

    package func tankDuelResign(accessToken: String, matchID: String, reason: String? = nil) async throws -> TankDuelActionResponse {
        try await tankDuelCall(.resign, body: TankDuelResignRequest(pMatchId: matchID, pReason: reason), accessToken: accessToken)
    }

    package func tankDuelRanking(accessToken: String, scope: String? = nil, teamID: String? = nil) async throws
        -> TankDuelRankingResponse
    {
        try await tankDuelCall(.ranking, body: TankDuelRankingRequest(pScope: scope, pTeamId: teamID), accessToken: accessToken)
    }

    /// 서버 문(정수 하나 — 기본은 맥 문, 폰은 `iosDoorRPC`). 닫혀 있으면 2147483647.
    package func tankDuelMinBuild(accessToken: String, rpc: String = TankDuelWire.doorRPC) async throws -> Int {
        try await duelRPC(rpc, body: TankDuelDoorRequest(), accessToken: accessToken)
    }

    private func tankDuelCall<Body: Encodable, Response: Decodable>(
        _ rpc: TankDuelWire.RPC, body: Body, accessToken: String
    ) async throws -> Response {
        try await duelRPC(rpc.rawValue, body: body, accessToken: accessToken, retriesDeadlockOnce: rpc.retriesDeadlockOnce)
    }
}
