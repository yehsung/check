import Foundation
import Testing
@testable import check
@testable import CheckCore

// 그룹 개편 — 맥 근무 쓰기 키(계약 판 1 §1-7 · §3-3 · §8 · §13-2 ◇41, 설계 checkcore-group-layer.md §3-8 · §4-6).
//
// 재는 것:
//   · 키 정하기 표 — person_work 문이 열리면 사람 키(팀이 있어도), 아니면 팀 키, 팀도 없으면 nil.
//   · 사람 키 요청 바이트 — 본문에 team_id 키가 없다 · 상태 on_conflict=user_id · 기기 on_conflict=user_id,device_id ·
//     종료 PATCH 에 팀 필터 없음. 팀 키(대조)는 지금 바이트(team_id · 옛 on_conflict). 두 본문의 키 차이는 team_id 하나뿐.
//   · 되열기 PATCH 는 키와 무관하게 id + user_id 필터.
//   · 스토어: 개인(팀 없음)은 문이 열렸을 때만 근무 쓰기가 서버에 간다 · legacy 에서 팀 없음은 지금처럼 '소속 팀이 없어요'.
//   · 5분 이어지기 두 모드 — 고른 팀이 바뀌어도 그룹 모드는 이어 가고, legacy 는 지금처럼 새 근무.
//   · 30분 자동 재개 — 그 마감 뒤 내 다른 세션이 있으면 되열지 않는다(계약 §8 끝 '함께 알게 된 것').

private let gkUser = "00000000-0000-0000-0000-000000000002"
private let gkTeam = URLProtocolStub.stubTeamID
private let gkOtherTeam = "10000000-0000-0000-0000-0000000000ff"
private let gkSession = "70000000-0000-0000-0000-000000000001"
private let gkDevice = "MAC-KEYING-DEVICE"
/// KST 2026-08-16 11:13:20 — 자정에서 멀다(V0389 와 같은 기준).
private let gkT0 = Date(timeIntervalSince1970: 1_787_000_000)

private func gkISO(_ date: Date) -> String { ISO8601DateFormatter().string(from: date) }

private func gkBootstrap(mode: ServerMode, personWork: Bool?) -> AppBootstrap {
    AppBootstrap(status: .ok, contract: 1, mode: mode, gate: .off, features: .init(personWork: personWork))
}

// MARK: - 기록 프로토콜(이 파일 전용 — 경로·메서드별 고정 응답 + 요청 · 본문 전수 기록)

final class GKRecordingURLProtocol: URLProtocol {
    struct Exchange {
        let request: URLRequest
        let body: String
        var path: String { request.url?.path ?? "" }
        var method: String { request.httpMethod ?? "" }
        var query: [URLQueryItem] {
            request.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false)?.queryItems } ?? []
        }
        func queryValue(_ name: String) -> String? { query.first { $0.name == name }?.value }
        var json: [String: Any] {
            (try? JSONSerialization.jsonObject(with: Data(body.utf8))) as? [String: Any] ?? [:]
        }
    }

    private static let lock = NSLock()
    private nonisolated(unsafe) static var scripted: [String: [String: (Int, String)]] = [:]
    private nonisolated(unsafe) static var recorded: [String: [Exchange]] = [:]

    static func script(host: String, method: String, path: String, status: Int = 200, body: String) {
        lock.lock(); defer { lock.unlock() }
        scripted[host, default: [:]]["\(method) \(path)"] = (status, body)
    }

    static func exchanges(host: String) -> [Exchange] {
        lock.lock(); defer { lock.unlock() }
        return recorded[host, default: []]
    }

    static func session() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [GKRecordingURLProtocol.self]
        return URLSession(configuration: configuration)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let host = request.url?.host ?? ""
        let body = Self.readBody(request)
        Self.lock.lock()
        Self.recorded[host, default: []].append(Exchange(request: request, body: body))
        let key = "\(request.httpMethod ?? "") \(request.url?.path ?? "")"
        let (status, payload) = Self.scripted[host]?[key] ?? (200, "[]")
        Self.lock.unlock()
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil,
                                       headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(payload.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    private static func readBody(_ request: URLRequest) -> String {
        if let data = request.httpBody { return String(decoding: data, as: UTF8.self) }
        guard let stream = request.httpBodyStream else { return "" }
        stream.open(); defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let read = stream.read(&buffer, maxLength: buffer.count)
            if read <= 0 { break }
            data.append(buffer, count: read)
        }
        return String(decoding: data, as: UTF8.self)
    }
}

private func gkService(host: String) -> SupabaseWorkService {
    SupabaseWorkService(projectURL: URL(string: "http://\(host)")!, anonKey: "anon-test-key", session: GKRecordingURLProtocol.session())
}

// MARK: - 스토어(상태 있는 스텁 `start-conflict…` — 서버의 work_sessions 표를 그대로 비춘다)

@MainActor
private func gkStore(host: String, teamID: String?, bootstrap: AppBootstrap?) -> WorkTimerStore {
    let service = SupabaseWorkService(projectURL: URL(string: "http://\(host)")!, anonKey: "anon-test-key",
                                      session: URLSession(configuration: .stubbed))
    let suiteName = CheckTestScratch.uniqueSuitePath()
    let defaults = UserDefaults(suiteName: suiteName)!
    defaults.removePersistentDomain(forName: suiteName)
    let store = WorkTimerStore(service: service, environment: ["CHECK_SUPABASE_ANON_KEY": "anon-test-key"], defaults: defaults)
    store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: gkUser)
    store.currentTeamID = teamID
    store.appBootstrap = bootstrap
    return store
}

@MainActor
private func gkCancel(_ store: WorkTimerStore) {
    store.tickerTask?.cancel()
    store.refreshTask?.cancel()
    store.pokePollTask?.cancel()
}

@MainActor
private func gkDrain(_ store: WorkTimerStore) async {
    for _ in 0..<5 {
        await store.syncTask?.value
        if store.pendingItems.isEmpty { break }
    }
}

/// 요청 · 본문 짝(URLProtocolStub 은 호스트별로 같은 순서로 적는다).
private func gkStubExchanges(host: String, since start: Int = 0) -> [(request: URLRequest, json: [String: Any])] {
    zip(URLProtocolStub.requests(forHost: host), URLProtocolStub.bodies(forHost: host)).dropFirst(start).map { pair in
        (pair.0, (try? JSONSerialization.jsonObject(with: Data(pair.1.utf8))) as? [String: Any] ?? [:])
    }
}

private func gkQuery(_ request: URLRequest) -> [URLQueryItem] {
    request.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false)?.queryItems } ?? []
}

@Suite(.serialized)
@MainActor
struct GroupWorkWriteKeyingTests {
    // MARK: - 1. 키 정하기 표

    @Test func keyingResolveTable() {
        #expect(WorkWriteKeying.resolve(personWorkKeys: false, currentTeamID: "t") == .team("t"))
        #expect(WorkWriteKeying.resolve(personWorkKeys: false, currentTeamID: nil) == nil, "legacy 의 팀 없음은 지금처럼 못 쓴다")
        #expect(WorkWriteKeying.resolve(personWorkKeys: true, currentTeamID: "t") == .person, "문이 열리면 팀이 있어도 사람 키")
        #expect(WorkWriteKeying.resolve(personWorkKeys: true, currentTeamID: nil) == .person, "개인은 문이 열렸을 때만 쓴다")
        // 부트가 없으면(옛 서버 · 로그인 직후) 지금 그대로 팀 키.
        #expect(WorkWriteKeying.resolve(gates: .legacy, currentTeamID: "t") == .team("t"))
        // 그룹 모드라도 features.person_work 칸이 없으면 팀 키(칸이 없으면 거짓 — G02 전 서버를 만나도 안 끊긴다).
        let groupWithoutDoor = GroupGates(bootstrap: gkBootstrap(mode: .group, personWork: nil))
        #expect(WorkWriteKeying.resolve(gates: groupWithoutDoor, currentTeamID: "t") == .team("t"))
        let legacyWithDoor = GroupGates(bootstrap: gkBootstrap(mode: .legacy, personWork: true))
        #expect(WorkWriteKeying.resolve(gates: legacyWithDoor, currentTeamID: "t") == .person)
        #expect(WorkWriteKeying.team("t").statusConflictTarget == "team_id,user_id")
        #expect(WorkWriteKeying.person.statusConflictTarget == "user_id")
        #expect(WorkWriteKeying.team("t").deviceConflictTarget == "team_id,user_id,device_id")
        #expect(WorkWriteKeying.person.deviceConflictTarget == "user_id,device_id")
    }

    // MARK: - 2. 요청 바이트 — 두 키를 같은 호출로 나란히 잰다

    /// 한 호출을 팀 키 · 사람 키로 각각 낸 요청들.
    private func both(_ label: String, _ call: (SupabaseWorkService, WorkWriteKeying) async throws -> Void) async throws
        -> (team: [GKRecordingURLProtocol.Exchange], person: [GKRecordingURLProtocol.Exchange]) {
        let teamHost = "keying-\(label)-team"
        let personHost = "keying-\(label)-person"
        try await call(gkService(host: teamHost), .team(gkTeam))
        try await call(gkService(host: personHost), .person)
        return (GKRecordingURLProtocol.exchanges(host: teamHost), GKRecordingURLProtocol.exchanges(host: personHost))
    }

    /// 두 본문의 키 차이가 team_id 하나뿐인가(사람 키 본문이 공용 모델과 칸이 어긋나지 않았는가).
    private func expectOnlyTeamIDDiffers(_ team: GKRecordingURLProtocol.Exchange, _ person: GKRecordingURLProtocol.Exchange,
                                         sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(team.json["team_id"] as? String == gkTeam, "팀 키 본문에 team_id 가 없다: \(team.body)", sourceLocation: sourceLocation)
        #expect(person.json["team_id"] == nil, "사람 키 본문에 team_id 키가 있다: \(person.body)", sourceLocation: sourceLocation)
        #expect(!person.body.contains("team_id"), sourceLocation: sourceLocation)
        #expect(Set(team.json.keys).subtracting(["team_id"]) == Set(person.json.keys),
                "본문 칸이 team_id 말고도 다르다: \(team.body) / \(person.body)", sourceLocation: sourceLocation)
    }

    @Test func startWorkKeyedBytes() async throws {
        let (team, person) = try await both("start") { service, keying in
            _ = try await service.startWork(accessToken: "t", keying: keying, userID: gkUser, sessionID: gkSession, startedAt: gkT0)
        }
        #expect(team.map(\.path) == ["/rest/v1/work_sessions", "/rest/v1/work_statuses"])
        #expect(person.map(\.path) == team.map(\.path))
        #expect(team[0].queryValue("on_conflict") == "id")
        #expect(person[0].queryValue("on_conflict") == "id")
        expectOnlyTeamIDDiffers(team[0], person[0])
        // 상태 행 — 팀 키는 지금 그대로, 사람 키는 user_id 하나.
        #expect(team[1].queryValue("on_conflict") == "team_id,user_id")
        #expect(person[1].queryValue("on_conflict") == "user_id")
        expectOnlyTeamIDDiffers(team[1], person[1])
        #expect(person[1].json["status"] as? String == "working")
        #expect(person[1].json["active_session_id"] as? String == gkSession)
    }

    @Test func stopWorkKeyedBytesIncludingTheZeroRowFallback() async throws {
        // PATCH 가 0행(`[]` — 기본 응답)이라 폴백 POST · 열린 세션 GET · 꼬리 상태 행까지 다 나간다.
        let (team, person) = try await both("stop") { service, keying in
            try await service.stopWork(accessToken: "t", keying: keying, userID: gkUser, startedAt: gkT0,
                                       endedAt: gkT0.addingTimeInterval(3_600), durationSeconds: 3_600, fallbackSessionID: gkSession)
        }
        #expect(team.map(\.method) == ["PATCH", "POST", "GET", "POST"], "\(team.map { "\($0.method) \($0.path)" })")
        #expect(person.map(\.method) == team.map(\.method))
        // 종료 PATCH 필터 — 팀 키는 지금 그대로(id · team_id · user_id · ended_at), 사람 키는 팀 필터만 빠진다.
        #expect(team[0].query.map(\.name) == ["id", "team_id", "user_id", "ended_at"])
        #expect(team[0].queryValue("team_id") == "eq.\(gkTeam)")
        #expect(person[0].query.map(\.name) == ["id", "user_id", "ended_at"])
        #expect(person[0].queryValue("user_id") == "eq.\(gkUser)")
        // 본문 글자 순서는 사전 순서라 실행마다 다르다(12-07 간헐 빨강) — 풀어서 값으로 비교한다.
        #expect(NSDictionary(dictionary: person[0].json) == NSDictionary(dictionary: team[0].json) && !team[0].json.isEmpty,
                "종료 본문은 키와 무관하게 같아야 한다")
        // 닫힌 행 폴백 POST.
        expectOnlyTeamIDDiffers(team[1], person[1])
        #expect(person[1].json["ended_at"] != nil)
        // 꼬리 상태 행(off_work).
        #expect(team[3].queryValue("on_conflict") == "team_id,user_id")
        #expect(person[3].queryValue("on_conflict") == "user_id")
        expectOnlyTeamIDDiffers(team[3], person[3])
        #expect(person[3].json["status"] as? String == "off_work")
    }

    @Test func heartbeatAndDeviceRowsKeyedBytes() async throws {
        let (team, person) = try await both("heartbeat") { service, keying in
            try await service.heartbeat(accessToken: "t", keying: keying, userID: gkUser, sessionID: gkSession, lastInputAt: gkT0)
            try await service.upsertStatusDevice(accessToken: "t", keying: keying, userID: gkUser, deviceID: gkDevice,
                                                 sessionID: gkSession, openedSession: true, lastInputAt: gkT0)
            try await service.reportDeviceInput(accessToken: "t", keying: keying, userID: gkUser, deviceID: gkDevice, lastInputAt: gkT0)
        }
        #expect(team.map(\.path) == ["/rest/v1/work_statuses", "/rest/v1/work_status_devices", "/rest/v1/work_status_devices"])
        #expect(person.map(\.path) == team.map(\.path))
        #expect(team[0].queryValue("on_conflict") == "team_id,user_id")
        #expect(person[0].queryValue("on_conflict") == "user_id")
        #expect(team[1].queryValue("on_conflict") == "team_id,user_id,device_id")
        #expect(person[1].queryValue("on_conflict") == "user_id,device_id")
        #expect(team[2].queryValue("on_conflict") == "team_id,user_id,device_id")
        #expect(person[2].queryValue("on_conflict") == "user_id,device_id")
        for index in 0..<3 { expectOnlyTeamIDDiffers(team[index], person[index]) }
        #expect(person[1].json["opened_session"] as? Bool == true)
        // 비소유 맥 입력 보고는 세션 주장 칸을 싣지 않는다(사람 키에서도).
        #expect(Set(person[2].json.keys) == ["user_id", "device_id", "last_input_at"])
    }

    @Test func insertClosedSessionKeyedBytes() async throws {
        let (team, person) = try await both("closed") { service, keying in
            try await service.insertClosedSession(accessToken: "t", keying: keying, userID: gkUser, sessionID: gkSession,
                                                  startedAt: gkT0, endedAt: gkT0.addingTimeInterval(600))
        }
        #expect(team.count == 1 && person.count == 1)
        #expect(person[0].queryValue("on_conflict") == "id")
        expectOnlyTeamIDDiffers(team[0], person[0])
        #expect(person[0].json["duration_seconds"] as? Int == 600)
    }

    @Test func reopenFilterIsAlwaysIDAndUserAndOnlyTheStatusRowFollowsTheKey() async throws {
        let (team, person) = try await both("reopen") { service, keying in
            _ = try await service.reopenSession(accessToken: "t", keying: keying, userID: gkUser, sessionID: gkSession)
        }
        #expect(team.map(\.method) == ["PATCH", "POST"])
        #expect(person.map(\.method) == ["PATCH", "POST"])
        for patch in [team[0], person[0]] {
            #expect(patch.query.map(\.name) == ["id", "user_id"], "되열기 필터: \(patch.query)")
            #expect(patch.queryValue("id") == "eq.\(gkSession)")
            #expect(patch.queryValue("user_id") == "eq.\(gkUser)")
        }
        #expect(NSDictionary(dictionary: person[0].json) == NSDictionary(dictionary: team[0].json) && !team[0].json.isEmpty)
        #expect(team[1].queryValue("on_conflict") == "team_id,user_id")
        #expect(person[1].queryValue("on_conflict") == "user_id")
        expectOnlyTeamIDDiffers(team[1], person[1])
    }

    // MARK: - 3. 스토어 — 개인은 문이 열렸을 때만 근무 쓰기가 서버에 간다

    @Test func personalUserWritesWorkOnlyWhenThePersonDoorIsOpen() async throws {
        let host = "start-conflict-keying-personal"
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [])
        let store = gkStore(host: host, teamID: nil, bootstrap: gkBootstrap(mode: .group, personWork: true))
        defer { gkCancel(store) }
        #expect(store.workWriteKeying == .person)
        store.start(now: gkT0)
        await gkDrain(store)
        #expect(store.pendingItems.isEmpty, "개인 근무 시작이 큐에 갇혔다: \(store.syncMessage)")
        let rows = URLProtocolStub.startConflictRows(forHost: host)
        #expect(rows.count == 1 && rows.first?.isOpen == true)
        let writes = gkStubExchanges(host: host).filter { $0.request.httpMethod == "POST" }
        let open = try #require(writes.first { $0.request.url?.path == "/rest/v1/work_sessions" })
        #expect(open.json["team_id"] == nil)
        let status = try #require(writes.first { $0.request.url?.path == "/rest/v1/work_statuses" })
        #expect(gkQuery(status.request).first { $0.name == "on_conflict" }?.value == "user_id")
        #expect(status.json["team_id"] == nil)
    }

    @Test func legacyTeamlessStillCannotWriteAndSaysSoAsBefore() async throws {
        let host = "start-conflict-keying-teamless"
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [])
        let store = gkStore(host: host, teamID: nil, bootstrap: nil)
        defer { gkCancel(store) }
        #expect(store.workWriteKeying == nil)
        store.start(now: gkT0)
        await gkDrain(store)
        #expect(!store.pendingItems.isEmpty, "legacy 팀 없음이 서버에 썼다")
        #expect(store.syncMessage == "소속 팀이 없어요 — 팀 코드로 참여해 주세요")
        #expect(URLProtocolStub.startConflictRows(forHost: host).isEmpty)
        #expect(!gkStubExchanges(host: host).contains { $0.request.url?.path == "/rest/v1/work_sessions" })
    }

    @Test func teamUserInLegacyKeepsTodaysBytes() async throws {
        // 대조: 문이 없으면(부트 없음 · legacy) 팀 키 그대로 — team_id 본문 · 옛 on_conflict.
        let host = "start-conflict-keying-team"
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [])
        let store = gkStore(host: host, teamID: gkTeam, bootstrap: nil)
        defer { gkCancel(store) }
        store.start(now: gkT0)
        await gkDrain(store)
        let writes = gkStubExchanges(host: host).filter { $0.request.httpMethod == "POST" }
        let open = try #require(writes.first { $0.request.url?.path == "/rest/v1/work_sessions" })
        #expect(open.json["team_id"] as? String == gkTeam)
        let status = try #require(writes.first { $0.request.url?.path == "/rest/v1/work_statuses" })
        #expect(gkQuery(status.request).first { $0.name == "on_conflict" }?.value == "team_id,user_id")
    }

    // MARK: - 4. 5분 이어지기 — 두 모드

    /// 팀 A 에서 한 시간 일하고 끝낸 뒤 고른 팀이 B 로 바뀐 채 3분 뒤 다시 시작한다. 돌려주는 값 = 처음 세션 id.
    private func stopThenSwitchTeamAndRestart(_ store: WorkTimerStore, host: String) async throws -> String {
        store.start(now: gkT0)
        await gkDrain(store)
        let sessionID = try #require(store.currentSessionID)
        store.stop(now: gkT0.addingTimeInterval(3_600))
        await gkDrain(store)
        store.currentTeamID = gkOtherTeam
        store.start(now: gkT0.addingTimeInterval(3_600 + 180))
        await gkDrain(store)
        return sessionID
    }

    @Test func groupModeResumesEvenWhenTheChosenGroupChanged() async throws {
        let host = "start-conflict-keying-qr-group"
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [])
        let store = gkStore(host: host, teamID: gkTeam, bootstrap: gkBootstrap(mode: .group, personWork: true))
        defer { gkCancel(store) }
        let before = URLProtocolStub.requests(forHost: host).count
        let sessionID = try await stopThenSwitchTeamAndRestart(store, host: host)
        #expect(store.currentSessionID == sessionID, "그룹 모드에서 고른 그룹이 바뀌었다고 이어 가지 않았다")
        #expect(store.startedAt == gkT0)
        let rows = URLProtocolStub.startConflictRows(forHost: host)
        #expect(rows.count == 1 && rows.first?.isOpen == true)
        // 되열기 PATCH 는 id + user_id(팀 필터 없음), 상태 행은 사람 키.
        let exchanges = gkStubExchanges(host: host, since: before)
        let reopen = try #require(exchanges.last { $0.request.httpMethod == "PATCH" && $0.json["ended_at"] is NSNull })
        #expect(gkQuery(reopen.request).map(\.name) == ["id", "user_id"])
        let lastStatus = try #require(exchanges.last { $0.request.url?.path == "/rest/v1/work_statuses" && $0.request.httpMethod == "POST" })
        #expect(gkQuery(lastStatus.request).first { $0.name == "on_conflict" }?.value == "user_id")
        #expect(lastStatus.json["team_id"] == nil)
        #expect(lastStatus.json["active_session_id"] as? String == sessionID)
    }

    @Test func legacyModeStillDoesNotResumeAcrossATeamChange() async throws {
        // 켜는 날 전(legacy)은 지금 규칙 그대로 — 사람 키 문이 열려 있어도 팀이 바뀌면 새 근무.
        for (label, bootstrap) in [("none", nil as AppBootstrap?), ("door", gkBootstrap(mode: .legacy, personWork: true))] {
            let host = "start-conflict-keying-qr-legacy-\(label)"
            URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [])
            let store = gkStore(host: host, teamID: gkTeam, bootstrap: bootstrap)
            defer { gkCancel(store) }
            let sessionID = try await stopThenSwitchTeamAndRestart(store, host: host)
            #expect(store.currentSessionID != sessionID, "legacy(\(label))에서 팀이 바뀌었는데 이어 갔다")
            #expect(store.startedAt == gkT0.addingTimeInterval(3_600 + 180))
            #expect(URLProtocolStub.startConflictRows(forHost: host).first { $0.id == sessionID }?.isOpen == false)
        }
    }

    // MARK: - 5. 30분 자동 재개 — 그 마감 뒤 내 다른 세션이 있으면 되열지 않는다

    private let closedID = "a0000000-0000-0000-0000-000000000001"

    /// 무신호(인터넷 끊김)로 서버가 자동 마감한 내 세션(T−2시간 시작 · T−60초 마감 · 행 사유 abandoned)을 재개 대상으로 세운 스토어.
    /// 행에 사유를 싣는 까닭(0.4.9): 넛지 재개도 되열기 전에 그 행이 정말 저절로 닫힌 그대로인지 본다 — 사유 없는 행은 사람이 끝낸 것이다.
    private func armAutoResume(host: String, extra: [URLProtocolStub.StartConflictRow]) -> WorkTimerStore {
        let now = gkT0
        let closedStart = now.addingTimeInterval(-7_200)
        let closedEnd = now.addingTimeInterval(-60)
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [
            URLProtocolStub.StartConflictRow(
                id: closedID, startedAt: gkISO(closedStart), endedAt: gkISO(closedEnd), durationSeconds: 7_140, autoClosedReason: "abandoned"
            )
        ] + extra)
        let store = gkStore(host: host, teamID: gkTeam, bootstrap: nil)
        store.clock = { now }
        store.lastAutoClosedSessionID = closedID
        store.lastAutoClosedStartedAt = closedStart
        store.lastAutoClosedAt = now
        store.lastAutoClosedEndedAt = closedEnd
        store.lastAutoClosedReason = .abandoned
        store.lastAutoClosedSeconds = 0
        return store
    }

    @Test func autoResumeReopensWhenNothingHappenedInBetween() async throws {
        // 대조: 사이에 아무 세션도 없으면 지금처럼 되연다(검사가 재개 자체를 죽이지 않았다).
        let host = "start-conflict-keying-resume-clean"
        let store = armAutoResume(host: host, extra: [])
        defer { gkCancel(store) }
        await store.performResumeRecentlyClosedSession()
        #expect(URLProtocolStub.startConflictRows(forHost: host).first { $0.id == closedID }?.isOpen == true)
        #expect(store.currentSessionID == closedID)
        #expect(store.syncMessage == "근무 재개됨")
    }

    @Test func autoResumeInLegacySendsTheIntendedNewBytes() async throws {
        // legacy(부트 없음 · 지금 운영)에서도 30분 재개는 사이 세션 GET 하나를 먼저 내고, 되열기 PATCH 는 id+user_id 필터다(팀 필터 없음).
        // 0.3.88 과 다른 바이트지만 의도다(계약 §8 1·5번 · §8 끝 ◇ · 설계 정본 §0 결정 7) — 서버 로그로 바이트를 대조하는 검증의 기준.
        // 0.4.9: 그 사이에 그 행 GET 하나(id + user_id · 팀 필터 없음 — 사람이 폰에서 끝낸 근무를 되살리지 않는 검사)가 더해졌다. 나머지 그대로.
        // 상태 행만 지금 팀 키(on_conflict=team_id,user_id · 본문 team_id).
        let host = "start-conflict-keying-resume-bytes"
        let store = armAutoResume(host: host, extra: [])
        defer { gkCancel(store) }
        let before = URLProtocolStub.requests(forHost: host).count
        await store.performResumeRecentlyClosedSession()
        let sent = gkStubExchanges(host: host, since: before).filter {
            let path = $0.request.url?.path ?? ""
            return path == "/rest/v1/work_sessions" || path == "/rest/v1/work_statuses"
        }
        #expect(sent.map { "\($0.request.httpMethod ?? "") \($0.request.url?.path ?? "")" } == [
            "GET /rest/v1/work_sessions", "GET /rest/v1/work_sessions", "PATCH /rest/v1/work_sessions", "POST /rest/v1/work_statuses"
        ])
        let lookup = try #require(sent.first)
        #expect(gkQuery(lookup.request).first { $0.name == "user_id" }?.value == "eq.\(gkUser)")
        #expect(gkQuery(lookup.request).contains { $0.name == "or" && ($0.value ?? "").hasPrefix("(ended_at.is.null,ended_at.gte.") })
        #expect(!gkQuery(lookup.request).contains { $0.name == "team_id" })
        try #require(sent.count == 4)
        let closeFacts = sent[1]
        #expect(gkQuery(closeFacts.request).map(\.name) == ["select", "id", "user_id", "limit"])
        #expect(gkQuery(closeFacts.request).first { $0.name == "id" }?.value == "eq.\(closedID)")
        #expect(gkQuery(closeFacts.request).first { $0.name == "user_id" }?.value == "eq.\(gkUser)")
        let patch = sent[2]
        #expect(gkQuery(patch.request).map(\.name) == ["id", "user_id"])
        #expect(gkQuery(patch.request).first { $0.name == "id" }?.value == "eq.\(closedID)")
        let status = sent[3]
        #expect(gkQuery(status.request).first { $0.name == "on_conflict" }?.value == "team_id,user_id")
        #expect(status.json["team_id"] as? String == gkTeam)
    }

    @Test func autoResumeDoesNotCoverAClosedSessionInBetween() async throws {
        // 자동 마감 → 폰에서 잠깐 켰다 끔 → 맥 넛지 재개. 되열면 폰 세션 시간을 덮어 폰 · 안드로이드 합계가 그 분을 두 번 센다.
        let host = "start-conflict-keying-resume-between"
        let phone = URLProtocolStub.StartConflictRow(
            id: "a0000000-0000-0000-0000-0000000000b1",
            startedAt: gkISO(gkT0.addingTimeInterval(-50)), endedAt: gkISO(gkT0.addingTimeInterval(-20)), durationSeconds: 30
        )
        let store = armAutoResume(host: host, extra: [phone])
        defer { gkCancel(store) }
        let before = URLProtocolStub.requests(forHost: host).count
        await store.performResumeRecentlyClosedSession()
        #expect(URLProtocolStub.startConflictRows(forHost: host).first { $0.id == closedID }?.isOpen == false, "사이 세션을 덮으며 되열었다")
        #expect(store.startedAt == nil)
        #expect(store.lastAutoClosedSessionID == nil, "재개 대상이 남았다(다음 넛지가 또 되열려 든다)")
        #expect(!gkStubExchanges(host: host, since: before).contains { $0.request.httpMethod == "PATCH" }, "되열기 PATCH 를 냈다")
    }

    @Test func autoResumeLeavesAnotherOpenSessionAlone() async throws {
        // 자동 마감 → 폰에서 근무 시작(열린 채) → 맥 넛지 재개. 폰 근무를 건드리지 않고 로컬은 비근무 그대로.
        let host = "start-conflict-keying-resume-open"
        let phoneID = "a0000000-0000-0000-0000-0000000000c1"
        let phone = URLProtocolStub.StartConflictRow(id: phoneID, startedAt: gkISO(gkT0.addingTimeInterval(-30)), endedAt: nil, durationSeconds: nil)
        let store = armAutoResume(host: host, extra: [phone])
        defer { gkCancel(store) }
        await store.performResumeRecentlyClosedSession()
        let rows = URLProtocolStub.startConflictRows(forHost: host)
        #expect(rows.first { $0.id == phoneID }?.isOpen == true)
        #expect(rows.first { $0.id == closedID }?.isOpen == false)
        #expect(store.startedAt == nil)
        #expect(store.currentSessionID == nil)
        #expect(store.lastAutoClosedSessionID == nil)
        #expect(store.syncMessage != "재개 실패", "열린 근무가 있다는 것은 실패가 아니다")
    }
}
