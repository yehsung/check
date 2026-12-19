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
private let tvMyWorkStatePath = "/rest/v1/rpc/my_work_state"
private let tv500 = #"{"code":"XX000","message":"내부 오류","details":null,"hint":null}"#

/// 개인(board 없음) v2 응답. `openSession` 이 있으면 내가 그 세션으로 `openStartedAt` 부터 근무 중, 없으면 비근무(다른 기기가 끝냈다).
private func tvV2PersonalJSON(now: Date, openSession: String?, openStartedAt: Date = tvT0) -> String {
    let fresh = tvISO(Date())
    let me: String
    if let openSession {
        me = """
        {"status":"working","active_session_id":"\(openSession)","last_seen_at":"\(fresh)",
         "open_session":{"id":"\(openSession)","started_at":"\(tvISO(openStartedAt))","source":"mac"},
         "devices":[{"device_id":"\(tvDevice)","session_id":"\(openSession)","last_seen_at":"\(fresh)","opened_session":true,"last_input_at":null}]}
        """
    } else {
        me = #"{"status":"off_work","active_session_id":null,"last_seen_at":"\#(fresh)","open_session":null,"devices":[]}"#
    }
    return """
    {"v":2,"status":"ok","now":"\(tvISO(now))","heartbeat":null,"me":\(me),"board":null,"teams":null,"away":\(tvAwayJSON())}
    """
}

/// `my_work_state`(계약 §13-6 L) — today · week 는 열린 몫 포함.
private func tvMyWorkStateJSON(now: Date, openSession: String?, openStartedAt: Date = tvT0, today: Int, week: Int) -> String {
    let open = openSession.map { #"{"id":"\#($0)","started_at":"\#(tvISO(openStartedAt))","source":"mac"}"# } ?? "null"
    return """
    {"status":"ok","server_now":"\(tvISO(now))","week_start":"2026-08-17","open_session":\(open),"today_seconds":\(today),
     "week_seconds":\(week),"presence":"\(openSession == nil ? "off_work" : "working")","stale":false}
    """
}

private func tvFallback(today: Int, week: Int) -> WorkTickV2Assembler.OwnRowFallback {
    WorkTickV2Assembler.OwnRowFallback(name: "아잉", todaySeconds: today, weekSeconds: week)
}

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
    // group 모드면 그룹 목록이 이미 확정된 사람으로 세운다(통합 — refreshTeamStatus 가 목록이 없으면 team_mine 부터 읽는다).
    if store.groupGates.isGroupMode, let teamID {
        let json = #"{"status":"ok","mode":"group","teams":[{"team_id":"\#(teamID)","name":"팀","role":"member"}],"requests_out":[]}"#
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        store.groupState.list = try? decoder.decode(GroupList.self, from: Data(json.utf8))
    }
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

    @Test func diagnosticsLineCountsTheV2TickActuallySent() async throws {
        // 0.4.9 S02: 제보 첨부 진단 줄이 옛 게이트(service.workTickGate)를 읽어 그룹 모드에서 늘 '성공 0회'였다(12-07 · 12-16 · 12-17).
        // 실제 v2 틱 한 번 뒤 줄이 v2 게이트의 '성공 1회'를 말해야 한다.
        let host = "tick-v2-diagnostics"
        let clock = TVClock(tvT0.addingTimeInterval(600))
        let (store, service) = tvMakeStore(host: host, teamID: tvTeam, bootstrap: tvBoot(mode: .group, personWork: true), clock: clock)
        defer { tvCancel(store) }
        let mine = tvBeginOwnedWork(store, at: tvT0)
        GKRecordingURLProtocol.script(host: host, method: "POST", path: tvV2Path, body: tvV2JSON(mySession: mine, boardNow: clock.now))
        await tvRunTick(store)
        #expect(store.workTickV2Gate.snapshot.successCount == 1)
        #expect(service.workTickGate.snapshot.successCount == 0, "대조: 옛 게이트는 0회 — 예전 줄이 말하던 그 수")
        let line = store.workTickDiagnosticsLine
        #expect(line.hasPrefix("v2 · work_tick 사용"), "\(line)")
        #expect(line.contains("성공 1회"), "\(line)")
    }

    @Test func personalUserWithTheDoorOpenUsesV2WithoutATeam() async throws {
        let host = "tick-v2-personal"
        let clock = TVClock(tvT0.addingTimeInterval(600))
        let (store, _) = tvMakeStore(host: host, teamID: nil, bootstrap: tvBoot(mode: .group, personWork: true), clock: clock)
        defer { tvCancel(store) }
        store.displayName = "아잉"
        let mine = tvBeginOwnedWork(store, at: tvT0)
        store.accumulatedSeconds = 900
        store.accumulatedDayStart = TeamWeeklyGoal.koreanDayStart(for: clock.now)
        GKRecordingURLProtocol.script(host: host, method: "POST", path: tvV2Path,
                                      body: tvV2JSON(mySession: mine, boardNow: clock.now, withBoard: false))
        // 서버: 오늘 900(이 맥) + 1200(폰) + 열린 600 · 이번 주는 거기에 지난 날 10시간.
        GKRecordingURLProtocol.script(host: host, method: "POST", path: tvMyWorkStatePath,
                                      body: tvMyWorkStateJSON(now: clock.now, openSession: mine, today: 2_700, week: 38_700))
        #expect(store.workTickRoute == .v2(viewTeamID: nil))
        let mark = tvMark(host)
        await tvRunTick(store)
        let sent = tvRequests(host: host, since: mark)
        #expect(sent.map(\.path) == [tvV2Path, tvMyWorkStatePath], "\(sent.map { "\($0.method) \($0.path)" })")
        #expect(sent.first?.json["p_view_team_id"] is NSNull)
        #expect(store.snapshot.isWorking)
        #expect(store.teamMembers.map(\.id) == [tvUser])
        let me = try #require(store.teamMembers.first)
        #expect(me.name == "아잉", "board 가 없는 개인의 내 줄 이름이 비었다(대결 얼굴의 '나' 대체가 꺼진다)")
        #expect(me.weeklyDurationSeconds == 38_100, "이번 주 = 서버 이번 주 − 열린 몫(0 을 박지 않는다)")
        #expect(me.todayDurationSeconds == 2_100)
        #expect(store.accumulatedSeconds == 2_100, "폰에서 한 오늘 근무가 맥 '오늘'에 안 잡혔다")
        #expect(store.teamWeeklyAverageSeconds(now: clock.now) == 0, "팀이 없는데 팀 평균이 생겼다('팀 목표 달성' 축하가 나간다)")
    }

    @Test func personalWeekAndTodaySurviveTheEndOfWorkOnAnotherDevice() async throws {
        // 검토 시나리오: 개인이 한 시간 일하고 폰에서 끝낸다 → 끝낸 뒤 '이번 주' · 헤더 게이지가 0 이 되면 안 되고, 그 한 시간이 오늘에서 사라지면 안 된다.
        let host = "tick-v2-personal-end"
        let clock = TVClock(tvT0.addingTimeInterval(3_600))
        let (store, _) = tvMakeStore(host: host, teamID: nil, bootstrap: tvBoot(mode: .group, personWork: true), clock: clock)
        defer { tvCancel(store) }
        store.displayName = "아잉"
        let mine = tvBeginOwnedWork(store, at: tvT0)
        store.accumulatedSeconds = 900
        store.accumulatedDayStart = TeamWeeklyGoal.koreanDayStart(for: clock.now)
        GKRecordingURLProtocol.script(host: host, method: "POST", path: tvV2Path, body: tvV2PersonalJSON(now: clock.now, openSession: mine))
        GKRecordingURLProtocol.script(host: host, method: "POST", path: tvMyWorkStatePath,
                                      body: tvMyWorkStateJSON(now: clock.now, openSession: mine, today: 900 + 3_600, week: 900 + 3_600 + 36_000))
        await tvRunTick(store)
        #expect(store.snapshot.isWorking)

        // 폰에서 끝냈다(서버가 tvT0+3650 에 닫음). 같은 5분 안이라도 열린 세션이 바뀌었으니 my_work_state 를 다시 읽는다.
        clock.now = tvT0.addingTimeInterval(3_700)
        GKRecordingURLProtocol.script(host: host, method: "POST", path: tvV2Path, body: tvV2PersonalJSON(now: clock.now, openSession: nil))
        GKRecordingURLProtocol.script(host: host, method: "POST", path: tvMyWorkStatePath,
                                      body: tvMyWorkStateJSON(now: clock.now, openSession: nil, today: 900 + 3_650, week: 900 + 3_650 + 36_000))
        let mark = tvMark(host)
        await tvRunTick(store)
        #expect(tvRequests(host: host, since: mark).map(\.path).filter { $0 != tvAwayPath } == [tvV2Path, tvMyWorkStatePath])
        #expect(store.startedAt == nil, "다른 기기에서 끝낸 근무가 맥에서 안 내려갔다")
        #expect(store.accumulatedSeconds == 4_550, "끝난 근무 몫이 오늘에서 사라졌다(이 맥이 아는 오늘만 남음)")
        #expect(store.myLiveWeeklySeconds == 40_550, "끝낸 뒤 이번 주가 0 이 됐다")
        #expect(store.teamMembers.first?.name == "아잉")
    }

    @Test func personalWorkStateIsReadOnlyWhenNeeded() async {
        // 개인 한 사람의 요청: 30초에 v2 한 건, my_work_state 는 처음 · 5분마다 · 근무가 바뀔 때만.
        let host = "tick-v2-personal-throttle"
        let clock = TVClock(tvT0.addingTimeInterval(600))
        let (store, _) = tvMakeStore(host: host, teamID: nil, bootstrap: tvBoot(mode: .group, personWork: true), clock: clock)
        defer { tvCancel(store) }
        let mine = tvBeginOwnedWork(store, at: tvT0)
        GKRecordingURLProtocol.script(host: host, method: "POST", path: tvV2Path, body: tvV2PersonalJSON(now: clock.now, openSession: mine))
        GKRecordingURLProtocol.script(host: host, method: "POST", path: tvMyWorkStatePath,
                                      body: tvMyWorkStateJSON(now: clock.now, openSession: mine, today: 600, week: 600))
        func tick() async -> [String] {
            let mark = tvMark(host)
            await tvRunTick(store)
            return tvRequests(host: host, since: mark).map(\.path).filter { $0 != tvAwayPath }
        }
        #expect(await tick() == [tvV2Path, tvMyWorkStatePath])
        clock.now = clock.now.addingTimeInterval(30)
        #expect(await tick() == [tvV2Path], "같은 근무 · 5분 안인데 my_work_state 를 또 읽었다")
        clock.now = clock.now.addingTimeInterval(240)
        #expect(await tick() == [tvV2Path])
        clock.now = clock.now.addingTimeInterval(40)
        #expect(await tick() == [tvV2Path, tvMyWorkStatePath], "5분이 지났는데 다시 읽지 않았다(맥이 못 본 폰 근무를 못 잡는다)")
    }

    @Test func personalWorkStateFailureNeitherFailsTheTickNorInventsZero() async throws {
        let host = "tick-v2-personal-mws-missing"
        let missing = #"{"code":"PGRST202","message":"Could not find the function public.my_work_state","details":null,"hint":null}"#
        GKRecordingURLProtocol.script(host: host, method: "POST", path: tvMyWorkStatePath, status: 404, body: missing)
        let clock = TVClock(tvT0.addingTimeInterval(600))
        let (store, _) = tvMakeStore(host: host, teamID: nil, bootstrap: tvBoot(mode: .group, personWork: true), clock: clock)
        defer { tvCancel(store) }
        store.displayName = ""
        let mine = tvBeginOwnedWork(store, at: tvT0)
        store.accumulatedSeconds = 900
        store.accumulatedDayStart = TeamWeeklyGoal.koreanDayStart(for: clock.now)
        GKRecordingURLProtocol.script(host: host, method: "POST", path: tvV2Path, body: tvV2PersonalJSON(now: clock.now, openSession: mine))
        await tvRunTick(store)
        let gate = store.workTickV2Gate.snapshot
        #expect(gate.successCount == 1 && gate.consecutiveTransientFailures == 0, "my_work_state 실패를 v2 틱 실패로 셌다")
        let me = try #require(store.teamMembers.first { $0.id == tvUser })
        #expect(me.todayDurationSeconds == 900)
        #expect(me.weeklyDurationSeconds == 900, "모르는 이번 주를 0 으로 박았다(하한은 오늘)")
        #expect(me.name == "나", "별명도 직전 줄도 없을 때는 대결 얼굴과 같은 '나'")
        #expect(store.accumulatedSeconds == 900)
    }

    // MARK: - 3-1. 현황 읽기도 같은 길(refreshTeamStatus — 대기열 비운 끝 · 이름 바꾼 뒤 · 실패 폴백)

    @Test func refreshTeamStatusKeepsThePersonalOwnRowAndTodaysTeamlessWords() async throws {
        // 켜는 날 전(legacy) + 사람 키 문 · 팀 없음. 전에는 틱이 [내 줄] · '동기화됨', refreshTeamStatus 가 [] · '소속 팀이 없어요' 로 번갈았다.
        let host = "tick-v2-personal-refresh"
        let clock = TVClock(tvT0.addingTimeInterval(600))
        let (store, _) = tvMakeStore(host: host, teamID: nil, bootstrap: tvBoot(mode: .legacy, personWork: true), clock: clock)
        defer { tvCancel(store) }
        let mine = tvBeginOwnedWork(store, at: tvT0)
        GKRecordingURLProtocol.script(host: host, method: "POST", path: tvV2Path, body: tvV2PersonalJSON(now: clock.now, openSession: mine))
        GKRecordingURLProtocol.script(host: host, method: "POST", path: tvMyWorkStatePath,
                                      body: tvMyWorkStateJSON(now: clock.now, openSession: mine, today: 600, week: 600))
        await tvRunTick(store)
        #expect(store.syncMessage == WorkTimerStore.teamlessSyncMessage, "legacy 무소속 문구가 바뀌었다: \(store.syncMessage)")
        let afterTick = store.teamMembers

        clock.now = clock.now.addingTimeInterval(5)
        let mark = tvMark(host)
        await store.refreshTeamStatus()
        let sent = tvRequests(host: host, since: mark)
        #expect(sent.map(\.path) == [tvV2Path], "\(sent.map { "\($0.method) \($0.path)" })")
        #expect(sent.first?.json["p_heartbeat"] as? Bool == false, "현황 읽기가 하트비트를 실었다")
        #expect(store.teamMembers == afterTick, "refreshTeamStatus 가 내 줄 모양을 바꿨다")
        #expect(store.teamMembers.first?.openSession?.id == mine)
        #expect(store.syncMessage == WorkTimerStore.teamlessSyncMessage)
        #expect(store.snapshot.isWorking)
    }

    @Test func groupModeRefreshTeamStatusReadsV2WithMyFacts() async throws {
        // 그룹 모드 · 팀 있음: 현황 읽기도 v2 한 건(GET 넷 아님) — 내 줄에 열린 행 · 기기 주장이 있는 틱과 같은 모양.
        let host = "tick-v2-group-refresh"
        let clock = TVClock(tvT0.addingTimeInterval(600))
        let (store, _) = tvMakeStore(host: host, teamID: tvTeam, bootstrap: tvBoot(mode: .group, personWork: true), clock: clock)
        defer { tvCancel(store) }
        let mine = tvBeginOwnedWork(store, at: tvT0)
        GKRecordingURLProtocol.script(host: host, method: "POST", path: tvV2Path, body: tvV2JSON(mySession: mine, boardNow: clock.now))
        let mark = tvMark(host)
        await store.refreshTeamStatus()
        let sent = tvRequests(host: host, since: mark)
        #expect(sent.map(\.path) == [tvV2Path], "\(sent.map { "\($0.method) \($0.path)" })")
        #expect(sent.first?.json["p_heartbeat"] as? Bool == false)
        #expect(sent.first?.json["p_view_team_id"] as? String == tvTeam)
        let me = try #require(store.teamMembers.first { $0.id == tvUser })
        #expect(me.openSession == OpenSessionFact(id: mine, startedAt: tvT0))
        #expect(me.deviceClaims.map(\.deviceID) == [tvDevice])
        #expect(store.teamMembers.contains { $0.id == tvMate })
    }

    @Test func aTransientV2FailureIsNotKnockedTwiceByTheFallbackRefresh() async throws {
        // 팀: 실패한 틱은 지금 길(GET 넷)로 펼친다 — 그 자리의 refreshTeamStatus 가 v2 를 또 내지 않는다.
        let teamHost = "tick-v2-transient-team"
        GKRecordingURLProtocol.script(host: teamHost, method: "POST", path: tvV2Path, status: 500, body: tv500)
        let clock = TVClock(tvT0.addingTimeInterval(600))
        let (teamStore, _) = tvMakeStore(host: teamHost, teamID: tvTeam, bootstrap: tvBoot(mode: .group, personWork: true), clock: clock)
        defer { tvCancel(teamStore) }
        _ = tvBeginOwnedWork(teamStore, at: tvT0)
        var mark = tvMark(teamHost)
        #expect(await tvRunTick(teamStore) == .fallback)
        let teamSent = tvRequests(host: teamHost, since: mark)
        #expect(teamSent.filter { $0.path == tvV2Path }.count == 1, "\(teamSent.map { "\($0.method) \($0.path)" })")
        // group 모드의 펼침 길은 고른 그룹 현황(team_status_board)이다(통합 — legacy 면 지금 GET 넷).
        #expect(teamSent.contains { $0.method == "POST" && $0.path == "/rest/v1/rpc/team_status_board" }, "그룹 현황으로 펼치지 않았다")

        // 개인: 펼칠 지금 길이 없다 — v2 한 번 · 직전 내 줄 그대로.
        let personalHost = "tick-v2-transient-personal"
        let (personalStore, _) = tvMakeStore(host: personalHost, teamID: nil, bootstrap: tvBoot(mode: .group, personWork: true), clock: clock)
        defer { tvCancel(personalStore) }
        let mine = tvBeginOwnedWork(personalStore, at: tvT0)
        GKRecordingURLProtocol.script(host: personalHost, method: "POST", path: tvV2Path, body: tvV2PersonalJSON(now: clock.now, openSession: mine))
        GKRecordingURLProtocol.script(host: personalHost, method: "POST", path: tvMyWorkStatePath,
                                      body: tvMyWorkStateJSON(now: clock.now, openSession: mine, today: 600, week: 600))
        await tvRunTick(personalStore)
        let before = personalStore.teamMembers
        #expect(before.map(\.id) == [tvUser])
        GKRecordingURLProtocol.script(host: personalHost, method: "POST", path: tvV2Path, status: 500, body: tv500)
        clock.now = clock.now.addingTimeInterval(30)
        mark = tvMark(personalHost)
        await tvRunTick(personalStore)
        let personalSent = tvRequests(host: personalHost, since: mark)
        #expect(personalSent.filter { $0.path == tvV2Path }.count == 1, "\(personalSent.map { "\($0.method) \($0.path)" })")
        #expect(personalStore.teamMembers == before, "실패 폴백이 개인의 내 줄을 비웠다")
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
        // group 모드는 옛 work_tick 으로 돌아가지 않는다(통합 — `legacyWorkTickTeamID`: 켜는 날 옛 함수는 실행권을 잃고, 보드가 없다).
        // 그 실행 동안은 개별 요청(사람 키) + 고른 그룹 현황(team_status_board)이다.
        #expect(store.workTickRoute == .none)

        clock.now = clock.now.addingTimeInterval(30)
        mark = tvMark(host)
        await tvRunTick(store)
        let second = tvRequests(host: host, since: mark)
        #expect(!second.contains { $0.path == tvV1Path || $0.path == tvV2Path },
                "v2 가 없는 group 모드가 30초 통합을 다시 냈다: \(second.map { "\($0.method) \($0.path)" })")
        #expect(service.workTickGate.snapshot.successCount == 0)

        // 기준선: 같은 서버 · legacy 모드(켜는 날 전)의 팀 있는 사람은 v2 를 쓰지 않고 지금 work_tick 이다.
        let legacyHost = "tick-v2-missing-team-legacy"
        GKRecordingURLProtocol.script(host: legacyHost, method: "POST", path: tvV1Path, body: tvV1JSON())
        let (legacyStore, legacyService) = tvMakeStore(host: legacyHost, teamID: tvTeam, bootstrap: tvBoot(mode: .legacy, personWork: true), clock: clock)
        defer { tvCancel(legacyStore) }
        _ = tvBeginOwnedWork(legacyStore, at: tvT0)
        #expect(legacyStore.workTickRoute == .v1(teamID: tvTeam))
        mark = tvMark(legacyHost)
        await tvRunTick(legacyStore)
        #expect(tvRequests(host: legacyHost, since: mark).map(\.path) == [tvV1Path])
        #expect(legacyService.workTickGate.snapshot.successCount == 1)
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
        #expect(WorkTickV2Assembler.teamMembers(response, userID: tvUser, ownFallback: tvFallback(today: 5, week: 5), now: tvT0).isEmpty)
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
        let members = WorkTickV2Assembler.teamMembers(response, userID: tvUser, ownFallback: tvFallback(today: 42, week: 700), now: tvT0)
        #expect(members.count == 1)
        #expect(members.first?.status == .offWork)
        #expect(members.first?.todayDurationSeconds == 42)
        #expect(members.first?.weeklyDurationSeconds == 700)
        #expect(members.first?.name == "아잉")
    }

    @Test func hiddenWorkIsNotInvented() {
        let hidden = GroupBoardMember(userId: tvMate, displayName: "가림", work: MemberWork(visible: false, isWorking: nil))
        // 보드 줄 → 명단 변환은 두 길(work_tick_v2 조립 · team_status_board)이 한 함수를 쓴다(GroupLegacyMapping).
        let row = TeamMemberStatus(groupBoardMember: hidden, boardNow: tvT0)
        #expect(row.status == .offWork)
        #expect(row.todayDurationSeconds == 0 && row.weeklyDurationSeconds == 0)
        #expect(row.currentSessionStartedAt == nil)
    }
}

// MARK: - 틱 답 me 의 오늘 · 이번 주(계약 판 1 §13-7 G02b — 칸이 있으면 my_work_state 를 따로 묻지 않는다)

/// 개인 v2 응답 + `me` 세 칸(`my_work_state` 와 같은 셈 — 열린 몫 포함).
private func tvV2PersonalSecondsJSON(now: Date, openSession: String?, today: Int, week: Int) -> String {
    tvV2PersonalJSON(now: now, openSession: openSession).replacingOccurrences(
        of: #""open_session":"#,
        with: #""today_seconds":\#(today),"week_seconds":\#(week),"week_start":"2026-08-17","open_session":"#
    )
}

extension GroupWorkTickV2Tests {
    @Test func personalTickWithMeSecondsSkipsMyWorkStateAndFillsTheSameSlot() async throws {
        let host = "tick-v2-personal-me-seconds"
        let clock = TVClock(tvT0.addingTimeInterval(600))
        let (store, _) = tvMakeStore(host: host, teamID: nil, bootstrap: tvBoot(mode: .group, personWork: true), clock: clock)
        defer { tvCancel(store) }
        store.displayName = "아잉"
        let mine = tvBeginOwnedWork(store, at: tvT0)
        store.accumulatedSeconds = 900
        store.accumulatedDayStart = TeamWeeklyGoal.koreanDayStart(for: clock.now)
        // 서버: 오늘 900(이 맥) + 1200(폰) + 열린 600 · 이번 주는 거기에 지난 날 10시간(personalUserWithTheDoorOpen… 과 같은 숫자).
        GKRecordingURLProtocol.script(host: host, method: "POST", path: tvV2Path,
                                      body: tvV2PersonalSecondsJSON(now: clock.now, openSession: mine, today: 2_700, week: 38_700))
        // 따로 묻는 길이 남아 있으면 이 숫자가 이긴다 — 요청 0 과 함께 '틱 값을 썼다'를 값으로 가른다.
        GKRecordingURLProtocol.script(host: host, method: "POST", path: tvMyWorkStatePath,
                                      body: tvMyWorkStateJSON(now: clock.now, openSession: mine, today: 99_000, week: 99_000))
        let mark = tvMark(host)
        await tvRunTick(store)
        #expect(tvRequests(host: host, since: mark).map(\.path).filter { $0 != tvAwayPath } == [tvV2Path],
                "틱 답에 오늘 · 이번 주가 있는데 my_work_state 를 또 물었다")
        let me = try #require(store.teamMembers.first { $0.id == tvUser })
        #expect(me.weeklyDurationSeconds == 38_100, "이번 주 = 틱 이번 주 − 열린 몫")
        #expect(me.todayDurationSeconds == 2_100)
        #expect(store.accumulatedSeconds == 2_100, "폰에서 한 오늘 근무가 맥 '오늘'에 안 잡혔다")
        #expect(store.groupState.myWorkState?.weekSeconds == 38_700, "개인 헤더 '이번 주' 가 읽는 칸에 틱 값이 안 들어갔다")
        #expect(store.groupState.myWorkState?.todaySeconds == 2_700)
        #expect(store.groupState.myWorkState?.isWorking == true)
        #expect(store.groupState.myWorkStateFetchedAt == clock.now)

        // 폰에서 끝냈다 — 근무가 바뀌어도 틱이 새 숫자를 싣고 왔으면 따로 묻지 않는다.
        clock.now = tvT0.addingTimeInterval(3_700)
        GKRecordingURLProtocol.script(host: host, method: "POST", path: tvV2Path,
                                      body: tvV2PersonalSecondsJSON(now: clock.now, openSession: nil, today: 900 + 3_650, week: 900 + 3_650 + 36_000))
        let mark2 = tvMark(host)
        await tvRunTick(store)
        #expect(tvRequests(host: host, since: mark2).map(\.path).filter { $0 != tvAwayPath } == [tvV2Path])
        #expect(store.startedAt == nil, "다른 기기에서 끝낸 근무가 맥에서 안 내려갔다")
        #expect(store.accumulatedSeconds == 4_550, "끝난 근무 몫이 오늘에서 사라졌다")
        #expect(store.myLiveWeeklySeconds == 40_550, "끝낸 뒤 이번 주가 틱 숫자를 안 따랐다")
        #expect(store.groupState.myWorkState?.isWorking == false)
    }

    @Test func groupTickWithMeSecondsAlsoFillsTheSlotWithoutAskingMyWorkState() async throws {
        let host = "tick-v2-group-me-seconds"
        let clock = TVClock(tvT0.addingTimeInterval(600))
        let (store, _) = tvMakeStore(host: host, teamID: tvTeam, bootstrap: tvBoot(mode: .group, personWork: true), clock: clock)
        defer { tvCancel(store) }
        let mine = tvBeginOwnedWork(store, at: tvT0)
        let body = tvV2JSON(mySession: mine, boardNow: clock.now).replacingOccurrences(
            of: #""open_session":"#, with: #""today_seconds":720,"week_seconds":3600,"week_start":"2026-08-10","open_session":"#)
        GKRecordingURLProtocol.script(host: host, method: "POST", path: tvV2Path, body: body)
        let mark = tvMark(host)
        await tvRunTick(store)
        #expect(tvRequests(host: host, since: mark).map(\.path) == [tvV2Path])
        #expect(store.groupState.myWorkState?.weekSeconds == 3_600 && store.groupState.myWorkState?.todaySeconds == 720)
        let me = try #require(store.teamMembers.first { $0.id == tvUser })
        #expect(me.todayDurationSeconds == 120, "board 의 내 줄이 있으면 화면 값은 지금처럼 board 에서")
    }
}
