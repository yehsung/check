import Foundation
import Testing
@testable import check
@testable import CheckCore

// 0.4.7 — **업데이트 단추로 다시 켜지면 근무가 저절로 이어진다**(대표 12-12, 총괄 전달 · 서버 확인:
// "… 업데이트 버튼 눌러서 한사람들은 자동으로 앱만 다시 켜주고 근무시작은 안시키잖아. 이거 근무시작도 자동으로 되고
// 근무시간 이어서 되게끔 해야겠어.").
//
// 재는 것(상태 있는 스텁 `start-conflict…` 의 work_sessions 표 — 서버가 실제로 무엇을 갖게 되는지):
//   · 업데이트가 끈 근무 + 새 판(build 큼) + 5분 안 → 그 행이 다시 열리고(새 행 0) 상태 행이 근무 중으로 간다.
//   · 그냥 끔(⌘Q) · 같은 판(업데이트 실패) · 5분 넘음 · 사용자가 먼저 끝냄 · 다른 계정 → 이어 가지 않는다.
//   · 자정을 넘겼으면 그 세션은 닫힌 채 두고 다시 켜진 시각으로 새 근무를 연다.
//   · 0.4.6 이 남긴 대상(표식 칸 없음): 업데이트 로그의 '시작' 시각과 자동 시작 억제로 가른다.
//   · 오늘 누적이 이중으로 잡히지 않는다 · 끊긴 시간은 근무에 들어간다.

private let userID = "00000000-0000-0000-0000-000000000002"
private let otherUserID = "00000000-0000-0000-0000-000000000003"
/// KST 2026-08-16 11:13:20 — 자정에서 멀다. 벽시계를 읽지 않는다.
private let t0 = Date(timeIntervalSince1970: 1_787_000_000)
private let oldBuild = 149
private let newBuild = 150

@MainActor
private func makeStore(host: String, defaults: UserDefaults, user: String = userID, build: Int? = oldBuild) -> WorkTimerStore {
    let service = SupabaseWorkService(
        projectURL: URL(string: "http://\(host)")!,
        anonKey: "anon-test-key",
        session: URLSession(configuration: .stubbed)
    )
    let store = WorkTimerStore(
        service: service,
        environment: ["CHECK_SUPABASE_ANON_KEY": "anon-test-key"],
        defaults: defaults
    )
    store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: user)
    store.currentTeamID = URLProtocolStub.stubTeamID
    store.appBuildProvider = { build }
    // 시험은 이 맥의 실제 업데이트 로그를 읽지 않는다.
    store.updateLogLastStart = { nil }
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

/// 이 맥에서 `start` 에 근무를 열고, `endAt` 에 종료 시퀀스(앱 끄기)로 닫는다. `forUpdate` 면 업데이트 단추가 띄운 업데이트의 종료다.
/// 돌려주는 값은 그 세션 id. 첫 실행은 여기서 끝난다(타이머 정리).
@MainActor
private func workThenQuit(
    host: String, defaults: UserDefaults, forUpdate: Bool,
    start: Date = t0, endAt: Date = t0.addingTimeInterval(3_600)
) async -> String? {
    let first = makeStore(host: host, defaults: defaults)
    first.start(now: start)
    await drain(first)
    let sessionID = first.currentSessionID
    first.updateQuitProbe = { forUpdate }
    first.clock = { endAt }
    // 앱의 종료 훅이 부르는 그 함수 — stop(now:) 의 기본값이 벽시계라 종료 시각을 맞추려고 아래 한 줄로 대신한다.
    first.isTerminating = true
    first.terminatingForUpdate = first.updateQuitProbe()
    first.stop(now: endAt)
    await drain(first)
    cancelTasks(first)
    return sessionID
}

/// 0.4.6 이하가 남긴 모양으로 대상을 되돌린다(새 칸 두 개를 지운다).
@MainActor
private func stripToLegacyAnchor(_ defaults: UserDefaults) throws {
    let data = try #require(defaults.data(forKey: WorkTimerStore.quickResumeAnchorKey))
    var json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    json.removeValue(forKey: "endedForUpdate")
    json.removeValue(forKey: "fromBuild")
    defaults.set(try JSONSerialization.data(withJSONObject: json), forKey: WorkTimerStore.quickResumeAnchorKey)
}

@Suite(.serialized)
@MainActor
struct V0407UpdateResumeTests {
    // MARK: - 1. 업데이트로 다시 켜짐 → 그 세션이 이어진다

    @Test func updateRelaunchReopensTheSameSessionAndShowsWorking() async throws {
        let host = "start-conflict-v0407-update"
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [])
        let defaults = freshDefaults()
        let sessionID = try #require(await workThenQuit(host: host, defaults: defaults, forUpdate: true))
        let ended = t0.addingTimeInterval(3_600)
        let anchor = try #require(WorkTimerStore.decodeAnchorForTest(defaults))
        #expect(anchor.endedForUpdate == true)
        #expect(anchor.fromBuild == oldBuild)
        #expect(URLProtocolStub.startConflictRows(forHost: host).first?.isOpen == false, "종료 시퀀스가 서버 세션을 닫지 않았다")

        let second = makeStore(host: host, defaults: defaults, build: newBuild)
        defer { cancelTasks(second) }
        let relaunch = ended.addingTimeInterval(40)
        #expect(second.resumeWorkAfterUpdateIfNeeded(now: relaunch))
        #expect(second.currentSessionID == sessionID)
        #expect(second.startedAt == t0, "원래 시작 시각에서 이어지지 않았다")
        #expect(second.snapshot.isWorking)
        #expect(second.syncMessage == WorkTimerStore.updateResumeNotice)
        // 끊긴 40초도 근무다(#d_OQQIDcSTtqLp) — 오늘은 원래 시작부터 지금까지 한 덩어리.
        #expect(second.todayDuration(at: relaunch) == 3_600 + 40)
        let requestsBefore = URLProtocolStub.requests(forHost: host).count
        await drain(second)

        let rows = URLProtocolStub.startConflictRows(forHost: host)
        #expect(rows.count == 1, "새 행이 생겼다: \(rows)")
        #expect(rows.first?.id == sessionID)
        #expect(rows.first?.isOpen == true, "서버의 그 세션이 다시 열리지 않았다")
        #expect(openInserts(host: host).count == 1)
        #expect(second.ownsCurrentSessionStrongly, "이어 간 세션의 강한 소유가 끊겼다(하트비트가 멈춘다)")
        // 그룹 현황: 다시 연 뒤 상태 행이 근무 중으로 간다.
        let after = Array(zip(URLProtocolStub.requests(forHost: host), URLProtocolStub.bodies(forHost: host)).dropFirst(requestsBefore))
        #expect(after.contains { $0.0.url?.path == "/rest/v1/work_statuses" && $0.1.contains("\"working\"") },
                "다시 연 뒤 근무 중 상태를 보내지 않았다(그룹 현황에 쉬는 중으로 남는다)")
        // 실행당 한 번이다.
        #expect(!second.resumeWorkAfterUpdateIfNeeded(now: relaunch.addingTimeInterval(1)))
    }

    @Test func launchActivationRunsTheResume() async throws {
        // 실제 실행 길: 앱이 켜지며 부르는 저장 세션 활성화 → 서버 상태를 받은 뒤 이어 가기 판정.
        let host = "start-conflict-v0407-launch"
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [])
        let defaults = freshDefaults()
        let sessionID = try #require(await workThenQuit(host: host, defaults: defaults, forUpdate: true))
        let second = makeStore(host: host, defaults: defaults, build: newBuild)
        defer { cancelTasks(second) }
        let relaunch = t0.addingTimeInterval(3_600 + 25)
        second.clock = { relaunch }
        let task = try #require(second.activateStoredSessionOnLaunch(), "실행 활성화가 돌지 않았다")
        await task.value
        #expect(second.didEvaluateUpdateResume)
        #expect(second.currentSessionID == sessionID, "실행 활성화 끝에서 업데이트 전 근무를 잇지 않았다")
        #expect(second.startedAt == t0)
        await drain(second)
        #expect(URLProtocolStub.startConflictRows(forHost: host).first?.isOpen == true)
        #expect(URLProtocolStub.startConflictRows(forHost: host).count == 1)
    }

    @Test func exactlyFiveMinutesStillResumes() async throws {
        let host = "start-conflict-v0407-edge"
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [])
        let defaults = freshDefaults()
        let sessionID = try #require(await workThenQuit(host: host, defaults: defaults, forUpdate: true))
        let second = makeStore(host: host, defaults: defaults, build: newBuild)
        defer { cancelTasks(second) }
        #expect(second.resumeWorkAfterUpdateIfNeeded(now: t0.addingTimeInterval(3_600 + WorkTimerStore.quickResumeWindowSeconds)))
        #expect(second.currentSessionID == sessionID)
    }

    // MARK: - 2. 이어 가지 않는 경우

    @Test func plainQuitDoesNotResume() async throws {
        // ⌘Q · 메뉴 [앱 종료] — 업데이트가 끈 것이 아니다. 대상은 남아 [근무 시작]의 5분 이어 가기로는 쓰인다.
        let host = "start-conflict-v0407-quit"
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [])
        let defaults = freshDefaults()
        let sessionID = try #require(await workThenQuit(host: host, defaults: defaults, forUpdate: false))
        #expect(WorkTimerStore.decodeAnchorForTest(defaults)?.endedForUpdate == false)
        let second = makeStore(host: host, defaults: defaults, build: newBuild)
        defer { cancelTasks(second) }
        #expect(!second.resumeWorkAfterUpdateIfNeeded(now: t0.addingTimeInterval(3_600 + 60)))
        #expect(second.startedAt == nil)
        #expect(second.quickResumeAnchor()?.sessionID == sessionID, "판정이 손으로 이어 가기 대상까지 지웠다")
        #expect(URLProtocolStub.startConflictRows(forHost: host).first?.isOpen == false)
    }

    @Test func failedUpdateSameBuildDoesNotResume() async throws {
        let host = "start-conflict-v0407-samebuild"
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [])
        let defaults = freshDefaults()
        _ = try #require(await workThenQuit(host: host, defaults: defaults, forUpdate: true))
        let second = makeStore(host: host, defaults: defaults, build: oldBuild)
        defer { cancelTasks(second) }
        #expect(!second.resumeWorkAfterUpdateIfNeeded(now: t0.addingTimeInterval(3_600 + 60)))
        #expect(second.startedAt == nil)
        // build 를 모르는 실행(개발 빌드)도 이어 가지 않는다.
        let third = makeStore(host: host, defaults: defaults, build: nil)
        defer { cancelTasks(third) }
        #expect(!third.resumeWorkAfterUpdateIfNeeded(now: t0.addingTimeInterval(3_600 + 60)))
    }

    @Test func relaunchAfterFiveMinutesDoesNotResume() async throws {
        let host = "start-conflict-v0407-late"
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [])
        let defaults = freshDefaults()
        _ = try #require(await workThenQuit(host: host, defaults: defaults, forUpdate: true))
        let second = makeStore(host: host, defaults: defaults, build: newBuild)
        defer { cancelTasks(second) }
        #expect(!second.resumeWorkAfterUpdateIfNeeded(now: t0.addingTimeInterval(3_600 + WorkTimerStore.quickResumeWindowSeconds + 1)))
        #expect(second.startedAt == nil)
        #expect(openInserts(host: host).count == 1, "늦게 켠 실행이 새 근무를 열었다")
    }

    @Test func userEndedWorkBeforeUpdateDoesNotResume() async throws {
        // 사용자가 [근무 종료]를 누른 뒤 업데이트 → 종료 시퀀스는 닫을 근무가 없다. 대상은 수동 종료의 것(표식 false).
        let host = "start-conflict-v0407-manual"
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [])
        let defaults = freshDefaults()
        let first = makeStore(host: host, defaults: defaults)
        first.start(now: t0)
        await drain(first)
        first.stop(now: t0.addingTimeInterval(3_600))
        await drain(first)
        first.updateQuitProbe = { true }
        await first.finishWorkBeforeQuit()
        cancelTasks(first)
        #expect(WorkTimerStore.decodeAnchorForTest(defaults)?.endedForUpdate == false)

        let second = makeStore(host: host, defaults: defaults, build: newBuild)
        defer { cancelTasks(second) }
        #expect(!second.resumeWorkAfterUpdateIfNeeded(now: t0.addingTimeInterval(3_600 + 60)))
        #expect(second.startedAt == nil)
    }

    @Test func anotherAccountDoesNotResume() async throws {
        let host = "start-conflict-v0407-account"
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [])
        let defaults = freshDefaults()
        _ = try #require(await workThenQuit(host: host, defaults: defaults, forUpdate: true))
        let second = makeStore(host: host, defaults: defaults, user: otherUserID, build: newBuild)
        defer { cancelTasks(second) }
        #expect(!second.resumeWorkAfterUpdateIfNeeded(now: t0.addingTimeInterval(3_600 + 60)))
        #expect(second.startedAt == nil)
    }

    @Test func alreadyWorkingDoesNothing() async throws {
        // 그새 다른 기기의 근무를 흡수해 이미 근무 중이면 건드리지 않는다.
        let host = "start-conflict-v0407-working"
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [])
        let defaults = freshDefaults()
        _ = try #require(await workThenQuit(host: host, defaults: defaults, forUpdate: true))
        let second = makeStore(host: host, defaults: defaults, build: newBuild)
        defer { cancelTasks(second) }
        second.startedAt = t0.addingTimeInterval(3_620)
        #expect(!second.resumeWorkAfterUpdateIfNeeded(now: t0.addingTimeInterval(3_600 + 60)))
        #expect(second.startedAt == t0.addingTimeInterval(3_620))
        second.startedAt = nil
    }

    // MARK: - 3. 자정을 넘김 → 새 근무

    @Test func acrossKoreanMidnightStartsAFreshSession() async throws {
        let host = "start-conflict-v0407-midnight"
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [])
        let defaults = freshDefaults()
        let nextMidnight = TeamWeeklyGoal.koreanDayStart(for: t0).addingTimeInterval(86_400)
        let quitAt = nextMidnight.addingTimeInterval(-60)
        let sessionID = try #require(await workThenQuit(
            host: host, defaults: defaults, forUpdate: true, start: quitAt.addingTimeInterval(-3_600), endAt: quitAt))
        let second = makeStore(host: host, defaults: defaults, build: newBuild)
        defer { cancelTasks(second) }
        let relaunch = nextMidnight.addingTimeInterval(90)
        #expect(second.resumeWorkAfterUpdateIfNeeded(now: relaunch))
        #expect(second.currentSessionID != sessionID)
        #expect(second.startedAt == relaunch)
        #expect(second.syncMessage == WorkTimerStore.updateRestartNotice)
        await drain(second)
        let rows = URLProtocolStub.startConflictRows(forHost: host)
        #expect(rows.count == 2)
        #expect(rows.first { $0.id == sessionID }?.isOpen == false, "어제 세션을 자정 너머로 되열었다")
    }

    // MARK: - 4. 0.4.6 이 남긴 대상(표식 칸 없음)

    @Test func legacyAnchorWithUpdateLogResumes() async throws {
        let host = "start-conflict-v0407-legacy"
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [])
        let defaults = freshDefaults()
        let ended = t0.addingTimeInterval(3_600)
        let sessionID = try #require(await workThenQuit(host: host, defaults: defaults, forUpdate: false))
        try stripToLegacyAnchor(defaults)
        #expect(WorkTimerStore.decodeAnchorForTest(defaults)?.endedForUpdate == nil)

        let second = makeStore(host: host, defaults: defaults, build: newBuild)
        defer { cancelTasks(second) }
        // 0.4.6 의 [업데이트]가 2분 전에 스크립트를 띄웠다(로그 '시작' 줄).
        second.updateLogLastStart = { ended.addingTimeInterval(-120) }
        #expect(second.resumeWorkAfterUpdateIfNeeded(now: ended.addingTimeInterval(30)))
        #expect(second.currentSessionID == sessionID)
        await drain(second)
        #expect(URLProtocolStub.startConflictRows(forHost: host).count == 1)
        #expect(URLProtocolStub.startConflictRows(forHost: host).first?.isOpen == true)
    }

    @Test func legacyAnchorWithoutUpdateLogDoesNotResume() async throws {
        let host = "start-conflict-v0407-legacy-nolog"
        URLProtocolStub.resetStartConflictFixture(forHost: host, rows: [])
        let defaults = freshDefaults()
        let ended = t0.addingTimeInterval(3_600)
        _ = try #require(await workThenQuit(host: host, defaults: defaults, forUpdate: false))
        try stripToLegacyAnchor(defaults)
        for start in [nil, ended.addingTimeInterval(60), ended.addingTimeInterval(-UpdateRelaunchResume.legacyLookbackSeconds - 1)] {
            let store = makeStore(host: host, defaults: defaults, build: newBuild)
            defer { cancelTasks(store) }
            store.updateLogLastStart = { start }
            #expect(!store.resumeWorkAfterUpdateIfNeeded(now: ended.addingTimeInterval(30)), "로그 시작 \(String(describing: start))")
            #expect(store.startedAt == nil)
        }
    }

    @Test func legacyJudgeRules() {
        let ended = t0
        let legacy = QuickResumeAnchor(
            sessionID: "s", sessionStartedAt: t0.addingTimeInterval(-3_600), endedAt: ended,
            closedTodaySeconds: 3_600, closedDayStart: TeamWeeklyGoal.koreanDayStart(for: ended),
            ownerUserID: userID, teamID: nil
        )
        let judge = { (suppressed: Bool, start: Date?) in
            UpdateRelaunchResume.endedByUpdate(anchor: legacy, currentBuild: newBuild, autoStartSuppressed: suppressed, lastUpdateStartedAt: start)
        }
        #expect(judge(false, ended.addingTimeInterval(-60)))
        #expect(judge(false, ended))
        #expect(judge(false, ended.addingTimeInterval(1)), "같은 초에 잘려 적힌 '시작'을 놓쳤다")
        #expect(judge(false, ended.addingTimeInterval(-UpdateRelaunchResume.legacyLookbackSeconds)))
        #expect(!judge(true, ended.addingTimeInterval(-60)), "수동 종료(자동 시작 억제) 뒤에 이어 갔다")
        #expect(!judge(false, nil))
        #expect(!judge(false, ended.addingTimeInterval(10)), "종료 뒤에 띄운 업데이트를 근거로 삼았다")
        #expect(!judge(false, ended.addingTimeInterval(-UpdateRelaunchResume.legacyLookbackSeconds - 1)))
        // 새 판의 표식은 로그를 보지 않는다.
        var marked = legacy
        marked.endedForUpdate = false
        #expect(!UpdateRelaunchResume.endedByUpdate(anchor: marked, currentBuild: newBuild, autoStartSuppressed: false, lastUpdateStartedAt: ended))
        marked.endedForUpdate = true
        marked.fromBuild = oldBuild
        #expect(UpdateRelaunchResume.endedByUpdate(anchor: marked, currentBuild: newBuild, autoStartSuppressed: true, lastUpdateStartedAt: nil))
        #expect(!UpdateRelaunchResume.endedByUpdate(anchor: marked, currentBuild: oldBuild, autoStartSuppressed: false, lastUpdateStartedAt: nil))
        marked.fromBuild = nil
        #expect(!UpdateRelaunchResume.endedByUpdate(anchor: marked, currentBuild: newBuild, autoStartSuppressed: false, lastUpdateStartedAt: nil))
    }

    // MARK: - 5. 업데이트 로그 읽기 (0.4.6 스크립트가 적는 그대로)

    @Test func updateLogStartLinesParse() throws {
        let seoul = try #require(TimeZone(identifier: "Asia/Seoul"))
        let log = """
        [aing-check-update] ---- brew 업데이트 시작 2026-12-11T09:00:00
        [aing-check-update] 미리 받기: 3초 · 성공(0.4.5)
        [aing-check-update] ---- 시작 2026-12-12T15:01:02 → /Applications/aing-check.app
        [aing-check-update] 받음: 66882781 bytes
        ==> Upgrading 1 outdated package:
        [aing-check-update] ---- brew 업데이트 시작 2026-12-12T15:20:30
        ==> Moving App 'aing-check.app' to '/Applications/aing-check.app'
        """
        let last = try #require(UpdateRelaunchResume.lastUpdateStart(inLog: log, timeZone: seoul))
        // 2026-12-12 15:20:30 KST = 06:20:30 UTC
        #expect(last == ISO8601DateFormatter().date(from: "2026-12-12T06:20:30Z"))
        let dmgOnly = "[aing-check-update] ---- 시작 2026-12-12T15:01:02 → /Users/me/Applications/aing-check.app\n[aing-check-update] ---- 완료"
        #expect(UpdateRelaunchResume.lastUpdateStart(inLog: dmgOnly, timeZone: seoul) == ISO8601DateFormatter().date(from: "2026-12-12T06:01:02Z"))
        #expect(UpdateRelaunchResume.lastUpdateStart(inLog: "", timeZone: seoul) == nil)
        #expect(UpdateRelaunchResume.lastUpdateStart(inLog: "[aing-check-update] ---- 완료\n시작 2026-12-12T15:01:02", timeZone: seoul) == nil)
    }

    @Test func updateLogTailReadsOnlyTheEnd() throws {
        // 덧붙이기 로그가 커도 끝만 읽는다 — 끝 64KB 밖의 '시작'은 보지 않는다.
        let url = CheckTestScratch.root.appendingPathComponent("v0407-update-\(UUID().uuidString).log")
        var text = "[aing-check-update] ---- brew 업데이트 시작 2026-01-01T00:00:00\n"
        text += String(repeating: "==> 긴 brew 출력 줄 ··· 0123456789\n", count: 4_000)
        try text.write(to: url, atomically: true, encoding: .utf8)
        #expect(UpdateRelaunchResume.lastUpdateStart(logPath: url.path) == nil)
        let handle = try FileHandle(forWritingTo: url)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data("[aing-check-update] ---- 시작 2026-12-12T15:01:02 → /Applications/aing-check.app\n".utf8))
        try handle.close()
        #expect(UpdateRelaunchResume.lastUpdateStart(logPath: url.path) != nil)
        #expect(UpdateRelaunchResume.lastUpdateStart(logPath: url.path + ".none") == nil)
    }

    // MARK: - 6. 업데이트 단추 표식 · 연결

    @Test func runUpgradeMarksTheSpawnOnlyWhenItSpawns() {
        let runner = UpdateRunner(
            fileExists: { $0 == "/opt/homebrew/bin/brew" },
            directoryContents: { $0 == "/opt/homebrew/Caskroom/aing-check" ? ["0.4.6"] : [] },
            resolvePath: { $0.contains("/Caskroom/") ? "/Applications/aing-check.app" : $0 },
            isWritable: { _ in true },
            bundlePath: "/Applications/aing-check.app",
            processID: 4242,
            currentBuild: oldBuild,
            readState: { _ in nil },
            clearState: { _ in },
            spawn: { _ in false },
            spawnDMG: { _ in false },
            watchdogSleep: { _ in }
        )
        UpdateRunner.lastUpgradeSpawnedAt = nil
        runner.runUpgrade()
        #expect(UpdateRunner.lastUpgradeSpawnedAt == nil, "띄우지 못한 업데이트를 표식으로 남겼다")
        let spawning = UpdateRunner(
            fileExists: { $0 == "/opt/homebrew/bin/brew" },
            directoryContents: { $0 == "/opt/homebrew/Caskroom/aing-check" ? ["0.4.6"] : [] },
            resolvePath: { $0.contains("/Caskroom/") ? "/Applications/aing-check.app" : $0 },
            isWritable: { _ in true },
            bundlePath: "/Applications/aing-check.app",
            processID: 4242,
            currentBuild: oldBuild,
            readState: { _ in nil },
            clearState: { _ in },
            spawn: { _ in true },
            spawnDMG: { _ in false },
            watchdogSleep: { _ in }
        )
        let task = spawning.runUpgrade()
        task?.cancel()
        let at = UpdateRunner.lastUpgradeSpawnedAt
        #expect(at != nil)
        if let at {
            #expect(UpdateRunner.upgradeSpawnedRecently(now: at.addingTimeInterval(60)))
            #expect(UpdateRunner.upgradeSpawnedRecently(now: at.addingTimeInterval(UpdateRunner.updateQuitLookbackSeconds)))
            #expect(!UpdateRunner.upgradeSpawnedRecently(now: at.addingTimeInterval(UpdateRunner.updateQuitLookbackSeconds + 1)))
            #expect(!UpdateRunner.upgradeSpawnedRecently(now: at.addingTimeInterval(-5)))
        }
        UpdateRunner.lastUpgradeSpawnedAt = nil
    }

    @Test func finishWorkBeforeQuitAsksTheProbeEvenWhenIdle() async {
        let store = makeStore(host: "start-conflict-v0407-probe", defaults: freshDefaults())
        defer { cancelTasks(store) }
        var asked = 0
        store.updateQuitProbe = { asked += 1; return true }
        await store.finishWorkBeforeQuit()
        #expect(asked == 1)
        #expect(store.terminatingForUpdate)
    }

    @Test func wiringSourceContract() throws {
        let app = V0317ShopTests.stripped(try V0317ShopTests.source("CheckApp.swift"))
        #expect(app.contains("store.updateQuitProbe = { UpdateRunner.upgradeSpawnedRecently(now: Date()) }"),
                "앱이 업데이트 종료 표식 문을 끼우지 않는다 — 새 판이 업데이트로 끝난 근무를 모른다")
        let auth = V0317ShopTests.stripped(try V0317ShopTests.source("WorkTimerStoreAuth.swift"))
        #expect(auth.contains("await refreshTeamStatus() guard generation == sessionGeneration else { return } resumeWorkAfterUpdateIfNeeded() startStatusRefreshLoop()"),
                "실행 첫 활성화가 서버 상태를 받은 뒤 업데이트 이어 가기를 판정하지 않는다")
        let store = V0317ShopTests.stripped(try V0317ShopTests.source("WorkTimerStore.swift"))
        #expect(store.contains("isTerminating = true terminatingForUpdate = updateQuitProbe() guard session != nil, startedAt != nil, !adoptedRemoteSession else { return } stop()"),
                "종료 시퀀스가 stop() 전에 업데이트 종료인지 묻지 않는다")
        let runner = V0317ShopTests.stripped(try V0317ShopTests.source("CheckUpdateCheck.swift"))
        #expect(runner.contains("Self.lastUpgradeSpawnedAt = Date() progress = .unknown status = .running"))
    }

    // MARK: - 7. 디스크 계약 — 옛 대상도 읽힌다

    @Test func anchorRoundTripsAndLegacyStillDecodes() throws {
        let anchor = QuickResumeAnchor(
            sessionID: "s1", sessionStartedAt: t0, endedAt: t0.addingTimeInterval(60), closedTodaySeconds: 60,
            closedDayStart: TeamWeeklyGoal.koreanDayStart(for: t0), ownerUserID: userID, teamID: "team",
            endedForUpdate: true, fromBuild: oldBuild
        )
        let decoded = try JSONDecoder().decode(QuickResumeAnchor.self, from: JSONEncoder().encode(anchor))
        #expect(decoded == anchor)
        var json = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(anchor)) as? [String: Any])
        json.removeValue(forKey: "endedForUpdate")
        json.removeValue(forKey: "fromBuild")
        let legacy = try JSONDecoder().decode(QuickResumeAnchor.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(legacy.endedForUpdate == nil)
        #expect(legacy.fromBuild == nil)
        #expect(legacy.sessionID == "s1")
    }
}

extension WorkTimerStore {
    /// 시험용: defaults 에 남은 이어 가기 대상을 그대로 읽는다.
    static func decodeAnchorForTest(_ defaults: UserDefaults) -> QuickResumeAnchor? {
        guard let data = defaults.data(forKey: quickResumeAnchorKey) else { return nil }
        return try? JSONDecoder().decode(QuickResumeAnchor.self, from: data)
    }
}
