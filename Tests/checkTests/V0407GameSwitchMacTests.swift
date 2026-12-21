import Foundation
import Testing
@testable import check
@testable import CheckCore

// 〔게임 스위치 · 맥 12-12〕 서버가 끈 게임을 맥이 숨기고, 켜면 다시 보이는지 — 가짜 서버(`GomokuStubProtocol`)로만 잰다(운영 스위치 아님).
// 계약 `.claude/game-switch-1212/CONTRACT-game-switch.md` · 맥 할 일 `devices/TODO-mac.md` §1~§5 · 코어 시험 `GameSwitchCoreTests`.
// 0.4.6.1 의 '세 게임 숨김'(코드에 박은 집합)을 이 스위치로 바꿨다 — 그 판의 시험 뜻(세 게임이 어디에도 안 보임)은 여기와
// `V0407GameSwitchScreenTests`(실제 창 글자 읽기)가 잇는다.

private let gwMe = "00000000-0000-4000-8000-0000000000c1"
/// 운영 12-12 17:07 값(새 게임 셋 네 키 꺼짐).
// 〔12-19〕 운영의 혼자 언덕 꺼짐은 hill_stunt(새 앱) + hill(옛 맥 고전 코스 숨김)이 함께다.
private let gwFourOff: Set<GameSwitchKey> = [.hill, .hillStunt, .hillDuel, .bumpSoccer, .tank]

/// 가짜 서버가 돌려줄 꺼짐 목록(시험이 바꾼다).
private final class GWOff: @unchecked Sendable {
    private let lock = NSLock()
    private var keys: [String] = []
    var value: [String] {
        get { lock.lock(); defer { lock.unlock() }; return keys }
        set { lock.lock(); keys = newValue; lock.unlock() }
    }
}

@MainActor
private func gwStore(_ label: String, off: GWOff, saved: [String]? = nil, kind: MiniGameKind? = nil,
                     startStatus: String = "ok") -> (WorkTimerStore, String, UserDefaults) {
    let host = "gw-\(label)-\(UUID().uuidString.prefix(8))".lowercased()
    GomokuStubProtocol.register(host: host) { rpc, _, _ in
        switch rpc {
        case "game_switches":
            let list = off.value.map { "\"\($0)\"" }.joined(separator: ",")
            return GomokuStubProtocol.Reply(body: #"{"v": 1, "off": [\#(list)], "keys": []}"#)
        case "minigame_start_round":
            return GomokuStubProtocol.Reply(body: startStatus == "ok"
                ? #"{"status": "ok", "token": "tok-1"}"# : #"{"status": "\#(startStatus)"}"#)
        default:
            return nil
        }
    }
    let defaults = CheckTestScratch.defaults()
    if let saved { defaults.set(saved, forKey: GameSwitchStore.defaultsKey) }
    if let kind { defaults.set(kind.rawValue, forKey: WorkTimerStore.miniGameKindKey) }
    let service = SupabaseWorkService(projectURL: URL(string: "http://\(host)")!, anonKey: "anon-test-key",
                                      session: GomokuStubProtocol.session())
    let store = WorkTimerStore(service: service, environment: ["CHECK_SUPABASE_ANON_KEY": "anon-test-key"],
                               defaults: defaults, workspaceNotifications: nil)
    return (store, host, defaults)
}

/// 비동기로 나간 읽기(`refreshGameSwitches` 는 기다리지 않는다)가 닿을 때까지 — 결과 기준, 상한 5초.
@MainActor
private func gwWait(_ condition: @MainActor () -> Bool) async -> Bool {
    let deadline = Date().addingTimeInterval(5)
    while !condition() {
        if Date() > deadline { return false }
        try? await Task.sleep(for: .milliseconds(20))
    }
    return true
}

@Suite("게임 스위치 · 맥(12-12) — 서버가 끈 게임은 칸 · 문 · 신청째 숨고, 켜면 다시 보인다", .serialized)
@MainActor
struct V0407GameSwitchMacTests {
    @Test("키 21 = 혼자 6 + 같이 하기 문 13 + 옛 맥 hill 1 + 산타 보스전 1(미션 줄 입구) · 문 키는 그룹 잠그기 키와 다르다(1:1 테트리스 · 길건너 · 언덕은 _duel)")
    func keysMatchTheContract() {
        let solo = MiniGameKind.macCases.map(\.switchKey)
        let doors = MiniGameDuelDoor.allCases.map(\.switchKey)
        #expect(solo.count == 6 && doors.count == 13)
        #expect(Set(solo).isDisjoint(with: Set(doors)), "혼자 칸과 문이 같은 키를 쓴다 — 1:1 만 꺼도 혼자 칸이 숨는다")
        // 〔12-19〕 혼자 언덕 칸은 hill_stunt(묘기 코스) — hill 은 옛 맥 0.4.7~0.4.9 고전 코스 숨김용이라 새 맥 칸이 보지 않는다.
        // 〔12-21〕 santa_boss 는 게임 칸이 아니라 미션 화면 '크리스마스 이벤트' 줄의 입구 스위치다(SantaBossEventTests.entryRule).
        #expect(Set(solo).union(doors) == Set(GameSwitchKey.allCases).subtracting([.hill, .santaBoss]),
                "맥 칸 · 문 키가 서버 game_switch_keys() 21 − hill − santa_boss 와 다르다")
        #expect(MiniGameKind.hill.switchKey == .hillStunt)
        #expect(MiniGameDuelDoor.tetris.switchKey == .tetrisDuel)
        #expect(MiniGameDuelDoor.crossyDuel.switchKey == .crossyDuel)
        #expect(MiniGameDuelDoor.hillDuel.switchKey == .hillDuel)
        #expect(MiniGameDuelDoor.bumpSoccer.switchKey == .bumpSoccer)
    }

    @Test("지난번 값(운영 네 키 꺼짐)으로 켜면 — 혼자 칸 넷 · 문 둘이 빠지고, 고른 언덕은 첫 게임으로 열되 저장값은 그대로 · 꺼진 게임은 못 고르고 축구 창(연습)도 안 열린다")
    func savedValueHidesTheFourKeysAtLaunch() {
        let (store, _, defaults) = gwStore("saved", off: GWOff(), saved: gwFourOff.map(\.rawValue), kind: .hill)
        #expect(store.gameSwitches.off == gwFourOff)
        #expect(store.miniGameKind == .timingBar, "지난번 고른 꺼진 게임(언덕)으로 창이 열린다")
        #expect(defaults.string(forKey: WorkTimerStore.miniGameKindKey) == MiniGameKind.hill.rawValue, "저장값을 덮었다(다시 켜면 돌아와야 한다)")
        #expect(store.visibleMiniGameKinds(isPlaying: false) == [.timingBar, .flappy, .tetris, .crossy])
        #expect(store.switchHiddenDuelDoors == [.hillDuel, .bumpSoccer])
        #expect(store.hillDuel.isSwitchedOff && store.bumpSoccerDuel.isSwitchedOff, "앱이 스토어 깃발을 안 넣었다(받은 신청 · 배너가 남는다)")
        #expect(!store.gomoku.isSwitchedOff && !store.tetris.isSwitchedOff, "켜진 게임 깃발이 섰다")
        store.selectMiniGame(.tank)
        #expect(store.miniGameKind == .timingBar, "꺼진 게임(탱크)을 골랐다")
        store.selectMiniGame(.crossy)
        #expect(store.miniGameKind == .crossy, "기준선: 켜진 게임은 고른다")
        var presented = 0
        let previous = BumpSoccerWindowDoor.present
        BumpSoccerWindowDoor.present = { presented += 1 }
        defer { BumpSoccerWindowDoor.present = previous }
        store.openBumpSoccerFromMiniGame()
        #expect(presented == 0, "꺼진 박치기 축구 창(연습 포함)을 열었다")
    }

    @Test("가짜 서버로 끄고 켜기 — 1:1 테트리스만 끄면 혼자 테트리스는 남는다 · 언덕을 끄면 고른 언덕에서 첫 게임으로 · 다시 켜면 언덕으로 돌아온다")
    func serverValueTurnsGamesOffAndOn() async {
        let off = GWOff()
        let (store, host, defaults) = gwStore("flip", off: off)
        #expect(store.switchHiddenDuelDoors.isEmpty && store.visibleMiniGameKinds(isPlaying: false).count == 6, "처음(저장값 없음)은 모두 켜짐")
        store.selectMiniGame(.hill)
        #expect(store.miniGameKind == .hill)

        off.value = ["tetris_duel"]
        await store.gameSwitches.refresh(force: true)
        #expect(GomokuStubProtocol.count(host: host, rpc: "game_switches") == 1)
        #expect(store.switchHiddenDuelDoors == [.tetris])
        #expect(store.visibleMiniGameKinds(isPlaying: false).contains(.tetris), "1:1 테트리스만 껐는데 혼자 테트리스가 숨었다(키 섞임)")
        #expect(store.tetris.isSwitchedOff && store.duelRooms.switchedOffGames == [.tetris])

        off.value = ["hill_stunt", "tank"]
        await store.gameSwitches.refresh(force: true)
        #expect(store.switchHiddenDuelDoors.isEmpty && !store.tetris.isSwitchedOff && store.duelRooms.switchedOffGames.isEmpty)
        #expect(store.miniGameKind == .timingBar, "고른 게임(언덕)이 꺼졌는데 그대로다")
        #expect(defaults.string(forKey: WorkTimerStore.miniGameKindKey) == MiniGameKind.hill.rawValue, "사람의 선택(저장값)을 덮었다")
        #expect(!store.visibleMiniGameKinds(isPlaying: false).contains(.hill))

        // 〔12-19〕 옛 맥 숨김용 hill 줄만 남으면(여는 날 운영) 새 맥의 언덕은 선다.
        off.value = ["hill"]
        await store.gameSwitches.refresh(force: true)
        #expect(store.visibleMiniGameKinds(isPlaying: false).contains(.hill), "옛 맥 숨김 hill 줄에 새 맥 언덕까지 숨었다")

        off.value = []
        await store.gameSwitches.refresh(force: true)
        #expect(store.miniGameKind == .hill, "다시 켰는데 사람이 고른 게임(언덕)으로 안 돌아왔다")
        #expect(store.visibleMiniGameKinds(isPlaying: false).count == 6)
        #expect(defaults.stringArray(forKey: GameSwitchStore.defaultsKey) == [], "읽은 값을 남기지 않았다")
    }

    @Test("판 중에 꺼지면 — 그 칸은 판이 끝날 때까지 남고 게임도 안 바뀐다 · 판이 끝나면 켜진 게임으로 옮긴다")
    func liveRoundKeepsItsCellUntilItEnds() async {
        let off = GWOff()
        let (store, _, _) = gwStore("live", off: off)
        store.selectMiniGame(.crossy)
        store.beginMiniGameLiveRound(kind: .crossy)
        off.value = ["crossy"]
        await store.gameSwitches.refresh(force: true)
        #expect(store.miniGameKind == .crossy, "판 중인데 게임을 바꿨다(하던 판은 끝까지)")
        #expect(store.visibleMiniGameKinds(isPlaying: true).contains(.crossy), "판 중인 칸이 사라졌다 — 돌아갈 길이 없다")
        #expect(!store.visibleMiniGameKinds(isPlaying: false).contains(.crossy))
        store.finishMiniGameLiveRound(kind: .crossy, score: 3)
        #expect(await gwWait { store.miniGameKind == .timingBar }, "판이 끝났는데 꺼진 게임(길건너)에 머문다")
    }

    @Test("혼자 판 시작이 game_off — 백오프 없이 그 게임의 토큰 기다리는 인편만 지우고 · 안내 한 줄 · 스위치를 바로 다시 읽는다(옛 판 30분 되풀이 막기)")
    func soloStartGameOffDropsTokenWaits() async throws {
        let off = GWOff()
        off.value = ["hill"]
        let (store, host, _) = gwStore("start", off: off, kind: .hill, startStatus: "game_off")
        store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: gwMe)
        store.loadMiniGamePendingSubmitsIfNeeded()
        let t0 = Date()
        store.miniGamePendingSubmits = [
            MiniGamePendingSubmit(id: UUID(), kind: .hill, score: 120, token: nil, tokenIssuedAt: nil, recordedAt: t0, attempts: 0),
            MiniGamePendingSubmit(id: UUID(), kind: .hill, score: 90, token: "tok-held", tokenIssuedAt: t0, recordedAt: t0, attempts: 0),
            MiniGamePendingSubmit(id: UUID(), kind: .flappy, score: 9, token: nil, tokenIssuedAt: nil, recordedAt: t0, attempts: 0),
        ]
        store.persistMiniGamePendingSubmits()
        await store.performBeginMiniGameRound(kind: .hill, roundGeneration: store.miniGameRoundGeneration)
        #expect(GomokuStubProtocol.count(host: host, rpc: "minigame_start_round") == 1)
        let left = store.miniGamePendingSubmits.map { "\($0.kind.rawValue):\($0.token ?? "-")" }
        #expect(left == ["hill:tok-held", "flappy:-"], "꺼진 게임의 토큰 기다림만 지워야 한다 — 남은 것 \(left)")
        #expect(store.miniGamePendingRetryTask == nil, "백오프 타이머가 섰다 — 30분 동안 다시 청한다")
        #expect(store.miniGameSubmitNotice == GameSwitchText.off)
        #expect(await gwWait { GomokuStubProtocol.count(host: host, rpc: "game_switches") >= 1 }, "game_off 를 받고 스위치를 다시 안 읽었다")
    }

    @Test("거절 고리 — 1:1 · 대기방 · 여럿 스토어가 game_off 글을 받으면 스위치를 바로 다시 읽는다(글은 그대로)")
    func storeRefusalRereadsTheSwitch() async throws {
        let off = GWOff()
        let (store, host, _) = gwStore("hook", off: off)
        let hook = try #require(store.gomoku.gameBlockHook, "오목 스토어에 고리가 없다")
        #expect(hook.resolve(GameSwitchText.off, game: "gomoku") == GameSwitchText.off)
        #expect(await gwWait { GomokuStubProtocol.count(host: host, rpc: "game_switches") == 1 })
        // 같은 고리가 대기방 · 언덕 · 축구에도 달려 있다(조립 한 곳 — `makeGameBlockHook`).
        #expect(store.duelRooms.gameBlockHook != nil && store.hillDuel.gameBlockHook != nil && store.bumpSoccerDuel.gameBlockHook != nil)
        _ = store.bumpSoccerDuel.gameBlockHook?.resolve(GameSwitchText.off, game: "bump_soccer")
        #expect(await gwWait { GomokuStubProtocol.count(host: host, rpc: "game_switches") == 2 }, "force 읽기는 스로틀을 안 본다")
    }

    @Test("0.4.9: 윷놀이 · 줄다리기 내림을 풀었다(#d_uplcKyndgOiX) — 이제 스위치가 두 문을 여닫는다(켜면 서고 끄면 줄째 빠진다)")
    func yutAndTugStayClosedWhateverTheSwitchSays() async throws {
        let off = GWOff()
        let (store, _, _) = gwStore("yuttug", off: off)
        // ① 서버가 아무것도 안 끔(모두 켜짐) — 윷 · 줄 문이 선다(내림이 풀렸다).
        await store.gameSwitches.refresh(force: true)
        #expect(!store.yut.isSwitchedOff && !store.tug.isSwitchedOff && store.switchHiddenDuelDoors.isEmpty)
        #expect(MiniGameDuelDoor.hiddenFromSidebar.isEmpty, "윷 · 줄 내림이 아직 남았다")
        #expect(MiniGameDuelDoor.sidebarDoors.contains(.yut) && MiniGameDuelDoor.sidebarDoors.contains(.tug))
        #expect(MiniGameDuelDoor.hiddenGameBlockKeys.isEmpty)
        // ② 서버가 윷 · 줄을 끄면 스위치가 두 문을 줄째 뺀다(다시 막는 길 — 상시 규칙 #r_YBPkONiO6CrC).
        off.value = ["yut", "tug"]
        await store.gameSwitches.refresh(force: true)
        #expect(store.yut.isSwitchedOff && store.tug.isSwitchedOff && store.switchHiddenDuelDoors == [.yut, .tug])
        // ③ 사이드바는 두 문의 입구 단추를 세운다(꺼졌을 땐 줄이 환경값을 보고 그리지 않는다).
        let panel = V0317ShopTests.stripped(try CheckCoreSourceLayout.joinedSplitSource("MiniGamePanel.swift"))
        #expect(panel.contains("MiniGameYutEntryButton(") && panel.contains("MiniGameTugEntryButton("), "사이드바에 윷 · 줄 입구가 없다")
    }

    @Test("읽는 때(소스 계약) — 클라 게이트 박자 · 게임 창 열기 · 사이드바가 보이는 칸 · 숨길 문을 넘긴다 · 결과 '다시'는 꺼진 게임이면 숨는다")
    func wiringSourceContract() throws {
        func code(_ name: String) throws -> String {
            V0317ShopTests.stripped(try CheckCoreSourceLayout.joinedSplitSource(name))
        }
        let boot = try code("WorkTimerStoreBootstrap.swift")
        let cycle = try #require(boot.range(of: "func startClientGateCycle("))
        let cycleBody = boot[cycle.upperBound...].prefix(1_400)
        #expect(cycleBody.components(separatedBy: "self?.refreshGameSwitches()").count - 1 == 2,
                "클라 게이트 박자(5분)와 앞으로 옴에 스위치 읽기가 없다")
        #expect(cycleBody.contains("WorkTimerStore.gameSwitchReadInterval") && WorkTimerStore.gameSwitchReadInterval == 300)
        // 게이트 한 번(시험이 직접 부르는 `refreshClientGate`)은 스위치를 묻지 않는다 — 게이트 요청 목록 시험이 그대로 선다.
        let gate = try #require(boot.range(of: "func refreshClientGate(now: Date = Date()) async {"))
        #expect(!boot[gate.upperBound...].prefix(400).contains("refreshGameSwitches()"))
        let mini = try code("WorkTimerStoreMiniGame.swift")
        let open = try #require(mini.range(of: "func openMiniGameWindow() {"))
        #expect(mini[open.upperBound...].prefix(300).contains("refreshGameSwitches()"), "게임 창을 열 때 스위치를 안 읽는다")
        let panel = try code("MiniGamePanel.swift")
        #expect(panel.contains("soloKinds: store.visibleMiniGameKinds(isPlaying: isPlaying)"))
        #expect(panel.contains("switchHiddenDoors: store.switchHiddenDuelDoors"))
        #expect(panel.contains("hiddenDoors: showsHillDuel ? [] : [.hillDuel], switchHiddenDoors: switchHiddenDoors)"))
        #expect(panel.contains(".environment(\\.miniGameSwitchHiddenRows, Set(switchHiddenDoors.map(\\.sidebarRowTitle)))"),
                "같이 하기 줄이 스위치 숨김을 안 받는다")
        #expect(panel.contains("if !switchHiddenRows.contains(title) { row }"), "사이드바 줄이 숨김 이름을 안 본다")
        // 문 이름은 줄마다 다르다(같으면 한 문을 끄면 다른 문까지 숨는다).
        #expect(Set(MiniGameDuelDoor.allCases.map(\.sidebarRowTitle)).count == MiniGameDuelDoor.allCases.count)
        // 결과 '다시'(계약 §5): 꺼진 게임이면 숨는다.
        #expect(try code("GomokuPanel.swift").contains("if store.isSwitchedOff {"))
        #expect(try code("ChessPanel.swift").contains("if isAI && !store.isSwitchedOff {"))
        #expect(try code("ReversiPanelMatch.swift").contains("if match.isAI && !store.isSwitchedOff {"))
        #expect(try code("TugPanel.swift").contains("if match?.isPractice == true && !store.isSwitchedOff {"))
        #expect(try code("YutPanel.swift").contains("if table.isPractice && !store.isSwitchedOff {"))
        #expect(try code("RummyPanelResult.swift").contains("if !store.isSwitchedOff {"))
        #expect(try code("MahjongPanelResult.swift").components(separatedBy: "if !store.isSwitchedOff {").count - 1 == 2)
        #expect(try code("BumpSoccerDuelPanel.swift").contains("if !store.isSwitchedOff {"))
        #expect(try code("BumpSoccerPanel.swift").contains("newRoundsAllowed: !(duel?.isSwitchedOff ?? false)"))
        // 0.4.6.1 의 박은 집합은 남지 않는다(서버에서 켜면 다시 보여야 한다).
        let sources = CheckCoreSourceLayout.repoRoot.appendingPathComponent("Sources/check")
        let files = try FileManager.default.contentsOfDirectory(atPath: sources.path).filter { $0.hasSuffix(".swift") }
        for file in files {
            let text = try String(contentsOf: sources.appendingPathComponent(file), encoding: .utf8)
            #expect(!text.contains("MacGamesTakedown"), "\(file) 에 0.4.6.1 의 박은 숨김이 남았다")
        }
    }
}
