// 1:1 대기방(아잉 큐브처럼) — 맥 1:1 여섯 게임 공용 방(서버 duel-rooms 20261112120000).
//
// 방 = **상대를 정하지 않은 신청**. 방장이 게임 · 판돈을 골라 열면 그 게임 로비 '기다리는 방'에 뜨고, 누구든 [참가]하면 서버가
// 한 트랜잭션에서 그 게임의 신청(방장) + 수락(참가자)으로 판을 세운다 — 판돈 · 정산 · 전적 · 대국 중 판정은 각 게임 것 그대로다.
// 대표 결정 #d_xydpun7g29KO "추천안대로 만들기": 도전 남김 · 방장이 판돈 · 들어오면 바로 시작 · 맥 여섯 게임 한 번에 · 폰 다음 판.
//
// 이 스토어가 지키는 것:
//  ① 방장 기기는 방이 열려 있는 동안 창과 상관없이 숨(`duel_room_ping`)을 쉰다(20초 · 게임 초인종이 오면 바로) — 앱이 꺼지면
//     서버가 75초 뒤 목록에서 빼고 매분 훑기가 닫는다.
//  ② 숨이 '시작됨 + 판 id' 를 돌려주면 그 방마다 **한 번** `onRoomStarted` — 앱이 그 판을 이 기기가 연 판으로 받아 창을 연다
//     (게임 스토어의 '이 기기가 연 판' 장부 · GameDeviceLedger). 참가자는 `join` 이 ok 면 `onJoined`.
//  ③ 응답 상태는 모르는 값이 와도 죽지 않는다(.unknown). 문이 닫혀 있으면(unsupported_client · door_open 거짓) 방 칸을 감춘다.
//  ④ 응답 키는 두 디코더에서 다 맞는다(`DuelRoomWireKey`) — 운영(`duelRPC` → 서비스 디코더 `.convertFromSnakeCase`)은 키를 먼저
//     카멜로 바꾸고(`created_ms` → `createdMs`), 하네스 픽스처를 읽는 평범한 JSONDecoder 는 원문 그대로다. 0.3.83 은 스네이크
//     원문만 CodingKeys 에 적어 운영에서 방 줄 · 내 방 · 판 id · 서버 시각이 전부 빠졌다(방 90 열림 · 참가 0 · 방장 방 'replaced' 되풀이).
import Foundation
import Observation

/// 방을 열 수 있는 게임(서버 `duel_rooms_games()` 와 같은 글자).
package enum DuelRoomGame: String, CaseIterable, Sendable, Hashable {
    case gomoku, chess, tetris, reversi, crossyDuel = "crossy_duel", alkkagi
    /// 아잉 언덕 드라이브 1:1(서버 초안 `duel_rooms_games()` 에 'hill_duel' — 방 판은 서버 지금 판 번호로 서고 옛 앱은 문으로 거른다).
    case hillDuel = "hill_duel"
    /// 아잉 박치기 축구 1:1(계약 §9 — `duel_room_open('bump_soccer', …)`). 처음 판돈은 [0] 뿐이라 group 모드에서만 방이 선다.
    case bumpSoccer = "bump_soccer"
    /// 아잉 탱크 1:1(탱크 계약 — `duel_room_open('tank_duel', …)`). 처음 판돈은 [0] 뿐(축구와 같다).
    case tankDuel = "tank_duel"

    /// 사용자에게 보이는 짧은 이름(다른 게임 방을 열어 두었을 때 한 줄에 쓴다).
    package var title: String {
        switch self {
        case .gomoku: "오목"
        case .chess: "체스"
        case .tetris: "테트리스"
        case .reversi: "아잉 뒤집기"
        case .crossyDuel: "1:1 길건너"
        case .alkkagi: "1:1 알까기"
        case .hillDuel: "1:1 언덕 드라이브"
        case .bumpSoccer: "1:1 박치기 축구"
        case .tankDuel: "1:1 아잉 탱크"
        }
    }
}

package struct DuelRoomHost: Decodable, Equatable, Sendable {
    package var userID: String
    package var displayName: String
    package var avatarURL: String?
    package var character: String?

    package init(userID: String, displayName: String, avatarURL: String? = nil, character: String? = nil) {
        self.userID = userID
        self.displayName = displayName
        self.avatarURL = avatarURL
        self.character = character
    }

    package init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: DuelRoomWireKey.self)
        userID = try c.required(String.self, "user_id")
        displayName = try c.required(String.self, "display_name")
        avatarURL = try c.optional(String.self, "avatar_url")
        character = try c.optional(String.self, "character")
    }
}

package struct DuelRoom: Decodable, Equatable, Identifiable, Sendable {
    package var id: String
    package var gameRaw: String
    package var stake: Int
    package var status: String
    package var createdMs: Double
    package var seenMs: Double?
    package var expiresMs: Double?
    package var matchID: String?
    package var closeReason: String?
    package var host: DuelRoomHost?

    package var game: DuelRoomGame? { DuelRoomGame(rawValue: gameRaw) }
    package var isOpen: Bool { status == "open" }
    package var isStarted: Bool { status == "started" && !(matchID ?? "").isEmpty }

    package init(id: String, game: DuelRoomGame, stake: Int, status: String = "open", createdMs: Double,
                 seenMs: Double? = nil, expiresMs: Double? = nil, matchID: String? = nil, closeReason: String? = nil,
                 host: DuelRoomHost? = nil) {
        self.id = id
        self.gameRaw = game.rawValue
        self.stake = stake
        self.status = status
        self.createdMs = createdMs
        self.seenMs = seenMs
        self.expiresMs = expiresMs
        self.matchID = matchID
        self.closeReason = closeReason
        self.host = host
    }

    /// 서버 `duel__room_json` 의 키(스네이크 원문). 운영 디코더에서도 맞게 `DuelRoomWireKey` 로 찾는다.
    package init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: DuelRoomWireKey.self)
        id = try c.required(String.self, "id")
        gameRaw = try c.required(String.self, "game")
        stake = try c.required(Int.self, "stake")
        status = try c.required(String.self, "status")
        createdMs = try c.required(Double.self, "created_ms")
        seenMs = try c.optional(Double.self, "seen_ms")
        expiresMs = try c.optional(Double.self, "expires_ms")
        matchID = try c.optional(String.self, "match_id")
        closeReason = try c.optional(String.self, "close_reason")
        host = try c.optional(DuelRoomHost.self, "host")
    }
}

/// 서버 응답 상태(모르는 값은 .unknown — 디코드가 죽지 않는다).
package enum DuelRoomStatus: String, Sendable {
    case ok, unauthorized, invalid, insufficient, busy, stale, focused, blackout
    case unsupportedClient = "unsupported_client", unsupportedGame = "unsupported_game", notFound = "not_found"
    case roomGone = "room_gone", ownRoom = "own_room", updateRequired = "update_required", hostBusy = "host_busy"
    /// 부르는 사람이 이용 정지다(그룹 개편 계약 판 1 §13-7 · 대결 05e — 두 모드 다). 신청 · 수락(수락만 — 거절 · 취소는 열림) · 대기방이
    /// 맨 앞에서 낸다. 문구는 대결 8종 공용 `DuelGroupText.suspended`(안드로이드 판 10 과 같은 글).
    case suspended
    /// 〔GGL v2 §6〕 `duel_room_join` — 방장과 내가 함께 든 그룹이 이 게임을 막았다(글 `GameBlockText`). 들어가는 사람만 거절되고
    /// **방은 그대로** 열려 있다(v1 의 `room_gone` + `host_game_blocked` 는 v2 서버가 보내지 않는다 — 와도 방이 닫힌 것으로 읽는다).
    case gameBlocked = "game_blocked"
    /// 〔게임 스위치 12-12〕 서버가 이 게임을 껐다(계약 CONTRACT-game-switch §4 — 새 판 시작만 막는다 · 거절 · 취소 · 판 중은 그대로).
    /// 그룹 막기(`game_blocked`)보다 먼저 온다. 글은 `GameSwitchText.off` — 받으면 `GameBlockHook` 이 스위치를 다시 읽게 한다.
    case gameOff = "game_off"
    case unknown
}

package struct DuelRoomsResponse: Decodable, Sendable {
    package var status: DuelRoomStatus
    package var serverNowMs: Double?
    package var stakes: [Int]?
    package var doorOpen: Bool?
    package var rooms: [DuelRoom]?
    package var myRoom: DuelRoom?
    package var room: DuelRoom?
    package var need: Int?
    package var have: Int?
    package var reason: String?
    package var matchID: String?
    package var gameRaw: String?
    package var rubyBalance: Int?

    package init(status: DuelRoomStatus, serverNowMs: Double? = nil, stakes: [Int]? = nil, doorOpen: Bool? = nil,
                 rooms: [DuelRoom]? = nil, myRoom: DuelRoom? = nil, room: DuelRoom? = nil, need: Int? = nil,
                 have: Int? = nil, reason: String? = nil, matchID: String? = nil, game: DuelRoomGame? = nil,
                 rubyBalance: Int? = nil) {
        self.status = status
        self.serverNowMs = serverNowMs
        self.stakes = stakes
        self.doorOpen = doorOpen
        self.rooms = rooms
        self.myRoom = myRoom
        self.room = room
        self.need = need
        self.have = have
        self.reason = reason
        self.matchID = matchID
        self.gameRaw = game?.rawValue
        self.rubyBalance = rubyBalance
    }

    package init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: DuelRoomWireKey.self)
        status = DuelRoomStatus(rawValue: (try? c.required(String.self, "status")) ?? "") ?? .unknown
        serverNowMs = try? c.optional(Double.self, "server_now_ms")
        stakes = try? c.optional([Int].self, "stakes")
        doorOpen = try? c.optional(Bool.self, "door_open")
        // 방 줄 하나가 깨져도 나머지는 산다.
        if let raw = try? c.optional([FailableRoom].self, "rooms") {
            rooms = raw.compactMap(\.room)
        }
        myRoom = try? c.optional(DuelRoom.self, "my_room")
        room = try? c.optional(DuelRoom.self, "room")
        need = try? c.optional(Int.self, "need")
        have = try? c.optional(Int.self, "have")
        reason = try? c.optional(String.self, "reason")
        matchID = try? c.optional(String.self, "match_id")
        gameRaw = try? c.optional(String.self, "game")
        rubyBalance = try? c.optional(Int.self, "ruby_balance")
    }

    private struct FailableRoom: Decodable {
        let room: DuelRoom?
        init(from decoder: any Decoder) throws { room = try? DuelRoom(from: decoder) }
    }
}

/// 서버 키(스네이크 원문)를 **두 디코더 모두에서** 찾는 열쇠(`AlkkagiWireKey` 와 같은 규약).
/// 운영 길(`DuelRoomLiveService` → `duelRPC` → `SupabaseWorkService.decoder`)은 `.convertFromSnakeCase` 라 키를 먼저 카멜로
/// 바꾼 뒤 맞춘다(`server_now_ms` → `serverNowMs` · `match_id` → `matchId`). 평범한 JSONDecoder 는 원문 그대로다.
/// 원문 키가 있으면 그것을, 없으면 같은 규칙으로 바꾼 카멜 키를 쓴다.
private struct DuelRoomWireKey: CodingKey {
    let stringValue: String
    var intValue: Int? { nil }
    init(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { nil }
}

private extension KeyedDecodingContainer where Key == DuelRoomWireKey {
    func wireKey(_ snake: String) -> Key {
        let exact = Key(stringValue: snake)
        if contains(exact) { return exact }
        let parts = snake.split(separator: "_")
        return Key(stringValue: String(parts.first ?? "") + parts.dropFirst().map { $0.capitalized }.joined())
    }

    func required<T: Decodable>(_ type: T.Type, _ snake: String) throws -> T {
        try decode(type, forKey: wireKey(snake))
    }

    func optional<T: Decodable>(_ type: T.Type, _ snake: String) throws -> T? {
        try decodeIfPresent(type, forKey: wireKey(snake))
    }
}

/// RPC 다섯. 서명은 서버 초안과 같다(p_protocol 은 맨 뒤).
package enum DuelRoomCall: Equatable, Sendable {
    case list(DuelRoomGame)
    case open(DuelRoomGame, stake: Int)
    case close(roomID: String)
    case ping
    case join(roomID: String)

    package var rpcName: String {
        switch self {
        case .list: "duel_rooms_list"
        case .open: "duel_room_open"
        case .close: "duel_room_close"
        case .ping: "duel_room_ping"
        case .join: "duel_room_join"
        }
    }

    package var body: DuelRoomBody {
        switch self {
        case .list(let game): DuelRoomBody(game: game.rawValue)
        case .open(let game, let stake): DuelRoomBody(game: game.rawValue, stake: stake)
        case .close(let id): DuelRoomBody(room: id)
        case .ping: DuelRoomBody()
        case .join(let id): DuelRoomBody(room: id)
        }
    }
}

package struct DuelRoomBody: Encodable, Equatable, Sendable {
    var game: String?
    var stake: Int?
    var room: String?
    var protocolVersion = DuelRoomStore.protocolVersion

    private enum CodingKeys: String, CodingKey {
        case game = "p_game", stake = "p_stake", room = "p_room", protocolVersion = "p_protocol"
    }

    package func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(game, forKey: .game)
        try c.encodeIfPresent(stake, forKey: .stake)
        try c.encodeIfPresent(room, forKey: .room)
        try c.encode(protocolVersion, forKey: .protocolVersion)
    }
}

@MainActor
package protocol DuelRoomServing {
    func call(_ call: DuelRoomCall) async throws -> DuelRoomsResponse
}

/// 사용자 문구(서버 · 테스트 같은 내부 어휘 없음).
package enum DuelRoomText {
    package static let tabRooms = "방"
    package static let tabPeople = "상대 고르기"
    package static let roomsTitle = "기다리는 방"
    package static let create = "방 만들기"
    package static let createTitle = "방 만들기"
    package static let createHint = "판돈을 정해 방을 열어 두면, 누가 들어오는 순간 바로 대결이 시작돼요."
    package static let createButton = "만들기"
    package static let join = "참가"
    package static let notEnough = "루비 부족"
    package static let myRoomTitle = "내 방"
    package static let myRoomHint = "누가 들어오면 바로 시작해요 · 창을 닫아도 방은 30분 남아요"
    package static let closeRoom = "닫기"
    package static let emptyRooms = "기다리는 방이 없어요 · 방을 만들어 두고 일하세요"
    package static let loading = "방을 불러오는 중…"
    package static let stakeLabel = "판돈"
    package static func otherGameRoom(_ game: DuelRoomGame) -> String { "\(game.title) 방을 열어 두었어요" }
    package static func waiting(seconds: Int) -> String {
        if seconds < 60 { return "방금" }
        return "\(seconds / 60)분째 기다림"
    }
    /// 0 = "판돈 없이"(그룹 개편 DU-04 — 방을 열 때도 같은 선택).
    package static func stakeLine(_ stake: Int) -> String { DuelGroupText.stakeLine(stake) }

    /// 상태별 안내(열기 · 참가 · 닫기의 실패).
    package static func notice(_ status: DuelRoomStatus, need: Int? = nil) -> String? {
        switch status {
        case .ok: nil
        case .insufficient: need.map { "루비가 모자라요 · 판돈 \($0)" } ?? "루비가 모자라요"
        case .busy: "대결 중에는 방을 열거나 들어갈 수 없어요"
        case .roomGone: "방이 닫혔어요"
        case .ownRoom: "내가 연 방이에요"
        case .focused: "집중 모드를 끄면 들어갈 수 있어요"
        case .updateRequired, .unsupportedGame, .unsupportedClient: "앱을 업데이트하면 방을 쓸 수 있어요"
        case .blackout: "지금은 대결 신청을 받지 않는 시간이에요"
        case .hostBusy: "방장이 다른 신청을 기다리는 중이에요 · 잠시 뒤에 다시"
        // 내가 이용 정지(§13-7 · 05e — 방 열기 · 들어가기 맨 앞). 방장이 정지면 서버가 방을 닫고 room_gone 을 준다(위 줄).
        case .suspended: DuelGroupText.suspended
        // 〔GGL v2〕 같은 그룹 사람끼리라 못 한다 — 이름 붙은 까닭은 스토어가 `GameBlockHook` 으로 바꿔 쓴다(여기는 이름 모를 때 글).
        case .gameBlocked: GameBlockText.blockedFallback
        // 〔게임 스위치〕 꺼진 게임 방은 열기 · 들어가기를 받지 않는다 — 한 줄 안내 + 스위치 다시 읽기(스토어 고리).
        case .gameOff: GameSwitchText.off
        case .notFound, .stale: "방이 바뀌었어요 · 다시 불러올게요"
        case .invalid, .unauthorized, .unknown: "잠시 뒤에 다시 해 주세요"
        }
    }
}

@MainActor
@Observable
package final class DuelRoomStore {
    package nonisolated static let protocolVersion = 1
    /// 방장 숨 간격(서버는 75초 안 본 방을 목록에서 뺀다).
    package nonisolated static let pingSeconds: TimeInterval = 20

    package internal(set) var rooms: [DuelRoomGame: [DuelRoom]] = [:]
    package internal(set) var loadedGames: Set<DuelRoomGame> = []
    /// 내 방(열림 · 막 시작). 시작된 방은 방장 기기가 판을 받아 간 뒤에도 잠깐 남는다(서버 30분).
    package internal(set) var myRoom: DuelRoom?
    /// 문(서버 duel_rooms_min_build). nil = 아직 모름. 거짓이면 방 칸을 감춘다.
    package internal(set) var doorOpen: Bool?
    package internal(set) var stakes: [Int] = [3, 5, 10]
    package internal(set) var isBusy = false
    package var notice: String?
    /// 〔GGL〕 그룹 게임 잠그기 거절 고리(앱 조립이 넣는다 — `GameBlockHook`). 없으면 `game_blocked` 글이 이름 없이 그대로 보인다.
    package var gameBlockHook: GameBlockHook?
    /// 〔게임 스위치 12-12〕 서버가 끈 게임(앱이 `GameSwitchStore` 값으로 `DuelRoomGame.switchKey` 를 거쳐 넣는다 — 계약 §5).
    /// 그 게임의 기다리는 방 줄은 보이지 않는다(`rooms(for:)`). 서버 v1 은 꺼진 게임 방을 목록에서 빼지 않는다(계약 §9 v1.1 할 일).
    package var switchedOffGames: Set<DuelRoomGame> = []
    package var selectedStake = 5

    /// 루비 잔액(앱 미러 — WorkTimerStore 가 넣는다). [참가] · 판돈 버튼을 미리 막는 데만 쓴다(서버가 다시 잰다).
    @ObservationIgnored package var rubyBalanceSource: (@MainActor () -> Int?)?
    package var rubyBalance: Int? { rubyBalanceSource?() }

    /// 방장 기기 — 내 방에 사람이 들어와 판이 섰다(방마다 한 번).
    @ObservationIgnored package var onRoomStarted: (@MainActor (DuelRoomGame, String) -> Void)?
    /// 참가자 — 참가 ok(그 게임 판 id).
    @ObservationIgnored package var onJoined: (@MainActor (DuelRoomGame, String) -> Void)?

    @ObservationIgnored private var service: (any DuelRoomServing)?
    @ObservationIgnored let clock: () -> Date
    @ObservationIgnored private var serverOffsetMs: Double = 0
    @ObservationIgnored private var handledStarts: Set<String> = []
    @ObservationIgnored private var pingTask: Task<Void, Never>?
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var lastSignalPingAt: Date = .distantPast
    @ObservationIgnored private var pingStep: TimeInterval

    package init(service: (any DuelRoomServing)? = nil, clock: @escaping () -> Date = Date.init,
                 pingSeconds: TimeInterval = DuelRoomStore.pingSeconds) {
        self.service = service
        self.clock = clock
        self.pingStep = pingSeconds
    }

    package var isAvailable: Bool { service != nil && doorOpen == true }
    package var serverNowMs: Double { clock().timeIntervalSince1970 * 1000 + serverOffsetMs }

    package func rooms(for game: DuelRoomGame) -> [DuelRoom] {
        switchedOffGames.contains(game) ? [] : rooms[game] ?? []
    }
    package func myOpenRoom(for game: DuelRoomGame) -> DuelRoom? {
        guard let myRoom, myRoom.isOpen, myRoom.game == game else { return nil }
        return myRoom
    }
    /// 다른 게임에 열어 둔 내 방(이 게임 로비에 한 줄로 알린다).
    package func myOpenRoom(otherThan game: DuelRoomGame) -> DuelRoom? {
        guard let myRoom, myRoom.isOpen, let g = myRoom.game, g != game else { return nil }
        return myRoom
    }

    package func waitedSeconds(_ room: DuelRoom) -> Int { max(0, Int((serverNowMs - room.createdMs) / 1000)) }

    // MARK: 부르기

    /// 〔GGL〕 방 열기 · 들어가기 거절 글 — `game_blocked` 면 이름 붙은 까닭으로 바꾸고 `team_mine` 을 다시 읽게 한다.
    private func resolveBlock(_ text: String?, game: DuelRoomGame) -> String? {
        gameBlockHook.map { $0.resolve(text, game: game.rawValue) } ?? text
    }

    package func refresh(_ game: DuelRoomGame) async {
        guard let response = await perform(.list(game)) else { return }
        guard response.status == .ok else { return }
        rooms[game] = response.rooms ?? []
        loadedGames.insert(game)
        if let stakes = response.stakes, !stakes.isEmpty { self.stakes = stakes }
        applyMyRoom(response.myRoom, from: response)
    }

    package func open(_ game: DuelRoomGame, stake: Int) async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        guard let response = await perform(.open(game, stake: stake)) else { return }
        guard response.status == .ok else {
            notice = resolveBlock(DuelRoomText.notice(response.status, need: response.need ?? stake), game: game)
            return
        }
        notice = nil
        selectedStake = stake
        applyMyRoom(response.myRoom, from: response)
    }

    package func closeMyRoom() async {
        guard let room = myRoom, room.isOpen, !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        guard let response = await perform(.close(roomID: room.id)) else { return }
        if response.status == .ok || response.status == .notFound {
            applyMyRoom(response.myRoom, from: response)
            if let game = room.game { await refresh(game) }
        }
    }

    package func join(_ room: DuelRoom) async {
        guard !isBusy, let game = room.game else { return }
        isBusy = true
        defer { isBusy = false }
        guard let response = await perform(.join(roomID: room.id)) else { return }
        if response.status == .ok, let matchID = response.matchID, !matchID.isEmpty {
            notice = nil
            rooms[game]?.removeAll { $0.id == room.id }
            onJoined?(game, matchID.lowercased())
            return
        }
        // 박치기 축구 몫 거절(server_busy · dispute_hold · pair_hold …)은 공용 바꿈표에 없어 `room_gone` + `reason` 으로 온다 — **방은 그대로
        // 열려 있다**(계약 §9). 그 까닭 문구를 띄우고 방 줄은 지우지 않는다. `host_…` 이면 방이 닫혔다(공용 '방이 닫혔어요').
        if response.status == .roomGone, game == .bumpSoccer || game == .tankDuel, !BumpSoccerDuelText.roomGoneClosesRoom(response.reason) {
            // 〔GGL〕 `reason = game_blocked` 도 같은 고리를 지난다(그룹 이름 붙은 까닭 + `team_mine` 다시 읽기 — 다른 게임 방과 같은 문).
            notice = resolveBlock(BumpSoccerDuelText.roomGoneReason(response.reason), game: game)
                ?? DuelRoomText.notice(.invalid)
            await refresh(game)
            return
        }
        notice = resolveBlock(DuelRoomText.notice(response.status, need: response.need ?? room.stake), game: game)
        // 〔게임 스위치〕 꺼진 게임 방 — 그 줄을 지우고 끝(다시 읽으면 서버 v1 목록이 그 방을 되살린다 · 스위치 다시 읽기는 안내줄 고리).
        if response.status == .gameOff {
            rooms[game]?.removeAll { $0.id == room.id }
            return
        }
        if response.status == .roomGone || response.status == .hostBusy { rooms[game]?.removeAll { $0.id == room.id } }
        await refresh(game)
    }

    package func ping() async {
        guard let response = await perform(.ping), response.status == .ok else { return }
        applyMyRoom(response.myRoom, from: response)
    }

    /// 게임 초인종이 왔다 — 내 방이 열려 있으면 바로 숨을 쉰다(방에 사람이 들어온 신호일 수 있다). 1초에 한 번.
    package func handleGameSignal() {
        guard myRoom?.isOpen == true else { return }
        let now = clock()
        guard now.timeIntervalSince(lastSignalPingAt) >= 1 else { return }
        lastSignalPingAt = now
        Task { [weak self] in await self?.ping() }
    }

    package func attach(service: any DuelRoomServing) {
        reset()
        self.service = service
    }

    package func reset() {
        generation &+= 1
        pingTask?.cancel()
        pingTask = nil
        rooms = [:]
        loadedGames = []
        myRoom = nil
        doorOpen = nil
        notice = nil
        isBusy = false
        handledStarts = []
    }

    // MARK: 안쪽

    private func applyMyRoom(_ room: DuelRoom?, from response: DuelRoomsResponse) {
        myRoom = room
        if let room, room.isStarted, let game = room.game, let matchID = room.matchID,
           handledStarts.insert(room.id).inserted {
            onRoomStarted?(game, matchID.lowercased())
        }
        updatePing()
    }

    private func updatePing() {
        let wantsPing = myRoom?.isOpen == true
        if !wantsPing {
            pingTask?.cancel()
            pingTask = nil
            return
        }
        guard pingTask == nil else { return }
        let gen = generation
        let step = pingStep
        pingTask = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(step)) } catch { return }
                guard let self, gen == self.generation else { return }
                guard self.myRoom?.isOpen == true else { self.pingTask = nil; return }
                await self.ping()
            }
        }
    }

    private func perform(_ call: DuelRoomCall) async -> DuelRoomsResponse? {
        guard let service else { return nil }
        let gen = generation
        let sentMs = clock().timeIntervalSince1970 * 1000
        do {
            let response = try await service.call(call)
            guard gen == generation, !Task.isCancelled else { return nil }
            if let now = response.serverNowMs, now.isFinite, now > 0 {
                let recvMs = clock().timeIntervalSince1970 * 1000
                serverOffsetMs = now - (sentMs + recvMs) / 2
            }
            switch response.status {
            case .unsupportedClient:
                doorOpen = false
            case .ok:
                doorOpen = true
            default:
                break
            }
            return response
        } catch {
            guard gen == generation, !(error is CancellationError) else { return nil }
            notice = DuelRoomText.notice(.unknown)
            return nil
        }
    }
}

// MARK: - 실제 서버

@MainActor
private final class DuelRoomLiveService: DuelRoomServing {
    private weak var host: (any GomokuStoreHost)?

    init(host: any GomokuStoreHost) { self.host = host }

    func call(_ call: DuelRoomCall) async throws -> DuelRoomsResponse {
        guard let host, let userID = host.session?.userID else { throw CancellationError() }
        let generation = host.sessionGeneration
        let service = host.service
        let body = call.body
        let response: DuelRoomsResponse = try await host.withSessionRetry { session in
            guard host.sessionGeneration == generation, session.userID == userID else { throw CancellationError() }
            return try await service.duelRPC(call.rpcName, body: body, accessToken: session.accessToken)
        }
        guard host.sessionGeneration == generation, host.session?.userID == userID else { throw CancellationError() }
        return response
    }
}

extension DuelRoomStore {
    package func attach(host: any GomokuStoreHost) {
        attach(service: DuelRoomLiveService(host: host))
    }
}
