import Foundation
import Observation

// 게임 끄고 켜기 스위치(12-12 서버 안정화) — 서버 표 `public.game_off` 에 줄이 있으면 그 게임은 꺼짐, 없으면 켜짐(기본 = 모두 켜짐).
// 근거: 대표 글 #1750DF1B "그리고 앞으로 게임 출시할때 언제든 게임 막을 수 있게 해놓자." · 상시 규칙 #r_YBPkONiO6CrC
// ("게임을 낼 때는 서버에서 언제든 그 게임을 막을 수 있게(세 기기 모두) 해 두고 낸다").
// 계약: `.claude/game-switch-1212/CONTRACT-game-switch.md`(키 §2 · 앱이 읽는 값 §3 · 서버 답 §4 · 앱이 할 일 §5).
// 서버는 12-12 17:07 운영에 들어갔다(`20261212180000_game_switch.sql`).
//
// 공용 코어(맥 · 아이폰이 같이 쓴다). 이 파일이 지키는 것:
//  ① 키는 허브 칸 하나 = 키 하나(20개 — 서버 `game_switch_keys()` 와 같은 글자 · 같은 차례). 혼자 언덕 칸은 `hill_stunt`(12-19) —
//     `hill` 은 옛 맥 앱 숨김용으로 목록에만 남는다(새 앱 칸이 보지 않는다). **그룹 잠그기 키(`GameBlockKey`)와 다르다** —
//     GGL 은 tetris · crossy · hill 하나로 혼자 · 1:1 을 함께 막지만 스위치는 칸마다 따로다(`tetris` ≠ `tetris_duel`).
//     그래서 `GameBlockKey.keyOf`(끝의 `_duel` 을 뗀다)로 스위치 키를 만들지 마라 — 1:1 테트리스만 껐는데 혼자 테트리스까지 숨는다.
//  ② 읽기(`rpc/game_switches`, anon)는 너그럽다 — `off` 칸이 없거나 이상하면 빈 목록, 모르는 키(다음 게임)는 버린다, `v` 가 2 이상이어도 `off` 만.
//  ③ 못 읽으면(망 끊김 · 함수 없는 옛 서버 404) **마지막으로 읽은 값**을 쓴다. 한 번도 못 읽었으면 **모두 켜짐**(서버가 입구에서 막으므로 안전).
//     마지막 값은 UserDefaults 한 키에 둔다 — **계정과 무관**(anon 함수라 사람마다 같은 값).
//  ④ 화면은 읽기를 기다리지 않는다 — 저장값으로 먼저 그리고 받으면 다시 그린다(`off` 는 @Observable).
//  ⑤ 서버가 `game_off` 로 거절하면 스토어 글표가 `GameSwitchText.off` 한 줄을 주고, `GameBlockHook.resolve` 가 그 글을 보면
//     `onSwitchOff`(→ `refresh(force: true)`)를 부른다(GroupGameBlocks.swift). 스토어마다 손댈 곳을 하나로 줄인 자리다.

/// 스위치 키(계약 §2 — 서버 정본 `public.game_switch_keys()` 와 같은 글자 · **같은 차례**). **영문 고정 · 이름 바꾸기 금지 · 새 게임은 끝에 더한다.**
/// 앱 안에서만 도는 모드(연습 · 컴퓨터 상대)는 그 게임 키를 따른다(따로 키 없음 — 박치기 축구가 꺼지면 연습까지 숨는다).
package enum GameSwitchKey: String, CaseIterable, Codable, Sendable, Hashable {
    // 혼자 하기(`minigame_start_round(p_game)` — `MiniGameKind.switchKey`).
    case timingBar = "timing_bar"
    case flappy
    case tetris
    case crossy
    case hill
    case tank
    // 1:1 · 여럿이(서버 입구 함수가 이 글자로 `game__off` 를 부른다).
    case gomoku
    case chess
    /// 1:1 테트리스 — 서버 함수 이름은 `tetris_challenge`, 대기방 게임 이름은 `tetris`(`DuelRoomGame.switchKey` 가 바꾼다).
    case tetrisDuel = "tetris_duel"
    case crossyDuel = "crossy_duel"
    case reversi
    case alkkagi
    case rummy
    case mahjong
    case yut
    case tug
    case hillDuel = "hill_duel"
    /// 1:1 박치기 축구 **+ 컴퓨터와 연습(앱 안)**.
    case bumpSoccer = "bump_soccer"
    /// 아잉 탱크 1:1(탱크 서버 초안이 `game_switch_keys()` 끝에 더한다 — 혼자 판 `tank` 와 따로).
    case tankDuel = "tank_duel"
    /// 혼자 언덕 드라이브 **묘기 코스**(12-19 · 대표 #d_I46mw2DgbD4Q) — 새 앱의 혼자 언덕 칸은 이 키를 본다(`MiniGameKind.hill.switchKey`).
    /// `hill` 줄은 옛 맥 0.4.7~0.4.9(고전 코스)를 숨기는 데만 남는다. 서버 `game__off('hill')` 이 이 줄로 판정한다
    /// (`.claude/games-fb-1212/hill/server-1218/draft/20261219160000_hill_stunt_switch.sql`).
    case hillStunt = "hill_stunt"
    /// 산타 보스전(12-21 · 대표 #d_DsRR0MIxBrlY — 기간 행사). 서버 `game_switch_keys()` 21번째(`santa_boss_event.sql` ③).
    /// 꺼지면 미션 화면 '크리스마스 이벤트' 의 산타 줄이 사라지고 `event_boss_start` 가 `game_off`(시작한 판의 잡기는 인정 — `SantaBossEvent.swift`).
    case santaBoss = "santa_boss"
}

/// 세 기기 같은 글자. 글자를 바꾸면 세 기기를 같이 바꾼다.
package enum GameSwitchText {
    /// 서버 `game_off`(신청 · 수락 · 대기방 · 여럿 만들기/들어가기/시작 · 혼자 판 시작) — 짧은 안내 한 줄(계약 §5).
    /// 스토어 글표가 이 글을 주면 `GameBlockHook` 이 스위치를 다시 읽게 한다 — **이 글을 다른 뜻으로 쓰지 마라**(다시 읽기 방아쇠다).
    package static let off = "지금은 쉬는 중인 게임이에요"
}

extension MiniGameKind {
    /// 혼자 하기 칸의 스위치 키 — rawValue 그대로(`minigame_start_round(p_game)` 이 같은 글자로 막는다).
    /// 단 언덕은 `hill_stunt`(12-19 묘기 코스 — 서버 `game__off('hill')` 이 `hill_stunt` 줄을 본다 · `hill` 줄은 옛 맥 숨김 전용).
    package var switchKey: GameSwitchKey {
        switch self {
        case .timingBar: .timingBar
        case .flappy: .flappy
        case .tetris: .tetris
        case .crossy: .crossy
        case .hill: .hillStunt
        case .tank: .tank
        }
    }
}

extension DuelRoomGame {
    /// 대기방 게임 이름 → 스위치 키(서버 `game__room_key()` 와 같은 규칙 — `tetris` → `tetris_duel`, 나머지는 같은 글자).
    package var switchKey: GameSwitchKey {
        switch self {
        case .gomoku: .gomoku
        case .chess: .chess
        case .tetris: .tetrisDuel
        case .reversi: .reversi
        case .crossyDuel: .crossyDuel
        case .alkkagi: .alkkagi
        case .hillDuel: .hillDuel
        case .bumpSoccer: .bumpSoccer
        case .tankDuel: .tankDuel
        }
    }
}

// MARK: - 선(관대한 디코드)

/// `rpc/game_switches` 응답 `{"v": 1, "off": ["hill", …], "keys": [...]}`. 칸마다 너그럽다(머리말 ②) —
/// 응답 전체가 객체가 아닐 때만 던진다(그때 스토어는 값을 유지한다).
package struct GameSwitchesResponse: Decodable, Equatable, Sendable {
    /// 서버 판(지금 1). 2 이상이어도 `off` 만 읽는다.
    package var version: Int?
    /// 지금 꺼진 키 — 앱이 아는 키만.
    package var off: Set<GameSwitchKey>
    /// 서버가 아는 전체 키(진단용 — 글자 그대로, 모르는 키 포함).
    package var keys: [String]

    package init(version: Int? = 1, off: Set<GameSwitchKey>, keys: [String] = GameSwitchKey.allCases.map(\.rawValue)) {
        self.version = version
        self.off = off
        self.keys = keys
    }

    private enum CodingKeys: String, CodingKey { case v, off, keys }

    package init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = (try? c.decodeIfPresent(Int.self, forKey: .v)) ?? nil
        let offRaw = ((try? c.decodeIfPresent([GameSwitchLossyString].self, forKey: .off)) ?? nil) ?? []
        off = Set(offRaw.compactMap { $0.value.flatMap(GameSwitchKey.init(rawValue:)) })
        let keysRaw = ((try? c.decodeIfPresent([GameSwitchLossyString].self, forKey: .keys)) ?? nil) ?? []
        keys = keysRaw.compactMap(\.value)
    }
}

private struct GameSwitchLossyString: Decodable {
    let value: String?
    init(from decoder: any Decoder) throws {
        value = try? decoder.singleValueContainer().decode(String.self)
    }
}

// MARK: - 서비스

/// 스위치를 읽는 곳. nil = 이 서버에 함수가 없음(옛 서버 404 · PGRST202) — 스토어는 값을 유지한다.
package protocol GameSwitchServing: Sendable {
    func fetchGameSwitches() async throws -> GameSwitchesResponse?
}

extension SupabaseWorkService: GameSwitchServing {
    /// `game_switches()` anon(로그인 전에도 된다 · 인자 없음). 함수가 없으면 nil(`optionalRPC`), 그 밖 오류는 던진다.
    package func fetchGameSwitches() async throws -> GameSwitchesResponse? {
        try await optionalRPC("game_switches", body: EmptyRPCBody(), accessToken: nil)
    }
}

// MARK: - 스토어

/// 지금 꺼진 게임(앱 하나에 하나 — 맥 `WorkTimerStore` · 폰 `MobileAppModel` 이 만든다).
/// 읽는 때(계약 §3): 앱이 켜질 때 · 앞으로 나올 때(맥은 클라 게이트 5분 박자) · 게임 허브를 열 때 — `refresh()`(60초 스로틀) ·
/// 서버가 `game_off` 로 거절했을 때 — `refresh(force: true)`(`GameBlockHook` 의 `onSwitchOff`).
@MainActor
@Observable
package final class GameSwitchStore {
    /// 마지막 값을 두는 키(계정과 무관 — 머리말 ③).
    package nonisolated static let defaultsKey = "check.gameSwitches.off"
    /// 평소 읽기 간격(초). `force` 는 이 간격을 보지 않는다.
    package nonisolated static let throttleSeconds: TimeInterval = 60

    /// 지금 꺼진 키. 처음엔 저장값, 없으면 빈 집합(= 모두 켜짐).
    package private(set) var off: Set<GameSwitchKey>

    /// 값이 바뀌었을 때(읽기 성공 뒤 · 같은 값이면 부르지 않는다). 앱이 게임 스토어의 `isSwitchedOff` 깃발을 여기서 맞춘다.
    @ObservationIgnored package var onChange: (@MainActor (Set<GameSwitchKey>) -> Void)?
    @ObservationIgnored package var clock: () -> Date

    @ObservationIgnored private var service: (any GameSwitchServing)?
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var lastAttemptAt: Date?
    @ObservationIgnored private var inFlight = false
    /// 읽는 중에 `force` 가 또 왔다 — 지금 읽기가 그 거절보다 앞서 나갔을 수 있으니 끝나면 한 번 더 읽는다.
    @ObservationIgnored private var forceAgain = false

    package init(service: (any GameSwitchServing)? = nil, defaults: UserDefaults = .standard,
                 clock: @escaping () -> Date = Date.init) {
        self.service = service
        self.defaults = defaults
        self.clock = clock
        off = Self.restored(defaults)
    }

    /// 서비스를 잇는다(앱 조립 — 서비스가 스토어보다 늦게 서는 자리). 값 · 스로틀은 그대로다.
    package func attach(service: any GameSwitchServing) {
        self.service = service
    }

    /// 이 게임이 지금 꺼졌는가.
    package func isOff(_ key: GameSwitchKey) -> Bool { off.contains(key) }

    /// 스위치를 읽는다. 평소엔 마지막 시도에서 60초가 지나야 나가고, `force` 는 바로 나간다(`game_off` 를 받았을 때).
    /// 서비스가 없거나 · 함수가 없거나(nil) · 실패하면 값을 바꾸지 않는다(머리말 ③).
    package func refresh(force: Bool = false) async {
        if inFlight {
            if force { forceAgain = true }
            return
        }
        if !force, let lastAttemptAt, clock().timeIntervalSince(lastAttemptAt) < Self.throttleSeconds { return }
        guard let service else { return }
        inFlight = true
        defer { inFlight = false }
        var again = true
        while again {
            again = false
            forceAgain = false
            lastAttemptAt = clock()
            if let response = try? await service.fetchGameSwitches() { apply(response.off) }
            again = forceAgain
        }
    }

    private func apply(_ next: Set<GameSwitchKey>) {
        defaults.set(next.map(\.rawValue).sorted(), forKey: Self.defaultsKey)
        guard next != off else { return }
        off = next
        onChange?(next)
    }

    private static func restored(_ defaults: UserDefaults) -> Set<GameSwitchKey> {
        Set((defaults.stringArray(forKey: defaultsKey) ?? []).compactMap(GameSwitchKey.init(rawValue:)))
    }
}
