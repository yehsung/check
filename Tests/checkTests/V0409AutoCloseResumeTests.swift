import Foundation
import Testing
@testable import check
@testable import CheckCore

// 0.4.9 — **저절로 끝난 근무에 30분 안 [근무 시작]이면 그 근무를 이어 간다**(대표 12-18 #d_cBpTuX3urbmI "지금 하기":
// "맥에서 인터넷이 잠깐 끊기거나 뚜껑을 닫아 근무가 저절로 끝나도, 30분 안에 돌아오면 끊기기 전 근무가 그대로 이어집니다").
//
// 재는 것(전부 상태 있는 스텁 `start-conflict…` 의 work_sessions 표로 — 서버가 실제로 무엇을 갖게 되는지 · 시계는 주입):
//   · 뚜껑(잠자기 마감) · 인터넷 끊김(서버 무신호 마감) 뒤 30분 안 [근무 시작] → 새 행 없이 **그 행이 다시 열린다**(같은 id · 원래 시작).
//     팝오버 알약(toggle)과 단축키(WorkShortcutCoordinator)가 같은 결과다. 큐 순서는 잠자기 종료 → 다시 열기.
//   · 31분 · 자정 넘김 · 다른 계정 · legacy 팀 바뀜 · 추측 소유 · 자리 비움 · 12시간 미확인 → 새 근무.
//   · '자동 근무 시작'을 꺼도 [근무 시작]은 이어 간다(넛지의 저절로 되는 재개와 무관).
//   · 직접 끈 근무는 5분 규칙 그대로(30분 창이 끼어들지 않는다).
//   · 사이에 다른 기기 세션: 닫힌 것 → 누른 시각으로 새 근무 / 열린 것 → 되열지도 새로 열지도 않는다.
//   · 오늘 누적이 이중으로 잡히지 않는다.
//   · 제보 진단 줄이 지금 쓰는 게이트를 읽는다(S02).

private let userID = "00000000-0000-0000-0000-000000000002"
/// KST 2026-08-16 11:13:20 — 자정에서 멀다(클리핑 · 날짜 조건 개입 없음). 벽시계를 읽지 않는다.
private let t0 = Date(timeIntervalSince1970: 1_787_000_000)

private final class ACClock: @unchecked Sendable {
    var now: Date
    init(_ now: Date) { self.now = now }
}

@MainActor
private func makeStore(host: String, clock: ACClock, user: String = userID) -> WorkTimerStore {
    let service = SupabaseWorkService(
        projectURL: URL(string: "http://\(host)")!,
        anonKey: "anon-test-key",
        session: URLSession(configuration: .stubbed)
    )
    let suiteName = CheckTestScratch.uniqueSuitePath()
    let defaults = UserDefaults(suiteName: suiteName)!
    defaults.removePersistentDomain(forName: suiteName)
    let store = WorkTimerStore(
        service: service,
        environment: ["CHECK_SUPABASE_ANON_KEY": "anon-test-key"],
        defaults: defaults
    )
    store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: user)
    store.currentTeamID = URLProtocolStub.stubTeamID
    store.clock = { clock.now }
    return store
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
    for _ in 0..<6 {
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

/// 근무를 열고(이 맥 · 강한 소유) 서버에 닿게 한 뒤, `lidClosed` 에 뚜껑을 닫고 `wake` 에 깨운다(5분 넘게 → 잠자기 마감).
/// 마지막 입력은 뚜껑 닫은 그 시각이다 → 마감 시각(ended_at) = lidClosed. 잠자기 종료는 **큐에 남긴 채** 돌려준다
/// (깨어난 직후 와이파이가 아직 안 붙은 모양). 돌려주는 값 = 그 세션 id.
@MainActor
private func workThenSleep(
    _ store: WorkTimerStore, clock: ACClock, start: Date = t0, lidClosed: Date, wake: Date
) async -> String? {
    clock.now = start
    store.start(now: start)
    await drain(store)
    let sessionID = store.currentSessionID
    clock.now = lidClosed
    store.lastMeaningfulInputAt = lidClosed
    store.handleSleep(at: lidClosed)
    clock.now = wake
    store.handleWake(at: wake)
    return sessionID
}

/// 서버가 내 세션을 닫아 둔 뒤의 폴링 스냅샷(내 행이 off_work · 마지막 신호 seen).
private func offWorkMember(todaySeconds: Int, lastSeenAt: Date) -> TeamMemberStatus {
    TeamMemberStatus(
        id: userID,
        name: "아잉",
        status: .offWork,
        updatedAt: nil,
        currentSessionStartedAt: nil,
        weeklyDurationSeconds: todaySeconds,
        todayDurationSeconds: todaySeconds,
        avatarURL: nil,
        lastSeenAt: lastSeenAt,
        activeSessionID: nil
    )
}

/// 근무 중 인터넷이 끊겨 서버가 무신호 10분으로 그 세션을 `seen`(마지막 신호)으로 닫았고, 다시 붙은 `reconnect` 에 폴링이 그걸 본다.
/// 맥 자신은 끊긴 동안 근무를 끝내지 않는다(로컬은 근무 중이다가 이 폴링에서 내려간다). 돌려주는 값 = 그 세션 id.
@MainActor
private func workThenInternetDrop(
    _ store: WorkTimerStore, host: String, clock: ACClock, seen: Date, reconnect: Date
) async -> String? {
    clock.now = t0
    store.start(now: t0)
    await drain(store)
    guard let sessionID = store.currentSessionID.flatMap(WorkTimerStore.canonicalSessionID) else { return nil }
    // 서버 cron(close_abandoned_work_sessions): ended_at = 마지막 신호.
    var rows = URLProtocolStub.startConflictRows(forHost: host)
    if let index = rows.firstIndex(where: { $0.id == sessionID }) {
        rows[index].endedAt = isoString(seen)
        rows[index].durationSeconds = Int(seen.timeIntervalSince(t0))
    }
    URLProtocolStub.resetStartConflictFixture(forHost: host, rows: rows)
    clock.now = reconnect
    store.teamMembers = [offWorkMember(todaySeconds: Int(seen.timeIntervalSince(t0)), lastSeenAt: seen)]
    store.applyRemoteOwnStatus(writeGeneration: store.workStateWriteGeneration)
    return sessionID
}

/// 단축키 등록기 가짜(창 서버 없이 누름만 흉내).
private final class ACFakeRegistrar: WorkShortcutRegistrar {
    var onPressed: (@MainActor () -> Void)?
    func register(_ shortcut: WorkShortcut) -> OSStatus { 0 }
    func unregister() {}
}

@Suite(.serialized)
@MainActor
struct V0409AutoCloseResumeTests {
    // MARK: - 1. 뚜껑 · 인터넷 끊김 뒤 30분 안 [근무 시작] → 그 행이 다시 열린다

    @Test func lidCloseThenStartWithinThirtyMinutesReopensTheSameSession() async throws {
        let host = "start-conflict-v0409-sleep"
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [])
        let clock = ACClock(t0)
        let store = makeStore(host: host, clock: clock)
        defer { cancelTasks(store) }
        let lidClosed = t0.addingTimeInterval(3_600)
        let sessionID = try #require(await workThenSleep(
            store, clock: clock, lidClosed: lidClosed, wake: lidClosed.addingTimeInterval(20 * 60)
        ))
        #expect(!store.snapshot.isWorking)
        #expect(store.lastAutoClosedReason == .sleep)
        #expect(store.lastAutoClosedOwnerUserID == userID)
        #expect(store.lastWorkEndNote != nil, "대조: 저절로 끝난 까닭(시간 말풍선)이 섰다")

        // 팝오버 [근무 시작] — 알약의 동작 그대로(store.toggle()).
        clock.now = lidClosed.addingTimeInterval(22 * 60)
        store.toggle()
        #expect(store.startedAt == t0, "원래 시작 시각으로 이어 가지 않았다")
        #expect(store.currentSessionID == sessionID)
        #expect(store.snapshot.isWorking)
        #expect(store.syncMessage == WorkTimerStore.autoCloseResumeNotice)
        #expect(store.lastWorkEndNote == nil)
        #expect(store.lastAutoClosedSessionID == nil, "이어 간 뒤에도 재개 대상이 남았다(넛지가 또 되열려 든다)")
        // 순서: 아직 큐에 있는 잠자기 종료 **뒤에** 다시 열기.
        let operations = store.pendingItems.map(\.operation)
        #expect(operations.last == .reopen)
        #expect(operations.count == 2, "\(operations)")
        #expect(store.pendingItems.first?.autoCloseReason == .sleep)
        await drain(store)

        let rows = URLProtocolStub.startConflictRows(forHost: host)
        #expect(rows.count == 1, "새 행이 생겼다: \(rows)")
        #expect(rows.first?.id == sessionID)
        #expect(rows.first?.isOpen == true, "서버의 그 세션이 다시 열리지 않았다")
        #expect(openInserts(host: host).count == 1, "이어 가기가 새 세션을 INSERT 했다")
        #expect(store.pendingItems.isEmpty)
        #expect(store.ownsCurrentSessionStrongly, "이어 간 세션의 강한 소유가 끊겼다(하트비트가 멈춘다)")
        #expect(store.confirmedServerSessionID == sessionID)
    }

    @Test func internetDropThenShortcutWithinThirtyMinutesReopensTheSameSession() async throws {
        // 단축키는 팝오버 알약과 같은 길(toggle → start)이다 — 같은 결과여야 한다.
        let host = "start-conflict-v0409-abandoned-shortcut"
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [])
        let clock = ACClock(t0)
        let store = makeStore(host: host, clock: clock)
        defer { cancelTasks(store) }
        let seen = t0.addingTimeInterval(3_600)
        let sessionID = try #require(await workThenInternetDrop(
            store, host: host, clock: clock, seen: seen, reconnect: seen.addingTimeInterval(12 * 60)
        ))
        #expect(!store.snapshot.isWorking)
        #expect(store.syncMessage == WorkTimerStore.remoteAbandonedCloseNotice)
        #expect(store.lastAutoClosedReason == .abandoned)
        #expect(store.lastAutoClosedOwnerUserID == userID)

        let registrar = ACFakeRegistrar()
        let coordinator = WorkShortcutCoordinator(
            store: store, registrar: registrar, clock: { clock.now }, systemHotKeys: { [] }, onRejected: {}
        )
        clock.now = seen.addingTimeInterval(13 * 60)
        coordinator.handlePress()
        #expect(store.startedAt == t0)
        #expect(store.currentSessionID == sessionID)
        #expect(store.pendingItems.map(\.operation) == [.reopen], "서버가 이미 닫은 세션 — 큐엔 다시 열기 하나")
        await drain(store)

        let rows = URLProtocolStub.startConflictRows(forHost: host)
        #expect(rows.count == 1, "새 행이 생겼다: \(rows)")
        #expect(rows.first?.isOpen == true)
        #expect(openInserts(host: host).count == 1)
        #expect(store.snapshot.isWorking)
    }

    @Test func autoStartSwitchOffStillResumesOnStart() async throws {
        // '자동 근무 시작'은 넛지의 저절로 되는 시작 · 재개만 끈다 — 사람이 누른 [근무 시작]의 이어 가기는 그대로다.
        let host = "start-conflict-v0409-switch-off"
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [])
        let clock = ACClock(t0)
        let store = makeStore(host: host, clock: clock)
        defer { cancelTasks(store) }
        store.autoWorkStartEnabled = false
        let lidClosed = t0.addingTimeInterval(3_600)
        let sessionID = try #require(await workThenSleep(
            store, clock: clock, lidClosed: lidClosed, wake: lidClosed.addingTimeInterval(10 * 60)
        ))
        clock.now = lidClosed.addingTimeInterval(11 * 60)
        store.toggle()
        #expect(store.currentSessionID == sessionID)
        #expect(store.startedAt == t0)
        await drain(store)
        #expect(URLProtocolStub.startConflictRows(forHost: host).count == 1)
        #expect(URLProtocolStub.startConflictRows(forHost: host).first?.isOpen == true)
    }

    // MARK: - 2. 창 밖 · 대상 아님 → 새 근무

    @Test func thirtyOneMinutesLaterOpensANewSessionButThirtyStillResumes() async throws {
        let host = "start-conflict-v0409-late"
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [])
        let clock = ACClock(t0)
        let store = makeStore(host: host, clock: clock)
        defer { cancelTasks(store) }
        let lidClosed = t0.addingTimeInterval(3_600)
        let sessionID = try #require(await workThenSleep(
            store, clock: clock, lidClosed: lidClosed, wake: lidClosed.addingTimeInterval(25 * 60)
        ))
        await drain(store)
        // 경계: 정확히 30분은 이어 간다(판정만 — 기존 30분 창과 같은 닫힌 구간).
        #expect(store.autoCloseResumeCandidate(now: lidClosed.addingTimeInterval(WorkTimerStore.recentAutoCloseResumeWindowSeconds))?.sessionID == sessionID)

        let late = lidClosed.addingTimeInterval(31 * 60)
        clock.now = late
        #expect(store.autoCloseResumeCandidate(now: late) == nil)
        store.toggle()
        #expect(store.startedAt == late)
        #expect(store.currentSessionID != sessionID)
        await drain(store)
        let rows = URLProtocolStub.startConflictRows(forHost: host)
        #expect(rows.count == 2)
        #expect(rows.first { $0.id == sessionID }?.isOpen == false, "31분 지난 세션을 되열었다")
        #expect(openInserts(host: host).count == 2)
    }

    @Test func acrossKoreanMidnightOpensANewSession() async throws {
        // 연속 근무 일수는 '그날 시작한 세션'으로 센다 — 5분 · 업데이트 이어 가기와 같은 규칙.
        let host = "start-conflict-v0409-midnight"
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [])
        let midnight = TeamWeeklyGoal.koreanDayStart(for: t0).addingTimeInterval(86_400)
        let clock = ACClock(midnight.addingTimeInterval(-7_200))
        let store = makeStore(host: host, clock: clock)
        defer { cancelTasks(store) }
        let lidClosed = midnight.addingTimeInterval(-300)            // 23:55
        let sessionID = try #require(await workThenSleep(
            store, clock: clock, start: midnight.addingTimeInterval(-7_200),
            lidClosed: lidClosed, wake: midnight.addingTimeInterval(360)  // 00:06
        ))
        let press = midnight.addingTimeInterval(420)                  // 00:07 — 12분 뒤지만 날이 바뀌었다
        // 대조: 30분 창 자체는 열려 있다(넛지는 기존대로 본다) — 날짜 조건만 [근무 시작]을 막는다.
        #expect(store.canResumeRecentlyClosedSession(now: press))
        #expect(store.autoCloseResumeCandidate(now: press) == nil)
        clock.now = press
        store.toggle()
        #expect(store.currentSessionID != sessionID)
        #expect(store.startedAt == press)
        await drain(store)
        #expect(URLProtocolStub.startConflictRows(forHost: host).first { $0.id == sessionID }?.isOpen == false)
    }

    @Test func awayAndLongSessionClosesDoNotQualify() async throws {
        // 자리 비움(2시간 30분 무입력)은 대표 문장에 없고 그 사람은 맥 앞에 없었다 — 서버 임계가 30분 밑으로 내려가
        // 산술 창에 들어오더라도(아래 대조) [근무 시작]은 잇지 않는다. 12시간 미확인은 12시간 상한이라 잇지 않는다.
        let host = "start-conflict-v0409-away"
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [])
        let clock = ACClock(t0)
        let store = makeStore(host: host, clock: clock)
        defer { cancelTasks(store) }
        store.start(now: t0)
        await drain(store)
        let sessionID = try #require(store.currentSessionID)
        let endedAt = t0.addingTimeInterval(3_600)
        store.closeOwnedSessionLocally(endedAt: endedAt, message: "자리 비움으로 자동 근무종료됨", reason: .away)
        let press = endedAt.addingTimeInterval(10 * 60)
        #expect(store.canResumeRecentlyClosedSession(now: press), "대조: 산술 창 안이다")
        #expect(store.autoCloseResumeCandidate(now: press) == nil)
        // 같은 대상에서 사유만 바꾸면 이어 간다(조건이 사유 하나로 갈린다는 대조).
        store.lastAutoClosedReason = .sleep
        #expect(store.autoCloseResumeCandidate(now: press)?.sessionID == sessionID)
        store.lastAutoClosedReason = .longSession
        #expect(store.autoCloseResumeCandidate(now: press) == nil)
        store.lastAutoClosedReason = .away
        clock.now = press
        store.toggle()
        #expect(store.currentSessionID != sessionID)
        #expect(store.startedAt == press)
        await drain(store)
    }

    @Test func weakOwnershipAnotherAccountOrLegacyTeamChangeDoNotQualify() async throws {
        let host = "start-conflict-v0409-scope"
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [])
        let clock = ACClock(t0)
        let store = makeStore(host: host, clock: clock)
        defer { cancelTasks(store) }
        let lidClosed = t0.addingTimeInterval(3_600)
        let sessionID = try #require(await workThenSleep(
            store, clock: clock, lidClosed: lidClosed, wake: lidClosed.addingTimeInterval(10 * 60)
        ))
        let press = lidClosed.addingTimeInterval(12 * 60)
        #expect(store.autoCloseResumeCandidate(now: press)?.sessionID == sessionID, "대조: 그대로면 이어 간다")

        // 추측 소유(백스톱이 주운 세션 · 폰 세션을 이 맥이 닫은 것) — 이 맥이 되살릴 세션이 아니다.
        store.lastAutoClosedClaimStrength = .weak
        #expect(store.autoCloseResumeCandidate(now: press) == nil)
        store.lastAutoClosedClaimStrength = .strong

        // 다른 계정.
        store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: "00000000-0000-0000-0000-0000000000aa")
        #expect(store.autoCloseResumeCandidate(now: press) == nil)
        store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: userID)

        // 계정을 모르는 대상(적어 두지 않은 길)은 잇지 않는다.
        store.lastAutoClosedOwnerUserID = nil
        #expect(store.autoCloseResumeCandidate(now: press) == nil)
        store.lastAutoClosedOwnerUserID = userID

        // legacy 에서 고른 팀이 바뀌면 잇지 않는다. 그룹 모드는 근무가 사람 것이라 팀을 보지 않는다.
        store.currentTeamID = "77777777-0000-0000-0000-000000000077"
        #expect(!store.groupGates.isGroupMode)
        #expect(store.autoCloseResumeCandidate(now: press) == nil)
        store.appBootstrap = AppBootstrap(status: .ok, contract: 1, mode: .group, gate: .off, features: .init(personWork: true))
        #expect(store.groupGates.isGroupMode)
        #expect(store.autoCloseResumeCandidate(now: press)?.sessionID == sessionID)
        store.appBootstrap = nil
        store.currentTeamID = URLProtocolStub.stubTeamID
        await drain(store)
    }

    // MARK: - 3. 직접 끈 근무는 5분 규칙 그대로

    @Test func manualStopKeepsTheFiveMinuteRule() async throws {
        let host = "start-conflict-v0409-manual"
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [])
        let clock = ACClock(t0)
        let store = makeStore(host: host, clock: clock)
        defer { cancelTasks(store) }
        // 뚜껑 → 30분 안 [근무 시작]으로 이어 감.
        let lidClosed = t0.addingTimeInterval(3_600)
        let sessionID = try #require(await workThenSleep(
            store, clock: clock, lidClosed: lidClosed, wake: lidClosed.addingTimeInterval(10 * 60)
        ))
        clock.now = lidClosed.addingTimeInterval(11 * 60)
        store.toggle()
        #expect(store.currentSessionID == sessionID)
        await drain(store)

        // 이어 간 근무를 사람이 끝낸다 → 그 뒤는 5분 규칙이다(자동 마감 30분 창이 끼어들지 않는다).
        let manualStop = lidClosed.addingTimeInterval(13 * 60)
        clock.now = manualStop
        store.toggle()
        #expect(!store.snapshot.isWorking)
        await drain(store)
        #expect(store.lastAutoClosedSessionID == nil, "직접 끈 근무가 자동 마감 재개 대상으로 남았다")
        #expect(store.quickResumeAnchor()?.sessionID == sessionID)

        // 5분 안 → 5분 이어 가기(그쪽 글).
        clock.now = manualStop.addingTimeInterval(2 * 60)
        store.toggle()
        #expect(store.currentSessionID == sessionID)
        #expect(store.syncMessage == WorkTimerStore.quickResumeNotice)
        await drain(store)

        // 다시 끄고 6분 뒤 → 새 근무(처음 자동 마감에서 30분 안이어도 — 이제 그 대상은 없다).
        let secondStop = manualStop.addingTimeInterval(3 * 60)
        clock.now = secondStop
        store.toggle()
        await drain(store)
        let late = secondStop.addingTimeInterval(6 * 60)
        #expect(late.timeIntervalSince(lidClosed) < WorkTimerStore.recentAutoCloseResumeWindowSeconds, "전제: 처음 마감에서 30분 안")
        clock.now = late
        store.toggle()
        #expect(store.currentSessionID != sessionID)
        #expect(store.startedAt == late)
        await drain(store)
        #expect(openInserts(host: host).count == 2)
    }

    // MARK: - 4. 사이에 다른 기기 세션

    @Test func closedSessionFromAnotherDeviceInBetweenOpensANewSessionAtPressTime() async throws {
        // 뚜껑 → 폰에서 잠깐 켰다 끔 → 맥 [근무 시작](30분 안). 되열면 폰 세션 시간을 덮어 폰 합계가 두 번 센다 — 새 근무로 연다.
        let host = "start-conflict-v0409-between"
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [])
        let clock = ACClock(t0)
        let store = makeStore(host: host, clock: clock)
        defer { cancelTasks(store) }
        let lidClosed = t0.addingTimeInterval(3_600)
        let sessionID = try #require(await workThenSleep(
            store, clock: clock, lidClosed: lidClosed, wake: lidClosed.addingTimeInterval(10 * 60)
        ))
        await drain(store)
        var rows = URLProtocolStub.startConflictRows(forHost: host)
        rows.append(URLProtocolStub.StartConflictRow(
            id: "90000000-0000-0000-0000-0000000000d1",
            startedAt: isoString(lidClosed.addingTimeInterval(120)),
            endedAt: isoString(lidClosed.addingTimeInterval(400)),
            durationSeconds: 280
        ))
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: rows)

        let press = lidClosed.addingTimeInterval(12 * 60)
        clock.now = press
        store.toggle()
        await drain(store)
        let after = URLProtocolStub.startConflictRows(forHost: host)
        #expect(after.first { $0.id == sessionID }?.isOpen == false, "사이에 낀 세션을 덮으며 되열었다")
        #expect(after.filter(\.isOpen).count == 1)
        #expect(store.startedAt == press, "새 근무가 누른 시각이 아닌 때로 열렸다")
        #expect(store.currentSessionID != sessionID)
        #expect(openInserts(host: host).count == 2)
    }

    @Test func openSessionOnAnotherDeviceIsNeitherReopenedOverNorDuplicated() async throws {
        // 인터넷 끊김 → 그새 폰에서 근무 시작(열린 채) → 맥 [근무 시작]. 폰 근무를 죽이지 않고 새 행도 만들지 않는다.
        let host = "start-conflict-v0409-other-open"
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [])
        let clock = ACClock(t0)
        let store = makeStore(host: host, clock: clock)
        defer { cancelTasks(store) }
        let seen = t0.addingTimeInterval(3_600)
        let sessionID = try #require(await workThenInternetDrop(
            store, host: host, clock: clock, seen: seen, reconnect: seen.addingTimeInterval(11 * 60)
        ))
        let phoneID = "90000000-0000-0000-0000-0000000000d2"
        var rows = URLProtocolStub.startConflictRows(forHost: host)
        rows.append(URLProtocolStub.StartConflictRow(
            id: phoneID, startedAt: isoString(seen.addingTimeInterval(8 * 60)), endedAt: nil, durationSeconds: nil
        ))
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: rows)

        clock.now = seen.addingTimeInterval(12 * 60)
        store.toggle()
        await drain(store)
        let after = URLProtocolStub.startConflictRows(forHost: host)
        #expect(after.first { $0.id == phoneID }?.isOpen == true, "폰 근무를 닫았다")
        #expect(after.first { $0.id == sessionID }?.isOpen == false, "열린 폰 근무가 있는데 되열었다")
        #expect(openInserts(host: host).count == 1, "새 세션을 만들었다")
        #expect(store.currentSessionID != sessionID, "로컬이 되열지 못한 세션을 계속 이어 간다")
    }

    // MARK: - 5. 오늘 누적이 이중으로 잡히지 않는다

    @Test func todayTotalIsContinuousNotDoubled() async throws {
        let host = "start-conflict-v0409-today"
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [])
        let clock = ACClock(t0)
        let store = makeStore(host: host, clock: clock)
        defer { cancelTasks(store) }
        let seen = t0.addingTimeInterval(3_600)
        _ = try #require(await workThenInternetDrop(
            store, host: host, clock: clock, seen: seen, reconnect: seen.addingTimeInterval(12 * 60)
        ))
        // 서버 오늘(그 마감 몫 포함)을 받아 둔 상태.
        #expect(store.accumulatedSeconds == 3_600)
        let press = seen.addingTimeInterval(14 * 60)
        clock.now = press
        store.toggle()
        // 이어 간 뒤 '오늘'은 원래 시작부터 지금까지 한 덩어리다(끊긴 14분 포함) — 닫힌 몫을 누적에서 도로 뺐다.
        #expect(store.accumulatedSeconds == 0)
        #expect(store.todayDuration(at: press) == 3_600 + 14 * 60)
        await drain(store)
    }

    // MARK: - 6. 제보 진단 줄은 지금 쓰는 게이트를 읽는다(S02)

    @Test func diagnosticsLineReadsTheGateInUse() {
        let clock = ACClock(t0)
        // 그룹 모드 · 사람 키 문 열림 → v2 길. 성공은 v2 게이트에만 센다.
        let group = makeStore(host: "v0409-diag-group", clock: clock)
        defer { cancelTasks(group) }
        group.appBootstrap = AppBootstrap(status: .ok, contract: 1, mode: .group, gate: .off, features: .init(personWork: true))
        #expect(group.workTickRoute.isV2)
        group.workTickV2Gate.recordSuccess(serverNow: nil, localNow: t0)
        group.workTickV2Gate.recordSuccess(serverNow: nil, localNow: t0)
        #expect(group.workTickDiagnosticsLine.hasPrefix("v2 · work_tick 사용"), "\(group.workTickDiagnosticsLine)")
        #expect(group.workTickDiagnosticsLine.contains("성공 2회"), "\(group.workTickDiagnosticsLine)")
        // 대조: 옛 게이트는 0회다 — 예전 줄이 늘 '성공 0회'였던 까닭.
        #expect(group.service.workTickGate.snapshot.successCount == 0)

        // v2 가 이 실행 동안 꺼져 옛 길로 내려가면 옛 게이트 줄 + 꺼진 까닭.
        group.workTickV2Gate.disable(reason: "HTTP 404", at: t0)
        #expect(!group.workTickRoute.isV2)
        #expect(!group.workTickDiagnosticsLine.hasPrefix("v2"), "\(group.workTickDiagnosticsLine)")
        #expect(group.workTickDiagnosticsLine.hasSuffix(" · v2 꺼짐(HTTP 404)"), "\(group.workTickDiagnosticsLine)")

        // legacy(팀 있는 사람 · 옛 work_tick) → 옛 게이트 줄 그대로(접두 · 접미 없음).
        let legacy = makeStore(host: "v0409-diag-legacy", clock: clock)
        defer { cancelTasks(legacy) }
        #expect(!legacy.workTickRoute.isV2)
        legacy.service.workTickGate.recordSuccess(serverNow: nil, localNow: t0)
        #expect(legacy.workTickDiagnosticsLine.hasPrefix("work_tick 사용 · 성공 1회"), "\(legacy.workTickDiagnosticsLine)")
        #expect(!legacy.workTickDiagnosticsLine.contains("v2"), "\(legacy.workTickDiagnosticsLine)")
    }
}
