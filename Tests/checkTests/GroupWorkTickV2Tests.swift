import Foundation
import Testing
@testable import check
@testable import CheckCore

// 그룹 개편 — 30초 통합 work_tick_v2(계약 판 1 §3-3 · §13-6 A, 설계 checkcore-group-layer.md §3-8 · §4-6).
//
// 재는 것:
//   · 요청 — 아홉 키를 늘 싣는다(nil = null) · p_team_id 없음 · p_view_team_id = 고른 팀.
//   · 길 고르기 — 사람 키 문이 닫혔으면 지금 work_tick 그대로 · 켜는 날 전(legacy) 팀 있는 사람도 지금 work_tick ·
//     그룹 모드나 개인이면 v2 한 건.
//   · v2 가 없는 서버(404) — 그 틱은 지금처럼 개별 요청으로 펼치고, 이 실행 동안 v2 를 끄고 **지금 길**(옛 work_tick)로.
//   · 426 — 걸쇠만 선다. 게이트 실패로 세지 않고 옛 길로 펼치지도 않는다(두 길 모두).
//   · 응답 조립 — board 의 남 줄(열린 몫을 뺀 닫힌 몫) · me 의 내 줄(열린 행 · 기기 주장) · board 없으면 로컬 오늘 몫 유지.
//   · away 조각이 없는 v2 응답이면 away_sync 를 따로 부른다(정책이 조용히 비지 않게).

private let tvUser = "00000000-0000-0000-0000-000000000002"
private let tvMate = "00000000-0000-0000-0000-000000000003"
private let tvTeam = URLProtocolStub.stubTeamID
private let tvDevice = "MAC-V2-DEVICE"
private let tvT0 = Date(timeIntervalSince1970: 1_787_000_000)

private let tvV1Path = "/rest/v1/rpc/work_tick"
private let tvV2Path = "/rest/v1/rpc/work_tick_v2"
private let tvAwayPath = "/rest/v1/rpc/away_sync"
/// 틱과 무관한 독립 루프(start() 가 깨우는 콕 폴링 등) — 세지 않는다.
private let tvIndependent: Set<String> = ["/rest/v1/rpc/take_pokes", "/rest/v1/rpc/gomoku_inbox"]

private func tvISO(_ date: Date) -> String { ISO8601DateFormatter().string(from: date) }

private func tvBoot(mode: ServerMode, personWork: Bool?) -> AppBootstrap {
    AppBootstrap(status: .ok, contract: 1, mode: mode, gate: .off, features: .init(personWork: personWork))
}

private func tvAwayJSON() -> String {
    """
    {"status":"ok","server_now":"\(tvISO(tvT0))","close_threshold_seconds":600,"backstop_seconds":1800,"freeze_seconds":120,
     "restore_window_seconds":21600,"daily_restore_limit":3,"restorable_reasons":["away","sleep"],
     "restores_used_today":0,"restores_left_today":3,"open_session":null,"restorable":null}
    """
}

private func tvV1JSON() -> String {
    """
    {"v":1,"server_now":"\(tvISO(tvT0))","team_id":"\(tvTeam)","heartbeat":null,"statuses":[],"sessions_active":[],
     "sessions_weekly":[],"sessions_since":"\(tvISO(TeamWeeklyGoal.koreanWeekStart(for: tvT0)))","devices":[],
     "away":\(tvAwayJSON()),"meta":null}
    """
}

/// v2 성공 응답. 나는 `mySession` 으로 tvT0 부터 근무 중, 팀원은 boardNow−600초부터 근무 중(오늘 1600초 · 이번 주 5000초 — 열린 몫 포함).
private func tvV2JSON(mySession: String, boardNow: Date, withBoard: Bool = true, withAway: Bool = true) -> String {
    let fresh = tvISO(Date())
    let board = withBoard ? """
    {"status":"ok","team":{"team_id":"\(tvTeam)","name":"팀"},"week_start":"2026-08-10","now":"\(tvISO(boardNow))",
     "members":[
       {"user_id":"\(tvUser)","display_name":"나","avatar_url":null,"character":null,"status_message":null,"role":"member",
        "center":null,"focus_mode":false,"badge":null,
        "work":{"visible":true,"is_working":true,"working_since":"\(tvISO(tvT0))","today_seconds":\(Int(boardNow.timeIntervalSince(tvT0)) + 120),
                "week_seconds":\(Int(boardNow.timeIntervalSince(tvT0)) + 3_000),"stale":false}},
       {"user_id":"\(tvMate)","display_name":"영식","avatar_url":null,"character":null,"status_message":null,"role":"member",
        "center":null,"focus_mode":false,"badge":null,
        "work":{"visible":true,"is_working":true,"working_since":"\(tvISO(boardNow.addingTimeInterval(-600)))","today_seconds":1600,
                "week_seconds":5000,"stale":false}}
     ]}
    """ : "null"
    return """
    {"v":2,"status":"ok","now":"\(tvISO(boardNow))",
     "heartbeat":{"mode":"owner","status":"working","active_session_id":"\(mySession)","last_seen_at":"\(fresh)","device":true},
     "me":{"status":"working","active_session_id":"\(mySession)","last_seen_at":"\(fresh)",
           "open_session":{"id":"\(mySession)","started_at":"\(tvISO(tvT0))","source":"mac"},
           "devices":[{"device_id":"\(tvDevice)","session_id":"\(mySession)","last_seen_at":"\(fresh)","opened_session":true,"last_input_at":null}]},
     "board":\(board),"teams":null\(withAway ? ",\"away\":\(tvAwayJSON())" : "")}
    """
}

private let tv426 = #"{"code":"AING_UPDATE_REQUIRED","message":"메뉴에서 새 버전으로 업데이트해 주세요","details":null,"hint":null}"#
private let tv404 = #"{"code":"PGRST202","message":"Could not find the function public.work_tick_v2 in the schema cache","details":null,"hint":null}"#

// MARK: - 스토어

private final class TVClock: @unchecked Sendable {
    var now: Date
    init(_ now: Date) { self.now = now }
}

private func tvDefaults(_ name: String) -> UserDefaults {
    let path = CheckTestScratch.suitePath(named: name)
    let defaults = UserDefaults(suiteName: path)!
    defaults.removePersistentDomain(forName: path)
    return defaults
}

@MainActor
private func tvMakeStore(host: String, teamID: String?, bootstrap: AppBootstrap?, clock: TVClock) -> (WorkTimerStore, SupabaseWorkService) {
    let suiteName = "check-worktick-v2-\(host)"
    let service = SupabaseWorkService(projectURL: URL(string: "http://\(host)")!, anonKey: "anon-test-key",
                                      session: GKRecordingURLProtocol.session())
    let tmp = FileManager.default.temporaryDirectory
    let tokenUsage = TokenUsageStore(
        defaults: tvDefaults(suiteName + ".token"),
        homeDirectory: tmp.appendingPathComponent("check-worktick-v2-home-\(host)", isDirectory: true),
        cacheURL: tmp.appendingPathComponent("check-worktick-v2-cache-\(host).json", isDirectory: false)
    )
    let store = WorkTimerStore(service: service, environment: ["CHECK_SUPABASE_ANON_KEY": "anon-test-key"],
                               defaults: tvDefaults(suiteName), workspaceNotifications: nil, tokenUsage: tokenUsage)
    store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: tvUser)
    store.currentTeamID = teamID
    store.membershipConfirmed = true
    store.appBootstrap = bootstrap
    store.deviceID = tvDevice
    store.clock = { clock.now }
    service.workTickGate.jitter = { 1.0 }
    store.workTickV2Gate.jitter = { 1.0 }
    return (store, service)
}

@MainActor
private func tvCancel(_ store: WorkTimerStore) {
    store.tickerTask?.cancel()
    store.refreshTask?.cancel()
    store.syncTask?.cancel()
    store.pokePollTask?.cancel()
}

/// 근무 시작(소유 맥 · 서버 확인 도장까지 — WorkTickOverloadTests.ovBeginOwnedWork 와 같은 규약). 돌려주는 값 = 정규화한 세션 id.
@MainActor
private func tvBeginOwnedWork(_ store: WorkTimerStore, at: Date) -> String {
    store.start(now: at)
    store.pendingItems = []
    store.syncTask?.cancel()
    store.pokePollTask?.cancel()
    let id = WorkTimerStore.canonicalSessionID(store.currentSessionID) ?? ""
    store.confirmedServerSessionID = id
    return id
}

@MainActor
@discardableResult
private func tvRunTick(_ store: WorkTimerStore) async -> WorkTimerStore.WorkTickAwayHandoff {
    let tick = await store.workTickIfPossible()
    store.reconcileRealtimeWithWorkState()
    await store.finishWorkTick(tick)
    return tick
}

/// mark 이후의 요청(독립 루프 제외) — "METHOD path".
private func tvRequests(host: String, since mark: Int) -> [GKRecordingURLProtocol.Exchange] {
    GKRecordingURLProtocol.exchanges(host: host).dropFirst(mark).filter { !tvIndependent.contains($0.path) }
}

private func tvMark(_ host: String) -> Int { GKRecordingURLProtocol.exchanges(host: host).count }

@MainActor
@Suite(.serialized)
struct GroupWorkTickV2Tests {
    // MARK: - 1. 요청

    @Test func v2RequestCarriesNineKeysWithNullsAndNoTeamKey() async throws {
        let service = SupabaseWorkService(projectURL: URL(string: "http://tick-v2-encode")!, anonKey: "anon-test-key",
                                          session: GKRecordingURLProtocol.session())
        let request = await service.makeWorkTickV2Request(
            heartbeat: false, sessionID: nil, deviceID: nil, openedSession: false, lastInputAt: nil,
            viewTeamID: nil, includeMeta: false, now: tvT0
        )
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        let json = try #require(try JSONSerialization.jsonObject(with: encoder.encode(request)) as? [String: Any])
        #expect(Set(json.keys) == ["p_heartbeat", "p_session_id", "p_device_id", "p_opened_session", "p_seen_at",
                                   "p_last_input_at", "p_since", "p_view_team_id", "p_include_meta"])
        #expect(json["p_session_id"] is NSNull)
        #expect(json["p_view_team_id"] is NSNull)
        #expect(json["p_team_id"] == nil)
    }

    // MARK: - 2. 길 고르기 — 문이 닫혔거나 legacy 의 팀 있는 사람은 지금 work_tick

    @Test func doorClosedKeepsTodaysWorkTick() async {
        let host = "tick-v2-door-closed"
        GKRecordingURLProtocol.script(host: host, method: "POST", path: tvV1Path, body: tvV1JSON())
        let clock = TVClock(tvT0.addingTimeInterval(600))
        let (store, _) = tvMakeStore(host: host, teamID: tvTeam, bootstrap: nil, clock: clock)
        defer { tvCancel(store) }
        _ = tvBeginOwnedWork(store, at: tvT0)
        #expect(store.workTickRoute == .v1(teamID: tvTeam))
        let mark = tvMark(host)
        await tvRunTick(store)
        let sent = tvRequests(host: host, since: mark)
        #expect(sent.map(\.path) == [tvV1Path], "\(sent.map { "\($0.method) \($0.path)" })")
        #expect(sent.first?.json["p_team_id"] as? String == tvTeam)
    }

    @Test func legacyTeamUserKeepsTodaysWorkTickEvenWithThePersonDoorOpen() async {
        // 켜는 날 전 v2 의 board 는 not_enabled 라 팀 현황을 받으려면 GET 넷이 더 든다 — 지금 한 건 길을 지킨다.
        let host = "tick-v2-legacy-door"
        GKRecordingURLProtocol.script(host: host, method: "POST", path: tvV1Path, body: tvV1JSON())
        let clock = TVClock(tvT0.addingTimeInterval(600))
        let (store, _) = tvMakeStore(host: host, teamID: tvTeam, bootstrap: tvBoot(mode: .legacy, personWork: true), clock: clock)
        defer { tvCancel(store) }
        _ = tvBeginOwnedWork(store, at: tvT0)
        #expect(store.workTickRoute == .v1(teamID: tvTeam))
        let mark = tvMark(host)
        await tvRunTick(store)
        #expect(tvRequests(host: host, since: mark).map(\.path) == [tvV1Path])
    }

    // MARK: - 3. 그룹 모드 · 개인 — v2 한 건

    @Test func groupModeSendsOneV2TickAndAssemblesTheBoardAndMe() async throws {
        let host = "tick-v2-group"
        let clock = TVClock(tvT0.addingTimeInterval(600))
        let (store, service) = tvMakeStore(host: host, teamID: tvTeam, bootstrap: tvBoot(mode: .group, personWork: true), clock: clock)
        defer { tvCancel(store) }
        let mine = tvBeginOwnedWork(store, at: tvT0)
        GKRecordingURLProtocol.script(host: host, method: "POST", path: tvV2Path, body: tvV2JSON(mySession: mine, boardNow: clock.now))
        #expect(store.workTickRoute == .v2(viewTeamID: tvTeam))
        let mark = tvMark(host)
        let handoff = await tvRunTick(store)

        let sent = tvRequests(host: host, since: mark)
        #expect(sent.map(\.path) == [tvV2Path], "v2 틱은 한 건이어야 한다: \(sent.map { "\($0.method) \($0.path)" })")
        let body = try #require(sent.first?.json)
        #expect(body["p_team_id"] == nil)
        #expect(body["p_view_team_id"] as? String == tvTeam)
        #expect(body["p_heartbeat"] as? Bool == true)
        #expect(body["p_session_id"] as? String == mine)
        #expect(body["p_device_id"] as? String == tvDevice)
        #expect(body["p_opened_session"] as? Bool == true)
        #expect(body["p_include_meta"] as? Bool == false)
        if case .fromTick = handoff {} else { Issue.record("away 조각을 받아 놓고 따로 부르는 길로 갔다: \(handoff)") }

        #expect(store.lastHeartbeatSucceededAt == clock.now, "v2 하트비트 성공이 성공 시각을 찍는다")
        #expect(store.awayPolicy?.closeThresholdSeconds == 600)
        #expect(store.snapshot.isWorking, "내 근무가 흡수로 꺼졌다")
        #expect(store.currentSessionID.flatMap(WorkTimerStore.canonicalSessionID) == mine)
        let me = try #require(store.teamMembers.first { $0.id == tvUser })
        #expect(me.openSession == OpenSessionFact(id: mine, startedAt: tvT0))
        #expect(me.deviceClaims.map(\.deviceID) == [tvDevice])
        #expect(me.deviceClaims.first?.openedSession == true)
        #expect(me.todayDurationSeconds == 120, "내 오늘 닫힌 몫 = 서버 오늘 − 열린 몫")
        let mate = try #require(store.teamMembers.first { $0.id == tvMate })
        #expect(mate.status == .working)
        #expect(mate.name == "영식")
        #expect(mate.todayDurationSeconds == 1_000, "남의 오늘은 열린 몫을 뺀 닫힌 몫이어야 한다(라이브 계산과 두 번 세지 않게)")
        #expect(mate.weeklyDurationSeconds == 4_400)
        #expect(mate.liveTodayDurationSeconds(now: clock.now) == 1_600)
        #expect(service.workTickGate.snapshot.successCount == 0, "옛 게이트를 건드렸다")
        #expect(store.workTickV2Gate.snapshot.successCount == 1)
    }

    @Test func personalUserWithTheDoorOpenUsesV2WithoutATeam() async throws {
        let host = "tick-v2-personal"
        let clock = TVClock(tvT0.addingTimeInterval(600))
        let (store, _) = tvMakeStore(host: host, teamID: nil, bootstrap: tvBoot(mode: .group, personWork: true), clock: clock)
        defer { tvCancel(store) }
        let mine = tvBeginOwnedWork(store, at: tvT0)
        store.accumulatedSeconds = 900
        store.accumulatedDayStart = TeamWeeklyGoal.koreanDayStart(for: clock.now)
        GKRecordingURLProtocol.script(host: host, method: "POST", path: tvV2Path,
                                      body: tvV2JSON(mySession: mine, boardNow: clock.now, withBoard: false))
        #expect(store.workTickRoute == .v2(viewTeamID: nil))
        let mark = tvMark(host)
        await tvRunTick(store)
        let sent = tvRequests(host: host, since: mark)
        #expect(sent.map(\.path) == [tvV2Path])
        #expect(sent.first?.json["p_view_team_id"] is NSNull)
        #expect(store.snapshot.isWorking)
        #expect(store.teamMembers.map(\.id) == [tvUser])
        #expect(store.accumulatedSeconds == 900, "board 가 없는 개인의 오늘 누적을 흡수가 0 으로 밀었다")
    }

    // MARK: - 4. v2 가 없는 서버 → 지금 길

    @Test func missingV2FallsBackOnceThenUsesTodaysWorkTickForTheRun() async {
        let host = "tick-v2-missing-team"
        GKRecordingURLProtocol.script(host: host, method: "POST", path: tvV2Path, status: 404, body: tv404)
        GKRecordingURLProtocol.script(host: host, method: "POST", path: tvV1Path, body: tvV1JSON())
        let clock = TVClock(tvT0.addingTimeInterval(600))
        let (store, service) = tvMakeStore(host: host, teamID: tvTeam, bootstrap: tvBoot(mode: .group, personWork: true), clock: clock)
        defer { tvCancel(store) }
        _ = tvBeginOwnedWork(store, at: tvT0)

        var mark = tvMark(host)
        let first = await tvRunTick(store)
        #expect(first == .fallback)
        let firstSent = tvRequests(host: host, since: mark)
        #expect(firstSent.first?.path == tvV2Path)
        #expect(!firstSent.contains { $0.path == tvV1Path })
        // 그 틱은 개별 요청으로 펼쳤다 — 하트비트는 사람 키다(문이 열린 서버).
        let heartbeat = firstSent.first { $0.path == "/rest/v1/work_statuses" && $0.method == "POST" }
        #expect(heartbeat?.queryValue("on_conflict") == "user_id")
        #expect(store.workTickV2Gate.snapshot.disabledReason == "404 함수 없음 PGRST202")
        #expect(store.workTickRoute == .v1(teamID: tvTeam))

        clock.now = clock.now.addingTimeInterval(30)
        mark = tvMark(host)
        await tvRunTick(store)
        let second = tvRequests(host: host, since: mark)
        #expect(second.map(\.path) == [tvV1Path], "v2 가 없으면 지금 work_tick 이어야 한다: \(second.map { "\($0.method) \($0.path)" })")
        #expect(service.workTickGate.snapshot.successCount == 1)
    }

    @Test func missingV2ForAPersonalUserKeepsWritingWithPersonKeys() async {
        let host = "tick-v2-missing-personal"
        GKRecordingURLProtocol.script(host: host, method: "POST", path: tvV2Path, status: 404, body: tv404)
        let clock = TVClock(tvT0.addingTimeInterval(600))
        let (store, _) = tvMakeStore(host: host, teamID: nil, bootstrap: tvBoot(mode: .group, personWork: true), clock: clock)
        defer { tvCancel(store) }
        _ = tvBeginOwnedWork(store, at: tvT0)
        await tvRunTick(store)
        #expect(store.workTickRoute == .none)
        clock.now = clock.now.addingTimeInterval(30)
        let mark = tvMark(host)
        await tvRunTick(store)
        let sent = tvRequests(host: host, since: mark)
        #expect(!sent.contains { $0.path == tvV2Path || $0.path == tvV1Path })
        let heartbeat = sent.first { $0.path == "/rest/v1/work_statuses" && $0.method == "POST" }
        #expect(heartbeat?.queryValue("on_conflict") == "user_id", "개인 하트비트가 끊겼다: \(sent.map { "\($0.method) \($0.path)" })")
        #expect(heartbeat?.json["team_id"] == nil)
    }

    // MARK: - 5. 426 — 걸쇠만, 게이트에 세지 않고 펼치지 않는다

    @Test func updateRequiredOnV2OnlyTripsTheLatch() async {
        let host = "tick-v2-426"
        GKRecordingURLProtocol.script(host: host, method: "POST", path: tvV2Path, status: 426, body: tv426)
        let clock = TVClock(tvT0.addingTimeInterval(600))
        let (store, service) = tvMakeStore(host: host, teamID: tvTeam, bootstrap: tvBoot(mode: .group, personWork: true), clock: clock)
        defer { tvCancel(store) }
        _ = tvBeginOwnedWork(store, at: tvT0)
        let mark = tvMark(host)
        let handoff = await tvRunTick(store)
        #expect(handoff == .skipped)
        #expect(tvRequests(host: host, since: mark).map(\.path) == [tvV2Path], "426 뒤 옛 길로 펼쳤다")
        #expect(service.updateRequiredLatch.snapshot?.message == "메뉴에서 새 버전으로 업데이트해 주세요")
        let gate = store.workTickV2Gate.snapshot
        #expect(gate.consecutiveTransientFailures == 0)
        #expect(gate.fallbackCount == 0)
        #expect(gate.disabledReason == nil)
        #expect(gate.consecutiveOverloadFailures == 0)
    }

    @Test func updateRequiredOnTodaysWorkTickOnlyTripsTheLatch() async {
        let host = "tick-v1-426"
        GKRecordingURLProtocol.script(host: host, method: "POST", path: tvV1Path, status: 426, body: tv426)
        let clock = TVClock(tvT0.addingTimeInterval(600))
        let (store, service) = tvMakeStore(host: host, teamID: tvTeam, bootstrap: nil, clock: clock)
        defer { tvCancel(store) }
        _ = tvBeginOwnedWork(store, at: tvT0)
        let mark = tvMark(host)
        for _ in 0..<3 {
            #expect(await tvRunTick(store) == .skipped)
            clock.now = clock.now.addingTimeInterval(30)
        }
        #expect(tvRequests(host: host, since: mark).map(\.path) == [tvV1Path, tvV1Path, tvV1Path])
        #expect(service.updateRequiredLatch.snapshot != nil)
        let gate = service.workTickGate.snapshot
        #expect(gate.consecutiveTransientFailures == 0, "426 을 일시 실패로 셌다(3회면 15분 정지)")
        #expect(gate.suspendedUntil == nil)
        #expect(gate.fallbackCount == 0)
    }

    // MARK: - 6. away 조각이 없으면 away_sync 를 따로

    @Test func v2WithoutAwayPieceAsksAwaySyncSeparately() async {
        let host = "tick-v2-no-away"
        GKRecordingURLProtocol.script(host: host, method: "POST", path: tvAwayPath, body: tvAwayJSON())
        let clock = TVClock(tvT0.addingTimeInterval(600))
        let (store, _) = tvMakeStore(host: host, teamID: tvTeam, bootstrap: tvBoot(mode: .group, personWork: true), clock: clock)
        defer { tvCancel(store) }
        let mine = tvBeginOwnedWork(store, at: tvT0)
        GKRecordingURLProtocol.script(host: host, method: "POST", path: tvV2Path,
                                      body: tvV2JSON(mySession: mine, boardNow: clock.now, withAway: false))
        let mark = tvMark(host)
        await tvRunTick(store)
        #expect(tvRequests(host: host, since: mark).map(\.path) == [tvV2Path, tvAwayPath])
        #expect(store.awayPolicy?.closeThresholdSeconds == 600, "away 정책이 비었다(자리 비움 마감이 멈춘다)")
    }

    // MARK: - 7. 조립(순수)

    @Test func assemblerIgnoresABoardThatIsNotOKAndDropsMyRowWithoutMe() throws {
        let data = Data("""
        {"v":2,"status":"ok","now":"\(tvISO(tvT0))","board":{"status":"not_enabled"},"me":null,"away":null}
        """.utf8)
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let response = try decoder.decode(WorkTickV2Response.self, from: data)
        #expect(WorkTickV2Assembler.teamMembers(response, userID: tvUser, ownFallback: (today: 5, week: 0), now: tvT0).isEmpty)
    }

    @Test func assemblerSurvivesABoardOfAnUnexpectedShape() throws {
        // board 한 조각이 어긋나도 응답 전체가 죽지 않는다(그 조각만 nil — v2 를 이 실행 동안 끄지 않게).
        let data = Data("""
        {"v":2,"status":"ok","now":"\(tvISO(tvT0))","board":{"members":[{"display_name":"user_id 없음"}]},
         "me":{"status":"off_work","active_session_id":null,"open_session":null,"devices":[]}}
        """.utf8)
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let response = try decoder.decode(WorkTickV2Response.self, from: data)
        #expect(response.board == nil)
        let members = WorkTickV2Assembler.teamMembers(response, userID: tvUser, ownFallback: (today: 42, week: 0), now: tvT0)
        #expect(members.count == 1)
        #expect(members.first?.status == .offWork)
        #expect(members.first?.todayDurationSeconds == 42)
    }

    @Test func hiddenWorkIsNotInvented() {
        let hidden = GroupBoardMember(userId: tvMate, displayName: "가림", work: MemberWork(visible: false, isWorking: nil))
        let row = WorkTickV2Assembler.member(from: hidden, boardNow: tvT0)
        #expect(row.status == .offWork)
        #expect(row.todayDurationSeconds == 0 && row.weeklyDurationSeconds == 0)
        #expect(row.currentSessionStartedAt == nil)
    }
}
