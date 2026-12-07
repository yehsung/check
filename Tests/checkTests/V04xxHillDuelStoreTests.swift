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

/// 방송 채널 엿보개 — 연 토픽 · 닫은 수만 센다(소켓 없음).
@MainActor
private final class HDSSpyChannel: HillDuelFrameChannel {
    var onEvent: ((HillDuelFrameChannelEvent) -> Void)?
    private(set) var connects: [String] = []
    private(set) var connectTokens: [String] = []
    private(set) var disconnects = 0
    func connect(url: URL, apiKey: String, accessToken: String, topic: String) {
        connects.append(topic)
        connectTokens.append(accessToken)
    }
    func send(event: String, payload: [String: Any]) {}
    func pushAccessToken(_ token: String) {}
    func disconnect() { disconnects += 1 }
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
        store.doorOpen = true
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
        // 문이 닫히면(판 중 문 닫힘 · unsupported_client · 서버 함수 없음) 남은 옛 로비의 신청도 모든 표면에서 빠진다 — 사이드바 입구와
        // 같은 문 하나. 없으면: 입구는 숨었는데 팝오버 배너 · 메뉴바 점 · 말풍선이 남아 수락하면 '업데이트해 주세요' 만 돌아온다.
        store.doorOpen = false
        #expect(!store.hasIncomingInvite && store.visibleInvites.isEmpty && store.lobby?.me?.incoming?.count == 1,
                "문이 닫혔는데 받은 신청이 표면에 남았다")
        store.doorOpen = true
        #expect(store.hasIncomingInvite, "★ 기준선: 같은 로비 · 문 열림이면 선다")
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
            // 앱 루프는 걸음마다 0.02초 쉬어 조회가 돌아온다 — 시험 걸음도 루프가 낸 조회가 돌아올 때까지 기다린다.
            await hdsWait("조회 왕복") { store.statePollSentUptime == nil }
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

    /// 없으면: 상대 보고와 같은 순간에 낸 결승 · 끝 보고는 서버가 판을 못 닫고 `active` 로 돌려준다(12-06 경합 실측 12판 중 6~11판) —
    /// 초인종만 기다리면 결과가 매분 백스톱(최대 약 1분)까지 늦는다. 거꾸로 닫힌 뒤에도 계속 물으면 서버를 두드린다.
    @Test("계약 §6-5: 끝 보고가 active 로 돌아오면 finished 가 될 때까지 1초마다 state — 닫히면 멈춘다", arguments: ["goal", "time"])
    func overlappedEndKeepsAskingUntilFinished(kind: String) async throws {
        let clock = HDSClock()
        let start = clock.wallMs
        let goalM = kind == "goal" ? 25 : 1_000
        let limitS = kind == "time" ? 6 : 180
        // 다섯째 state 에서야 닫힌다 — 그 앞 넷은 겹쳐서 못 닫힌 active(결승은 적혔다).
        let closeAt = 4
        let book = HDSBook()
        let (store, host, _) = hdsMake("overlap-\(kind)", clock: clock) { rpc, body, index in
            switch rpc {
            case "hill_duel_report":
                book.note(seq: hdsInt(body, "p_seq") ?? 0, dist: hdsInt(body, "p_dist_m") ?? 0, out: false, goal: goalM)
            case "hill_duel_state":
                break
            default:
                return nil
            }
            let s = book.snapshot()
            let closed = rpc == "hill_duel_state" && index >= closeAt
            return hdsOK(hdwAction(state: hdwStateJSON(
                status: closed ? "finished" : "active", nowMs: start, startMs: start, meSeq: s.seq, meDist: s.dist,
                meGoalMs: s.goal ? start + 1 : nil, result: closed ? "challenger_win" : nil, winner: closed ? hdwMe : nil,
                reason: closed ? kind : nil, finalMe: closed ? s.dist : nil, finalOp: closed ? 0 : nil, frames: !closed,
                goalM: goalM, limitS: limitS)))
        }
        hdsSetWindow(store, .visible)
        store.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(nowMs: start, startMs: start, goalM: goalM, limitS: limitS)))
        store.pedal(gas: true, down: true)
        var endedAt: Double?
        var finishedAt: Double?
        var reportsAfterEndReport: Int?
        var t = 0.0
        while t < 40, finishedAt == nil || t < (finishedAt ?? 0) + 3 {
            store.tick()
            await hdsWait("보고 왕복") { !store.reportInFlight }
            await hdsWait("조회 왕복") { store.statePollSentUptime == nil }
            if endedAt == nil, store.game?.endReason != nil { endedAt = t }
            if let e = endedAt, reportsAfterEndReport == nil, t >= e + 0.5 {
                reportsAfterEndReport = GomokuStubProtocol.count(host: host, rpc: "hill_duel_report")
            }
            if finishedAt == nil, store.match?.isFinished == true { finishedAt = t }
            clock.advance(0.05)
            t += 0.05
        }
        let ended = try #require(endedAt, "엔진이 끝나지 않았다")
        let finished = try #require(finishedAt, "판이 끝나지 않았다 — active 를 받고 묻기를 멈췄다")
        #expect(store.game?.endReason == (kind == "goal" ? .goal : .timeUp))
        #expect(store.match?.outcome == .win && store.match?.endReason == (kind == "goal" ? .goal : .time))
        // 다섯 번(넷은 active · 다섯째 finished) — 닫힌 뒤 3초 동안은 한 번도 더 묻지 않았다.
        #expect(GomokuStubProtocol.count(host: host, rpc: "hill_duel_state") == closeAt + 1,
                "state \(GomokuStubProtocol.count(host: host, rpc: "hill_duel_state"))번 — 닫힌 뒤에도 물었거나 덜 물었다")
        // 1~2초마다: 넷 사이(첫 조회는 끝 직후) → 끝에서 4~8초 안에 닫힌다. 걸음마다(0.05초) 물었다면 0.3초 안에 닫혔다.
        #expect((3.5...8.5).contains(finished - ended), "끝 뒤 \(finished - ended)초에 닫혔다 — 1~2초마다가 아니다")
        // 끝 보고가 적힌 뒤로는 보고를 더 내지 않는다(묻기만) — 끝 보고 0.5초 뒤의 수와 마지막 수가 같다.
        let settled = try #require(reportsAfterEndReport)
        #expect(GomokuStubProtocol.count(host: host, rpc: "hill_duel_report") == settled, "끝 보고가 적힌 뒤에도 보고를 냈다")
    }

    /// 없으면: 멎은 보고 하나(망 바뀜 · 반쯤 열린 연결 — 요청 한도 15초 · 전체 30초)가 그동안 모든 보고를 막아 서버가 15초 침묵 패를
    /// 낸다(길건너 · 테트리스는 3초에 놓는다). 놓을 때 표를 안 바꾸면, 늦게 온 옛 답이 지금 나가 있는 새 보고의 자리를 풀어 겹쳐 보낸다.
    @Test("멎은 보고는 3초 뒤 놓고 새로 낸다 — 2.9초엔 기다린다 · 늦게 온 옛 답은 나가 있는 보고의 자리를 풀지 않는다")
    func stalledReportIsAbandonedAfterThreeSeconds() async throws {
        let clock = HDSClock()
        let start = clock.wallMs - 10_000
        let (store, host, _) = hdsMake("stall", clock: clock) { rpc, body, index in
            guard rpc == "hill_duel_report" else { return nil }
            let reply = hdwAction(state: hdwStateJSON(nowMs: 1_800_000_000_000, startMs: start, meSeq: hdsInt(body, "p_seq") ?? 0))
            // 첫 보고는 실제 1.2초 멎는다(가상 시계로는 그 사이 3초 넘게 흐른다) · 둘째는 곧바로 · 셋째는 2.5초 걸린다.
            return hdsOK(reply, delay: index == 0 ? 1.2 : (index == 2 ? 2.5 : 0))
        }
        hdsSetWindow(store, .visible)
        store.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(nowMs: clock.wallMs, startMs: start, meSeq: 5)))
        let firstSent = Date()
        store.tick()
        await hdsWait("첫 보고 나감") { GomokuStubProtocol.count(host: host, rpc: "hill_duel_report") == 1 }
        #expect(store.reportInFlight)
        clock.advance(2.9)
        store.tick()
        try await Task.sleep(for: .milliseconds(30))
        #expect(GomokuStubProtocol.count(host: host, rpc: "hill_duel_report") == 1 && store.reportInFlight,
                "★ 기준선: 3초 전엔 나가 있는 보고를 기다린다")
        clock.advance(0.2)
        store.tick()
        await hdsWait("멎은 보고를 놓고 새 보고") { GomokuStubProtocol.count(host: host, rpc: "hill_duel_report") == 2 }
        await hdsWait("새 보고 왕복") { !store.reportInFlight }
        #expect(store.match?.mySeq == 7 && !store.connectionTrouble, "멎음 한 번은 연결 문제로 띄우지 않는다")
        // 셋째 보고(2.5초 걸림)를 낸 채로 첫 보고의 늦은 답(1.2초)이 닿게 둔다.
        clock.advance(1.1)
        store.tick()
        await hdsWait("셋째 보고 나감") { GomokuStubProtocol.count(host: host, rpc: "hill_duel_report") == 3 }
        let lateArrives = 1.45 - Date().timeIntervalSince(firstSent)
        if lateArrives > 0 { try await Task.sleep(for: .seconds(lateArrives)) }
        #expect(store.reportInFlight, "늦게 온 첫 보고의 답이 셋째 보고의 자리를 풀었다")
        let seqs = GomokuStubProtocol.calls(host: host, rpc: "hill_duel_report").compactMap { hdsInt($0.body, "p_seq") }
        #expect(seqs == [6, 7, 8], "놓은 뒤 새 보고는 다음 seq — \(seqs)")
        await hdsWait("셋째 보고 왕복", timeout: 4) { !store.reportInFlight }
        #expect(store.match?.mySeq == 8)
    }

    /// 없으면: 되돌리기 1단계(서버 방송 스위치 끔 → `state.frames` null)에도 이미 붙은 채널이 남아 프레임이 오가고 보고가 3초 박자로 남는다.
    @Test("계약 §7: state.frames 가 null 이 되면 방송을 닫고 · 다시 오면 연다(기준선: 켜진 채 온 state 는 그대로)")
    func framesNullClosesTheChannel() throws {
        let clock = HDSClock()
        let spy = HDSSpyChannel()
        let (store, _, _) = hdsMake("frames-null", clock: clock) { _, _, _ in nil }
        store.makeFrameChannel = { spy }
        let start = clock.wallMs - 5_000
        func state(seq: Int, frames: Bool) throws -> HillDuelStatePayload {
            try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(nowMs: clock.wallMs, startMs: start, meSeq: seq, frames: frames))
        }
        store.applyState(try state(seq: 3, frames: true))
        #expect(spy.connects == ["hill_duel:\(hdwMatch)"])
        store.receiveFrameEvent(.transport(.joined))
        store.receiveFrameEvent(.frame(HillDuelFrame(seq: 1, tick: 600, xCentimeters: 6_000, yCentimeters: 0, angle4096: 0,
                                                     distance: 61, status: .running)))
        #expect(store.broadcastHealthy(at: clock.up))
        store.applyState(try state(seq: 4, frames: true))
        #expect(spy.disconnects == 0 && store.framesJoined && spy.connects.count == 1, "★ 기준선: 켜진 채면 그대로 둔다")
        store.applyState(try state(seq: 5, frames: false))
        #expect(spy.disconnects == 1 && store.frameTopicOpen == nil && !store.framesJoined, "방송이 꺼졌는데 채널이 남았다")
        #expect(!store.broadcastHealthy(at: clock.up), "방송이 닫혔으니 보고는 1초 박자로 돌아간다")
        store.applyState(try state(seq: 6, frames: true))
        #expect(spy.connects.count == 2, "방송이 다시 켜지면 다시 연다")
    }

    /// 없으면(12-07 안드로이드 1:1 검토 · 맥도 같은 자리): 정책이 방송 토픽을 거절해도 보고 응답마다 `applyState` 가 채널을 다시 열어
    /// 1초마다 소켓을 새로 붙였다 거절당한다(방송이 없으니 보고가 1초 박자 — 3분 판 내내 180번). 같은 판 · 같은 토큰이면 다시 열지 않고,
    /// 로그인 토큰이 바뀌거나 서버가 방송을 껐다 켜면 한 번 더 열어 본다. 끊김은 잇달아 세 번까지만 다시 열고, 붙으면 다시 센다.
    @Test("방송 거절 · 잇단 실패 셋이면 접는다 — 보고 응답이 다시 열지 않는다 · 새 토큰 · 방송 껐다 켬이면 다시 연다 · 붙으면 실패 수를 다시 센다")
    func rejectedBroadcastStaysClosedUntilTheTokenOrTheSwitchChanges() async throws {
        let clock = HDSClock()
        let spy = HDSSpyChannel()
        let (store, _, host) = hdsMake("frames-giveup", clock: clock) { _, _, _ in nil }
        store.makeFrameChannel = { spy }
        let start = clock.wallMs - 5_000
        func state(_ seq: Int, frames: Bool = true) throws -> HillDuelStatePayload {
            try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(nowMs: clock.wallMs, startMs: start, meSeq: seq, frames: frames))
        }
        let unauthorized = HillDuelFrameChannelEvent.transport(.joinRejected(.unauthorized))
        store.applyState(try state(3))
        #expect(spy.connects.count == 1)
        store.receiveFrameEvent(unauthorized)
        #expect(store.frameTopicOpen == nil)
        for seq in 4...8 { store.applyState(try state(seq)) }   // 보고 응답 다섯 번(1초 박자)
        #expect(spy.connects.count == 1, "거절당한 방송을 보고 응답마다 다시 열었다 — \(spy.connects.count)번")
        #expect(!store.broadcastHealthy(at: clock.up), "방송이 없으니 보고는 1초 박자")
        // 토큰이 바뀌면 한 번 더 열어 본다(거절이 옛 토큰 탓일 수 있다).
        host.session = SupabaseSession(accessToken: "access-token-2", refreshToken: nil, userID: hdwMe)
        store.applyState(try state(9))
        #expect(spy.connectTokens == ["access-token", "access-token-2"], "새 토큰으로 다시 열어야 한다 — \(spy.connectTokens)")
        store.receiveFrameEvent(unauthorized)
        store.applyState(try state(10))
        store.applyState(try state(11))
        #expect(spy.connects.count == 2, "같은 토큰으로 또 열었다")
        // 서버가 방송을 껐다가(frames null) 다시 켜면 연다(계약 §7).
        store.applyState(try state(12, frames: false))
        #expect(spy.connects.count == 2)
        store.applyState(try state(13))
        #expect(spy.connects.count == 3, "서버가 방송을 다시 켰는데 열지 않았다")
        // 새 판이면 풀린다 — 앞 판에서 같은 토큰으로 접었어도 판이 끝나면 접은 표를 버려, 다음 판의 방송은 연다(같은 토큰 그대로).
        store.receiveFrameEvent(unauthorized)
        store.applyState(try state(14))
        #expect(spy.connects.count == 3, "같은 토큰으로 또 열었다")
        store.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(status: "finished", nowMs: clock.wallMs, startMs: start,
                                                                              meSeq: 15, result: "draw", reason: "time", frames: false)))
        #expect(store.framesGaveUpToken == nil, "끝난 판이 접은 표를 들고 있다")
        let nextMatch = "bbbbbbbb-0000-4000-8000-0000000000bb"
        store.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(nowMs: clock.wallMs, startMs: clock.wallMs + 3_000, meSeq: 1,
                                                                              matchID: nextMatch)))
        #expect(spy.connects.count == 4 && spy.connects.last == "hill_duel:\(nextMatch)", "새 판인데 방송을 열지 않았다 — \(spy.connects)")

        // ★ 기준선: 끊김(closed)은 잠깐 뒤 다시 연다 — 붙으면 실패 수를 다시 세어, 잇달아 세 번 실패해야 접는다.
        let flakySpy = HDSSpyChannel()
        let (flaky, _, _) = hdsMake("frames-flaky", clock: clock) { _, _, _ in nil }
        flaky.makeFrameChannel = { flakySpy }
        flaky.frameRetryDelaySeconds = 0.01
        flaky.applyState(try state(3))
        for round in 1...4 {
            flaky.receiveFrameEvent(.transport(.joined))
            flaky.receiveFrameEvent(.transport(.closed(code: nil)))
            await hdsWait("다시 열기 \(round)") { flakySpy.connects.count == round + 1 }
        }
        #expect(flakySpy.connects.count == 5, "붙었다 끊기기 네 번 — 매번 다시 열어야 한다(붙으면 다시 센다)")
        flaky.receiveFrameEvent(.transport(.joined))
        for round in 1...3 {
            flaky.receiveFrameEvent(.transport(.closed(code: nil)))
            await hdsWait("잇단 끊김 다시 열기 \(round)") { flakySpy.connects.count == 5 + round }
        }
        flaky.receiveFrameEvent(.transport(.closed(code: nil)))
        try await Task.sleep(for: .milliseconds(80))
        #expect(flakySpy.connects.count == 8, "붙지 못한 채 잇단 끊김은 세 번까지만 다시 연다 — \(flakySpy.connects.count)번")
        #expect(flaky.framesGaveUpToken != nil)
        flaky.applyState(try state(4))
        #expect(flakySpy.connects.count == 8, "접은 방송을 보고 응답이 다시 열었다")
    }

    /// 없으면: 같은 계정의 다른 기기가 두는 판을 보는 창은 보고 응답이 없어, 초인종이 끊기면 판이 끝나도 '다른 기기에서 하고 있어요' 에 멈춘다.
    @Test("다른 기기 판을 보는 창: 보고 없이 2초마다 state 만 — 창이 닫혀 있으면 묻지 않는다", arguments: [true, false])
    func otherDeviceWatcherPolls(visible: Bool) async throws {
        let clock = HDSClock()
        let (store, host, _) = hdsMake("watch-\(visible)", clock: clock) { rpc, _, _ in
            rpc == "hill_duel_state"
                ? hdsOK(hdwAction(state: hdwStateJSON(nowMs: 1_800_000_000_000, startMs: 1_799_999_998_000, myDevice: "other")))
                : nil
        }
        hdsSetWindow(store, visible ? .visible : .closed)
        store.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(startMs: clock.wallMs - 2_000, myDevice: "other")))
        for _ in 0..<100 {   // 5초
            store.tick()
            await hdsWait("조회 왕복") { store.statePollSentUptime == nil }
            clock.advance(0.05)
        }
        let polls = GomokuStubProtocol.count(host: host, rpc: "hill_duel_state")
        if visible {
            #expect((2...3).contains(polls), "보는 창은 2초마다 — 5초에 \(polls)번")
        } else {
            #expect(polls == 0, "★ 기준선: 창이 닫혀 있으면 묻지 않는다(초인종 몫) — \(polls)번")
        }
        #expect(GomokuStubProtocol.count(host: host, rpc: "hill_duel_report") == 0 && store.game == nil, "다른 기기 판은 쓰기 0")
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

    /// 없으면: 상대가 결승 · 커피 끝을 내면 그쪽 방송은 끝난 뒤 1초만 오고 멎는다 — 아직 달리는 내 판에 유령이 흐려지고 '연결 확인 중'이
    /// 뜬다(12-07 검토 F1). 끝난 상대는 끊김이 아니다: 흐리지 않고 마지막 자리에 서고, 상태는 칩(결승 · 커피 끝)이 말한다.
    /// 끝 장을 놓쳐 마지막 장이 '달림'이어도 서버 state 의 상대 끝(goal_at · out_at)이 먼저다.
    @Test("상대 끝: 방송이 멎어도 흐리지 않고 칩 — 서버 끝 표가 마지막 장보다 먼저(기준선: 마지막 장이 달림이면 흐림 · 칩 없음)",
          arguments: [HillGame.DuelStatus.finished, .outOfCoffee])
    func opponentDoneIsNotStale(status: HillGame.DuelStatus) throws {
        let clock = HDSClock()
        let label = status == .finished ? "done-goal" : "done-out"
        let (store, _, _) = hdsMake(label, clock: clock) { _, _, _ in nil }
        store.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(startMs: clock.wallMs - 60_000, opDist: 600)))
        func frame(_ seq: Int, _ tick: Int, _ st: HillGame.DuelStatus) -> HillDuelFrame {
            HillDuelFrame(seq: seq, tick: tick, xCentimeters: tick * 10, yCentimeters: 0, angle4096: 0, distance: 600 + seq, status: st)
        }
        // 끝 장(결승 · 커피 끝)까지 받고 1.5초 — 상대 앱은 끝난 뒤 1초만 보내고 멎었다.
        store.receiveFrameEvent(.frame(frame(1, 7_000, .running)))
        store.receiveFrameEvent(.frame(frame(2, 7_024, status)))
        clock.advance(1.5)
        store.advanceGhost(at: clock.up)
        let done = store.snapshot(at: clock.up)
        #expect(store.ghost.isStale(at: clock.up), "유령 장부는 1초 넘게 멎었다(그래도 화면은 끊김이 아니어야 한다)")
        #expect(done.hasGhost && !done.ghostStale, "끝난 상대 유령이 흐리다 · '연결 확인 중' 자리")
        #expect(done.opponentStatus == status)
        #expect(HillDuelNoticeText.ghostChip(done.opponentStatus) == (status == .finished ? "결승" : "커피 끝"), "칩 낱말")
        let pose = try #require(store.ghost.pose())
        #expect(pose.status == status && pose.distance == 602, "유령이 마지막 장(끝 장)에 서지 않았다")

        // ★ 기준선: 같은 시각 · 같은 흐름인데 마지막 장이 달림이면 끊김이다(흐림 · 칩 없음).
        let (running, _, _) = hdsMake(label + "-baseline", clock: clock) { _, _, _ in nil }
        running.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(nowMs: clock.wallMs, startMs: clock.wallMs - 60_000,
                                                                                  opDist: 600)))
        running.receiveFrameEvent(.frame(frame(1, 7_000, .running)))
        running.receiveFrameEvent(.frame(frame(2, 7_024, .running)))
        clock.advance(1.5)
        let cut = running.snapshot(at: clock.up)
        #expect(cut.ghostStale && cut.opponentStatus == .running && HillDuelNoticeText.ghostChip(cut.opponentStatus) == nil)

        // 서버 끝 표가 먼저: 끝 장을 놓쳐 마지막 장이 달림인데 state 가 상대 끝을 싣는다 → 끝 · 흐리지 않음.
        let goalMs: Double? = status == .finished ? clock.wallMs - 1_000 : nil
        let outMs: Double? = status == .outOfCoffee ? clock.wallMs - 1_000 : nil
        running.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(nowMs: clock.wallMs, startMs: clock.wallMs - 63_000,
                                                                                  opDist: 620, opGoalMs: goalMs, opOutMs: outMs)))
        let told = running.snapshot(at: clock.up)
        #expect(told.opponentStatus == status && !told.ghostStale, "서버가 상대 끝을 실었는데 끊김으로 그린다")
    }

    /// 경계(12-07 검토 F1): 상대 결승 직후 **늦게 온 옛 장**(끝 장보다 앞 걸음의 '달림')은 버려져 상대를 '달림'으로 되돌리지 않는다.
    /// **늦게 온 옛 state**(같은 내 seq · 상대 끝 칸 없음)도 서버에 선 상대 결승을 지우지 않는다 — 끝 장을 놓친 판(마지막 장 '달림')에서
    /// 지우면 상대가 '달림'으로 돌아가 '연결 확인 중'이 다시 떴다. ★ 기준선: 상대 끝을 알기 전 같은 멎음은 끊김이다.
    @Test("상대 끝 경계: 늦게 온 옛 장 · 옛 state 가 상대 결승을 되돌리지 않는다(기준선: 끝을 알기 전 멎음은 끊김)")
    func opponentDoneSurvivesLateOldFrameAndState() throws {
        let clock = HDSClock()
        let start = clock.wallMs - 60_000
        func state(seq: Int, goal: Bool, out: Bool = false) throws -> HillDuelStatePayload {
            try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(nowMs: clock.wallMs, startMs: start, meSeq: seq, opDist: 990,
                                                                  opGoalMs: goal ? clock.wallMs - 500 : nil,
                                                                  opOutMs: out ? clock.wallMs - 500 : nil))
        }
        func frame(_ seq: Int, _ tick: Int, _ st: HillGame.DuelStatus) -> HillDuelFrame {
            HillDuelFrame(seq: seq, tick: tick, xCentimeters: tick * 10, yCentimeters: 0, angle4096: 0, distance: tick / 10, status: st)
        }
        // (가) 늦게 온 옛 장: 끝 장까지 받고 1.5초 뒤, 그보다 앞 걸음의 '달림' 장이 늦게 닿는다.
        let (store, _, _) = hdsMake("done-late-frame", clock: clock) { _, _, _ in nil }
        store.applyState(try state(seq: 3, goal: false))
        store.receiveFrameEvent(.frame(frame(1, 7_000, .running)))
        store.receiveFrameEvent(.frame(frame(3, 7_024, .finished)))
        clock.advance(1.5)
        store.receiveFrameEvent(.frame(frame(2, 7_012, .running)))
        store.advanceGhost(at: clock.up)
        let late = store.snapshot(at: clock.up)
        #expect(store.ghost.latest?.status == .finished && store.ghost.isStale(at: clock.up), "늦게 온 옛 장이 최신 장 · 도착 시각을 바꿨다")
        #expect(late.opponentStatus == .finished && !late.ghostStale, "늦게 온 옛 '달림' 장이 상대를 되돌려 끊김으로 그린다")
        #expect(store.ghost.pose()?.distance == 702, "유령이 끝 장 자리를 떠났다")

        // (나) 늦게 온 옛 state: 끝 장을 놓친 판(마지막 장 '달림').
        let (missed, _, _) = hdsMake("done-late-state", clock: clock) { _, _, _ in nil }
        missed.applyState(try state(seq: 3, goal: false))
        missed.receiveFrameEvent(.frame(frame(1, 7_000, .running)))
        missed.receiveFrameEvent(.frame(frame(2, 7_012, .running)))
        clock.advance(1.5)
        let before = missed.snapshot(at: clock.up)
        #expect(before.ghostStale && before.opponentStatus == .running, "★ 기준선: 상대 끝을 알기 전 1.5초 멎음은 끊김이다")
        missed.applyState(try state(seq: 4, goal: true))     // 보고 응답이 상대 결승을 싣는다
        #expect(!missed.snapshot(at: clock.up).ghostStale)
        missed.applyState(try state(seq: 4, goal: false))    // 늦게 온 옛 state(같은 내 seq · 상대 끝 칸 없음)
        let after = missed.snapshot(at: clock.up)
        #expect(missed.match?.opponentGoal == true, "늦게 온 옛 state 가 서버에 선 상대 결승을 지웠다")
        #expect(after.opponentStatus == .finished && !after.ghostStale, "늦게 온 옛 state 로 '연결 확인 중'이 다시 떴다")

        // (다) 상대 커피 끝도 같다(out_at — 결승과 다른 칸이라 따로 든다). 12-07 안드로이드 검토(999383cb): 이 칸의 앞 값 들기만 빼도
        // 세 기기 시험이 모두 초록이었다(결승만 쟀다) — 맥 · 아이폰도 같은 빈자리.
        let (ranOut, _, _) = hdsMake("done-late-state-out", clock: clock) { _, _, _ in nil }
        ranOut.applyState(try state(seq: 3, goal: false))
        ranOut.receiveFrameEvent(.frame(frame(1, 7_000, .running)))
        ranOut.receiveFrameEvent(.frame(frame(2, 7_012, .running)))
        clock.advance(1.5)
        let outBefore = ranOut.snapshot(at: clock.up)
        #expect(outBefore.ghostStale && outBefore.opponentStatus == .running, "★ 기준선: 상대 커피 끝을 알기 전 1.5초 멎음은 끊김이다")
        ranOut.applyState(try state(seq: 4, goal: false, out: true))    // 보고 응답이 상대 커피 끝을 싣는다
        #expect(!ranOut.snapshot(at: clock.up).ghostStale)
        ranOut.applyState(try state(seq: 4, goal: false))               // 늦게 온 옛 state(같은 내 seq · 상대 끝 칸 없음)
        let outAfter = ranOut.snapshot(at: clock.up)
        #expect(ranOut.match?.opponentOut == true, "늦게 온 옛 state 가 서버에 선 상대 커피 끝을 지웠다")
        #expect(outAfter.opponentStatus == .outOfCoffee && !outAfter.ghostStale, "늦게 온 옛 state 로 상대 커피 끝이 '연결 확인 중'이 됐다")
        // 같은 판 안에서만 든다 — 새 판은 앞 판의 상대 커피 끝을 들고 오지 않는다.
        ranOut.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(
            nowMs: clock.wallMs, startMs: clock.wallMs - 5_000, matchID: "dddddddd-0000-4000-8000-0000000000d2")))
        #expect(ranOut.match?.opponentOut == false, "새 판이 앞 판의 상대 커피 끝을 들고 왔다")
    }

    /// 없으면(12-07 결정 G1): 판이 끝나 결과 카드가 떠도 화면 프레임이 엔진 · 유령을 계속 밀어 결과 카드 뒤에서 손 뗀 차가 굴러가고
    /// 남은 시간이 흘렀다(유령은 1초 뒤 흐려졌다). 끝나면 엔진 · 남은 시간 · 유령 · 한 장 전부가 끝난 자리에 선다.
    /// ★ 기준선: 끝나기 전 같은 3초는 엔진 360걸음 · 남은 시간 3초 · 유령 머리가 간다.
    @Test("판 끝: 결과 카드가 뜨면 엔진 · 남은 시간 · 유령 · 한 장이 멈춘다(기준선: 끝나기 전 같은 3초는 간다)")
    func finishedMatchFreezesTheBoard() throws {
        let clock = HDSClock()
        let start = clock.wallMs
        let (store, _, _) = hdsMake("freeze", clock: clock) { _, _, _ in nil }
        store.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(nowMs: start, startMs: start, opDist: 0)))
        store.pedal(gas: true, down: true)
        var seq = 0
        /// 0.2초 걸음 — 상대 프레임 한 장 · 화면 프레임처럼 엔진 · 유령을 민다.
        func run(_ seconds: Double) {
            var t = 0.0
            while t < seconds - 1e-9 {
                clock.advance(0.2)
                t += 0.2
                seq += 1
                store.receiveFrameEvent(.frame(HillDuelFrame(seq: seq, tick: seq * 24, xCentimeters: seq * 60, yCentimeters: 0,
                                                             angle4096: 0, distance: seq / 2, status: .running)))
                store.catchUpEngine(at: clock.up)
                store.advanceGhost(at: clock.up)
            }
        }
        run(5)
        let tick0 = try #require(store.game?.tick), head0 = try #require(store.ghost.playhead)
        let left0 = try #require(store.snapshot(at: clock.up).remainingSeconds)
        run(3)   // ★ 기준선
        let tick1 = try #require(store.game?.tick), head1 = try #require(store.ghost.playhead)
        let shot1 = store.snapshot(at: clock.up)
        #expect(tick1 - tick0 == 360 && shot1.remainingSeconds == left0 - 3 && head1 > head0, "★ 기준선: 끝나기 전 3초는 간다")
        #expect((store.game?.score ?? 0) > 0, "가속을 밟았다")

        // 서버 결과: 상대 기권 — 판이 끝났다(결과 카드).
        store.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(
            status: "finished", nowMs: clock.wallMs, startMs: start, meSeq: 9, meDist: shot1.myDistance, opDist: shot1.opponentDistance,
            result: "challenger_win", winner: hdwMe, reason: "resign", finalMe: shot1.myDistance, finalOp: shot1.opponentDistance)))
        let done = store.snapshot(at: clock.up)
        let pose = try #require(store.game?.pose), score = store.game?.score
        #expect(done.screen == .finished)
        run(3)
        for _ in 0..<8 { store.catchUpEngine(at: clock.up); store.advanceGhost(at: clock.up) }
        #expect(store.game?.tick == tick1 && store.game?.pose == pose && store.game?.score == score,
                "결과 카드 뒤에서 엔진이 굴렀다 — \(tick1) → \(store.game?.tick ?? -1)걸음")
        #expect(store.ghost.playhead == head1, "결과 카드 뒤에서 유령 머리가 움직였다")
        let later = store.snapshot(at: clock.up)
        #expect(later.remainingSeconds == done.remainingSeconds, "결과 카드 뒤 남은 시간이 흘렀다")
        #expect(later == done, "끝난 뒤 3초에 한 장이 바뀌었다(유령 흐림 · 시계 · 거리) — \(done) → \(later)")
    }

    /// 없으면(12-07 결정 G2): 출발 30초가 지난 판에서 앱을 다시 켜면 새 엔진은 출발선에서 손 뗀 채 따라잡다 30초(커피 한 통)에 커피가
    /// 떨어져, 판이 다시 켠 자리(서버 거리)에서 끝난다 — 규칙은 그대로인데 끝 알약 · 결과 까닭이 '커피가 떨어졌어요'라 사람은 커피를
    /// 놓친 줄 안다. 다시 켠 판('다시 켬' 표시 — 엔진을 만들 때 서버엔 내 보고가 있고 · 이 앱은 아직 안 냈고 · 내 판이 서버에서 안 끝났다)이
    /// 따라잡는 사이 커피가 떨어졌으면 '앱을 다시 켜서 이 판은 여기서 멈췄어요'. ★ 기준선 넷: (가) 처음부터 이 앱이 둔 판의 30초 커피 끝은
    /// 커피 글 그대로. (나) 출발 20초에 다시 켠 판은 손에 쥔 10초가 있어 30초 커피 끝은 커피 글 그대로. (다) 내 커피 끝 · 결승이 서버에 굳은
    /// 뒤 다시 켠 판은 다시 켬이 아니다(커피는 정말 떨어졌다 — 안드로이드 기준선 (다)와 같은 뜻). (라) 이 앱이 보고를 낸 뒤 지은 엔진도 아니다.
    @Test("다시 켠 판: 출발 30초 뒤 다시 켜면 끝 알약 · 결과 까닭이 '앱을 다시 켜서…' · 서버 거리 그대로(기준선: 처음부터 둔 판 · 20초에 다시 켠 판 · 이미 끝난 판 · 이 앱이 낸 판)")
    func relaunchPastCoffeeStopsWithRelaunchLine() throws {
        let clock = HDSClock()
        let relaunch = "앱을 다시 켜서 이 판은 여기서 멈췄어요"
        #expect(HillDuelNoticeText.relaunchStopped == relaunch, "세 기기 같은 글")
        // 출발 40초에 다시 켠 앱 — 서버에는 앞 앱이 적은 내 거리 120 m · seq 9 · 준비.
        let (revived, _, _) = hdsMake("relaunch-40", clock: clock) { _, _, _ in nil }
        let startR = clock.wallMs - 40_000
        revived.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(
            nowMs: clock.wallMs, startMs: startR, meSeq: 9, meDist: 120, opDist: 300)))
        #expect(revived.resumedAtTick == 4_800, "'다시 켬' 표시 = 다시 켠 순간이 출발 뒤 40초(4,800걸음) — \(revived.resumedAtTick ?? -1)")
        for _ in 0..<30 { revived.catchUpEngine(at: clock.up) }
        let shot = revived.snapshot(at: clock.up)
        #expect(revived.game?.endReason == .outOfCoffee && shot.screen == .playing && shot.waitingForResult)
        #expect(shot.stoppedByRelaunch, "다시 켠 엔진이 따라잡는 사이 커피가 떨어졌는데 다시 켠 자리에서 멈춘 판으로 안 본다")
        #expect(shot.myDistance == 120, "서버 거리 그대로 — \(shot.myDistance)")
        #expect(HillDuelNoticeText.endLine(shot.myStatus, stoppedByRelaunch: shot.stoppedByRelaunch) == relaunch)
        // 결과(둘 다 커피 끝 — fuel): 까닭도 같은 글 · 거리는 서버 최종.
        revived.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(
            status: "finished", nowMs: clock.wallMs, startMs: startR, meSeq: 10, meDist: 120, opDist: 300,
            meOutMs: clock.wallMs - 500, opOutMs: clock.wallMs - 200, result: "opponent_win", winner: hdwPeer, reason: "fuel",
            finalMe: 120, finalOp: 300)))
        let done = revived.snapshot(at: clock.up)
        #expect(done.screen == .finished && done.stoppedByRelaunch && done.myDistance == 120)
        #expect(HillDuelNoticeText.reasonText(.fuel, won: false, stoppedByRelaunch: done.stoppedByRelaunch) == relaunch)
        // 커피를 말하지 않는 까닭은 그대로(결승 · 3분).
        #expect(HillDuelNoticeText.reasonText(.goal, won: false, stoppedByRelaunch: true) == "상대가 먼저 결승에 닿았어요")
        #expect(HillDuelNoticeText.reasonText(.time, won: false, stoppedByRelaunch: true) == "3분이 끝났어요 · 더 멀리 간 쪽이 이겨요")

        // ★ (가) 처음부터 이 앱이 둔 판: 엔진을 먼저 만들고(준비 전) → 준비 · 출발 → 손 안 대고 30초에 커피 끝.
        let (fresh, _, _) = hdsMake("relaunch-fresh", clock: clock) { _, _, _ in nil }
        fresh.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(
            nowMs: clock.wallMs, startMs: nil, meReady: false, opReady: false, meSeq: 0)))
        #expect(fresh.game != nil && fresh.resumedAtTick == nil, "처음 받은 판에 '다시 켬' 표시가 섰다")
        fresh.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(nowMs: clock.wallMs, startMs: clock.wallMs, meSeq: 1)))
        #expect(fresh.resumedAtTick == nil, "준비 뒤 state 가 '다시 켬' 표시를 세웠다")
        clock.advance(31)
        for _ in 0..<20 { fresh.catchUpEngine(at: clock.up) }
        let freshShot = fresh.snapshot(at: clock.up)
        #expect(fresh.game?.endReason == .outOfCoffee && freshShot.waitingForResult && !freshShot.stoppedByRelaunch)
        #expect(HillDuelNoticeText.endLine(freshShot.myStatus, stoppedByRelaunch: freshShot.stoppedByRelaunch)
                == HillDuelNoticeText.outOfCoffee)

        // ★ (나) 출발 20초에 다시 켠 판 — 다시 켠 뒤 10초는 손에 쥐었다.
        let (early, _, _) = hdsMake("relaunch-20", clock: clock) { _, _, _ in nil }
        early.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(
            nowMs: clock.wallMs, startMs: clock.wallMs - 20_000, meSeq: 9, meDist: 80)))
        #expect(early.resumedAtTick == 2_400)
        for _ in 0..<15 { early.catchUpEngine(at: clock.up) }
        #expect(early.game?.endReason == nil, "다시 켠 순간(20초)엔 아직 커피가 있다")
        clock.advance(11)
        for _ in 0..<10 { early.catchUpEngine(at: clock.up) }
        let earlyShot = early.snapshot(at: clock.up)
        #expect(early.game?.endReason == .outOfCoffee && earlyShot.waitingForResult && !earlyShot.stoppedByRelaunch,
                "다시 켠 뒤 제 손으로 달린 판의 커피 끝을 '다시 켜서 멈춤'으로 그린다")

        // ★ (다) 내 판이 서버에서 이미 끝난 뒤 다시 켠 앱(12-07 애플 검토 — 안드로이드 `resumedRun` 기준선 (다)와 같은 뜻): 앞 앱이 출발 31초에
        // 커피가 정말 떨어져 `p_out` 을 적었다. 출발 40초에 다시 켜도 다시 켠 자리에서 멈춘 판이 아니다 — 커피 글 그대로(알약 · 결과 까닭).
        let (spent, _, _) = hdsMake("relaunch-after-out", clock: clock) { _, _, _ in nil }
        let startS = clock.wallMs - 40_000
        spent.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(
            nowMs: clock.wallMs, startMs: startS, meSeq: 12, meDist: 150, opDist: 300, meOutMs: clock.wallMs - 9_000)))
        #expect(spent.game != nil && spent.resumedAtTick == nil, "서버에 이미 굳은 내 커피 끝을 다시 켬으로 봤다")
        for _ in 0..<30 { spent.catchUpEngine(at: clock.up) }
        let spentShot = spent.snapshot(at: clock.up)
        #expect(spent.game?.endReason == .outOfCoffee && spentShot.waitingForResult && !spentShot.stoppedByRelaunch)
        #expect(HillDuelNoticeText.endLine(spentShot.myStatus, stoppedByRelaunch: spentShot.stoppedByRelaunch)
                == HillDuelNoticeText.outOfCoffee, "이미 끝난 판을 다시 켰는데 '앱을 다시 켜서…'라 한다")
        spent.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(
            status: "finished", nowMs: clock.wallMs, startMs: startS, meSeq: 12, meDist: 150, opDist: 300,
            meOutMs: clock.wallMs - 9_000, opOutMs: clock.wallMs - 200, result: "opponent_win", winner: hdwPeer, reason: "fuel",
            finalMe: 150, finalOp: 300)))
        let spentDone = spent.snapshot(at: clock.up)
        #expect(spentDone.screen == .finished && !spentDone.stoppedByRelaunch)
        #expect(HillDuelNoticeText.reasonText(.fuel, won: false, stoppedByRelaunch: spentDone.stoppedByRelaunch)
                == "둘 다 커피가 떨어져 더 멀리 간 쪽이 이겨요")
        // 내 결승이 서버에 굳은 뒤 다시 켠 앱도 같다(다시 켬 표시 없음).
        let (arrived, _, _) = hdsMake("relaunch-after-goal", clock: clock) { _, _, _ in nil }
        arrived.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(
            nowMs: clock.wallMs, startMs: startS, meSeq: 14, meDist: 1_000, opDist: 300, meGoalMs: clock.wallMs - 3_000)))
        #expect(arrived.game != nil && arrived.resumedAtTick == nil, "서버에 이미 굳은 내 결승을 다시 켬으로 봤다")

        // ★ (라) 이 앱이 이 판에 보고(준비)를 이미 낸 뒤 엔진을 지은 판 — 같은 앱이라 다시 켬이 아니다(보고 번호를 이 앱이 잇는다).
        let (sent, _, _) = hdsMake("relaunch-sent", clock: clock) { _, _, _ in nil }
        sent.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(
            nowMs: clock.wallMs, startMs: nil, seed: "null", meReady: false, opReady: false, meSeq: 0)))
        #expect(sent.match != nil && sent.game == nil, "판 번호(seed)를 모르면 엔진을 아직 안 짓는다")
        sent.lastSentSeq = 1   // 이 앱이 준비(seq 1)를 냈다(`sendReport` 가 적는 값)
        sent.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(
            nowMs: clock.wallMs, startMs: clock.wallMs - 40_000, meSeq: 1, meDist: 0)))
        #expect(sent.game != nil && sent.resumedAtTick == nil, "이 앱이 이미 보고를 낸 판에 '다시 켬' 표시가 섰다")
        for s in [revived, fresh, early, spent, arrived, sent] { s.reset() }
    }

    /// 경계(12-07 검토 F1): 상대 커피 끝(서버 out_at)으로 방송이 멎은 것은 끊김이 아니지만, **내 쪽이 진짜로 끊기면**(보고가 연달아 실패)
    /// '연결 확인 중'은 선다 — 유령은 흐리지 않고(상대 끝) 알림은 보고 실패(`connectionTrouble` → 판 그림 아래 알약)가 낸다.
    /// ★ 기준선: 보고 한 번 실패는 아직 띄우지 않는다(두 번 연달아부터).
    @Test("상대 커피 끝 뒤 진짜 끊김: 내 보고가 두 번 연달아 실패하면 '연결 확인 중'(유령은 안 흐림 · 기준선: 한 번 실패는 아직)")
    func opponentOutThenMyReportsFail() async throws {
        let clock = HDSClock()
        let start = clock.wallMs - 30_000
        let (store, host, _) = hdsMake("done-out-cut", clock: clock) { rpc, _, _ in
            rpc == "hill_duel_report" ? GomokuStubProtocol.Reply(status: 500, body: "{\"message\": \"boom\"}") : nil
        }
        hdsSetWindow(store, .visible)
        store.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(nowMs: clock.wallMs, startMs: start, meSeq: 5,
                                                                              opDist: 420, opOutMs: clock.wallMs - 2_000)))
        store.receiveFrameEvent(.frame(HillDuelFrame(seq: 1, tick: 3_000, xCentimeters: 30_000, yCentimeters: 0, angle4096: 0,
                                                     distance: 420, status: .outOfCoffee)))
        clock.advance(1.5)
        let quiet = store.snapshot(at: clock.up)
        #expect(!quiet.ghostStale && quiet.opponentStatus == .outOfCoffee && !store.connectionTrouble, "상대 커피 끝 멎음은 끊김이 아니다")
        store.tick()
        await hdsWait("첫 보고 실패") { GomokuStubProtocol.count(host: host, rpc: "hill_duel_report") == 1 && !store.reportInFlight }
        #expect(!store.connectionTrouble, "★ 기준선: 한 번 실패는 아직 띄우지 않는다")
        clock.advance(1.1)
        store.tick()
        await hdsWait("둘째 보고 실패") { GomokuStubProtocol.count(host: host, rpc: "hill_duel_report") == 2 && !store.reportInFlight }
        let cut = store.snapshot(at: clock.up)
        #expect(store.connectionTrouble, "내 보고가 두 번 연달아 실패했는데 '연결 확인 중'이 안 선다")
        #expect(!cut.ghostStale && cut.opponentStatus == .outOfCoffee, "상대 커피 끝 유령은 흐리지 않는다(알림은 보고 실패가 낸다)")
    }

    /// 경계 — 판 끝(12-07 검토 F1): 3분이 되면 상대 앱도 끝나 1초 방송하고 멎는다. 판정이 닫힐 때까지(끝 + 3초 유예 + 정산) 유령을
    /// 흐리지 않는다. ★ 기준선: 같은 1.5초 멎음이 3분 전(2:58)이면 끊김이다.
    @Test("판 끝: 3분이 지나 방송이 멎어도 유령을 흐리지 않는다(기준선: 3분 전 같은 멎음은 끊김)")
    func timeUpSilenceIsNotStale() throws {
        let clock = HDSClock()
        let (store, _, _) = hdsMake("timeup-quiet", clock: clock) { _, _, _ in nil }
        store.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(nowMs: clock.wallMs, startMs: clock.wallMs - 177_000,
                                                                              opDist: 640)))
        func catchUp() { for _ in 0..<120 { store.catchUpEngine(at: clock.up) } }
        func frame(_ seq: Int, seconds: Double) -> HillDuelFrame {
            let tick = Int(seconds * Double(HillGame.stepsPerSecond))
            return HillDuelFrame(seq: seq, tick: tick, xCentimeters: tick * 10, yCentimeters: 0, angle4096: 0, distance: 640, status: .running)
        }
        store.receiveFrameEvent(.frame(frame(1, seconds: 177)))
        clock.advance(1.5)                                     // 178.5초
        catchUp()
        #expect(store.snapshot(at: clock.up).ghostStale, "★ 기준선: 3분 전 1.5초 멎음은 끊김이다")
        // 상대는 180초에 끝나 1초 더 보내고(181초까지) 멎는다.
        var seq = 1
        for t in stride(from: 179.0, through: 181.0, by: 0.5) {
            clock.advance(t - (clock.up - store.startUptime!))
            seq += 1
            store.receiveFrameEvent(.frame(frame(seq, seconds: min(t, 180))))
        }
        clock.advance(1.5)                                     // 182.5초 — 마지막 장 1.5초 뒤
        catchUp()
        let shot = store.snapshot(at: clock.up)
        #expect(store.ghost.isStale(at: clock.up) && store.game?.endReason != nil && shot.waitingForResult)
        #expect(shot.screen == .playing && !shot.ghostStale, "3분 끝 뒤 판정을 기다리는데 유령을 흐린다")
    }

    // MARK: 12-07 결정 H1 ~ H4

    /// 없으면(12-07 결정 H1 · H2 · H5): 받은 신청 카드 글이 기기마다 달랐다(맥 '시험사용자2 · 3루비' · 아이폰 '…님의 신청' · 안드로이드 배너 글) —
    /// 아이폰 글이 기준. 판돈 없는 신청의 둘째 줄은 다른 대결 게임과 같게 '판돈 없이 · 42초 남음'(H5 — 앞 물결의 '42초 남음'만을 바꿈).
    /// 다른 기기 판 겹에 '곧 출발해요'가 붙어 이미 달리는 판에도 거짓말이었다.
    /// ★ 기준선: 판돈 있는 신청은 '판돈 5루비 · 이기면 +5' 줄 · 이 기기 판의 준비 기다림은 '곧 출발해요'가 있다.
    @Test("글: 받은 신청 카드 '…님의 신청' / '판돈 5루비 · 이기면 +5 · 42초 남음' · 판돈 0 은 '판돈 없이 · 42초 남음' · 다른 기기 겹은 제목만")
    func incomingCardAndWaitingText() {
        #expect(HillDuelNoticeText.incomingTitle("구름빵") == "구름빵님의 신청")
        #expect(HillDuelNoticeText.incomingTitle("  ") == "사용자님의 신청", "이름이 비면 '사용자'")
        #expect(HillDuelNoticeText.stakeLine(5) == "판돈 5루비 · 이기면 +5")
        #expect(HillDuelNoticeText.stakeLine(0) == "판돈 없이", "판돈 없는 신청의 판돈 줄")
        let now = 1_800_000_000_000.0
        #expect(HillDuelNoticeText.inviteDetail(stake: 5, expiresAtMs: now + 41_200, serverNowMs: now) == "판돈 5루비 · 이기면 +5 · 42초 남음")
        #expect(HillDuelNoticeText.inviteDetail(stake: 0, expiresAtMs: now + 41_200, serverNowMs: now) == "판돈 없이 · 42초 남음",
                "판돈 없는 신청은 '판돈 없이 · 42초 남음'(H5)")
        #expect(HillDuelNoticeText.inviteDetail(stake: 5, expiresAtMs: nil, serverNowMs: now) == "판돈 5루비 · 이기면 +5")
        #expect(HillDuelNoticeText.inviteDetail(stake: 0, expiresAtMs: nil, serverNowMs: now) == "판돈 없이", "만료 시각을 모르면 판돈 줄만")
        #expect(HillDuelNoticeText.waitingTitle(otherDevice: true) == "다른 기기에서 이 판을 하고 있어요")
        #expect(HillDuelNoticeText.waitingSubtitle(otherDevice: true) == nil, "다른 기기 판 겹에 '곧 출발해요'가 붙었다")
        #expect(HillDuelNoticeText.waitingTitle(otherDevice: false) == "상대를 기다려요")
        #expect(HillDuelNoticeText.waitingSubtitle(otherDevice: false) == "곧 출발해요", "★ 기준선: 이 기기 판의 준비 기다림은 부제가 있다")
    }

    /// 없으면(12-07 결정 H3): 남은 시간이 엔진 걸음을 따라 내 판이 먼저 끝나면(커피 끝 · 결승) · 다시 켠 엔진이 따라잡다 멈추면 그 자리에
    /// 섰다 — 상대는 아직 달리는데 시계가 커피 끝 자리(2:30 언저리)에 멈춰 있었다. 남은 시간은 판 시계(서버 출발 시각 + 3분 · 서버 시계 보정)다.
    /// 끝난 판은 **판이 끝난 서버 시각**(finished_at)의 판 시계로 선다 — 결과를 받은 시각이 아니다 · 3분 끝이면 0:00 · 출발 전에 끝난 판은 3:00.
    /// ★ 기준선: 같은 장면의 엔진 남은 시간(`duelTicksLeft`)은 커피 끝 자리에 서서 안 움직인다 — 이 장면이 엔진 시계와 판 시계를 가른다.
    @Test("판 시계: 내 판이 먼저 끝나도 · 다시 켠 판 · 다른 기기 판도 남은 시간이 흐른다 · 끝나면 끝난 시각의 값(3분 끝 0:00 · 출발 전 끝 3:00)")
    func remainingFollowsTheMatchClock() throws {
        let clock = HDSClock()
        func engineLeft(_ store: HillDuelStore) -> Int? {
            store.game?.duelTicksLeft.map { Int((Double($0) / Double(HillGame.stepsPerSecond)).rounded(.up)) }
        }
        // (가) 처음부터 이 앱이 둔 판 — 손 안 대고 30초에 커피 끝(내 판 끝) · 상대는 아직 달린다.
        let (mine, _, _) = hdsMake("clock-mine", clock: clock) { _, _, _ in nil }
        mine.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(
            nowMs: clock.wallMs, startMs: nil, meReady: false, opReady: false, meSeq: 0)))
        #expect(mine.snapshot(at: clock.up).remainingSeconds == nil, "출발 시각을 모르면 nil(화면은 3:00)")
        mine.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(nowMs: clock.wallMs, startMs: clock.wallMs, opDist: 0)))
        #expect(mine.resumedAtTick == nil)
        #expect(mine.snapshot(at: clock.up).remainingSeconds == 180)
        clock.advance(40)
        for _ in 0..<30 { mine.catchUpEngine(at: clock.up) }
        let at40 = mine.snapshot(at: clock.up)
        #expect(mine.game?.endReason == .outOfCoffee && at40.waitingForResult, "내 판이 커피 끝으로 먼저 끝난 장면이어야 한다")
        let stuck = try #require(engineLeft(mine))
        #expect(stuck >= 148 && stuck <= 151, "★ 기준선: 엔진 시계는 커피 끝(30초 언저리)에 서 있다 — \(stuck)")
        #expect(at40.remainingSeconds == 140, "내 판이 먼저 끝나도 판 시계는 흐른다(40초 → 2:20) — \(at40.remainingSeconds ?? -1)")
        clock.advance(20)
        for _ in 0..<4 { mine.catchUpEngine(at: clock.up) }
        #expect(mine.snapshot(at: clock.up).remainingSeconds == 120 && engineLeft(mine) == stuck, "상대가 달리는 동안 20초가 흘렀다")

        // (나) 다시 켠 판 — 출발 40초에 켜져 엔진이 따라잡다 30초에 커피가 떨어진다(G2 장면).
        let (revived, _, _) = hdsMake("clock-revived", clock: clock) { _, _, _ in nil }
        revived.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(
            nowMs: clock.wallMs, startMs: clock.wallMs - 40_000, meSeq: 9, meDist: 120, opDist: 300)))
        for _ in 0..<30 { revived.catchUpEngine(at: clock.up) }
        let back = revived.snapshot(at: clock.up)
        #expect(back.stoppedByRelaunch && back.remainingSeconds == 140, "다시 켠 판의 남은 시간 — \(back.remainingSeconds ?? -1)")
        #expect(engineLeft(revived) == stuck, "★ 기준선: 다시 켠 엔진 시계는 커피 끝 자리")
        clock.advance(5)
        #expect(revived.snapshot(at: clock.up).remainingSeconds == 135)

        // (다) 다른 기기가 두는 판 — 이 기기엔 엔진이 없어도 판 시계는 흐른다.
        let (watch, _, _) = hdsMake("clock-other", clock: clock) { _, _, _ in nil }
        watch.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(
            nowMs: clock.wallMs, startMs: clock.wallMs - 30_000, meSeq: 9, meDist: 200, myDevice: "other", frames: false)))
        #expect(watch.game == nil && watch.snapshot(at: clock.up).remainingSeconds == 150)
        clock.advance(10)
        #expect(watch.snapshot(at: clock.up).remainingSeconds == 140)

        // (라) 끝난 판 — 상대가 출발 70.4초에 결승, 이 앱은 72초에 결과를 받았다: 끝난 서버 시각의 판 시계 1:50(받은 시각이면 1:48).
        let (won, _, _) = hdsMake("clock-finished", clock: clock) { _, _, _ in nil }
        let startW = clock.wallMs - 72_000
        won.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(nowMs: clock.wallMs - 1_600, startMs: startW, opDist: 600)))
        won.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(
            status: "finished", nowMs: clock.wallMs, startMs: startW, meSeq: 30, meDist: 600, opDist: 1_000,
            opGoalMs: startW + 70_400, result: "opponent_win", winner: hdwPeer, reason: "goal", finalMe: 600, finalOp: 1_000,
            finishedMs: startW + 70_400)))
        let done = won.snapshot(at: clock.up)
        #expect(done.screen == .finished && done.remainingSeconds == 110, "끝난 시각의 판 시계가 아니다 — \(done.remainingSeconds ?? -1)")
        clock.advance(5)
        #expect(won.snapshot(at: clock.up).remainingSeconds == 110, "결과 카드 뒤 남은 시간이 흘렀다(G1)")

        // (마) 3분 끝 판(time — 끝 + 3초 유예 뒤 닫힘) → 0:00. (바) 출발 전에 끝난 판(no_show) → 3:00.
        let (timed, _, _) = hdsMake("clock-time", clock: clock) { _, _, _ in nil }
        let startT = clock.wallMs - 185_000
        timed.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(
            status: "finished", nowMs: clock.wallMs, startMs: startT, meSeq: 90, meDist: 640, opDist: 700, result: "opponent_win",
            winner: hdwPeer, reason: "time", finalMe: 640, finalOp: 700, finishedMs: startT + 183_200)))
        #expect(timed.snapshot(at: clock.up).remainingSeconds == 0)
        let (noShow, _, _) = hdsMake("clock-noshow", clock: clock) { _, _, _ in nil }
        noShow.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(
            status: "finished", nowMs: clock.wallMs, startMs: nil, meReady: true, opReady: false, result: "draw", reason: "no_show")))
        #expect(noShow.snapshot(at: clock.up).remainingSeconds == 180, "출발 전에 끝난 판의 판 시계는 3:00")
        for s in [mine, revived, watch, won, timed, noShow] { s.reset() }
    }

    /// 없으면(12-07 결정 H4): 3분이 지나 판정을 기다리는 사이 앱을 다시 켜면 다시 켠 엔진이 따라잡다 30초에 커피가 떨어져 끝 알약이
    /// '앱을 다시 켜서 이 판은 여기서 멈췄어요'(G2 글)였다 — 내 판은 다시 켜기 전에 3분으로 끝났다. 끝 알약은 3분 끝 글이고, 엔진이 따라잡기
    /// 전에도 판정 기다림이다(판 시계가 3분을 넘었다). ★ 기준선: 2:59 에 다시 켠 판(3분 전)은 G2 글 그대로.
    @Test("3분 뒤 다시 켠 앱: 끝 알약은 3분 끝 글 · 남은 시간 0:00 · 따라잡기 전에도 판정 기다림(기준선: 2:59 에 다시 켠 판은 '다시 켜서 멈춤')")
    func relaunchAfterTimeUpShowsTimeUpLine() throws {
        let clock = HDSClock()
        let (late, _, _) = hdsMake("relaunch-181", clock: clock) { _, _, _ in nil }
        late.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(
            nowMs: clock.wallMs, startMs: clock.wallMs - 181_000, meSeq: 60, meDist: 640, opDist: 700)))
        #expect(late.resumedAtTick == 21_720, "다시 켠 순간 = 출발 뒤 181초 — \(late.resumedAtTick ?? -1)")
        let first = late.snapshot(at: clock.up)    // 엔진이 아직 출발선(따라잡기 전)
        #expect(first.screen == .playing && first.waitingForResult && first.remainingSeconds == 0,
                "3분이 지났는데 따라잡기 전 장이 판정 기다림이 아니다")
        #expect(HillDuelNoticeText.endLine(first) == HillDuelNoticeText.timeUpLine)
        for _ in 0..<30 { late.catchUpEngine(at: clock.up) }
        let shot = late.snapshot(at: clock.up)
        #expect(late.game?.endReason == .outOfCoffee, "다시 켠 엔진이 따라잡다 커피가 떨어진 장면이어야 한다")
        #expect(shot.relaunchedAfterTimeUp && !shot.stoppedByRelaunch && shot.waitingForResult && shot.remainingSeconds == 0)
        #expect(HillDuelNoticeText.endLine(shot) == "3분 끝! 판정을 기다려요", "3분 뒤 다시 켠 앱의 끝 알약 — \(HillDuelNoticeText.endLine(shot))")
        #expect(shot.myDistance == 640, "서버 거리 그대로")

        // ★ 기준선: 2:59 에 다시 켠 판 — 3분 전이라 다시 켠 자리에서 멈춘 판(G2 글).
        let (before, _, _) = hdsMake("relaunch-179", clock: clock) { _, _, _ in nil }
        before.applyState(try hdwDecode(HillDuelStatePayload.self, hdwStateJSON(
            nowMs: clock.wallMs, startMs: clock.wallMs - 179_000, meSeq: 60, meDist: 640, opDist: 700)))
        for _ in 0..<30 { before.catchUpEngine(at: clock.up) }
        let early = before.snapshot(at: clock.up)
        #expect(before.resumedAtTick == 21_480 && early.stoppedByRelaunch && !early.relaunchedAfterTimeUp && early.remainingSeconds == 1)
        #expect(HillDuelNoticeText.endLine(early) == HillDuelNoticeText.relaunchStopped)
        for s in [late, before] { s.reset() }
    }

    /// 없으면(12-07 세 기기 대조 검토 · H3 경계 '서버 시계 보정'): 기기 시계가 서버보다 크게 늦거나(2시간) 빨라도(하루) 남은 시간은 **서버** 출발 시각
    /// + 3분이다 — 보정이 빠지면 2:20 이 아니라 3:00(기기가 늦음 — 출발이 2시간 뒤로 보인다) · 0:00(기기가 빠름)이 선다. 끝난 판은 서버 시각끼리
    /// (`finished_at − start_at`)라 기기 시계와 결과가 늦게 닿은 것에 무관하다. 앱의 실제 길(state 조회 → 서버 지금 재기 → 판 들이기)로 잰다.
    /// 안드로이드 `h3_theMatchClockFollowsTheServerClockWhateverTheDeviceClockSays` 와 같은 장면 · 같은 값. ★ 기준선: 어긋남 0 도 같은 값.
    @Test("판 시계는 서버 시계: 기기 시계가 2시간 늦거나 하루 빨라도 남은 시간 = 서버 출발 + 3분 · 끝난 판은 서버가 닫은 순간(기준선: 어긋남 0)",
          arguments: [0.0, 7_200_000.0, -86_400_000.0])
    func matchClockFollowsTheServerClock(skewMs: Double) async throws {
        let clock = HDSClock()
        let serverNow0 = clock.wallMs + skewMs
        let serverStart = serverNow0 - 40_000
        let closed = HDSFlag()
        let (store, _, _) = hdsMake("skew-\(Int(skewMs))", clock: clock) { rpc, _, _ in
            guard rpc == "hill_duel_state" else { return nil }
            guard closed.isOn else {
                return hdsOK(hdwAction(state: hdwStateJSON(nowMs: serverNow0, startMs: serverStart, meSeq: 6, meDist: 120, opDist: 300)))
            }
            // 상대가 출발 70.4초에 결승 — 서버가 그 순간 닫았다(결과는 이 앱에 늦게 닿는다).
            return hdsOK(hdwAction(state: hdwStateJSON(
                status: "finished", nowMs: serverStart + 70_400, startMs: serverStart, meSeq: 9, meDist: 300, opDist: 1_000,
                opGoalMs: serverStart + 70_400, result: "opponent_win", winner: hdwPeer, reason: "goal", finalMe: 300, finalOp: 1_000)))
        }
        await store.refreshState(matchID: hdwMatch)
        #expect(store.match?.isFinished == false, "기준선: 진행 중 판을 받았다")
        #expect(store.snapshot(at: clock.up).remainingSeconds == 140,
                "남은 시간이 서버 출발 40초 뒤(2:20)가 아니다 — \(store.snapshot(at: clock.up).remainingSeconds ?? -1)")
        clock.advance(10)
        #expect(store.snapshot(at: clock.up).remainingSeconds == 130, "10초 뒤 2:10 이 아니다")
        clock.advance(25)   // 출발 75초
        closed.turnOn()
        await store.refreshState(matchID: hdwMatch)
        let done = store.snapshot(at: clock.up)
        #expect(done.screen == .finished && done.remainingSeconds == 110,
                "끝난 판이 서버가 닫은 순간(출발 70.4초 = 1:50)의 판 시계가 아니다 — \(done.remainingSeconds ?? -1)")
        store.reset()
    }
}

/// 스텁 처리기(다른 스레드)가 읽는 켜짐 표시 하나.
private final class HDSFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var on = false
    var isOn: Bool { lock.lock(); defer { lock.unlock() }; return on }
    func turnOn() { lock.lock(); on = true; lock.unlock() }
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
