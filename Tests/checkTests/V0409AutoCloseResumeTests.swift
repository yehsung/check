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
//   · 오늘 누적이 이중으로 잡히지 않는다 · 되열지 못하면 뺀 몫을 도로 더한다(리뷰 지적 5).
//   · 제보 진단 줄이 지금 쓰는 게이트를 읽는다(S02).
//   · (리뷰 12-18) 뚜껑 · 인터넷 끊김 사이 사람이 폰에서 끝낸 근무(사유 없음)는 잇지 않는다 · 스캐빈저가 먼저 닫은 흔한 잠자기는 잇는다 ·
//     다른 기기 근무를 받아 오면 재개 대상이 끝난다 · 이 맥의 7분 정리(재실행 뒤)는 [근무 시작]이 잇지 않는다 · 서버 행 판정표.
//   · (리뷰 12-18 셋째) 7분 정리는 서버 행에 abandoned 를 남긴다 — 재실행 뒤 정리한 근무를 넛지가 0.4.8 처럼 되열고, 같은 계정
//     다른 맥이 뚜껑 닫힌 맥의 근무를 먼저 정리해도 그 맥의 [근무 시작] · 넛지가 잇는다. 사람이 끝낸 행에는 사유를 덧씌우지 않는다.
//   · (리뷰 12-18 남은 틈) 넛지 30분 재개(자동 시작 스위치 뒤)도 되열기 전에 같은 서버 행 검사를 한다 — 뚜껑 · 인터넷 끊김 사이 폰에서
//     끝낸 근무는 되열지 않고 넛지의 새 근무(지금 시각)로 떨어진다 · 사람이 아무것도 안 한 뚜껑은 예전처럼 되연다(GET 하나만 더).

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

/// **열린** 행 INSERT(새 근무)만 — 잠자기 종료가 이미 닫힌 행을 만나 내는 닫힌 행 폴백 POST(본문에 ended_at)는 세지 않는다.
private func openInserts(host: String) -> [URLRequest] {
    zip(URLProtocolStub.requests(forHost: host), URLProtocolStub.bodies(forHost: host)).filter { request, body in
        request.url?.path == "/rest/v1/work_sessions" && request.httpMethod == "POST" && !body.contains("\"ended_at\"")
    }.map(\.0)
}

private func isoString(_ date: Date) -> String { ISO8601DateFormatter().string(from: date) }

/// 근무를 열고(이 맥 · 강한 소유) 서버에 닿게 한 뒤, `lidClosed` 에 뚜껑을 닫고 `wake` 에 깨운다(5분 넘게 → 잠자기 마감).
/// 마지막 입력은 뚜껑 닫은 그 시각이다 → 마감 시각(ended_at) = lidClosed. 잠자기 종료는 **큐에 남긴 채** 돌려준다
/// (깨어난 직후 와이파이가 아직 안 붙은 모양). 돌려주는 값 = 그 세션 id.
@MainActor
private func workThenSleep(
    _ store: WorkTimerStore, clock: ACClock, start: Date = t0, lidClosed: Date, wake: Date, lastInput: Date? = nil,
    whileAsleep: (String) -> Void = { _ in }
) async -> String? {
    clock.now = start
    store.start(now: start)
    await drain(store)
    let sessionID = store.currentSessionID
    clock.now = lidClosed
    store.lastMeaningfulInputAt = lastInput ?? lidClosed
    store.handleSleep(at: lidClosed)
    // 잠든 사이 서버에서 일어나는 일(스캐빈저 마감 · 폰 [근무 종료]) — 깨어나기 전에 표를 바꾼다.
    if let canonical = sessionID.flatMap(WorkTimerStore.canonicalSessionID) { whileAsleep(canonical) }
    clock.now = wake
    store.handleWake(at: wake)
    return sessionID
}

/// 이 호스트 표에서 그 행을 닫는다(서버 cron 무신호 마감이면 사유 abandoned · 폰 [근무 종료]면 사유 없음).
private func closeRow(host: String, id: String, endedAt: Date, startedAt: Date = t0, reason: String?) {
    var rows = URLProtocolStub.startConflictRows(forHost: host)
    if let index = rows.firstIndex(where: { $0.id == id }) {
        rows[index].endedAt = isoString(endedAt)
        rows[index].durationSeconds = Int(endedAt.timeIntervalSince(startedAt))
        rows[index].autoClosedReason = reason
    }
    URLProtocolStub.resetStartConflictFixture(forHost: host, rows: rows)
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
/// `serverReason` 기본 abandoned(서버 cron). nil 이면 **폰 [근무 종료]**다 — 서버 work_phone_stop 은 사유 없이 ended_at 과
/// last_seen_at 을 그때로 찍는다(맥은 다시 붙은 뒤 그 신호가 10분 넘게 낡았으면 무신호 마감으로 읽는다).
@MainActor
private func workThenInternetDrop(
    _ store: WorkTimerStore, host: String, clock: ACClock, seen: Date, reconnect: Date, serverReason: String? = "abandoned"
) async -> String? {
    clock.now = t0
    store.start(now: t0)
    await drain(store)
    guard let sessionID = store.currentSessionID.flatMap(WorkTimerStore.canonicalSessionID) else { return nil }
    // 서버 cron(close_abandoned_work_sessions): ended_at = 마지막 신호 · 사유 abandoned.
    closeRow(host: host, id: sessionID, endedAt: seen, reason: serverReason)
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
        let todayBefore = store.todayDuration(at: press)
        clock.now = press
        store.toggle()
        await drain(store)
        // 되열지 못했다 — 이어 가며 누적에서 뺀 그 세션 몫을 도로 더했다(다음 폴링 전에도 '오늘'이 모자라지 않다 · 리뷰 지적 5).
        #expect(store.todayDuration(at: press) == todayBefore, "되열지 못한 뒤 오늘이 \(todayBefore) → \(store.todayDuration(at: press))")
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

    // MARK: - 6. (리뷰 12-18) 사람이 끝낸 근무는 잇지 않는다 · 스캐빈저가 먼저 닫은 잠자기는 잇는다

    @Test func phoneStopWhileLidClosedIsNotResumed() async throws {
        // 뚜껑 L → L+3 폰 [근무 종료](사유 없음 · ended_at L+3) → L+20 깨어남(잠자기 마감은 그 닫힌 행을 못 건드린다) → L+22 [근무 시작].
        // 그 행을 되열면 사람이 끝낸 L+3 ~ L+22 가 근무가 된다 — 누른 시각으로 새 근무, 그 행은 L+3 그대로.
        let host = "start-conflict-v0409-phone-stop-lid"
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [])
        let clock = ACClock(t0)
        let store = makeStore(host: host, clock: clock)
        defer { cancelTasks(store) }
        let lidClosed = t0.addingTimeInterval(3_600)
        let phoneStop = lidClosed.addingTimeInterval(3 * 60)
        let sessionID = try #require(await workThenSleep(
            store, clock: clock, lidClosed: lidClosed, wake: lidClosed.addingTimeInterval(20 * 60),
            whileAsleep: { id in closeRow(host: host, id: id, endedAt: phoneStop, reason: nil) }
        ))
        #expect(store.lastAutoClosedReason == .sleep, "전제: 맥은 저절로 끝났다고 믿는다")
        let press = lidClosed.addingTimeInterval(22 * 60)
        #expect(store.autoCloseResumeCandidate(now: press)?.sessionID == sessionID, "전제: 로컬 판정만으로는 잇는다")
        let todayBefore = store.todayDuration(at: press)
        clock.now = press
        store.toggle()
        #expect(store.pendingItems.last?.operation == .reopen)
        #expect(store.pendingItems.last?.autoCloseReason == .sleep, "이 길의 다시 열기는 사유(서버 행 검사 표지)를 싣는다")
        await drain(store)

        let rows = URLProtocolStub.startConflictRows(forHost: host)
        let closed = try #require(rows.first { $0.id == sessionID })
        #expect(closed.isOpen == false, "사람이 끝낸 근무를 되열었다")
        #expect(closed.endedAt == isoString(phoneStop), "사람이 끝낸 시각이 바뀌었다: \(closed)")
        #expect(closed.autoClosedReason == nil)
        #expect(rows.filter(\.isOpen).count == 1)
        #expect(openInserts(host: host).count == 2, "누른 시각으로 새 근무를 열지 않았다")
        #expect(store.startedAt == press)
        #expect(store.currentSessionID != sessionID)
        #expect(store.snapshot.isWorking)
        #expect(store.todayDuration(at: press) == todayBefore)
        #expect(store.pendingItems.isEmpty)
    }

    @Test func phoneStopDuringInternetDropIsNotResumed() async throws {
        // 인터넷 끊김 → 폰이 T 에 [근무 종료](사유 없음 · last_seen T) → 맥이 T+12 에 다시 붙어 무신호 마감으로 읽음 → T+13 [근무 시작].
        let host = "start-conflict-v0409-phone-stop-net"
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [])
        let clock = ACClock(t0)
        let store = makeStore(host: host, clock: clock)
        defer { cancelTasks(store) }
        let phoneStop = t0.addingTimeInterval(3_600)
        let sessionID = try #require(await workThenInternetDrop(
            store, host: host, clock: clock, seen: phoneStop, reconnect: phoneStop.addingTimeInterval(12 * 60), serverReason: nil
        ))
        #expect(store.lastAutoClosedReason == .abandoned, "전제: 맥은 무신호 마감으로 읽는다(신호 공백 > 10분)")
        let press = phoneStop.addingTimeInterval(13 * 60)
        #expect(store.autoCloseResumeCandidate(now: press)?.sessionID == sessionID)
        clock.now = press
        store.toggle()
        await drain(store)
        let rows = URLProtocolStub.startConflictRows(forHost: host)
        #expect(rows.first { $0.id == sessionID }?.isOpen == false, "폰에서 끝낸 근무를 되열었다")
        #expect(rows.first { $0.id == sessionID }?.endedAt == isoString(phoneStop))
        #expect(openInserts(host: host).count == 2)
        #expect(store.startedAt == press)
        #expect(store.currentSessionID != sessionID)
    }

    @Test func scavengerClosedSleepIsStillResumed() async throws {
        // 흔한 뚜껑: 10분이 지나 서버 cron 이 마지막 하트비트로 abandoned 마감 → 깨어난 맥의 잠자기 종료가 사유를 sleep 으로 고친다.
        //  (A) 마지막 하트비트가 마지막 입력(= 맥의 마감 시각 L)보다 **이르다** → 서버 끝 시각 < L(정정은 늦추지 않는다) — 그 행은
        //      `since L` 조회에 안 잡힌다. id 로 읽어 잇는다.
        //  (B) 마지막 입력이 하트비트보다 이르다 → 서버 끝 시각 > L → 정정이 L 로 당긴다. 잇는다.
        for (label, inputBeforeLid, heartbeatBeforeLid) in [("A", 0.0, 20.0), ("B", 120.0, 30.0)] {
            let host = "start-conflict-v0409-scavenged-\(label)"
            URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [])
            let clock = ACClock(t0)
            let store = makeStore(host: host, clock: clock)
            defer { cancelTasks(store) }
            let lidClosed = t0.addingTimeInterval(3_600)
            let lastInput = lidClosed.addingTimeInterval(-inputBeforeLid)
            let lastHeartbeat = lidClosed.addingTimeInterval(-heartbeatBeforeLid)
            let sessionID = try #require(await workThenSleep(
                store, clock: clock, lidClosed: lidClosed, wake: lidClosed.addingTimeInterval(20 * 60), lastInput: lastInput,
                whileAsleep: { id in closeRow(host: host, id: id, endedAt: lastHeartbeat, reason: "abandoned") }
            ))
            #expect(store.lastAutoClosedEndedAt == lastInput, "\(label): 전제 — 맥의 마감 시각은 마지막 입력")
            clock.now = lidClosed.addingTimeInterval(22 * 60)
            store.toggle()
            await drain(store)
            let rows = URLProtocolStub.startConflictRows(forHost: host)
            #expect(rows.count == 1, "\(label): 새 행이 생겼다: \(rows)")
            #expect(rows.first?.id == sessionID)
            #expect(rows.first?.isOpen == true, "\(label): 스캐빈저가 먼저 닫은 잠자기를 잇지 못했다")
            #expect(openInserts(host: host).count == 1, "\(label)")
            #expect(store.currentSessionID == sessionID, "\(label)")
            #expect(store.startedAt == t0, "\(label)")
            #expect(store.confirmedServerSessionID == sessionID, "\(label)")
        }
    }

    @Test func serverRowRuleTable() {
        // 큐 .reopen(이 길)이 되열기 전에 보는 서버 행 판정 — 유일한 판정자의 표.
        let expected = t0.addingTimeInterval(3_600)
        func row(_ ended: Date?, _ reason: String?) -> WorkSessionRow {
            WorkSessionRow(
                id: "x", userId: userID, startedAt: isoString(t0), endedAt: ended.map(isoString), durationSeconds: nil,
                autoClosedReason: reason
            )
        }
        func allows(_ row: WorkSessionRow?, _ ended: Date?, expected: Date? = expected) -> Bool {
            WorkTimerStore.autoClosedRowAllowsResume(row, rowEndedAt: ended, expectedEndedAt: expected)
        }
        #expect(!allows(nil, nil), "행 없음")
        #expect(allows(row(nil, nil), nil), "열려 있다 — 되열기는 같은 행을 돌려준다(예전과 같다)")
        #expect(!allows(row(expected, nil), expected), "사유 없음 = 사람이 끝냈다")
        #expect(!allows(row(expected, "away"), expected))
        #expect(!allows(row(expected, "long_session"), expected))
        #expect(!allows(row(expected, "weird"), expected), "모르는 사유")
        #expect(allows(row(expected, "sleep"), expected))
        #expect(allows(row(expected, "abandoned"), expected))
        let earlier = expected.addingTimeInterval(-600)
        #expect(allows(row(earlier, "sleep"), earlier), "서버 끝 시각이 이르다(스캐빈저가 먼저 닫음)")
        let withinSlack = expected.addingTimeInterval(WorkTimerStore.autoCloseResumeEndedAtSlackSeconds)
        #expect(allows(row(withinSlack, "abandoned"), withinSlack), "여유 경계")
        let late = expected.addingTimeInterval(WorkTimerStore.autoCloseResumeEndedAtSlackSeconds + 1)
        #expect(!allows(row(late, "sleep"), late), "그 뒤 다른 기기가 들고 있다 닫았다")
        #expect(!allows(row(expected, "sleep"), nil), "끝 시각을 못 읽음")
        #expect(!allows(row(expected, "sleep"), expected, expected: nil), "마감 시각 모름")
    }

    // MARK: - 7. (리뷰 12-18) 받아 온 근무는 재개 대상을 끝낸다 · 이 맥의 7분 정리(재실행 뒤)는 잇지 않는다

    @Test func adoptingAnotherDevicesSessionEndsTheTarget() async throws {
        // 뚜껑 → 폰에서 근무 시작(맥이 받아 옴) → 폰에서 끝 → 맥 [근무 시작]. 옛 세션을 '이어 간' 모양이 한순간도 서지 않는다.
        let host = "start-conflict-v0409-adopt"
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [])
        let clock = ACClock(t0)
        let store = makeStore(host: host, clock: clock)
        defer { cancelTasks(store) }
        let lidClosed = t0.addingTimeInterval(3_600)
        let sessionID = try #require(await workThenSleep(
            store, clock: clock, lidClosed: lidClosed, wake: lidClosed.addingTimeInterval(10 * 60)
        ))
        await drain(store)
        #expect(store.lastAutoClosedSessionID != nil, "전제: 재개 대상이 섰다")

        let phoneID = "90000000-0000-0000-0000-0000000000d3"
        let phoneStart = lidClosed.addingTimeInterval(11 * 60)
        var rows = URLProtocolStub.startConflictRows(forHost: host)
        rows.append(URLProtocolStub.StartConflictRow(id: phoneID, startedAt: isoString(phoneStart), endedAt: nil, durationSeconds: nil))
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: rows)
        clock.now = phoneStart.addingTimeInterval(30)
        var working = offWorkMember(todaySeconds: 3_600, lastSeenAt: clock.now)
        working.status = .working
        working.currentSessionStartedAt = phoneStart
        working.openSession = OpenSessionFact(id: phoneID, startedAt: phoneStart)
        store.teamMembers = [working]
        store.applyRemoteOwnStatus(writeGeneration: store.workStateWriteGeneration)
        #expect(store.currentSessionID == phoneID, "전제: 폰 근무를 받아 왔다")
        #expect(store.lastAutoClosedSessionID == nil, "받아 온 뒤에도 옛 세션 재개 대상이 남았다")
        #expect(store.autoCloseResumeCandidate(now: clock.now) == nil)

        // 폰에서 끝(신호 신선 → '다른 기기에서 끝냄').
        let phoneEnd = lidClosed.addingTimeInterval(15 * 60)
        closeRow(host: host, id: phoneID, endedAt: phoneEnd, startedAt: phoneStart, reason: nil)
        clock.now = phoneEnd.addingTimeInterval(20)
        store.teamMembers = [offWorkMember(todaySeconds: 3_600 + 240, lastSeenAt: phoneEnd)]
        store.applyRemoteOwnStatus(writeGeneration: store.workStateWriteGeneration)
        #expect(!store.snapshot.isWorking)

        let press = lidClosed.addingTimeInterval(16 * 60)
        clock.now = press
        store.toggle()
        // 로컬에서 곧바로 새 근무다(드레인을 기다리지 않는다) — 옛 세션 시작 시각으로 뛰지 않는다.
        #expect(store.startedAt == press, "옛 세션을 이어 간 모양으로 섰다")
        #expect(store.currentSessionID != sessionID)
        #expect(store.syncMessage != WorkTimerStore.autoCloseResumeNotice)
        #expect(store.pendingItems.map(\.operation) == [.start])
        await drain(store)
        #expect(URLProtocolStub.startConflictRows(forHost: host).first { $0.id == sessionID }?.isOpen == false)
    }

    @Test func relaunchSevenMinuteCleanupIsNotResumedByStart() async throws {
        // 근무 중 앱이 죽었다(충돌 · 강제 종료 · 전원) → 다시 켠 실행은 startedAt 이 없고 소유 id 만 남는다 → 마지막 신호 7분 뒤 이 맥이
        // 그 세션을 정리한다. 이것은 '인터넷 끊김 · 뚜껑'이 아니다 — [근무 시작]은 잇지 않는다(리뷰 지적 3).
        let host = "start-conflict-v0409-relaunch"
        let sessionID = "90000000-0000-0000-0000-0000000000e1"
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [
            URLProtocolStub.StartConflictRow(id: sessionID, startedAt: isoString(t0), endedAt: nil, durationSeconds: nil)
        ])
        let seen = t0.addingTimeInterval(3_600)
        let clock = ACClock(seen.addingTimeInterval(8 * 60))
        let store = makeStore(host: host, clock: clock)
        defer { cancelTasks(store) }
        store.claimSessionOwnership(sessionID, strength: .strong)
        #expect(store.startedAt == nil)
        let member = TeamMemberStatus(
            id: userID, name: "아잉", status: .working, updatedAt: nil, currentSessionStartedAt: t0,
            weeklyDurationSeconds: 0, todayDurationSeconds: 0, avatarURL: nil, lastSeenAt: seen,
            activeSessionID: sessionID, openSession: OpenSessionFact(id: sessionID, startedAt: t0)
        )
        await store.applyFetchedTeamStatuses(
            [member], generation: store.sessionGeneration, writeGeneration: store.workStateWriteGeneration
        )
        #expect(URLProtocolStub.startConflictRows(forHost: host).first?.isOpen == false, "전제: 7분 정리가 닫았다")
        // 서버 행에는 스캐빈저와 같은 사유가 남는다(리뷰 12-18 셋째) — [근무 시작]이 안 잇는 까닭은 사유가 아니라 계정을 안 적어서다.
        #expect(URLProtocolStub.startConflictRows(forHost: host).first?.autoClosedReason == "abandoned")
        #expect(store.lastAutoClosedReason == .abandoned)
        #expect(store.lastAutoClosedClaimStrength == .strong, "전제: 이 맥이 연 세션(강한 소유)")
        #expect(store.lastAutoClosedOwnerUserID == nil, "7분 정리가 [근무 시작] 재개 범위(계정)를 적었다")
        let press = seen.addingTimeInterval(12 * 60)
        #expect(store.canResumeRecentlyClosedSession(now: press), "대조: 30분 창(넛지 재개)은 그대로 열려 있다")
        #expect(store.autoCloseResumeCandidate(now: press) == nil)
        clock.now = press
        store.toggle()
        #expect(store.startedAt == press)
        #expect(store.currentSessionID != sessionID)
        await drain(store)
        #expect(URLProtocolStub.startConflictRows(forHost: host).first { $0.id == sessionID }?.isOpen == false)
    }

    // MARK: - 7-1. (리뷰 12-18 셋째) 7분 정리는 서버 행에 abandoned 를 남긴다

    /// 같은 계정 비근무 맥이 폴링에서 '7분 넘게 신호 없는 내 열린 세션'을 보는 스냅샷(마지막 신호 seen · 그 세션 열림).
    private func staleWorkingMember(sessionID: String, lastSeenAt: Date) -> TeamMemberStatus {
        TeamMemberStatus(
            id: userID, name: "아잉", status: .working, updatedAt: nil, currentSessionStartedAt: t0,
            weeklyDurationSeconds: 0, todayDurationSeconds: 0, avatarURL: nil, lastSeenAt: lastSeenAt,
            activeSessionID: sessionID, openSession: OpenSessionFact(id: sessionID, startedAt: t0)
        )
    }

    @Test func relaunchSevenMinuteCleanupIsResumedByTheNudgeAsIn048() async throws {
        // 근무 중 앱이 죽었다 → 다시 켠 실행의 7분 정리. [근무 시작]은 잇지 않지만(위 시험) 자동 시작 넛지는 0.4.8 처럼 그 세션을 되연다:
        // 정리가 서버 행에 abandoned 를 남겨 되열기 전 서버 행 검사를 지난다. 사유 없이 닫던 판에선 '사람이 끝낸 행'으로 막혀 새 근무였다.
        let host = "start-conflict-v0409-relaunch-nudge"
        let sessionID = "90000000-0000-0000-0000-0000000000e3"
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [
            URLProtocolStub.StartConflictRow(id: sessionID, startedAt: isoString(t0), endedAt: nil, durationSeconds: nil)
        ])
        let seen = t0.addingTimeInterval(3_600)
        let clock = ACClock(seen.addingTimeInterval(8 * 60))
        let store = makeStore(host: host, clock: clock)
        defer { cancelTasks(store) }
        store.claimSessionOwnership(sessionID, strength: .strong)
        await store.applyFetchedTeamStatuses(
            [staleWorkingMember(sessionID: sessionID, lastSeenAt: seen)],
            generation: store.sessionGeneration, writeGeneration: store.workStateWriteGeneration
        )
        let closed = try #require(URLProtocolStub.startConflictRows(forHost: host).first { $0.id == sessionID })
        #expect(closed.isOpen == false, "전제: 7분 정리가 닫았다")
        #expect(closed.autoClosedReason == "abandoned", "7분 정리가 서버 행에 사유를 남기지 않았다: \(closed)")
        #expect(closed.endedAt == isoString(seen), "끝 시각은 마지막 신호(스캐빈저와 같은 값): \(closed)")

        let nudgeAt = seen.addingTimeInterval(14 * 60)
        clock.now = nudgeAt
        let sent = try await nudgeResume(store, host: host)
        #expect(sent.map { $0.httpMethod ?? "" } == ["GET", "GET", "PATCH"], "\(sent.map { $0.httpMethod ?? "" })")
        #expect(store.currentSessionID == sessionID, "재실행 뒤 정리한 근무를 넛지가 되열지 않았다")
        #expect(store.startedAt == t0)
        #expect(store.ownsCurrentSessionStrongly, "이 맥이 연 세션 — 강도를 물려받는다")
        await drain(store)
        let rows = URLProtocolStub.startConflictRows(forHost: host)
        #expect(rows.count == 1, "새 행이 생겼다: \(rows)")
        #expect(rows.first?.isOpen == true)
        #expect(openInserts(host: host).isEmpty)
    }

    @Test func anotherMacsSevenMinuteCleanupStillLetsTheLidClosedMacResume() async throws {
        // 리뷰 12-18 셋째의 둘째 경우(정직한 뚜껑): 맥 A 가 10:00 뚜껑(마지막 하트비트도 그때) → 같은 계정 맥 B 가 10:08 켜져 폴링이
        // A 의 세션을 7분 정리로 닫는다 → A 가 10:20 깨어나 잠자기 종료(0행 → 사유 정정) → A 의 [근무 시작] / 넛지.
        // B 가 사유 없이 닫던 판에선 A 의 정정(abandoned 행만)이 그 행을 못 고쳐 두 길 다 막혔다 — 아무도 끄지 않은 공백이 통째로 빠졌다.
        for variant in ["start", "nudge"] {
            let host = "start-conflict-v0409-other-mac-cleanup-\(variant)"
            URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [])
            let clockA = ACClock(t0)
            let macA = makeStore(host: host, clock: clockA)
            defer { cancelTasks(macA) }
            macA.start(now: t0)
            await drain(macA)
            let sessionID = try #require(macA.currentSessionID.flatMap(WorkTimerStore.canonicalSessionID))
            let lidClosed = t0.addingTimeInterval(3_600)
            clockA.now = lidClosed
            macA.lastMeaningfulInputAt = lidClosed
            macA.handleSleep(at: lidClosed)

            // 맥 B(비근무 · S 를 연 적 없음): 8분 뒤 폴링이 S 를 정리한다 — 열린 행만(ended_at is null) · 사유 abandoned · 끝 = 마지막 신호.
            let clockB = ACClock(lidClosed.addingTimeInterval(8 * 60))
            let macB = makeStore(host: host, clock: clockB)
            defer { cancelTasks(macB) }
            await macB.applyFetchedTeamStatuses(
                [staleWorkingMember(sessionID: sessionID, lastSeenAt: lidClosed)],
                generation: macB.sessionGeneration, writeGeneration: macB.workStateWriteGeneration
            )
            let closedByB = try #require(URLProtocolStub.startConflictRows(forHost: host).first { $0.id == sessionID })
            #expect(closedByB.isOpen == false, "\(variant): 전제 — B 가 정리했다")
            #expect(closedByB.autoClosedReason == "abandoned", "\(variant): B 의 7분 정리가 사유를 남기지 않았다: \(closedByB)")
            #expect(closedByB.endedAt == isoString(lidClosed), "\(variant): \(closedByB)")
            #expect(macB.lastAutoClosedClaimStrength == .weak, "\(variant): B 는 S 를 연 적이 없다")
            let closePatch = zip(URLProtocolStub.requests(forHost: host), URLProtocolStub.bodies(forHost: host)).first { request, body in
                request.httpMethod == "PATCH" && body.contains("\"auto_closed_reason\":\"abandoned\"")
            }
            #expect(closePatch.map { queryItems($0.0) }?.contains(URLQueryItem(name: "ended_at", value: "is.null")) == true,
                    "\(variant): 정리 PATCH 가 열린 행만 노리지 않는다(사람이 닫은 행에 사유를 덧씌울 수 있다)")

            // A 가 깨어난다(20분 — 잠자기 유예 밖): 잠자기 종료는 0행 → 사유 정정이 abandoned 를 sleep 으로.
            let wake = lidClosed.addingTimeInterval(20 * 60)
            clockA.now = wake
            macA.handleWake(at: wake)
            await drain(macA)
            #expect(macA.lastAutoClosedReason == .sleep, "\(variant): 전제 — A 는 뚜껑으로 끝났다고 안다")
            let corrected = try #require(URLProtocolStub.startConflictRows(forHost: host).first { $0.id == sessionID })
            #expect(corrected.autoClosedReason == "sleep", "\(variant): 잠자기 정정이 B 가 닫은 행을 못 고쳤다: \(corrected)")

            let resumedAt: Date
            if variant == "start" {
                resumedAt = wake.addingTimeInterval(60)
                clockA.now = resumedAt
                macA.toggle()
            } else {
                resumedAt = wake.addingTimeInterval(5 * 60)
                clockA.now = resumedAt
                _ = try await nudgeResume(macA, host: host)
            }
            await drain(macA)
            #expect(macA.currentSessionID == sessionID, "\(variant): 다른 맥이 정리한 뚜껑 근무를 잇지 못했다")
            #expect(macA.startedAt == t0, "\(variant)")
            #expect(macA.todayDuration(at: resumedAt) == Int(resumedAt.timeIntervalSince(t0)), "\(variant): 공백이 오늘에 들지 않았다")
            let rows = URLProtocolStub.startConflictRows(forHost: host)
            #expect(rows.count == 1, "\(variant): 새 행이 생겼다: \(rows)")
            #expect(rows.first?.isOpen == true, "\(variant): 서버의 그 세션이 다시 열리지 않았다")
            #expect(openInserts(host: host).count == 1, "\(variant)")
        }
    }

    @Test func sevenMinuteCleanupNeverLabelsARowAPersonClosed() async throws {
        // 안전: 사람이 폰에서 끝낸 행(사유 없음)이 이미 닫혀 있는데 상태 행은 아직 '근무중'(낡은 신호)으로 읽힌 찢어진 폴링에서 이 맥의
        // 7분 정리가 돈다. 닫기 PATCH 는 열린 행만(0행)이고, 0행 갈래는 abandoned 사유에 정정 PATCH 를 내지 않는다(내더라도 abandoned 행만)
        // — 그 행은 사람이 끝낸 그대로다.
        let host = "start-conflict-v0409-cleanup-human-row"
        let sessionID = "90000000-0000-0000-0000-0000000000e4"
        let seen = t0.addingTimeInterval(3_600)
        let phoneStop = seen.addingTimeInterval(30)
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [
            URLProtocolStub.StartConflictRow(
                id: sessionID, startedAt: isoString(t0), endedAt: isoString(phoneStop),
                durationSeconds: Int(phoneStop.timeIntervalSince(t0)), autoClosedReason: nil
            )
        ])
        let clock = ACClock(seen.addingTimeInterval(8 * 60))
        let store = makeStore(host: host, clock: clock)
        defer { cancelTasks(store) }
        await store.applyFetchedTeamStatuses(
            [staleWorkingMember(sessionID: sessionID, lastSeenAt: seen)],
            generation: store.sessionGeneration, writeGeneration: store.workStateWriteGeneration
        )
        let sent = zip(URLProtocolStub.requests(forHost: host), URLProtocolStub.bodies(forHost: host)).filter {
            $0.0.url?.path == "/rest/v1/work_sessions" && $0.0.httpMethod == "PATCH"
        }
        #expect(!sent.isEmpty, "전제: 7분 정리가 돌았다")
        // 사유를 싣는 PATCH 는 전부 열린 행(ended_at is null)이거나 abandoned 행(auto_closed_reason=eq.abandoned)만 노린다.
        for (request, body) in sent where body.contains("\"auto_closed_reason\"") {
            let items = queryItems(request)
            #expect(
                items.contains(URLQueryItem(name: "ended_at", value: "is.null"))
                    || items.contains(URLQueryItem(name: "auto_closed_reason", value: "eq.abandoned")),
                "사람이 닫은 행까지 닿는 사유 PATCH: \(items)"
            )
        }
        let row = try #require(URLProtocolStub.startConflictRows(forHost: host).first { $0.id == sessionID })
        #expect(row.autoClosedReason == nil, "사람이 끝낸 행에 자동 마감 사유를 덧씌웠다: \(row)")
        #expect(row.endedAt == isoString(phoneStop), "사람이 끝낸 시각이 바뀌었다: \(row)")
    }

    // MARK: - 7-2. (리뷰 12-18 남은 틈) 넛지 30분 재개도 되열기 전에 같은 서버 행 검사를 한다

    /// 넛지 30분 재개(`resumeRecentlyClosedSession` — 자동 시작 스위치 뒤 · 큐 밖 왕복)를 한 번 태우고, 그 사이 work_sessions 로 나간 요청을 돌려준다.
    private func nudgeResume(_ store: WorkTimerStore, host: String) async throws -> [URLRequest] {
        let before = URLProtocolStub.requests(forHost: host).count
        let task = try #require(store.resumeRecentlyClosedSession(), "전제: 넛지 재개 대상이 서 있다")
        await task.value
        return Array(URLProtocolStub.requests(forHost: host).dropFirst(before)).filter { $0.url?.path == "/rest/v1/work_sessions" }
    }

    private func queryItems(_ request: URLRequest) -> [URLQueryItem] {
        request.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false)?.queryItems } ?? []
    }

    /// 넛지 길에 더한 GET 하나 — 그 행 하나를 id + 나로 읽고, 팀으로 넓히지 않는다(개인정보 계약의 예외 그대로).
    private func expectCloseFactsLookup(_ request: URLRequest?, sessionID: String, _ label: String) {
        let items = request.map(queryItems) ?? []
        #expect(request?.httpMethod == "GET", "\(label): 넛지 재개가 서버 행을 읽지 않았다")
        #expect(items.first { $0.name == "id" }?.value == "eq.\(sessionID)", "\(label): \(items)")
        #expect(items.first { $0.name == "user_id" }?.value == "eq.\(userID)", "\(label): \(items)")
        #expect(items.first { $0.name == "select" }?.value?.contains("auto_closed_reason") == true, "\(label): \(items)")
        #expect(!items.contains { $0.name == "team_id" }, "\(label): 팀 범위로 읽었다")
    }

    @Test func phoneStopThenNudgeDoesNotReopen() async throws {
        // 자동 시작 스위치를 켠 사람. 뚜껑을 닫은 · 인터넷이 끊긴 사이 폰에서 [근무 종료](사유 없음) → 맥으로 돌아와 5분 쓰면 넛지가 발화한다.
        // 예전엔 넛지 재개가 그 행을 되열어 사람이 끝낸 뒤의 시간이 근무가 됐다. 이제 되열지 않고, 재개 대상이 없을 때의 넛지와 같은
        // 새 근무(지금 시각)를 연다. 그 행은 사람이 끝낸 그대로(끝 시각 · 사유 없음).
        for variant in ["lid", "internet"] {
            let host = "start-conflict-v0409-nudge-phone-stop-\(variant)"
            URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [])
            let clock = ACClock(t0)
            let store = makeStore(host: host, clock: clock)
            defer { cancelTasks(store) }
            let phoneStop: Date
            let sessionID: String
            let nudgeAt: Date
            if variant == "lid" {
                let lidClosed = t0.addingTimeInterval(3_600)
                phoneStop = lidClosed.addingTimeInterval(3 * 60)
                let wake = lidClosed.addingTimeInterval(20 * 60)
                sessionID = try #require(await workThenSleep(
                    store, clock: clock, lidClosed: lidClosed, wake: wake,
                    whileAsleep: { id in closeRow(host: host, id: id, endedAt: phoneStop, reason: nil) }
                ).flatMap(WorkTimerStore.canonicalSessionID))
                #expect(store.lastAutoClosedReason == .sleep, "\(variant): 전제 — 맥은 저절로 끝났다고 믿는다")
                // 깨어난 뒤 5분을 써야 넛지가 발화한다 — 그새 잠자기 종료는 큐를 떠났다(닫힌 행이라 그 행을 못 건드린다).
                await drain(store)
                nudgeAt = wake.addingTimeInterval(5 * 60)
            } else {
                phoneStop = t0.addingTimeInterval(3_600)
                let reconnect = phoneStop.addingTimeInterval(12 * 60)
                sessionID = try #require(await workThenInternetDrop(
                    store, host: host, clock: clock, seen: phoneStop, reconnect: reconnect, serverReason: nil
                ))
                #expect(store.lastAutoClosedReason == .abandoned, "\(variant): 전제 — 맥은 무신호 마감으로 읽는다")
                nudgeAt = reconnect.addingTimeInterval(5 * 60)
            }
            clock.now = nudgeAt
            #expect(store.canResumeRecentlyClosedSession(), "\(variant): 전제 — 넛지 30분 창 안")
            let todayBefore = store.todayDuration(at: nudgeAt)

            let sent = try await nudgeResume(store, host: host)
            // 사이 세션 GET → 그 행 GET(새) 다음 되열기 PATCH 가 없다.
            #expect(sent.count >= 2, "\(variant): \(sent.map { $0.httpMethod ?? "" })")
            #expect(sent.first.map(queryItems)?.contains { $0.name == "or" } == true, "\(variant): 사이 세션 검사가 먼저가 아니다")
            expectCloseFactsLookup(sent.count > 1 ? sent[1] : nil, sessionID: sessionID, variant)
            #expect(!sent.contains { request in
                request.httpMethod == "PATCH" && queryItems(request).contains { $0.name == "id" && $0.value == "eq.\(sessionID)" }
            }, "\(variant): 사람이 끝낸 근무에 되열기 PATCH 를 냈다")
            #expect(store.lastAutoClosedSessionID == nil, "\(variant): 재개 대상이 남았다(다음 넛지가 또 되열려 든다)")
            #expect(store.startedAt == nudgeAt, "\(variant): 넛지의 새 근무(지금 시각)로 떨어지지 않았다")
            #expect(store.currentSessionID != sessionID, "\(variant)")
            #expect(store.snapshot.isWorking, "\(variant)")
            #expect(store.ownsCurrentSessionStrongly, "\(variant)")
            #expect(store.todayDuration(at: nudgeAt) == todayBefore, "\(variant): 사람이 끝낸 뒤의 시간이 오늘에 들어왔다")
            await drain(store)

            let rows = URLProtocolStub.startConflictRows(forHost: host)
            let closed = try #require(rows.first { $0.id == sessionID })
            #expect(closed.isOpen == false, "\(variant): 사람이 끝낸 근무를 되열었다")
            #expect(closed.endedAt == isoString(phoneStop), "\(variant): 사람이 끝낸 시각이 바뀌었다: \(closed)")
            #expect(closed.autoClosedReason == nil, "\(variant)")
            #expect(rows.filter(\.isOpen).count == 1, "\(variant): \(rows)")
            #expect(openInserts(host: host).count == 2, "\(variant): 새 근무를 열지 않았다")
            #expect(store.pendingItems.isEmpty, "\(variant)")
        }
    }

    @Test func honestLidCloseThenNudgeReopensAsBefore() async throws {
        // 대조: 사람이 아무것도 안 했으면 넛지 재개는 예전처럼 그 행을 되연다(같은 id · 원래 시작 · 새 행 없음). 요청은 예전 그대로에
        // 그 행 GET 하나만 더해진다 — 사이 세션 GET → 그 행 GET → 되열기 PATCH(id + user_id).
        let host = "start-conflict-v0409-nudge-honest-lid"
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [])
        let clock = ACClock(t0)
        let store = makeStore(host: host, clock: clock)
        defer { cancelTasks(store) }
        let lidClosed = t0.addingTimeInterval(3_600)
        let wake = lidClosed.addingTimeInterval(20 * 60)
        let sessionID = try #require(await workThenSleep(
            store, clock: clock, lidClosed: lidClosed, wake: wake
        ).flatMap(WorkTimerStore.canonicalSessionID))
        await drain(store)
        let row = try #require(URLProtocolStub.startConflictRows(forHost: host).first { $0.id == sessionID })
        #expect(row.autoClosedReason == "sleep" && row.endedAt == isoString(lidClosed), "전제: 잠자기 종료가 그 행을 닫았다: \(row)")
        let nudgeAt = wake.addingTimeInterval(5 * 60)
        clock.now = nudgeAt

        let sent = try await nudgeResume(store, host: host)
        #expect(sent.map { $0.httpMethod ?? "" } == ["GET", "GET", "PATCH"], "\(sent.map { $0.httpMethod ?? "" })")
        #expect(sent.first.map(queryItems)?.contains { $0.name == "or" } == true)
        expectCloseFactsLookup(sent.count > 1 ? sent[1] : nil, sessionID: sessionID, "honest")
        if sent.count > 2 {
            #expect(queryItems(sent[2]).map(\.name) == ["id", "user_id"])
            #expect(queryItems(sent[2]).first { $0.name == "id" }?.value == "eq.\(sessionID)")
        }
        #expect(store.currentSessionID == sessionID, "사람이 끝내지 않은 뚜껑을 넛지가 되열지 않았다")
        #expect(store.startedAt == t0)
        #expect(store.syncMessage == "근무 재개됨")
        #expect(store.ownsCurrentSessionStrongly)
        #expect(store.lastAutoClosedSessionID == nil)
        #expect(store.todayDuration(at: nudgeAt) == 3_600 + 25 * 60)
        await drain(store)
        let rows = URLProtocolStub.startConflictRows(forHost: host)
        #expect(rows.count == 1, "새 행이 생겼다: \(rows)")
        #expect(rows.first?.isOpen == true, "서버의 그 세션이 다시 열리지 않았다")
        #expect(openInserts(host: host).count == 1)
    }

    // MARK: - 8. 제보 진단 줄은 지금 쓰는 게이트를 읽는다(S02)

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
