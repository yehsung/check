import Foundation
import Testing
@testable import check
@testable import CheckCore

// 0.3.89 — **근무 종료 5분 안에 다시 시작하면 그 근무를 이어 간다**(대표 11-25, 총괄 전달 · 서버 확인:
// "그리고 근무 종료하고 5분 이내에 근무 다시 시작하면 해당 근무 이어지게끔 해줘.").
//
// 재는 것(전부 상태 있는 스텁 `start-conflict…` 의 work_sessions 표로 — 서버가 실제로 무엇을 갖게 되는지):
//   · 5분 안 다시 시작 → 새 행 없이 **그 행이 다시 열린다**(같은 id · 원래 시작 시각). 큐 순서는 종료 → 다시 열기.
//   · 5분 넘음 · 자정 넘김 · 다른 계정 · 흡수 세션 · 자동 마감 → 이어 가지 않는다(새 행).
//   · 앱을 껐다 켜도(같은 defaults · 종료 시퀀스의 종료) 5분 안이면 이어 간다.
//   · 서버가 못 되열면: 0행 · 사이에 낀 내 다른 세션 → 누른 시각으로 새 근무 / 다른 열린 세션 → 로컬만 내림.
//   · 오늘 누적이 이중으로 잡히지 않는다(이어 간 구간을 누적과 진행분에 두 번 세지 않는다).

private let userID = "00000000-0000-0000-0000-000000000002"
/// KST 2026-08-16 11:13:20 — 자정에서 멀다(클리핑 개입 없음). 벽시계를 읽지 않는다.
private let t0 = Date(timeIntervalSince1970: 1_787_000_000)

@MainActor
private func makeStore(host: String, defaults: UserDefaults? = nil, user: String = userID) -> WorkTimerStore {
    let service = SupabaseWorkService(
        projectURL: URL(string: "http://\(host)")!,
        anonKey: "anon-test-key",
        session: URLSession(configuration: .stubbed)
    )
    let resolvedDefaults: UserDefaults
    if let defaults {
        resolvedDefaults = defaults
    } else {
        let suiteName = CheckTestScratch.uniqueSuitePath()
        resolvedDefaults = UserDefaults(suiteName: suiteName)!
        resolvedDefaults.removePersistentDomain(forName: suiteName)
    }
    let store = WorkTimerStore(
        service: service,
        environment: ["CHECK_SUPABASE_ANON_KEY": "anon-test-key"],
        defaults: resolvedDefaults
    )
    store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: user)
    store.currentTeamID = URLProtocolStub.stubTeamID
    return store
}

@MainActor
private func freshDefaults() -> UserDefaults {
    let suiteName = CheckTestScratch.uniqueSuitePath()
    let defaults = UserDefaults(suiteName: suiteName)!
    defaults.removePersistentDomain(forName: suiteName)
    return defaults
}

@MainActor
private func cancelTasks(_ store: WorkTimerStore) {
    store.tickerTask?.cancel()
    store.refreshTask?.cancel()
    store.pokePollTask?.cancel()
}

/// 큐를 끝까지 비운다(체인으로 이어진 sync 작업까지).
@MainActor
private func drain(_ store: WorkTimerStore) async {
    for _ in 0..<5 {
        await store.syncTask?.value
        if store.pendingItems.isEmpty { break }
    }
}

private func openInserts(host: String) -> [URLRequest] {
    URLProtocolStub.requests(forHost: host).filter {
        $0.url?.path == "/rest/v1/work_sessions" && $0.httpMethod == "POST"
    }
}

private func isoString(_ date: Date) -> String { ISO8601DateFormatter().string(from: date) }

/// 이 맥이 연 세션 하나로 한 시간 일하고 [근무 종료] 한 상태를 세운다. 돌려주는 값은 그 세션 id.
@MainActor
private func workOneHourAndStop(_ store: WorkTimerStore, host: String, start: Date = t0) async -> String? {
    store.start(now: start)
    await drain(store)
    let sessionID = store.currentSessionID
    store.stop(now: start.addingTimeInterval(3_600))
    await drain(store)
    return sessionID
}

@Suite(.serialized)
@MainActor
struct V0389QuickResumeTests {
    // MARK: - 1. 5분 안 다시 시작 → 그 행이 다시 열린다

    @Test func restartWithinFiveMinutesReopensTheSameSession() async throws {
        let host = "start-conflict-v0389-reopen"
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [])
        let store = makeStore(host: host)
        defer { cancelTasks(store) }

        let sessionID = try #require(await workOneHourAndStop(store, host: host))
        let ended = t0.addingTimeInterval(3_600)
        #expect(URLProtocolStub.startConflictRows(forHost: host).first { $0.id == sessionID }?.isOpen == false)
        #expect(store.quickResumeAnchor()?.sessionID == sessionID)
        #expect(openInserts(host: host).count == 1)

        store.start(now: ended.addingTimeInterval(180))
        // 로컬은 누른 순간 이어 간 상태다 — 원래 시작 시각 · 같은 세션.
        #expect(store.startedAt == t0)
        #expect(store.currentSessionID == sessionID)
        #expect(store.snapshot.isWorking)
        #expect(store.syncMessage == WorkTimerStore.quickResumeNotice)
        #expect(store.quickResumeAnchor() == nil, "이어 간 뒤에도 대상이 남았다")
        await drain(store)

        let rows = URLProtocolStub.startConflictRows(forHost: host)
        #expect(rows.count == 1, "새 행이 생겼다: \(rows)")
        #expect(rows.first?.id == sessionID)
        #expect(rows.first?.isOpen == true, "서버의 그 세션이 다시 열리지 않았다")
        #expect(openInserts(host: host).count == 1, "이어 가기가 새 세션을 INSERT 했다")
        #expect(store.pendingItems.isEmpty)
        #expect(store.ownsCurrentSessionStrongly, "이어 간 세션의 강한 소유가 끊겼다(하트비트가 멈춘다)")
    }

    @Test func queueOrderIsStopThenReopen() async throws {
        // 종료가 아직 서버에 안 간 채 다시 시작해도 순서가 지켜진다(같은 직렬 큐).
        let host = "start-conflict-v0389-order"
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [])
        let store = makeStore(host: host)
        defer { cancelTasks(store) }
        store.start(now: t0)
        await drain(store)
        let sessionID = try #require(store.currentSessionID)

        store.stop(now: t0.addingTimeInterval(3_600))
        store.start(now: t0.addingTimeInterval(3_660))
        let operations = store.pendingItems.map(\.operation)
        #expect(operations.last == .reopen)
        if operations.count == 2 {
            #expect(operations.first == .stop(durationSeconds: 3_600))
        }
        await drain(store)
        #expect(URLProtocolStub.startConflictRows(forHost: host).first { $0.id == sessionID }?.isOpen == true)
        #expect(openInserts(host: host).count == 1)
    }

    // MARK: - 2. 이어 가지 않는 경우

    @Test func restartAfterFiveMinutesOpensANewSession() async throws {
        let host = "start-conflict-v0389-late"
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [])
        let store = makeStore(host: host)
        defer { cancelTasks(store) }
        let sessionID = try #require(await workOneHourAndStop(store, host: host))

        let later = t0.addingTimeInterval(3_600 + WorkTimerStore.quickResumeWindowSeconds + 1)
        store.start(now: later)
        #expect(store.startedAt == later)
        #expect(store.currentSessionID != sessionID)
        await drain(store)
        let rows = URLProtocolStub.startConflictRows(forHost: host)
        #expect(rows.count == 2)
        #expect(rows.first { $0.id == sessionID }?.isOpen == false, "5분 넘은 세션을 되열었다")
        #expect(openInserts(host: host).count == 2)
    }

    @Test func exactlyFiveMinutesStillResumes() async throws {
        let host = "start-conflict-v0389-edge"
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [])
        let store = makeStore(host: host)
        defer { cancelTasks(store) }
        let sessionID = try #require(await workOneHourAndStop(store, host: host))
        store.start(now: t0.addingTimeInterval(3_600 + WorkTimerStore.quickResumeWindowSeconds))
        #expect(store.currentSessionID == sessionID)
        #expect(store.startedAt == t0)
    }

    @Test func restartAcrossKoreanMidnightOpensANewSession() async throws {
        // 연속 근무 일수는 '그날 시작한 세션'으로 센다 — 자정을 넘겨 이어 가면 새 날이 빠진다.
        let host = "start-conflict-v0389-midnight"
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [])
        let store = makeStore(host: host)
        defer { cancelTasks(store) }
        // 그날 KST 23:58 에 끝나도록 시작을 잡는다.
        let nextMidnight = TeamWeeklyGoal.koreanDayStart(for: t0).addingTimeInterval(86_400)
        let stopAt = nextMidnight.addingTimeInterval(-120)
        let start = stopAt.addingTimeInterval(-3_600)
        store.start(now: start)
        await drain(store)
        let sessionID = try #require(store.currentSessionID)
        store.stop(now: stopAt)
        await drain(store)

        let restart = nextMidnight.addingTimeInterval(120)  // 00:02 — 4분 뒤지만 날이 바뀌었다
        #expect(store.quickResumeCandidate(now: restart) == nil)
        store.start(now: restart)
        #expect(store.currentSessionID != sessionID)
        #expect(store.startedAt == restart)
        await drain(store)
        #expect(URLProtocolStub.startConflictRows(forHost: host).first { $0.id == sessionID }?.isOpen == false)
    }

    @Test func anotherAccountDoesNotResume() async throws {
        let host = "start-conflict-v0389-account"
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [])
        let store = makeStore(host: host)
        defer { cancelTasks(store) }
        _ = try #require(await workOneHourAndStop(store, host: host))
        store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: "00000000-0000-0000-0000-0000000000aa")
        #expect(store.quickResumeCandidate(now: t0.addingTimeInterval(3_660)) == nil)
    }

    @Test func adoptedSessionStopDoesNotArmResume() async throws {
        // 다른 기기가 연 세션(흡수)을 여기서 끝낸 것은 이 맥이 되살릴 세션이 아니다.
        let host = "start-conflict-v0389-adopted"
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [])
        let store = makeStore(host: host)
        defer { cancelTasks(store) }
        store.startedAt = t0
        store.currentSessionID = "90000000-0000-0000-0000-0000000000a1"
        store.adoptedRemoteSession = true
        store.stop(now: t0.addingTimeInterval(3_600))
        #expect(store.quickResumeAnchor() == nil)
    }

    @Test func autoCloseDoesNotArmQuickResume() async throws {
        // 자동 마감(잠자기 등)은 이 기능의 대상이 아니다 — 그쪽은 30분 자동 재개가 맡는다.
        let host = "start-conflict-v0389-autoclose"
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [])
        let store = makeStore(host: host)
        defer { cancelTasks(store) }
        store.start(now: t0)
        await drain(store)
        store.closeOwnedSessionLocally(endedAt: t0.addingTimeInterval(3_600), message: "잠자기로 자동 근무종료됨", reason: .sleep)
        #expect(store.quickResumeAnchor() == nil)
        await drain(store)
    }

    @Test func freshStartClearsTheAnchor() async throws {
        // 5분 넘어 새 근무를 열면 그 앞 세션은 더는 대상이 아니다(다음 종료 전까지 되살아나지 않는다).
        let host = "start-conflict-v0389-clear"
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [])
        let store = makeStore(host: host)
        defer { cancelTasks(store) }
        _ = try #require(await workOneHourAndStop(store, host: host))
        store.start(now: t0.addingTimeInterval(3_600 + 600))
        #expect(store.quickResumeAnchor() == nil)
        await drain(store)
    }

    // MARK: - 3. 앱을 껐다 켜도 5분 안이면 이어 간다

    @Test func relaunchWithinFiveMinutesResumes() async throws {
        let host = "start-conflict-v0389-relaunch"
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [])
        let defaults = freshDefaults()
        let first = makeStore(host: host, defaults: defaults)
        first.start(now: t0)
        await drain(first)
        let sessionID = try #require(first.currentSessionID)
        // 종료 시퀀스(⌘Q · 업데이트 재실행)의 종료 — 사용자가 [근무 종료]를 누르지 않은 채 앱이 끝난다.
        first.isTerminating = true
        first.stop(now: t0.addingTimeInterval(3_600))
        await drain(first)
        cancelTasks(first)

        let second = makeStore(host: host, defaults: defaults)
        defer { cancelTasks(second) }
        #expect(second.quickResumeAnchor()?.sessionID == sessionID, "앱을 다시 켜니 대상이 사라졌다")
        second.start(now: t0.addingTimeInterval(3_600 + 120))
        #expect(second.currentSessionID == sessionID)
        #expect(second.startedAt == t0)
        await drain(second)
        let rows = URLProtocolStub.startConflictRows(forHost: host)
        #expect(rows.count == 1)
        #expect(rows.first?.isOpen == true)
    }

    // MARK: - 4. 서버가 되열 수 없을 때

    @Test func vanishedSessionFallsBackToANewSessionAtPressTime() async throws {
        let host = "start-conflict-v0389-vanished"
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [])
        let store = makeStore(host: host)
        defer { cancelTasks(store) }
        let sessionID = try #require(await workOneHourAndStop(store, host: host))
        // 그새 그 행이 사라졌다(다른 기기에서 지웠거나 팀이 바뀌었다).
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [])

        let press = t0.addingTimeInterval(3_600 + 120)
        // 아래 상태행 단언은 **다시 시작 이후의 쓰기만** 본다(처음 시작이 그 id 로 근무중을 쓴 것은 정상이다).
        let requestsBefore = URLProtocolStub.requests(forHost: host).count
        store.start(now: press)
        await drain(store)
        #expect(store.currentSessionID != sessionID)
        #expect(store.startedAt == press, "새 근무가 누른 시각이 아닌 때로 열렸다")
        let rows = URLProtocolStub.startConflictRows(forHost: host)
        #expect(rows.count == 1)
        #expect(rows.first?.isOpen == true)
        #expect(rows.first?.startedAt == isoString(press))
        // 되열기가 0행이면 상태행을 '근무중 · 그 id' 로 세우지 않는다(열린 세션 없는 근무중 금지).
        let statusBodies = zip(URLProtocolStub.requests(forHost: host), URLProtocolStub.bodies(forHost: host))
            .dropFirst(requestsBefore)
            .filter { $0.0.url?.path == "/rest/v1/work_statuses" }
            .map(\.1)
        // 대조: 다시 시작 이후에 상태행 쓰기가 실제로 있었다(새 근무의 근무중) — 비어서 통과하는 단언이 아니다.
        #expect(statusBodies.contains { $0.contains("\"working\"") })
        #expect(!statusBodies.contains { $0.contains("\"working\"") && $0.contains(sessionID) },
                "사라진 세션 id 로 근무중 상태를 썼다")
    }

    @Test func sessionInBetweenFallsBackToANewSessionInsteadOfCoveringIt() async throws {
        // 맥 종료 → 폰에서 잠깐 켰다 끔 → 맥 다시 시작(5분 안). 되열면 되연 세션이 폰 세션 시간을 덮어
        // 폰 · 안드로이드 합계가 그 분을 두 번 센다 — 새 근무로 연다.
        let host = "start-conflict-v0389-between"
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [])
        let store = makeStore(host: host)
        defer { cancelTasks(store) }
        let sessionID = try #require(await workOneHourAndStop(store, host: host))
        let ended = t0.addingTimeInterval(3_600)
        var rows = URLProtocolStub.startConflictRows(forHost: host)
        rows.append(URLProtocolStub.StartConflictRow(
            id: "90000000-0000-0000-0000-0000000000b1",
            startedAt: isoString(ended.addingTimeInterval(30)),
            endedAt: isoString(ended.addingTimeInterval(90)),
            durationSeconds: 60
        ))
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: rows)

        let press = ended.addingTimeInterval(150)
        store.start(now: press)
        await drain(store)
        let after = URLProtocolStub.startConflictRows(forHost: host)
        #expect(after.first { $0.id == sessionID }?.isOpen == false, "사이에 낀 세션을 덮으며 되열었다")
        #expect(after.filter(\.isOpen).count == 1)
        #expect(store.startedAt == press)
        #expect(store.currentSessionID != sessionID)
    }

    @Test func anotherOpenSessionOnlyDropsTheLocalResume() async throws {
        // 맥 종료 → 폰에서 근무 시작(열린 채) → 맥 다시 시작(5분 안). 폰 근무를 죽이지 않고 새 행도 만들지 않는다.
        let host = "start-conflict-v0389-other-open"
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [])
        let store = makeStore(host: host)
        defer { cancelTasks(store) }
        let sessionID = try #require(await workOneHourAndStop(store, host: host))
        let ended = t0.addingTimeInterval(3_600)
        let phoneID = "90000000-0000-0000-0000-0000000000c1"
        var rows = URLProtocolStub.startConflictRows(forHost: host)
        rows.append(URLProtocolStub.StartConflictRow(
            id: phoneID, startedAt: isoString(ended.addingTimeInterval(30)), endedAt: nil, durationSeconds: nil
        ))
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: rows)

        store.start(now: ended.addingTimeInterval(150))
        await drain(store)
        let after = URLProtocolStub.startConflictRows(forHost: host)
        #expect(after.first { $0.id == phoneID }?.isOpen == true, "폰 근무를 닫았다")
        #expect(after.first { $0.id == sessionID }?.isOpen == false, "열린 폰 근무가 있는데 되열었다")
        #expect(openInserts(host: host).count == 1, "새 세션을 만들었다")
        #expect(store.currentSessionID != sessionID, "로컬이 되열지 못한 세션을 계속 이어 간다")
    }

    // MARK: - 5. 오늘 누적이 이중으로 잡히지 않는다

    @Test func todayTotalIsContinuousNotDoubled() async throws {
        let host = "start-conflict-v0389-today"
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [])
        let store = makeStore(host: host)
        defer { cancelTasks(store) }
        store.start(now: t0)
        await drain(store)
        let before = store.accumulatedSeconds
        store.stop(now: t0.addingTimeInterval(3_600))
        let resumeAt = t0.addingTimeInterval(3_600 + 180)
        store.start(now: resumeAt)
        // 이어 간 뒤 '오늘'은 원래 시작부터 지금까지 한 덩어리다(끊긴 3분 포함) — 닫힌 몫을 누적에서 도로 뺐다.
        #expect(store.accumulatedSeconds == before)
        #expect(store.todayDuration(at: resumeAt) == before + 3_600 + 180)
        await drain(store)
    }

    // MARK: - 6. 큐 디스크 계약

    @Test func reopenItemRoundTripsAndOldQueueStillDecodes() throws {
        let item = PendingWorkItem(
            id: UUID(), operation: .reopen, sessionID: "s1", sessionStartedAt: t0,
            endedAt: t0.addingTimeInterval(3_600), ownerUserID: userID, resumeRequestedAt: t0.addingTimeInterval(3_700)
        )
        let decoded = try JSONDecoder().decode(PendingWorkItem.self, from: JSONEncoder().encode(item))
        #expect(decoded == item)
        // 0.3.88 까지의 큐(새 키 없음)도 그대로 읽힌다.
        let old = PendingWorkItem(id: UUID(), operation: .stop(durationSeconds: 60), sessionID: "s0", sessionStartedAt: t0, endedAt: t0)
        var json = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(old)) as? [String: Any])
        json.removeValue(forKey: "resumeRequestedAt")
        let oldDecoded = try JSONDecoder().decode(PendingWorkItem.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(oldDecoded.operation == .stop(durationSeconds: 60))
        #expect(oldDecoded.resumeRequestedAt == nil)
    }
}
