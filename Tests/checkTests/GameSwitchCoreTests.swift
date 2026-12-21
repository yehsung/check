import Foundation
import Testing
@testable import CheckCore

// 게임 끄고 켜기 스위치(12-12) 공용 코어 — 계약 `.claude/game-switch-1212/CONTRACT-game-switch.md` · 코어 할 일 `devices/TODO-mac.md` §0 · §5.
// 근거: 대표 글 #1750DF1B "그리고 앞으로 게임 출시할때 언제든 게임 막을 수 있게 해놓자." · 상시 규칙 #r_YBPkONiO6CrC.
// 서버 값은 운영 본문(`server/20261212180000_game_switch.sql` — `game_switches()` · 입구 함수의 `jsonb_build_object('status', 'game_off')`)을
// 손으로 옮긴 견본이다. `Fixtures/game-switch/game_switches__1212.json` = 12-12 17:07 운영 값(네 키 꺼짐 · keys = `game_switch_keys()` 차례 그대로).
//
// ★ 이 파일은 **혼자 선다** — 맥 담당이 이 커밋만 cherry-pick 해 가므로 두 줄기에 다 있는 도우미만 쓴다
//   (`GomokuStubProtocol` · `CheckTestScratch` · 알까기 `AKScript`/`AK` · 대기방 `DRScript`/`drFixture`).
//
// 없으면 어떤 결함이 초록으로 지나가는가(시험마다 한 줄):
//  · 키 글자 · 차례가 서버와 어긋나거나 1:1 테트리스가 혼자 테트리스와 같은 키가 된다 → `keysMatchServer`.
//  · `game_off` 가 `.unknown` 으로 접혀 '잠시 후 다시' · 무음 · '업데이트 필요'가 된다 → `statusVocabulary` · `textTables` · `alkkagiKeepsAvailability`.
//  · 혼자 판 시작 `game_off` 가 30분 동안 30초마다 되풀이된다 → `startRoundGameOffStopsRetryLoop`.
//  · 못 읽으면 값을 지우거나(모두 켜짐으로 튐) 스로틀이 없어 창을 열 때마다 두드린다 → `GameSwitchStoreTests`.
//  · `game_off` 를 받고도 스위치를 다시 읽지 않는다 · 받은 신청 카드가 남아 같은 거절을 되풀이한다 → `GameSwitchStoreHookTests`.

private func gsDecode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    return try decoder.decode(T.self, from: Data(json.utf8))
}

private func gsFixture(_ name: String) throws -> String {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("Fixtures/game-switch/\(name).json")
    return try String(contentsOf: url, encoding: .utf8)
}

/// 계약 §2 표 그대로(서버 `game_switch_keys()` 차례).
private let gsContractKeys = [
    "timing_bar", "flappy", "tetris", "crossy", "hill", "tank",
    "gomoku", "chess", "tetris_duel", "crossy_duel", "reversi", "alkkagi",
    "rummy", "mahjong", "yut", "tug", "hill_duel", "bump_soccer", "tank_duel", "hill_stunt",
    "santa_boss",
]

// MARK: - 키 · 선 · 글

@Suite("게임 스위치 — 키 · 선 · 상태 글자 · 글표")
struct GameSwitchWireTests {
    @Test("키 21 — 서버 game_switch_keys() 글자 · 차례 그대로 · 혼자 6 + 함께 13 + 옛 앱 hill 1 + 산타 보스전 1 · 그룹 잠그기 키와 섞이지 않는다")
    func keysMatchServer() throws {
        // 언덕 묘기 코스 스위치(12-19) 서버 초안을 시험 DB 에 올린 뒤 받은 답 — 운영에 올리면 이 값이 된다(hill_stunt 가 끝에 붙고 꺼진 채).
        let hillDraft = try gsDecode(GameSwitchesResponse.self, try gsFixture("game_switches__1219_hill_stunt_draft"))
        #expect(hillDraft.off.contains(.hill) && hillDraft.off.contains(.hillStunt), "옛 앱 숨김 hill · 새 앱 hill_stunt 가 둘 다 꺼진 채여야 한다")
        // 산타 보스전(12-21 · `santa_boss_event.sql` ③) — 키 목록 끝에 santa_boss(21번째).
        let server = try gsDecode(GameSwitchesResponse.self, try gsFixture("game_switches__1221_santa_boss_draft"))
        #expect(GameSwitchKey.allCases.map(\.rawValue) == server.keys, "서버 정본 목록과 글자 · 차례가 다르다")
        #expect(GameSwitchKey.allCases.map(\.rawValue) == gsContractKeys)
        #expect(Set(server.keys).count == 21)
        #expect(server.keys.last == "santa_boss")

        // 혼자 하기 여섯 칸 = MiniGameKind 그대로(서버 minigame_start_round(p_game) 이 같은 글자로 막는다) —
        // 단 언덕은 hill_stunt(12-19 · 서버 game__off('hill') 이 hill_stunt 줄을 본다 · hill 줄은 옛 맥 고전 코스 숨김 전용).
        for kind in MiniGameKind.allCases where kind != .hill {
            #expect(kind.switchKey.rawValue == kind.rawValue, "\(kind) 혼자 칸 키가 판 이름과 다르다")
        }
        #expect(MiniGameKind.hill.switchKey == .hillStunt)
        let together: [GameSwitchKey] = [.gomoku, .chess, .tetrisDuel, .crossyDuel, .reversi, .alkkagi,
                                         .rummy, .mahjong, .yut, .tug, .hillDuel, .bumpSoccer, .tankDuel]
        #expect(MiniGameKind.allCases.count + together.count + 2 == 21)
        // 허브 칸이 보지 않는 키는 옛 앱 숨김용 hill 과 산타 보스전(미션 화면 '크리스마스 이벤트' 줄이 본다) 둘이다.
        #expect(Set(GameSwitchKey.allCases).subtracting(Set(MiniGameKind.allCases.map(\.switchKey)).union(together)) == [.hill, .santaBoss])

        // 대기방 게임 이름 → 키(서버 game__room_key): tetris 만 tetris_duel, 나머지는 같은 글자.
        #expect(DuelRoomGame.tetris.switchKey == .tetrisDuel)
        for game in DuelRoomGame.allCases where game != .tetris {
            #expect(game.switchKey.rawValue == game.rawValue, "\(game) 방 → 키가 서버와 다르다")
        }
        // ★ 섞임 함정: 1:1 테트리스 · 길건너 · 언덕은 혼자 하기와 다른 키다(GGL 키 · keyOf 는 `_duel` 을 떼어 하나로 접는다).
        #expect(DuelRoomGame.tetris.switchKey != MiniGameKind.tetris.switchKey)
        #expect(DuelRoomGame.crossyDuel.switchKey != MiniGameKind.crossy.switchKey)
        #expect(DuelRoomGame.hillDuel.switchKey != MiniGameKind.hill.switchKey)
        #expect(GameBlockKey.keyOf(GameSwitchKey.tetrisDuel.rawValue) == GameSwitchKey.tetris.rawValue,
                "keyOf 는 `_duel` 을 뗀다 — 그래서 스위치 키를 keyOf 로 만들면 안 된다(이 줄이 바뀌면 위 머리말도 다시 볼 것)")
    }

    @Test("응답 읽기 — 운영 값 넷 꺼짐 · 모르는 키 · 이상한 칸은 버림 · 칸 없음 = 모두 켜짐 · v2 여도 off 만 · 객체가 아니면 던짐")
    func responseDecode() throws {
        let now = try gsDecode(GameSwitchesResponse.self, try gsFixture("game_switches__1212"))
        #expect(now.version == 1)
        #expect(now.off == [.hill, .hillDuel, .bumpSoccer, .tank])

        let odd = try gsDecode(GameSwitchesResponse.self, #"{"v": 2, "off": ["hill", "future_game", 3, null, "tetris_duel"], "keys": "x"}"#)
        #expect(odd.off == [.hill, .tetrisDuel], "모르는 키 · 글자 아닌 칸이 아는 키까지 버렸다")
        #expect(odd.keys.isEmpty && odd.version == 2)
        #expect(try gsDecode(GameSwitchesResponse.self, "{}").off.isEmpty, "칸 없음 = 모두 켜짐")
        #expect(try gsDecode(GameSwitchesResponse.self, #"{"v": 1, "off": null}"#).off.isEmpty)
        #expect(try gsDecode(GameSwitchesResponse.self, #"{"v": "1", "off": "hill"}"#).off.isEmpty, "배열이 아닌 off 는 빈 목록")
        #expect(throws: (any Error).self) { try gsDecode(GameSwitchesResponse.self, "[]") }
    }

    @Test("상태 글자 — 열거 13개 모두 game_off → .gameOff(모르는 값으로 접히지 않는다)")
    func statusVocabulary() throws {
        func decode<T: Decodable>(_: T.Type) throws -> T { try JSONDecoder().decode(T.self, from: Data(#""game_off""#.utf8)) }
        #expect(try decode(GomokuRPCStatus.self) == .gameOff)
        #expect(try decode(ChessRPCStatus.self) == .gameOff)
        #expect(try decode(TetrisRPCStatus.self) == .gameOff)
        #expect(try decode(ReversiRPCStatus.self) == .gameOff)
        #expect(try decode(CrossyDuelRPCStatus.self) == .gameOff)
        #expect(try decode(AlkkagiRPCStatus.self) == .gameOff)
        #expect(try decode(HillDuelRPCStatus.self) == .gameOff)
        #expect(try decode(BumpSoccerDuelStatus.self) == .gameOff)
        #expect(try decode(TugRPCStatus.self) == .gameOff)
        #expect(try decode(YutRPCStatus.self) == .gameOff)
        #expect(try decode(RummyRPCStatus.self) == .gameOff)
        #expect(try decode(MahjongRPCStatus.self) == .gameOff)
        #expect(DuelRoomStatus(rawValue: "game_off") == .gameOff)
        #expect(try JSONDecoder().decode(DuelRoomsResponse.self, from: Data(#"{"status": "game_off"}"#.utf8)).status == .gameOff)
        // 기준선: 모르는 글자는 여전히 unknown.
        #expect(try JSONDecoder().decode(GomokuRPCStatus.self, from: Data(#""game_off_v2""#.utf8)) == .unknown)
    }

    @Test("글표 — game_off 는 어디서나 '지금은 쉬는 중인 게임이에요' · 수락 표는 수락일 때만(거절은 서버가 그대로 받는다)")
    func textTables() {
        let off = GameSwitchText.off
        #expect(off == "지금은 쉬는 중인 게임이에요")
        // 신청 · 수락 두 표(1:1 여섯).
        #expect(GomokuNoticeText.challenge(.gameOff) == off)
        #expect(GomokuNoticeText.respond(accept: true, .gameOff) == off)
        #expect(GomokuNoticeText.respond(accept: false, .gameOff) != off, "거절에 꺼짐 글을 썼다")
        #expect(ChessNoticeText.challenge(.gameOff) == off)
        #expect(ChessNoticeText.respond(accept: true, .gameOff) == off)
        #expect(ChessNoticeText.respond(accept: false, .gameOff) != off)
        #expect(TetrisDuelNoticeText.challenge(.gameOff) == off)
        #expect(TetrisDuelNoticeText.respond(accept: true, .gameOff) == off)
        #expect(TetrisDuelNoticeText.respond(accept: false, .gameOff) != off)
        #expect(ReversiNoticeText.challenge(.gameOff) == off)
        #expect(ReversiNoticeText.respond(accept: true, .gameOff) == off)
        #expect(ReversiNoticeText.respond(accept: false, .gameOff) != off)
        #expect(CrossyDuelNoticeText.challenge(.gameOff) == off)
        #expect(CrossyDuelNoticeText.respond(accept: true, .gameOff) == off)
        #expect(CrossyDuelNoticeText.respond(accept: false, .gameOff) != off)
        #expect(AlkkagiNoticeText.challenge(.gameOff) == off)
        #expect(AlkkagiNoticeText.respond(accept: true, .gameOff) == off)
        #expect(AlkkagiNoticeText.respond(accept: false, .gameOff) != off)
        // 한 표(언덕 · 축구는 전에 unknown 이 nil 이라 글이 안 떴다).
        #expect(HillDuelNoticeText.status(.gameOff) == off)
        #expect(BumpSoccerDuelText.status(.gameOff) == off)
        #expect(BumpSoccerDuelText.roomGoneReason("game_off") == off, "축구 방 room_gone + reason 길로 와도 같은 글")
        #expect(TugNoticeText.status(.gameOff) == off)
        #expect(YutNoticeText.status(.gameOff) == off)
        for action in [RummyNoticeText.Action.create, .invite, .join, .start] {
            #expect(RummyNoticeText.status(.gameOff, for: action) == off)
        }
        for action in [MahjongNoticeText.Action.create, .invite, .join, .start] {
            #expect(MahjongNoticeText.status(.gameOff, for: action) == off)
        }
        #expect(DuelRoomText.notice(.gameOff) == off)
        // 기준선: 그룹 막기 글과 다르다(고리가 둘을 가른다).
        #expect(off != GameBlockText.blockedFallback)
    }

    @Test("혼자 판 시작 game_off — 백오프 없이 그 게임의 토큰 기다리는 인편만 지운다 · 30분 되풀이가 한 번으로(옛 판 되돌이)")
    func startRoundGameOffStopsRetryLoop() throws {
        let refused = try gsDecode(MiniGameStartRoundResponse.self, #"{"status": "game_off"}"#)
        #expect(refused.isGameOff && refused.token == nil && !refused.isGameBlocked)
        #expect(!(try gsDecode(MiniGameStartRoundResponse.self, #"{"status": "ok", "token": "t-1"}"#).isGameOff))
        #expect(MiniGameSubmitRules.startRefusalDropsTokenWaits(MiniGameSubmitRules.gameOffStatus))
        for other in ["ok", "game_blocked", "invalid", "unauthorized", "too_fast", "brand_new", ""] {
            #expect(!MiniGameSubmitRules.startRefusalDropsTokenWaits(other), "\(other) 는 지금처럼 백오프한다")
        }

        // 30분(인편 수명)을 1초 박자로 돌린다 — 맥 `performBeginMiniGameRound` · 폰 `performStartRound` 가 할 일을 코어 판정만으로.
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        func run(_ status: String) -> (calls: Int, left: [MiniGamePendingSubmit]) {
            var pending = [
                MiniGamePendingSubmit(id: UUID(), kind: .hill, score: 120, token: nil, tokenIssuedAt: nil, recordedAt: t0, attempts: 0),
                MiniGamePendingSubmit(id: UUID(), kind: .hill, score: 80, token: nil, tokenIssuedAt: nil, recordedAt: t0, attempts: 0),
                // 다른 게임 인편은 건드리지 않는다(토큰 기다림 · 토큰 듦 둘 다).
                MiniGamePendingSubmit(id: UUID(), kind: .flappy, score: 9, token: nil, tokenIssuedAt: nil, recordedAt: t0, attempts: 0),
                MiniGamePendingSubmit(id: UUID(), kind: .tetris, score: 3, token: "tok", tokenIssuedAt: t0, recordedAt: t0, attempts: 0),
            ]
            var calls = 0
            var now = t0
            while now < t0.addingTimeInterval(MiniGameSubmitRules.pendingTTL - 1) {
                if case .requestToken = pending.nextStep(for: .hill, at: now) {
                    calls += 1
                    if MiniGameSubmitRules.startRefusalDropsTokenWaits(status) {
                        pending.removeTokenWaits(for: .hill)
                    } else if let index = pending.firstIndex(where: { $0.kind == .hill && $0.token == nil }) {
                        pending[index].noteFailure(delays: MiniGameSubmitRules.retryDelays, at: now)
                    }
                }
                now = now.addingTimeInterval(1)
            }
            return (calls, pending)
        }
        let off = run(MiniGameSubmitRules.gameOffStatus)
        #expect(off.calls == 1, "꺼진 게임에 판 시작을 \(off.calls)번 청했다")
        #expect(!off.left.contains { $0.kind == .hill }, "꺼진 게임 인편이 남았다 — 백오프 타이머가 다시 선다")
        #expect(off.left.map(\.kind) == [.flappy, .tetris], "다른 게임 인편까지 지웠다")
        #expect(off.left.nextRetryDate(after: t0) == nil)
        // 기준선(옛 판 모습): 가리지 않고 백오프하면 30분 동안 약 60번.
        let old = run("brand_new")
        #expect(old.calls > 50, "기준선이 무너졌다 — 되풀이 모형이 옛 판과 다르다(\(old.calls))")

        // 토큰을 든 인편은 꺼져도 남긴다(제출은 막지 않는다 — 계약 §4).
        var mixed = [
            MiniGamePendingSubmit(id: UUID(), kind: .tank, score: 5, token: "live", tokenIssuedAt: t0, recordedAt: t0, attempts: 0),
            MiniGamePendingSubmit(id: UUID(), kind: .tank, score: 6, token: nil, tokenIssuedAt: nil, recordedAt: t0, attempts: 0),
        ]
        #expect(mixed.removeTokenWaits(for: .tank) == 1)
        #expect(mixed.map(\.token) == ["live"])
    }
}

// MARK: - 스위치 스토어

/// 대역 서비스 — 정해 둔 답을 차례로(마지막 하나는 남는다). `duringCall` 은 읽는 중에 끼어들 일(겹친 force).
private actor GSFakeService: GameSwitchServing {
    enum Reply: Sendable { case off(Set<GameSwitchKey>), missing, failure }

    private var replies: [Reply]
    private(set) var calls = 0
    private var duringCall: (@Sendable (Int) async -> Void)?

    init(_ replies: [Reply]) { self.replies = replies }

    func setDuringCall(_ body: @escaping @Sendable (Int) async -> Void) { duringCall = body }

    func fetchGameSwitches() async throws -> GameSwitchesResponse? {
        calls += 1
        let call = calls
        if let duringCall { await duringCall(call) }
        let reply = replies.count > 1 ? replies.removeFirst() : (replies.first ?? .missing)
        switch reply {
        case let .off(keys): return GameSwitchesResponse(off: keys)
        case .missing: return nil
        case .failure: throw URLError(.notConnectedToInternet)
        }
    }
}

@MainActor
private final class GSClock {
    var now = Date(timeIntervalSince1970: 1_800_000_000)
    func advance(_ seconds: TimeInterval) { now = now.addingTimeInterval(seconds) }
}

private final class GSFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var stored = false
    var value: Bool {
        get { lock.lock(); defer { lock.unlock() }; return stored }
        set { lock.lock(); stored = newValue; lock.unlock() }
    }
}

@MainActor
@Suite("게임 스위치 — 스토어(마지막 값 · 스로틀 · force · 못 읽으면 유지)", .serialized)
struct GameSwitchStoreTests {
    @Test("처음은 모두 켜짐 · 읽으면 저장 · 다시 켜면 저장값으로 바로(읽기를 기다리지 않는다) · 저장값의 모르는 키는 버림")
    func savedValueOrAllOn() async {
        let defaults = CheckTestScratch.defaults()
        let clock = GSClock()
        let fake = GSFakeService([.off([.hill, .tank])])
        let store = GameSwitchStore(service: fake, defaults: defaults, clock: { clock.now })
        #expect(store.off.isEmpty && !store.isOff(.hill), "저장값이 없는데 꺼진 게임이 있다")
        await store.refresh()
        #expect(store.off == [.hill, .tank] && store.isOff(.tank) && !store.isOff(.hillDuel))
        #expect(defaults.stringArray(forKey: GameSwitchStore.defaultsKey) == ["hill", "tank"])

        let relaunched = GameSwitchStore(service: nil, defaults: defaults)
        #expect(relaunched.off == [.hill, .tank], "다시 켠 앱이 저장값을 안 읽었다")
        defaults.set(["hill", "future_game"], forKey: GameSwitchStore.defaultsKey)
        #expect(GameSwitchStore(defaults: defaults).off == [.hill])
        #expect(GameSwitchStore.defaultsKey == "check.gameSwitches.off")
    }

    @Test("평소 60초 스로틀 · force 는 바로 · 스로틀은 마지막 시도부터")
    func throttleAndForce() async {
        let clock = GSClock()
        let fake = GSFakeService([.off([.hill])])
        let store = GameSwitchStore(service: fake, defaults: CheckTestScratch.defaults(), clock: { clock.now })
        await store.refresh()
        #expect(await fake.calls == 1)
        clock.advance(30)
        await store.refresh()
        #expect(await fake.calls == 1, "60초 안에 또 읽었다(창을 열 때마다 두드린다)")
        await store.refresh(force: true)
        #expect(await fake.calls == 2, "game_off 를 받았는데 바로 안 읽었다")
        clock.advance(59)
        await store.refresh()
        #expect(await fake.calls == 2, "force 시도도 스로틀의 기준이다")
        clock.advance(2)
        await store.refresh()
        #expect(await fake.calls == 3)
    }

    @Test("못 읽으면(함수 없음 nil · 망 실패 · 서비스 없음) 값 · 저장값을 유지 · 빈 목록이 오면 모두 켜짐")
    func keepsValueWhenMissingOrFailing() async {
        let defaults = CheckTestScratch.defaults()
        let fake = GSFakeService([.off([.chess]), .missing, .failure, .off([])])
        let store = GameSwitchStore(service: fake, defaults: defaults)
        await store.refresh(force: true)
        #expect(store.off == [.chess])
        await store.refresh(force: true)
        #expect(store.off == [.chess], "옛 서버(함수 없음)가 값을 지웠다")
        await store.refresh(force: true)
        #expect(store.off == [.chess], "망 실패가 값을 지웠다")
        #expect(defaults.stringArray(forKey: GameSwitchStore.defaultsKey) == ["chess"])
        await store.refresh(force: true)
        #expect(store.off.isEmpty && defaults.stringArray(forKey: GameSwitchStore.defaultsKey) == [])
        #expect(await fake.calls == 4)

        let bare = GameSwitchStore(service: nil, defaults: defaults)
        await bare.refresh(force: true)
        #expect(bare.off.isEmpty)
        bare.attach(service: GSFakeService([.off([.yut])]))
        await bare.refresh(force: true)
        #expect(bare.off == [.yut], "늦게 이은 서비스로 안 읽었다")
    }

    @Test("onChange — 값이 바뀔 때만 한 번")
    func onChangeOnlyOnChange() async {
        let fake = GSFakeService([.off([.yut]), .off([.yut]), .off([])])
        let store = GameSwitchStore(service: fake, defaults: CheckTestScratch.defaults())
        var seen: [Set<GameSwitchKey>] = []
        store.onChange = { seen.append($0) }
        await store.refresh(force: true)
        await store.refresh(force: true)
        await store.refresh(force: true)
        #expect(seen == [[.yut], []])
    }

    @Test("읽는 중에 force 가 또 오면 끝난 뒤 한 번 더(앞선 읽기가 거절보다 먼저 나갔을 수 있다) · 평소 부름은 합친다")
    func forceDuringFlightReadsAgain() async {
        let fake = GSFakeService([.off([.hill]), .off([.hill, .tug])])
        let store = GameSwitchStore(service: fake, defaults: CheckTestScratch.defaults())
        await fake.setDuringCall { call in
            guard call == 1 else { return }
            await store.refresh()
            await store.refresh(force: true)
        }
        await store.refresh()
        #expect(await fake.calls == 2)
        #expect(store.off == [.hill, .tug], "겹친 force 뒤의 값을 안 읽었다")
    }

    @Test("진짜 서비스 — rpc/game_switches 에 {} · 운영 값 읽기 · 함수 없는 옛 서버(404)는 값 유지")
    func realServiceRoundTrip() async throws {
        let host = "gs-switch-\(UUID().uuidString.prefix(8))".lowercased()
        let body = try gsFixture("game_switches__1212")
        let missing = GSFlag()
        GomokuStubProtocol.register(host: host) { rpc, _, _ in
            guard rpc == "game_switches" else { return nil }
            if missing.value {
                return GomokuStubProtocol.Reply(status: 404, body: #"{"code": "PGRST202", "message": "Could not find the function public.game_switches"}"#)
            }
            return GomokuStubProtocol.Reply(body: body)
        }
        let service = SupabaseWorkService(projectURL: URL(string: "http://\(host)")!, anonKey: "anon-test-key",
                                          session: GomokuStubProtocol.session())
        let store = GameSwitchStore(service: service, defaults: CheckTestScratch.defaults())
        await store.refresh()
        #expect(store.off == [.hill, .hillDuel, .bumpSoccer, .tank])
        let calls = GomokuStubProtocol.calls(host: host, rpc: "game_switches")
        #expect(calls.count == 1 && calls.first?.json.isEmpty == true, "인자 없는 함수에 {} 를 안 실었다")
        missing.value = true
        await store.refresh(force: true)
        #expect(GomokuStubProtocol.count(host: host, rpc: "game_switches") == 2)
        #expect(store.off == [.hill, .hillDuel, .bumpSoccer, .tank], "함수 없는 서버가 값을 지웠다")
    }
}

// MARK: - 거절 고리 · 스토어 깃발

private let gsMe = "00000000-0000-4000-8000-0000000000a1"
private let gsPeer = "00000000-0000-4000-8000-0000000000b2"
private let gsInvite = "dddddddd-0000-4000-8000-0000000000dd"

/// 시험 호스트(코어 `GomokuStoreHost` — 언덕 · 윷도 같은 호스트). 서비스는 호스트마다 다른 스텁 주소.
@MainActor
private final class GSHost: GomokuStoreHost {
    var session: SupabaseSession? = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: gsMe)
    var sessionGeneration = 0
    let service: SupabaseWorkService
    var realtimeState: RealtimeState = .idle(.disabled)
    var rubyBalance: Int?

    init(stubHost: String) {
        service = SupabaseWorkService(projectURL: URL(string: "http://\(stubHost)")!, anonKey: "anon-test-key",
                                      session: GomokuStubProtocol.session())
    }

    func withSessionRetry<T>(_ operation: (SupabaseSession) async throws -> T) async throws -> T {
        guard let session else { throw URLError(.userAuthenticationRequired) }
        return try await operation(session)
    }

    func classifyAuthError(_ error: Error) -> AuthErrorDisposition { .transient }
}

/// 스토어는 호스트를 약참조로 든다 — 시험 동안 붙든다.
@MainActor private enum GSRetention { static var hosts: [GSHost] = [] }

@MainActor
private func gsHost(_ label: String, _ handler: @escaping GomokuStubProtocol.Handler) -> (GSHost, String) {
    let stub = "gs-\(label)-\(UUID().uuidString.prefix(8))".lowercased()
    GomokuStubProtocol.register(host: stub, handler: handler)
    let host = GSHost(stubHost: stub)
    GSRetention.hosts.append(host)
    return (host, stub)
}

private func gsReply(_ json: String) -> GomokuStubProtocol.Reply { GomokuStubProtocol.Reply(body: json) }

@MainActor
@Suite("게임 스위치 — game_off 거절 고리 · 받은 신청 · 스토어 깃발", .serialized)
struct GameSwitchStoreHookTests {
    @Test("고리 — 꺼짐 글은 그대로 두고 스위치만 다시 읽기 · 그룹 막기 글 · 다시 읽기와 안 섞임 · 옛 조립(onSwitchOff 없음)도 그대로")
    func hookSeparatesSwitchFromGroupBlocks() {
        var switchReads = 0
        var groupReads = 0
        let hook = GameBlockHook(
            blocks: { GameBlocks.of(switchOn: true, groups: [GameBlocks.Group(name: "소마", keys: [GameBlockKey.chess])]) },
            onRefusal: { groupReads += 1 }, onSwitchOff: { switchReads += 1 })
        #expect(hook.resolve(GameSwitchText.off, game: GameBlockKey.chess) == GameSwitchText.off)
        #expect(switchReads == 1 && groupReads == 0)
        #expect(hook.resolve(GameBlockText.blockedFallback, game: GameBlockKey.chess) == "소마 그룹 사람끼리는 할 수 없는 게임이에요")
        #expect(switchReads == 1 && groupReads == 1)
        #expect(hook.resolve("지금 다른 대결 중이에요", game: GameBlockKey.chess) == "지금 다른 대결 중이에요")
        #expect(hook.resolve(nil, game: GameBlockKey.chess) == nil)
        #expect(switchReads == 1 && groupReads == 1)
        let legacy = GameBlockHook(blocks: { .none }, onRefusal: { groupReads += 1 })
        #expect(legacy.resolve(GameSwitchText.off, game: GameBlockKey.chess) == GameSwitchText.off && groupReads == 1)
    }

    @Test("1:1 신청 · 수락(오목) — game_off 면 한 줄 + 스위치 다시 읽기 한 번씩 · 수락 거절된 받은 신청 카드는 지운다")
    func gomokuChallengeAndRespond() async {
        let (host, stub) = gsHost("gomoku") { rpc, _, _ in
            switch rpc {
            case "gomoku_challenge": gsReply(#"{"status": "game_off"}"#)
            case "gomoku_respond": gsReply(#"{"status": "game_off", "ruby_balance": 50}"#)
            default: nil
            }
        }
        let store = GomokuStore(host: host)
        var switchReads = 0
        store.gameBlockHook = GameBlockHook(blocks: { .none }, onSwitchOff: { switchReads += 1 })
        let peer = GomokuUser(id: gsPeer, displayName: "민수", avatarURL: nil, characterID: "fox",
                              isWorking: true, isCapable: true, inMatch: false)
        store.incoming = [GomokuInvite(id: gsInvite, peer: peer, stake: 3, expiresAt: Date().addingTimeInterval(60))]

        await store.challenge(userID: gsPeer)
        #expect(store.notice == GameSwitchText.off && switchReads == 1)
        await store.respond(inviteID: gsInvite, accept: true)
        #expect(store.notice == GameSwitchText.off && switchReads == 2)
        #expect(store.incoming.isEmpty, "꺼진 게임 받은 신청 카드가 남아 같은 거절을 되풀이한다")
        #expect(GomokuStubProtocol.count(host: stub, rpc: "gomoku_respond") == 1)
        store.reset()
    }

    @Test("언덕 1:1 — 신청 game_off 한 줄 · 수락 game_off 면 그 받은 신청을 숨김(다음 로비가 되살리지 않음) · 로그아웃이면 풀림")
    func hillHidesSwitchedOffInvite() async throws {
        let lobby = #"""
        {"status": "ok", "server_now_ms": 1800000000000, "stakes": [3, 5, 10],
         "me": {"ruby_balance": 50, "wins": 0, "losses": 0, "draws": 0, "active_match_id": null, "outgoing": null,
                "incoming": [{"match_id": "\#(gsInvite)", "from": {"id": "\#(gsPeer)", "display_name": "구름빵"}, "stake": 3,
                              "expires_at_ms": 1800000060000}]},
         "users": []}
        """#
        let (host, _) = gsHost("hill") { rpc, _, _ in
            switch rpc {
            case "hill_duel_challenge", "hill_duel_respond": gsReply(#"{"status": "game_off", "server_now_ms": 1800000000000}"#)
            case "hill_duel_lobby": gsReply(lobby)
            default: nil
            }
        }
        let store = HillDuelStore()
        store.attach(host: host)
        store.clock = { Date(timeIntervalSince1970: 1_800_000_000) }
        store.uptime = { 5_000 }
        store.loopStepSeconds = 3_600
        store.pollStepSeconds = 3_600
        store.outgoingPollSeconds = 3_600
        store.lobbyPollSeconds = 3_600
        store.makeFrameChannel = { nil }
        store.doorOpen = true
        var switchReads = 0
        store.gameBlockHook = GameBlockHook(blocks: { .none }, onSwitchOff: { switchReads += 1 })

        await store.loadLobby(users: false)
        #expect(store.visibleInvites.map(\.matchId) == [gsInvite], "★ 기준선: 받은 신청이 서야 한다")
        await store.challenge(userID: gsPeer)
        #expect(store.notice == GameSwitchText.off && switchReads == 1, "전에는 unknown → 글 없음(무음)이었다")
        await store.respond(matchID: gsInvite.uppercased(), accept: true)
        #expect(store.notice == GameSwitchText.off && switchReads == 2)
        #expect(store.visibleInvites.isEmpty, "꺼진 게임 받은 신청이 다음 로비에 되살아났다")
        #expect(store.lobby?.me?.incoming?.count == 1, "서버 값은 그대로 둔다(숨김만)")
        store.reset()
        #expect(store.switchedOffInviteIDs.isEmpty, "로그아웃 뒤에도 앞 계정의 숨긴 신청이 남았다")
    }

    @Test("여럿 만들기(윷) — game_off 면 한 줄 + 스위치 다시 읽기")
    func multiCreateRefusal() async {
        let (host, stub) = gsHost("yut") { rpc, _, _ in
            rpc == "yut_create" ? gsReply(#"{"status": "game_off"}"#) : nil
        }
        let store = YutStore()
        store.attach(host: host)
        var switchReads = 0
        store.gameBlockHook = GameBlockHook(blocks: { .none }, onSwitchOff: { switchReads += 1 })
        await store.createRoom(isPublic: false)
        #expect(GomokuStubProtocol.count(host: stub, rpc: "yut_create") == 1)
        #expect(store.notice == GameSwitchText.off && switchReads == 1)
        store.reset()
    }

    @Test("알까기 — game_off 는 '업데이트 필요'로 빠지지 않는다(availability 그대로) · 수락 거절된 카드는 걷는다 · 기준선: 모르는 값은 업데이트")
    func alkkagiKeepsAvailability() async throws {
        let script = AKScript([
            .response(AK.lobby(incoming: [AK.invite()])),
            .response(AK.response(status: .gameOff)),
            .response(AK.response(status: .gameOff)),
            .response(AK.lobby()),
            .response(AK.response(status: .unknown)),
        ])
        let store = AK.store(script)
        defer { store.reset(); script.finish() }
        var switchReads = 0
        store.gameBlockHook = GameBlockHook(blocks: { .none }, onSwitchOff: { switchReads += 1 })
        await store.refreshLobby()
        #expect(store.availability == .available && store.visibleIncoming != nil)

        await store.challenge(opponentID: AK.whiteID, stake: .three)
        #expect(store.availability == .available, "꺼진 게임이 알까기 화면을 '업데이트 필요'로 잠갔다")
        #expect(store.notice == GameSwitchText.off && switchReads == 1)

        await store.respond(inviteID: AK.inviteID.uuidString, accept: true)
        #expect(store.availability == .available && store.notice == GameSwitchText.off && switchReads == 2)
        #expect(store.incoming.isEmpty, "꺼진 게임 받은 신청 카드가 남았다")

        // 기준선(옛 판 모습): 모르는 status 는 '업데이트 필요'로 접힌다 — 위 두 줄이 이 길을 안 탔다는 대조.
        await store.refreshLobby()
        await store.challenge(opponentID: AK.whiteID, stake: .three)
        #expect(store.availability == .updateRequired)
    }

    @Test("대기방 — 들어가기 game_off 면 그 방 줄을 지우고 다시 읽지 않는다 · 열기는 글만 · switchedOffGames 는 그 게임 방 줄을 가린다")
    func duelRoomsJoinAndOpen() async throws {
        let refused = try JSONDecoder().decode(DuelRoomsResponse.self, from: Data(#"{"status": "game_off"}"#.utf8))
        let script = DRScript()
        script.on("duel_rooms_list", try drFixture("list__ok"))
        script.on("duel_room_join", refused)
        script.on("duel_room_open", refused)
        let store = DuelRoomStore(service: script, pingSeconds: 3_600)
        var switchReads = 0
        store.gameBlockHook = GameBlockHook(blocks: { .none }, onSwitchOff: { switchReads += 1 })
        await store.refresh(.reversi)
        let room = try #require(store.rooms(for: .reversi).first, "★ 기준선: 방 줄이 서야 한다")

        await store.join(room)
        #expect(store.notice == GameSwitchText.off && switchReads == 1)
        #expect(store.rooms(for: .reversi).isEmpty, "꺼진 게임 방 줄이 남았다")
        #expect(script.count("duel_rooms_list") == 1, "다시 읽으면 서버 v1 목록이 꺼진 방을 되살린다")

        await store.open(.reversi, stake: 5)
        #expect(store.notice == GameSwitchText.off && switchReads == 2 && store.myRoom == nil)

        await store.refresh(.reversi)
        #expect(store.rooms(for: .reversi).count == 1)
        store.switchedOffGames = [DuelRoomGame.reversi]
        #expect(store.rooms(for: .reversi).isEmpty, "꺼진 게임 방 줄이 보인다")
        #expect(store.rooms[.reversi]?.count == 1, "서버 값은 그대로 둔다(다시 켜면 바로 보인다)")
        store.switchedOffGames = []
        #expect(store.rooms(for: .reversi).count == 1)
        store.reset()
    }

    @Test("깃발 isSwitchedOff — 받은 신청(배너 · 점 · 말풍선이 읽는 값)이 열두 스토어 모두 빈다 · 내 판이 흐르면 그대로")
    func switchedOffHidesInvitesEverywhere() throws {
        let soon = Date().addingTimeInterval(60)
        let farMs = Date().addingTimeInterval(60).timeIntervalSince1970 * 1000

        let gomoku = GomokuStore()
        gomoku.incoming = [GomokuInvite(id: "g-1", peer: GomokuUser(id: gsPeer, displayName: "민수", avatarURL: nil, characterID: nil,
                                                                     isWorking: true, isCapable: true, inMatch: false),
                                        stake: 3, expiresAt: soon)]
        let chess = ChessStore()
        chess.incoming = ChessInvite(id: "c-1", peer: ChessUser(id: gsPeer, displayName: "민수", avatarURL: nil, characterID: nil,
                                                               isWorking: true, isCapable: true, inMatch: false, center: nil),
                                     stake: 5, expiresAt: soon)
        let tetris = TetrisDuelStore()
        tetris.incoming = [TetrisDuelInvite(id: "t-1", peer: TetrisDuelUser(id: gsPeer, displayName: "준호", avatarURL: nil,
                                                                            characterID: nil, isWorking: true, isCapable: true,
                                                                            inMatch: false, isFocused: false),
                                            stake: 3, expiresAt: soon)]
        let reversi = ReversiStore()
        reversi.incoming = [ReversiInvite(id: "r-1", peer: ReversiUser(id: gsPeer, displayName: "서연", characterID: nil, isWorking: true),
                                          stake: 5, expiresAt: soon)]
        let crossy = CrossyDuelStore()
        crossy.incoming = [CrossyDuelInvite(id: "x-1", peer: CrossyDuelUser(id: gsPeer, displayName: "하린", characterID: nil, isWorking: true),
                                            stake: 5, expiresAt: soon)]
        let alkkagi = AlkkagiOnlineStore()
        alkkagi.incoming = [AlkkagiInvite(id: "a-1", opponent: AlkkagiPeer(id: gsPeer, displayName: "도윤", characterID: nil),
                                          expiresAtMs: farMs, stake: 5)]
        let incomingRow = #"{"match_id": "\#(gsInvite)", "stake": 3, "expires_at_ms": \#(farMs)}"#
        let hill = HillDuelStore()
        hill.doorOpen = true
        hill.lobby = try gsDecode(HillDuelLobbyResponse.self, #"{"status": "ok", "me": {"incoming": [\#(incomingRow)]}}"#)
        let soccer = BumpSoccerDuelStore()
        soccer.doorOpen = true
        soccer.lobby = try gsDecode(BumpSoccerDuelLobbyResponse.self, #"{"status": "ok", "me": {"incoming": [\#(incomingRow)]}}"#)
        let tug = TugStore()
        tug.lobby = try gsDecode(TugLobbyResponse.self, #"{"status": "ok", "me": {"incoming": [\#(incomingRow)]}}"#)
        let yut = YutStore()
        yut.lobby = try gsDecode(YutLobbyResponse.self, #"{"status": "ok", "invites": [{"id": "\#(gsInvite)", "status": "forming"}]}"#)
        let rummy = RummyStore()
        rummy.lobby = try gsDecode(RummyLobby.self, #"{"status": "ok", "invites": [{"id": "\#(gsInvite)"}], "public_rooms": [], "users": []}"#)
        let mahjong = MahjongStore()
        mahjong.invites = [try gsDecode(MahjongRoom.self, #"{"id": "\#(gsInvite)"}"#)]

        // 이름 · 읽는 값 · 깃발 쓰기를 한 줄로(열두 스토어 — 앱이 GameSwitchStore 값으로 넣는 자리).
        let rows: [(String, () -> Int, (Bool) -> Void, () -> Bool)] = [
            ("오목", { gomoku.visibleIncoming.count + (gomoku.bannerInvite == nil ? 0 : 1) }, { gomoku.isSwitchedOff = $0 }, { gomoku.isHiddenBySwitch }),
            ("체스", { chess.visibleIncoming == nil ? 0 : 1 }, { chess.isSwitchedOff = $0 }, { chess.isHiddenBySwitch }),
            ("테트리스", { tetris.visibleIncomingInvites.count }, { tetris.isSwitchedOff = $0 }, { tetris.isHiddenBySwitch }),
            ("뒤집기", { reversi.visibleIncomingInvites.count }, { reversi.isSwitchedOff = $0 }, { reversi.isHiddenBySwitch }),
            ("길건너", { crossy.visibleIncomingInvites.count }, { crossy.isSwitchedOff = $0 }, { crossy.isHiddenBySwitch }),
            ("알까기", { alkkagi.visibleIncomingInvites.count }, { alkkagi.isSwitchedOff = $0 }, { alkkagi.isHiddenBySwitch }),
            ("언덕", { hill.visibleInvites.count }, { hill.isSwitchedOff = $0 }, { hill.isHiddenBySwitch }),
            ("축구", { soccer.visibleInvites.count }, { soccer.isSwitchedOff = $0 }, { soccer.isHiddenBySwitch }),
            ("줄", { tug.visibleInvites.count }, { tug.isSwitchedOff = $0 }, { tug.isHiddenBySwitch }),
            ("윷", { yut.visibleInvites.count }, { yut.isSwitchedOff = $0 }, { yut.isHiddenBySwitch }),
            ("큐브", { rummy.incomingInvites.count }, { rummy.isSwitchedOff = $0 }, { rummy.isHiddenBySwitch }),
            ("마작", { mahjong.visibleInvites.count }, { mahjong.isSwitchedOff = $0 }, { mahjong.isHiddenBySwitch }),
        ]
        for (name, shown, setOff, hidden) in rows {
            #expect(shown() > 0 && !hidden(), "★ 기준선: \(name) 받은 신청이 서야 한다")
            setOff(true)
            #expect(shown() == 0 && hidden(), "\(name) — 꺼졌는데 받은 신청이 보인다")
            setOff(false)
            #expect(shown() > 0 && !hidden(), "\(name) — 다시 켰는데 받은 신청이 안 돌아왔다")
        }

        // 내 판이 흐르는 동안은 그대로(하던 판은 끝까지 — 계약 §5).
        gomoku.isSwitchedOff = true
        gomoku.phase = .playing
        #expect(!gomoku.isHiddenBySwitch && gomoku.visibleIncoming.count == 1, "판 중인데 오목을 숨겼다")
        alkkagi.isSwitchedOff = true
        alkkagi.state = AK.match(phase: .aiming)
        #expect(!alkkagi.isHiddenBySwitch, "판 중인데 알까기를 숨겼다")
        alkkagi.state = AK.match(phase: .finished)
        #expect(alkkagi.isHiddenBySwitch, "끝난 판은 흐르는 판이 아니다")
        tetris.isSwitchedOff = true
        tetris.phase = .countdown
        #expect(!tetris.isHiddenBySwitch)
        rummy.isSwitchedOff = true
        rummy.phase = .room
        #expect(!rummy.isHiddenBySwitch, "앉은 방(모으는 중)이 있는데 숨겼다")
    }
}
