import AppKit
import Foundation
import Testing
@testable import check
@testable import CheckCore

// 아잉 언덕 드라이브 1:1 스토어(HillDuelStore) 시험 — 스텁 서버(GomokuStubProtocol) + 손에 쥔 두 시계(벽시계 · 단조 시계).
// 다섯 규칙(메모 duel-store-alert-doorbell-rules)은 **세 갈래**로 잰다: 창 닫힘 / 보이지만 가려짐 / 보이고 안 가려짐.
// 결과 단언마다 값 하나만 바꾼 기준선을 함께 둔다(같은 입력만 비교하면 영원히 초록).

private struct HDSError: Error {}

@MainActor
final class HDSHost: GomokuStoreHost {
    var session: SupabaseSession?
    var sessionGeneration = 0
    let service: SupabaseWorkService
    var realtimeState: RealtimeState = .idle(.disabled)
    var rubyBalance: Int?

    init(service: SupabaseWorkService, userID: String) {
        self.service = service
        session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: userID)
    }

    func withSessionRetry<T>(_ operation: (SupabaseSession) async throws -> T) async throws -> T {
        guard let session else { throw HDSError() }
        return try await operation(session)
    }

    func classifyAuthError(_ error: Error) -> AuthErrorDisposition { .transient }
}

/// 시험이 쥔 시계 — 벽시계(초) · 단조 시계(초).
@MainActor
final class HDSClock {
    var wall: Double = 1_800_000_000
    var up: Double = 5_000
    func advance(_ seconds: Double) {
        wall += seconds
        up += seconds
    }
    var wallMs: Double { wall * 1_000 }
}

@MainActor
private enum HDSRetention { static var hosts: [HDSHost] = [] }

/// 스텁 서버의 작은 장부(보고가 남긴 마지막 값). 스텁 처리기는 다른 스레드에서 불린다.
private final class HDSBook: @unchecked Sendable {
    private let lock = NSLock()
    private var seq = 0, dist = 0, out = false, goal = false
    func note(seq: Int, dist: Int, out: Bool, goal goalM: Int) {
        lock.lock(); defer { lock.unlock() }
        guard !self.out, !self.goal else { return }
        self.seq = max(self.seq, seq)
        self.dist = max(self.dist, min(dist, goalM))
        self.out = out
        self.goal = self.dist >= goalM
    }
    func snapshot() -> (seq: Int, dist: Int, out: Bool, goal: Bool) {
        lock.lock(); defer { lock.unlock() }
        return (seq, dist, out, goal)
    }
}

/// 스텁 서버 + 스토어. `replies(rpc, 본문, 몇 번째)` 가 nil 이면 `[]`(200).
@MainActor
private func hdsMake(_ label: String, clock: HDSClock, build: Int? = 500,
                     replies: @escaping @Sendable (String, String, Int) -> GomokuStubProtocol.Reply?) -> (HillDuelStore, String, HDSHost) {
    // 이름표에 한글 · 빈칸(시험 인자 설명)이 들어오면 URL 이 안 선다 — 영숫자 · 줄표만 남긴다.
    let safe = String(label.lowercased().unicodeScalars.filter { ("a"..."z").contains($0) || ("0"..."9").contains($0) || $0 == "-" })
    let host = "hill-duel-\(safe)-\(UUID().uuidString.prefix(8))".lowercased()
    GomokuStubProtocol.register(host: host, handler: replies)
    let service = SupabaseWorkService(projectURL: URL(string: "http://\(host)")!, anonKey: "anon-test-key",
                                      session: GomokuStubProtocol.session())
    let owner = HDSHost(service: service, userID: hdwMe)
    HDSRetention.hosts.append(owner)
    let store = HillDuelStore()
    store.attach(host: owner)
    store.clock = { [clock] in Date(timeIntervalSince1970: clock.wall) }
    store.uptime = { [clock] in clock.up }
    store.loopStepSeconds = 3_600
    store.pollStepSeconds = 3_600
    store.outgoingPollSeconds = 3_600
    store.lobbyPollSeconds = 3_600
    store.appBuild = { build }
    store.makeFrameChannel = { nil }
    return (store, host, owner)
}

private func hdsOK(_ body: String, delay: TimeInterval = 0) -> GomokuStubProtocol.Reply {
    GomokuStubProtocol.Reply(body: body, delay: delay)
}

@MainActor
private func hdsWait(_ what: String, timeout: Double = 3, _ condition: () -> Bool) async {
    let deadline = Date().addingTimeInterval(timeout)
    while !condition() {
        if Date() > deadline { Issue.record("기다림 끝: \(what)"); return }
        try? await Task.sleep(for: .milliseconds(5))
    }
}

/// 몸에서 정수 칸 하나.
private func hdsInt(_ body: String, _ key: String) -> Int? {
    let object = (try? JSONSerialization.jsonObject(with: Data(body.utf8))) as? [String: Any]
    return (object?[key] as? NSNumber)?.intValue
}

private func hdsBool(_ body: String, _ key: String) -> Bool? {
    let object = (try? JSONSerialization.jsonObject(with: Data(body.utf8))) as? [String: Any]
    return object?[key] as? Bool
}

/// 창 세 갈래.
enum HDSWindow: CaseIterable, Sendable, CustomStringConvertible {
    case closed, occluded, visible
    var description: String {
        switch self {
        case .closed: "창 닫힘"
        case .occluded: "보이지만 가려짐"
        case .visible: "보이고 안 가려짐"
        }
    }
}

@MainActor
private func hdsSetWindow(_ store: HillDuelStore, _ state: HDSWindow) {
    store.isWindowVisible = state != .closed
    store.isWindowOccluded = state == .occluded
}

@MainActor
@Suite("언덕 드라이브 1:1 스토어 — 문 · 다섯 규칙 세 갈래 · 판 흐름", .serialized)
struct V04xxHillDuelStoreTests {
    // MARK: 문(능력 협상)

    /// 없으면: 서버 문이 닫혀 있어도(2147483647) 입구가 서서 옛 서버 · 옛 앱 사이에 신청이 날아간다.
    @Test("문: min_build ≤ 내 build 일 때만 열린다 · build 를 모르면 닫힘 · 닫혀 있으면 팝오버가 로비를 안 부른다")
    func doorOpensOnlyForCapableBuilds() async {
        let clock = HDSClock()
        let replies: @Sendable (String, String, Int) -> GomokuStubProtocol.Reply? = { rpc, _, _ in
            switch rpc {
            case "hill_duel_min_build": hdsOK("2147483647")
            case "hill_duel_lobby": hdsOK(hdwLobbyJSON(users: false))
            default: nil
            }
        }
        let (closed, closedHost, _) = hdsMake("door-closed", clock: clock, replies: replies)
        closed.refreshLobbyIfStale()
        await hdsWait("문 조회") { GomokuStubProtocol.count(host: closedHost, rpc: "hill_duel_min_build") == 1 }
        try? await Task.sleep(for: .milliseconds(60))
        #expect(!closed.doorOpen)
        #expect(GomokuStubProtocol.count(host: closedHost, rpc: "hill_duel_lobby") == 0, "닫힌 문이면 로비를 부르지 않는다")

        // ★ 기준선: 문이 내 build 로 내려오면 열리고 가벼운 로비(p_users false)를 부른다.
        let (open, openHost, _) = hdsMake("door-open", clock: clock, build: 500) { rpc, _, _ in
            switch rpc {
            case "hill_duel_min_build": hdsOK("500")
            case "hill_duel_lobby": hdsOK(hdwLobbyJSON(users: false))
            default: nil
            }
        }
        open.refreshLobbyIfStale()
        await hdsWait("가벼운 로비") { GomokuStubProtocol.count(host: openHost, rpc: "hill_duel_lobby") == 1 }
        #expect(open.doorOpen)
        #expect(hdsBool(GomokuStubProtocol.calls(host: openHost, rpc: "hill_duel_lobby")[0].body, "p_users") == false)

        // build 를 못 읽으면(nil) 같은 문 값에도 닫힘.
        let (blind, blindHost, _) = hdsMake("door-blind", clock: clock, build: nil) { rpc, _, _ in
            rpc == "hill_duel_min_build" ? hdsOK("500") : nil
        }
        await blind.refreshDoor(force: true)
        #expect(!blind.doorOpen && GomokuStubProtocol.count(host: blindHost, rpc: "hill_duel_min_build") == 1)
        // 한 단계 낮은 build 도 닫힘(경계).
        let (older, _, _) = hdsMake("door-older", clock: clock, build: 499) { rpc, _, _ in
            rpc == "hill_duel_min_build" ? hdsOK("500") : nil
        }
        await older.refreshDoor(force: true)
        #expect(!older.doorOpen)
    }

    /// 없으면: 초인종 · 팝오버 · 창 열기마다 문을 다시 물어 서버를 두드린다(10분 스로틀이 빠짐).
    @Test("문 조회 스로틀: 10분 안의 두 번째는 서버를 안 부르고, 지나면 다시 부른다")
    func doorRecheckIsThrottled() async {
        let clock = HDSClock()
        let (store, host, _) = hdsMake("door-throttle", clock: clock) { rpc, _, _ in
            rpc == "hill_duel_min_build" ? hdsOK("1") : nil
        }
        await store.refreshDoor()
        await store.refreshDoor()
        #expect(GomokuStubProtocol.count(host: host, rpc: "hill_duel_min_build") == 1)
        clock.advance(601)
        await store.refreshDoor()
        #expect(GomokuStubProtocol.count(host: host, rpc: "hill_duel_min_build") == 2)
    }

    // MARK: 규칙 1 — 시작 주의 문

    /// 없으면: 보고 있는 창에서도 말풍선이 뜨거나(성가심), 열린 채 가려진 창에서 판이 섰는데 아무 말도 안 한다(판을 놓친다).
    @Test("규칙 1: 판 시작 주의는 창이 닫혔거나 가려졌을 때만 — 보이고 안 가려졌으면 없다", arguments: HDSWindow.allCases)
    func startAttentionFollowsTheBubbleDoor(window: HDSWindow) throws {
        let clock = HDSClock()
        let (store, _, _) = hdsMake("rule1-\(window)", clock: clock) { _, _, _ in nil }
        hdsSetWindow(store, window)
        var attentions: [HillDuelAttention] = []
        var started = 0
        store.onAttention = { attentions.append($0) }
        store.onMatchStarted = { _ in started += 1 }
        let state = try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(meReady: false, opReady: false, meSeq: 0))
        store.applyState(state)
        #expect(started == 1, "판이 선 것은 창 상태와 상관없이 한 번 알린다(창을 띄우는 문)")
        switch window {
        case .closed, .occluded:
            #expect(attentions == [.matchStarted(matchID: hdwMatch, opponentName: "시험사용자2")])
        case .visible:
            #expect(attentions.isEmpty)
        }
        // 같은 판을 다시 받아도 다시 알리지 않는다.
        store.applyState(state)
        #expect(started == 1 && attentions.count == (window == .visible ? 0 : 1))
    }

    // MARK: 규칙 2 — 다시 부르기는 가림을 안 지운다

    /// 없으면: 판 시작의 presentWindow 가 열린 채 가려진 창을 '안 가려짐'으로 바꿔 폴링이 돌고 말풍선 문이 닫힌다(가려진 채로).
    @Test("규칙 2: windowDidShow — 닫힘이면 보임 · 가려진 채 다시 부르면 가림 유지 · 보임이면 그대로", arguments: HDSWindow.allCases)
    func reshowKeepsOcclusion(window: HDSWindow) {
        let clock = HDSClock()
        let (store, _, owner) = hdsMake("rule2-\(window)", clock: clock) { _, _, _ in nil }
        owner.session = nil   // 조회는 이 시험의 몫이 아니다
        hdsSetWindow(store, window)
        store.windowDidShow()
        #expect(store.isWindowVisible)
        #expect(store.isWindowOccluded == (window == .occluded))
        store.windowDidHide()
        #expect(!store.isWindowVisible && !store.isWindowOccluded)
    }

    // MARK: 규칙 3 — 로비 합치기

    /// 없으면: 겹친 초인종 셋이 로비 셋으로 나가거나, 사람 목록을 원한 부름이 가벼운 로비로 접혀 신청할 사람 목록이 안 채워진다.
    @Test("규칙 3: 도는 로비에 겹친 부름은 끝난 뒤 한 번 — 하나라도 사람 목록을 원했으면 그 바퀴는 전체 로비")
    func lobbyCallsCoalesce() async {
        let clock = HDSClock()
        let (store, host, _) = hdsMake("rule3", clock: clock) { rpc, _, index in
            rpc == "hill_duel_lobby" ? hdsOK(hdwLobbyJSON(users: false), delay: index == 0 ? 0.15 : 0) : nil
        }
        let first = Task { await store.loadLobby(users: false) }
        await hdsWait("첫 로비 출발") { GomokuStubProtocol.count(host: host, rpc: "hill_duel_lobby") == 1 }
        await store.loadLobby(users: false)
        await store.loadLobby(users: true)
        await store.loadLobby(users: false)
        await first.value
        let calls = GomokuStubProtocol.calls(host: host, rpc: "hill_duel_lobby")
        #expect(calls.count == 2, "겹친 셋은 한 번으로 — \(calls.count)")
        #expect(calls.map { hdsBool($0.body, "p_users") } == [false, true])

        // ★ 기준선: 겹친 부름이 모두 가벼우면 둘째도 가볍다.
        let (light, lightHost, _) = hdsMake("rule3-light", clock: clock) { rpc, _, index in
            rpc == "hill_duel_lobby" ? hdsOK(hdwLobbyJSON(users: false), delay: index == 0 ? 0.15 : 0) : nil
        }
        let carrier = Task { await light.loadLobby(users: true) }
        await hdsWait("첫 로비 출발") { GomokuStubProtocol.count(host: lightHost, rpc: "hill_duel_lobby") == 1 }
        await light.loadLobby(users: false)
        await carrier.value
        #expect(GomokuStubProtocol.calls(host: lightHost, rpc: "hill_duel_lobby").map { hdsBool($0.body, "p_users") } == [true, false])
    }

    // MARK: 규칙 4 — 폴링 걸음 사이 가드

    /// 없으면: 가려진 창 · 닫힌 창에서도 폴링 걸음이 로비를 두드린다(창 밖 조회는 팝오버 스로틀 몫).
    @Test("규칙 4: 폴링 한 걸음은 보이고 안 가려졌을 때만 조회한다", arguments: HDSWindow.allCases)
    func pollStepRespectsTheWindow(window: HDSWindow) async {
        let clock = HDSClock()
        let (store, host, _) = hdsMake("rule4-\(window)", clock: clock) { rpc, _, _ in
            rpc == "hill_duel_lobby" ? hdsOK(hdwLobbyJSON()) : nil
        }
        hdsSetWindow(store, window)
        await store.pollTick(at: Date(timeIntervalSince1970: clock.wall))
        #expect(GomokuStubProtocol.count(host: host, rpc: "hill_duel_lobby") == (window == .visible ? 1 : 0))
    }

    /// 없으면: 보낸 신청 조회가 도는 사이 창이 가려져도 같은 걸음의 로비 조회가 나간다(걸음 사이 가드가 빠짐).
    @Test("규칙 4: 걸음 사이 — 보낸 신청 조회 중에 가려지면 같은 걸음의 로비는 안 나간다(기준선: 안 가려지면 나간다)",
          arguments: [true, false])
    func pollGuardsBetweenSteps(occludeMidway: Bool) async throws {
        let clock = HDSClock()
        let outID = "cccccccc-0000-4000-8000-0000000000cc"
        let (store, host, _) = hdsMake("rule4-mid-\(occludeMidway)", clock: clock) { rpc, _, _ in
            switch rpc {
            case "hill_duel_state": hdsOK(hdwAction(state: hdwStateJSON(status: "pending", matchID: outID)), delay: 0.1)
            case "hill_duel_lobby": hdsOK(hdwLobbyJSON())
            default: nil
            }
        }
        store.lobby = try hdwDecode(HillDuelLobbyResponse.self,
                                    hdwLobbyJSON(outgoing: (id: outID, to: hdwPeer, expires: clock.wallMs + 50_000)))
        hdsSetWindow(store, .visible)
        let step = Task { await store.pollTick(at: Date(timeIntervalSince1970: clock.wall)) }
        await hdsWait("보낸 신청 조회") { GomokuStubProtocol.count(host: host, rpc: "hill_duel_state") == 1 }
        if occludeMidway { store.windowOcclusionDidChange(visible: false) }
        await step.value
        #expect(GomokuStubProtocol.count(host: host, rpc: "hill_duel_lobby") == (occludeMidway ? 0 : 1))
    }

    // MARK: 규칙 5 — 나르던 작업이 취소되면 넘긴다

    /// 없으면: 폴링 작업이 취소될 때 그 작업이 나르던 '한 번 더'가 같이 사라져 겹친 초인종의 신청을 놓친다.
    @Test("규칙 5: 나르던 작업이 취소돼 로비가 접히면 겹친 부름을 취소 밖에서 한 번 낸다(기준선: 겹친 부름이 없으면 안 낸다)",
          arguments: [true, false])
    func cancelledCarrierHandsOff(owed: Bool) async {
        let clock = HDSClock()
        let (store, host, _) = hdsMake("rule5-\(owed)", clock: clock) { rpc, _, index in
            rpc == "hill_duel_lobby" ? hdsOK(hdwLobbyJSON(), delay: index == 0 ? 0.5 : 0) : nil
        }
        let carrier = Task { await store.loadLobby(users: false) }
        await hdsWait("첫 로비 출발") { GomokuStubProtocol.count(host: host, rpc: "hill_duel_lobby") == 1 }
        if owed { await store.loadLobby(users: true) }
        carrier.cancel()
        await carrier.value
        try? await Task.sleep(for: .milliseconds(150))
        let calls = GomokuStubProtocol.calls(host: host, rpc: "hill_duel_lobby")
        #expect(calls.count == (owed ? 2 : 1))
        if owed { #expect(hdsBool(calls[1].body, "p_users") == true, "넘긴 부름은 겹친 부름이 원한 전체 로비") }
    }

    // MARK: 받은 신청 표면 · 차단 · 만료

    /// 없으면: 차단한 사람의 신청이 배너 · 말풍선 · 메뉴바 점에 남거나, 만료된 신청이 1분 넘게 점을 켠다.
    @Test("받은 신청: 처음 본 것만 알린다 · 차단한 사람은 빠진다 · 만료되면 걷힌다")
    func incomingInvitesSurface() async throws {
        let clock = HDSClock()
        let (store, _, _) = hdsMake("incoming", clock: clock) { _, _, _ in nil }
        var arrived: [String] = []
        store.onInviteArrived = { arrived.append($0.matchId) }
        let inviteID = "bbbbbbbb-0000-4000-8000-0000000000bb"
        let lobby = try hdwDecode(HillDuelLobbyResponse.self, hdwLobbyJSON(
            nowMs: clock.wallMs, incoming: [(id: inviteID, from: hdwPeer, name: "시험사용자2", expires: clock.wallMs + 60_000)]))
        await store.applyLobby(lobby, users: true)
        await store.applyLobby(lobby, users: true)
        #expect(arrived == [inviteID] && store.hasIncomingInvite)
        store.hiddenPeerIDs = [hdwPeer]
        #expect(!store.hasIncomingInvite, "차단한 사람의 신청은 표면에서 빠진다")
        store.hiddenPeerIDs = []
        #expect(store.hasIncomingInvite)
        clock.advance(61)
        store.pruneExpiredInvites()
        #expect(!store.hasIncomingInvite, "만료된 신청은 걷힌다")
    }

    // MARK: 판 흐름

    /// 없으면: 창을 열지 않고 수락만 한 판이 저 혼자 준비돼 카운트다운이 아무도 안 보는 화면에서 흐른다.
    @Test("준비 보고(seq 1 · 0 m)는 창이 보일 때만 — 닫혀 있으면 state 만 묻는다", arguments: [true, false])
    func readyReportNeedsTheWindow(visible: Bool) async throws {
        let clock = HDSClock()
        let (store, host, _) = hdsMake("ready-\(visible)", clock: clock) { rpc, body, _ in
            switch rpc {
            case "hill_duel_report":
                hdsOK(hdwAction(state: hdwStateJSON(nowMs: 1_800_000_000_000, meReady: true, opReady: false,
                                                    meSeq: hdsInt(body, "p_seq") ?? 0)))
            case "hill_duel_state":
                hdsOK(hdwAction(state: hdwStateJSON(nowMs: 1_800_000_000_000, meReady: false, opReady: false, meSeq: 0)))
            default: nil
            }
        }
        hdsSetWindow(store, visible ? .visible : .closed)
        store.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(meReady: false, opReady: false, meSeq: 0)))
        store.tick()
        if visible {
            await hdsWait("준비 보고") { GomokuStubProtocol.count(host: host, rpc: "hill_duel_report") == 1 }
            let body = GomokuStubProtocol.calls(host: host, rpc: "hill_duel_report")[0].body
            #expect(hdsInt(body, "p_seq") == 1 && hdsInt(body, "p_dist_m") == 0 && hdsBool(body, "p_out") == false)
            await hdsWait("준비 반영") { store.match?.meReady == true }
        } else {
            await hdsWait("state 조회") { GomokuStubProtocol.count(host: host, rpc: "hill_duel_state") == 1 }
            #expect(GomokuStubProtocol.count(host: host, rpc: "hill_duel_report") == 0)
        }
    }

    /// 없으면: 3-2-1 동안 누른 페달이 버려지거나(출발이 늦다), 출발 전에 엔진이 굴러 서버 시작과 거리가 어긋난다.
    @Test("카운트다운 → 출발: start_at 전에는 엔진이 안 구르고 페달은 저장만 · start_at 에 action() · 그 뒤 벽시계만큼만 간다")
    func countdownThenStartAtServerTime() throws {
        let clock = HDSClock()
        let (store, _, _) = hdsMake("countdown", clock: clock) { _, _, _ in nil }
        hdsSetWindow(store, .visible)
        store.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(nowMs: clock.wallMs, startMs: clock.wallMs + 3_000)))
        var shot = store.snapshot(at: clock.up)
        #expect(shot.screen == .countdown && abs((shot.countdown ?? 0) - 3) < 0.001 && shot.remainingSeconds == 180)
        #expect(store.acceptsPedals, "3-2-1 동안 밟아 둘 수 있다")
        store.pedal(gas: true, down: true)
        clock.advance(2.5)
        store.catchUpEngine(at: clock.up)
        #expect(store.game?.tick == 0 && store.fedUnits == 0, "출발 전에는 엔진이 구르지 않는다")
        clock.advance(0.5 + 2.0)   // 출발 + 2초
        store.catchUpEngine(at: clock.up)
        #expect(store.game?.tick == 240, "출발 뒤 2초 = 240걸음(\(store.game?.tick ?? -1))")
        #expect((store.game?.score ?? 0) > 0, "카운트다운에 밟은 가속을 첫 걸음부터 들었다")
        shot = store.snapshot(at: clock.up)
        #expect(shot.screen == .playing && shot.remainingSeconds == 178)
        // 같은 시각에 몇 번을 불러도 더 가지 않는다.
        store.catchUpEngine(at: clock.up)
        #expect(store.game?.tick == 240)
        // ★ 기준선: 페달을 안 밟은 같은 판은 2초 뒤에도 0 m.
        let (idle, _, _) = hdsMake("countdown-idle", clock: clock) { _, _, _ in nil }
        idle.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(nowMs: clock.wallMs, startMs: clock.wallMs + 3_000)))
        clock.advance(5)
        idle.catchUpEngine(at: clock.up)
        #expect(idle.game?.tick == 240 && idle.game?.score == 0)
    }

    /// 없으면: 거리가 안 늘면 보고를 멈춰 15초 침묵 = 패(disconnect)가 된다 — 넘어져 멈춘 3초 · 오르막에서 미끄러지는 동안에도.
    @Test("달리는 중 보고: 거리가 안 늘어도 보낸다 — 방송 없으면 1초 · 방송 살아 있으면 3초 · 끊기면 다시 1초, seq 는 늘기만")
    func runningReportsKeepTheSilenceAway() async throws {
        let clock = HDSClock()
        let start = clock.wallMs - 1_000
        let (store, host, _) = hdsMake("cadence", clock: clock) { rpc, body, _ in
            rpc == "hill_duel_report"
                ? hdsOK(hdwAction(state: hdwStateJSON(nowMs: 1_800_000_000_000, startMs: start, meSeq: hdsInt(body, "p_seq") ?? 0)))
                : nil
        }
        hdsSetWindow(store, .visible)
        store.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(nowMs: clock.wallMs, startMs: start)))
        var ghostSeq = 0
        /// `ghost` 가 참이면 0.2초마다 상대 프레임이 온다(방송이 살아 있다).
        func run(seconds: Double, ghost: Bool = false) async {
            var t = 0.0
            while t < seconds - 0.0001 {
                if ghost, Int((t * 10).rounded()) % 2 == 0 {
                    ghostSeq += 1
                    store.receiveFrameEvent(.frame(HillDuelFrame(seq: ghostSeq, tick: ghostSeq * 24, xCentimeters: ghostSeq * 10,
                                                                 yCentimeters: 0, angle4096: 0, distance: ghostSeq / 10,
                                                                 status: .running)))
                }
                store.tick()
                await hdsWait("보고 왕복") { !store.reportInFlight }
                clock.advance(0.1)
                t += 0.1
            }
        }
        await run(seconds: 6)
        let plain = GomokuStubProtocol.count(host: host, rpc: "hill_duel_report")
        #expect((5...7).contains(plain), "방송 없으면 1초마다 — 6초에 \(plain)번")
        store.receiveFrameEvent(.transport(.joined))
        // 채널은 붙었는데 상대 프레임이 아직 한 장도 없다 — 살아 있는지 모르니 1초 그대로(계약 §7 끝 줄).
        await run(seconds: 3)
        let joinedNoFrames = GomokuStubProtocol.count(host: host, rpc: "hill_duel_report") - plain
        #expect((2...4).contains(joinedNoFrames), "붙었지만 프레임이 없으면 1초마다 — 3초에 \(joinedNoFrames)번")
        await run(seconds: 9, ghost: true)
        let healthy = GomokuStubProtocol.count(host: host, rpc: "hill_duel_report") - plain - joinedNoFrames
        #expect((2...4).contains(healthy), "방송이 살아 있으면 3초마다 — 9초에 \(healthy)번")
        #expect(store.broadcastHealthy(at: clock.up))
        // ★ 대조: 같은 채널이 붙은 채 상대 프레임만 끊겼다(1초 넘게) — 다시 1초마다(상대 진행 막대가 DB 로만 움직인다).
        await run(seconds: 6)
        let broken = GomokuStubProtocol.count(host: host, rpc: "hill_duel_report") - plain - joinedNoFrames - healthy
        #expect(store.framesJoined && !store.broadcastHealthy(at: clock.up))
        #expect((5...7).contains(broken), "프레임이 1초 넘게 끊기면 1초마다 — 6초에 \(broken)번")
        let seqs = GomokuStubProtocol.calls(host: host, rpc: "hill_duel_report").compactMap { hdsInt($0.body, "p_seq") }
        #expect(seqs == Array(seqs.sorted()) && Set(seqs).count == seqs.count, "seq 는 늘기만 한다")
        #expect(store.game?.score == 0, "페달을 안 밟았다 — 거리 0 인데도 보냈다")
    }

    /// 없으면: 결승을 다음 체크포인트(최대 3초)까지 미뤄 먼저 닿고도 진다 · 연료 끝을 p_out 없이 보내 침묵 판정에 걸린다.
    @Test("결승 · 연료 끝 · 3분: 곧바로 보고(결승 거리 · p_out · 마지막 거리), 서버에 굳으면 보고 대신 state", arguments: ["goal", "fuel", "time"])
    func endReportsGoOutImmediately(kind: String) async throws {
        let clock = HDSClock()
        let start = clock.wallMs
        let goalM = kind == "goal" ? 25 : 1_000
        let limitS = kind == "time" ? 6 : 180
        // 서버가 적은 것(마지막 거리 · 결승 · 연료 끝)을 기억해 state 에도 그대로 싣는다 — 굳은 뒤의 조회가 굳은 값을 돌려준다.
        let book = HDSBook()
        let (store, host, _) = hdsMake("end-\(kind)", clock: clock) { rpc, body, _ in
            switch rpc {
            case "hill_duel_report":
                book.note(seq: hdsInt(body, "p_seq") ?? 0, dist: hdsInt(body, "p_dist_m") ?? 0, out: hdsBool(body, "p_out") ?? false,
                          goal: goalM)
            case "hill_duel_state":
                break
            default:
                return nil
            }
            let s = book.snapshot()
            return hdsOK(hdwAction(state: hdwStateJSON(nowMs: start, startMs: start, meSeq: s.seq, meDist: s.dist,
                                                       meGoalMs: s.goal ? start + 1 : nil, meOutMs: s.out ? start + 1 : nil,
                                                       goalM: goalM, limitS: limitS)))
        }
        hdsSetWindow(store, .visible)
        store.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(nowMs: start, startMs: start, goalM: goalM, limitS: limitS)))
        if kind != "fuel" { store.pedal(gas: true, down: true) }
        var endedAt: Double?
        var endDist: Int?
        var t = 0.0
        while t < 40, endedAt == nil || t < (endedAt ?? 0) + 3 {
            store.tick()
            await hdsWait("보고 왕복") { !store.reportInFlight }
            if endedAt == nil, store.game?.endReason != nil {
                endedAt = t
                endDist = store.game?.score
            }
            clock.advance(0.05)
            t += 0.05
        }
        let ended = try #require(endedAt, "엔진이 끝나지 않았다")
        let reports = GomokuStubProtocol.calls(host: host, rpc: "hill_duel_report")
        let last = try #require(reports.last)
        switch kind {
        case "goal":
            #expect(store.game?.endReason == .goal && hdsInt(last.body, "p_dist_m") == 25 && hdsBool(last.body, "p_out") == false)
        case "fuel":
            #expect(store.game?.endReason == .outOfCoffee && hdsBool(last.body, "p_out") == true)
            #expect(abs(ended - 30) < 0.2, "가만히 있으면 30초(3,600걸음)에 커피가 떨어진다 — \(ended)")
        default:
            #expect(store.game?.endReason == .timeUp && hdsInt(last.body, "p_dist_m") == endDist)
            #expect(abs(ended - 6) < 0.1)
        }
        // 끝을 안 뒤 0.25초(하한) 남짓 안에 끝 보고가 나갔고, 그 뒤 3초 동안 보고는 그 하나뿐이다(굳었으니 state 로 묻는다).
        let endReports = reports.filter { kind == "fuel" ? hdsBool($0.body, "p_out") == true : hdsInt($0.body, "p_dist_m") == endDist }
        #expect(endReports.count == 1, "끝 보고가 \(endReports.count)번 — 굳은 뒤에도 보냈다")
        if kind != "time" {
            // 조회는 앱 루프처럼 비동기 작업으로 나간다 — 시험 걸음은 보고 왕복만 기다리므로 쌓인 조회가 다 나갈 때까지 잠깐 기다린다.
            // 굳은 뒤 3초(60걸음) 동안 1초마다 한 번 — 둘 이상 · 넷 이하(걸음마다 묻지 않는다).
            await hdsWait("굳은 뒤 state 조회") { GomokuStubProtocol.count(host: host, rpc: "hill_duel_state") >= 2 }
            try? await Task.sleep(for: .milliseconds(50))
            let polls = GomokuStubProtocol.count(host: host, rpc: "hill_duel_state")
            #expect((2...4).contains(polls), "굳은 뒤 3초에 state 조회가 \(polls)번 — 1초마다 한 번이어야 한다")
        }
    }

    /// 없으면: 끝난 판 · 늦은 seq 응답이 화면을 되돌려(결과 카드가 판 화면으로 돌아감) 보고가 다시 나간다.
    @Test("늦은 응답 버리기: 낮은 seq 의 진행 중 state · 끝난 뒤 온 진행 중 state 는 버린다")
    func staleStatesAreDropped() throws {
        let clock = HDSClock()
        let (store, _, _) = hdsMake("stale", clock: clock) { _, _, _ in nil }
        #expect(store.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(startMs: clock.wallMs, meSeq: 9, meDist: 120))) == .applied)
        #expect(store.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(startMs: clock.wallMs, meSeq: 7, meDist: 90))) == .ignored)
        #expect(store.match?.myServerDist == 120)
        // ★ 기준선: 같은 · 높은 seq 는 받는다.
        #expect(store.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(startMs: clock.wallMs, meSeq: 10, meDist: 130))) == .applied)
        var finished = 0
        store.onMatchFinished = { finished += 1 }
        let done = try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(
            status: "finished", startMs: clock.wallMs, meSeq: 11, meDist: 130, opDist: 300, result: "challenger_win", winner: hdwPeer,
            reason: "time", finalMe: 130, finalOp: 300, frames: false))
        #expect(store.applyState(done) == .applied)
        #expect(store.applyState(done) == .applied && finished == 1, "같은 끝은 한 번만 알린다(미션 새로 읽기)")
        #expect(store.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(startMs: clock.wallMs, meSeq: 12, meDist: 140))) == .ignored)
        let match = try #require(store.match)
        #expect(match.isFinished && match.outcome == .loss && match.rubyDelta == -3 && match.finalOpponent == 300)
        #expect(store.snapshot(at: clock.up).screen == .finished)
    }

    /// 없으면: no_show · void 판이 '졌어요 −3' 으로 보이거나 미션 새로 읽기를 부른다(판돈은 돌려받았다).
    @Test("무효 판: no_show 는 루비 0 · 비김 · void 는 끝 알림 없음")
    func voidLikeEndsMoveNoRubies() throws {
        let clock = HDSClock()
        let (store, _, _) = hdsMake("void", clock: clock) { _, _, _ in nil }
        var finished = 0
        store.onMatchFinished = { finished += 1 }
        store.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(status: "finished", result: "draw", reason: "no_show", frames: false)))
        #expect(store.match?.outcome == .draw && store.match?.rubyDelta == 0 && finished == 1)
        let (other, _, _) = hdsMake("void2", clock: clock) { _, _, _ in nil }
        var otherFinished = 0
        other.onMatchFinished = { otherFinished += 1 }
        other.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(status: "finished", result: "draw", reason: "void", frames: false)))
        #expect(other.match?.rubyDelta == 0 && otherFinished == 0)
    }

    /// 없으면: 같은 계정의 다른 맥이 두는 판에 이 맥이 페달 · 보고를 보내 서로 `other_device` 를 주고받는다.
    @Test("다른 기기 판: 엔진을 안 만들고 페달 · 보고 · 준비를 안 보낸다(기준선: this 면 만든다)")
    func otherDeviceIsWatchOnly() async throws {
        let clock = HDSClock()
        let (store, host, _) = hdsMake("other", clock: clock) { _, _, _ in nil }
        hdsSetWindow(store, .visible)
        store.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(startMs: clock.wallMs - 2_000, meReady: false, myDevice: "other")))
        store.tick()
        store.pedal(gas: true, down: true)
        try await Task.sleep(for: .milliseconds(60))
        #expect(store.game == nil && !store.acceptsPedals && !store.gasHeld)
        #expect(GomokuStubProtocol.count(host: host, rpc: "hill_duel_report") == 0)
        let (mine, _, _) = hdsMake("other-baseline", clock: clock) { _, _, _ in nil }
        mine.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(startMs: clock.wallMs - 2_000, myDevice: "this")))
        #expect(mine.game != nil && mine.acceptsPedals)
    }

    /// 없으면: 창을 닫으면 기권(resign)이 나가거나 판 장부가 지워져 보고가 멈춘다(15초 뒤 패).
    @Test("창 닫기는 기권이 아니다: 진행 중 판은 남고 보고도 간다 · 끝난 판은 접는다")
    func closingIsNotResigning() async throws {
        let clock = HDSClock()
        let start = clock.wallMs - 1_000
        let (store, host, _) = hdsMake("close", clock: clock) { rpc, body, _ in
            rpc == "hill_duel_report"
                ? hdsOK(hdwAction(state: hdwStateJSON(nowMs: start, startMs: start, meSeq: hdsInt(body, "p_seq") ?? 0))) : nil
        }
        hdsSetWindow(store, .visible)
        store.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(startMs: start)))
        store.pedal(gas: true, down: true)
        store.windowDidClose()
        #expect(store.match != nil && !store.gasHeld, "닫으면 페달은 놓지만 판은 남는다")
        clock.advance(1.2)
        store.tick()
        await hdsWait("닫힌 창에서도 보고") { GomokuStubProtocol.count(host: host, rpc: "hill_duel_report") == 1 }
        #expect(GomokuStubProtocol.count(host: host, rpc: "hill_duel_resign") == 0)
        store.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(status: "finished", startMs: start, meSeq: 50,
                                                                                 result: "draw", reason: "time", frames: false)))
        store.windowDidClose()
        #expect(store.match == nil, "끝난 판은 닫으면 접는다")
    }

    /// 없으면: 남의 판에서 온 방송 · 끝난 판의 방송이 유령을 흔든다.
    @Test("방송: 진행 중 판에서만 유령에 넣는다 · 들어간 프레임은 상대 거리를 앞당긴다")
    func framesFeedTheGhostOnlyDuringTheMatch() throws {
        let clock = HDSClock()
        let (store, _, _) = hdsMake("frames", clock: clock) { _, _, _ in nil }
        store.applyFrame(HillDuelFrame(seq: 1, tick: 10, xCentimeters: 0, yCentimeters: 0, angle4096: 0, distance: 5, status: .running))
        #expect(store.ghost.latest == nil, "판이 없으면 버린다")
        store.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(startMs: clock.wallMs - 5_000, opDist: 40)))
        #expect(store.snapshot(at: clock.up).opponentDistance == 40)
        store.receiveFrameEvent(.frame(HillDuelFrame(seq: 1, tick: 600, xCentimeters: 6_000, yCentimeters: 0, angle4096: 0,
                                                     distance: 61, status: .running)))
        #expect(store.snapshot(at: clock.up).opponentDistance == 61 && store.snapshot(at: clock.up).hasGhost)
        clock.advance(1.5)
        #expect(store.snapshot(at: clock.up).ghostStale, "1초 넘게 안 오면 흐리게")
    }
}

// MARK: - 키 규칙(창 전용)

@MainActor
@Suite("언덕 드라이브 1:1 키 — 뗌은 언제나 · 누름은 이 창 · 판 중만")
struct V04xxHillDuelKeyTests {
    /// 없으면: 다른 창에서 뗀 → 키가 버려져 차가 혼자 달리거나, ⌘W 의 W·A 가 페달로 먹힌다.
    @Test("뗌은 게이트보다 먼저 · 수식키 붙은 누름 · 남의 창 · 판 밖 누름은 안 받는다 · 반복은 삼키기만")
    func keyRule() {
        let right: UInt16 = 124, a: UInt16 = 0, space: UInt16 = 49
        let down = HillDuelKeyRule.handle(keyCode: right, isUp: false, isRepeat: false, hasModifier: false, belongs: true, live: true)
        #expect(down == .init(consumed: true, stroke: .init(pedal: .gas, isDown: true)))
        let foreignUp = HillDuelKeyRule.handle(keyCode: right, isUp: true, isRepeat: false, hasModifier: false, belongs: false, live: false)
        #expect(foreignUp == .init(consumed: false, stroke: .init(pedal: .gas, isDown: false)), "남의 창 뗌도 놓는다(삼키지는 않는다)")
        #expect(HillDuelKeyRule.handle(keyCode: a, isUp: false, isRepeat: false, hasModifier: true, belongs: true, live: true)
                == .init(consumed: false, stroke: nil))
        #expect(HillDuelKeyRule.handle(keyCode: a, isUp: false, isRepeat: false, hasModifier: false, belongs: false, live: true)
                == .init(consumed: false, stroke: nil))
        #expect(HillDuelKeyRule.handle(keyCode: a, isUp: false, isRepeat: false, hasModifier: false, belongs: true, live: false)
                == .init(consumed: false, stroke: nil))
        #expect(HillDuelKeyRule.handle(keyCode: a, isUp: false, isRepeat: true, hasModifier: false, belongs: true, live: true)
                == .init(consumed: true, stroke: nil))
        #expect(HillDuelKeyRule.handle(keyCode: space, isUp: false, isRepeat: false, hasModifier: false, belongs: true, live: true)
                == .init(consumed: false, stroke: nil), "스페이스는 페달이 아니다")
        // ★ 기준선: 같은 A 누름이 판 중 · 이 창이면 브레이크다.
        #expect(HillDuelKeyRule.handle(keyCode: a, isUp: false, isRepeat: false, hasModifier: false, belongs: true, live: true)
                == .init(consumed: true, stroke: .init(pedal: .brake, isDown: true)))
    }

    /// 없으면: 판 밖(로비 · 결과)에서 누른 → 가 엔진 페달로 쌓였다가 다음 판 출발부터 혼자 간다.
    @Test("스토어 페달: 판 밖 누름은 버리고, 뗌 · 놓기는 언제나 받는다")
    func storePedalGate() throws {
        let clock = HDSClock()
        let store = HillDuelStore()
        store.clock = { [clock] in Date(timeIntervalSince1970: clock.wall) }
        store.uptime = { [clock] in clock.up }
        store.makeFrameChannel = { nil }
        store.pedal(gas: true, down: true)
        #expect(!store.gasHeld, "판 밖 누름은 버린다")
        store.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(nowMs: clock.wallMs, startMs: clock.wallMs + 3_000)))
        store.pedal(gas: true, down: true)
        store.pedal(gas: false, down: true)
        #expect(store.gasHeld && store.brakeHeld)
        store.pedal(gas: false, down: false)
        #expect(store.gasHeld && !store.brakeHeld)
        store.releasePedals()
        #expect(!store.gasHeld && !store.brakeHeld)
    }
}
