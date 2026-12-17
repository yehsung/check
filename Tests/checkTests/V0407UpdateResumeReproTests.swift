import Foundation
import Testing
@testable import check
@testable import CheckCore

// 0.4.7 업데이트 뒤 근무 이어 가기 — **두 프로세스 재현**(손으로 돌리는 재현 · 평소 스위트에서는 아무것도 하지 않는다).
//
// 평소 시험은 한 프로세스 안에서 같은 defaults 객체로 '다시 켬'을 흉내 낸다. 이 재현은 실제로 프로세스가 끝나고 새로 뜬다:
//   1단계(옛 판 · build 149 · 벽시계): 근무 1시간 → 실제 UpdateRunner.runUpgrade()(띄우기만 주입) → 앱과 같은 종료 표식 문 →
//         실제 finishWorkBeforeQuit() → 서버 표(스텁)를 파일로 남기고 **프로세스 끝**.
//   2단계(새 판 · build 150 · 벽시계 · 새 프로세스): 같은 디스크 defaults · 같은 서버 표 → 실제 activateStoredSessionOnLaunch() →
//         결과를 파일로 남긴다.
// 돌리기: CHECK_V0407_REPRO_DIR=<빈 폴더> CHECK_V0407_REPRO_PHASE=1-update|1-quit … swift test --skip-build --filter V0407UpdateResumeRepro
//         이어서 CHECK_V0407_REPRO_PHASE=2 로 한 번 더.

private let reproHost = "start-conflict-v0407-repro"
private let reproUser = "00000000-0000-0000-0000-000000000002"

private struct ReproRow: Codable {
    var id: String
    var startedAt: String
    var endedAt: String?
    var durationSeconds: Int?
}

/// 두 프로세스가 넘겨받는 defaults(1단계 끝에 적고 2단계 처음에 읽는다). 스위트 자체는 프로세스마다 `CheckTestScratch` 에 둔다
/// (~/Library/Preferences 금지 — `PreferencesLeakGateTests`). 앱이 디스크에 남긴 값을 새 프로세스가 읽는 것과 같다.
private func reproExportURL(_ dir: URL) -> URL { dir.appendingPathComponent("defaults-export.plist") }

private func reproSuitePath(_ dir: URL) -> String {
    let reproName = "v0407-repro-" + dir.lastPathComponent
    let suitePath = CheckTestScratch.suitePath(named: reproName)
    return suitePath
}

@MainActor
private func reproStore(dir: URL, build: Int) -> WorkTimerStore {
    let service = SupabaseWorkService(
        projectURL: URL(string: "http://\(reproHost)")!,
        anonKey: "anon-test-key",
        session: URLSession(configuration: .stubbed)
    )
    // 절대 경로 스위트(스크래치 — `CheckTestScratch`). 앞 프로세스가 넘긴 값이 있으면 그것으로 시작한다(2단계).
    let suitePath = reproSuitePath(dir)
    let defaults = UserDefaults(suiteName: suitePath)!
    if let saved = NSDictionary(contentsOf: reproExportURL(dir)) as? [String: Any] {
        defaults.setPersistentDomain(saved, forName: suitePath)
    }
    let store = WorkTimerStore(
        service: service,
        environment: ["CHECK_SUPABASE_ANON_KEY": "anon-test-key"],
        defaults: defaults
    )
    store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: reproUser)
    store.currentTeamID = URLProtocolStub.stubTeamID
    store.appBuildProvider = { build }
    store.updateLogLastStart = { nil }
    return store
}

@MainActor
private func drainRepro(_ store: WorkTimerStore) async {
    for _ in 0..<5 {
        await store.syncTask?.value
        if store.pendingItems.isEmpty { break }
    }
}

@Suite(.serialized)
@MainActor
struct V0407UpdateResumeReproTests {
    @Test func twoProcessUpdateRelaunch() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let dirPath = env["CHECK_V0407_REPRO_DIR"], let phase = env["CHECK_V0407_REPRO_PHASE"] else { return }
        let dir = URL(fileURLWithPath: dirPath, isDirectory: true)
        let rowsURL = dir.appendingPathComponent("rows.json")
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let line: (String) -> Void = { text in
            let url = dir.appendingPathComponent("repro.log")
            let entry = "\(iso.string(from: Date())) pid \(ProcessInfo.processInfo.processIdentifier) · \(text)\n"
            if let handle = try? FileHandle(forWritingTo: url) {
                _ = try? handle.seekToEnd(); try? handle.write(contentsOf: Data(entry.utf8)); try? handle.close()
            } else {
                try? entry.write(to: url, atomically: true, encoding: .utf8)
            }
        }

        if phase.hasPrefix("1") {
            URLProtocolStub.resetStartConflictFixture(forHost: reproHost, rows: [])
            let store = reproStore(dir: dir, build: 149)
            let start = Date().addingTimeInterval(-3_600)
            store.start(now: start)
            await drainRepro(store)
            let sessionID = try #require(store.currentSessionID)
            line("1단계(build 149): 근무 시작 \(iso.string(from: start)) 세션 \(sessionID)")
            if phase == "1-update" {
                // 업데이트 단추 — 실제 runUpgrade(brew 경로), 띄우기만 주입.
                let runner = UpdateRunner(
                    fileExists: { $0 == "/opt/homebrew/bin/brew" },
                    directoryContents: { $0 == "/opt/homebrew/Caskroom/aing-check" ? ["0.4.6"] : [] },
                    resolvePath: { $0.contains("/Caskroom/") ? "/Applications/aing-check.app" : $0 },
                    isWritable: { _ in true },
                    bundlePath: "/Applications/aing-check.app",
                    processID: ProcessInfo.processInfo.processIdentifier,
                    currentBuild: 149,
                    readState: { _ in nil },
                    clearState: { _ in },
                    spawn: { _ in true },
                    spawnDMG: { _ in false },
                    watchdogSleep: { _ in }
                )
                runner.runUpgrade()?.cancel()
                line("1단계: [업데이트] 눌림 — 업데이트를 띄움")
            } else {
                line("1단계: 업데이트 없이 앱을 끔(⌘Q)")
            }
            // 앱이 실행 때 끼우는 그 문(CheckApp.applicationDidFinishLaunching)과 같다.
            store.updateQuitProbe = { UpdateRunner.upgradeSpawnedRecently(now: Date()) }
            await store.finishWorkBeforeQuit()
            await drainRepro(store)
            let anchor = WorkTimerStore.decodeAnchorForTest(store.defaults)
            line("1단계: 종료 시퀀스가 근무를 닫음 — 대상 endedForUpdate=\(String(describing: anchor?.endedForUpdate)) fromBuild=\(String(describing: anchor?.fromBuild)) 종료 \(anchor.map { iso.string(from: $0.endedAt) } ?? "-")")
            let rows = URLProtocolStub.startConflictRows(forHost: reproHost).map {
                ReproRow(id: $0.id, startedAt: $0.startedAt, endedAt: $0.endedAt, durationSeconds: $0.durationSeconds)
            }
            try JSONEncoder().encode(rows).write(to: rowsURL)
            // 앱이 디스크에 남긴 defaults 를 다음 프로세스에 넘긴다.
            let exported = (store.defaults.persistentDomain(forName: reproSuitePath(dir)) ?? [:]) as NSDictionary
            #expect(exported.write(to: reproExportURL(dir), atomically: true), "defaults 를 넘기지 못했다")
            line("1단계: 서버 표 \(rows.map { "\($0.id) 열림=\($0.endedAt == nil)" }) — 프로세스 끝")
            store.tickerTask?.cancel(); store.refreshTask?.cancel(); store.pokePollTask?.cancel()
            return
        }

        // 2단계 — 새 프로세스 · 새 판.
        let rows = try JSONDecoder().decode([ReproRow].self, from: Data(contentsOf: rowsURL))
        URLProtocolStub.resetStartConflictFixture(forHost: reproHost, rows: rows.map {
            URLProtocolStub.StartConflictRow(id: $0.id, startedAt: $0.startedAt, endedAt: $0.endedAt, durationSeconds: $0.durationSeconds)
        })
        let store = reproStore(dir: dir, build: 150)
        defer { store.tickerTask?.cancel(); store.refreshTask?.cancel(); store.pokePollTask?.cancel() }
        let before = URLProtocolStub.requests(forHost: reproHost).count
        let launchAt = Date()
        line("2단계(build 150): 새 프로세스로 켜짐 — 대상 \(WorkTimerStore.decodeAnchorForTest(store.defaults).map { "endedForUpdate=\(String(describing: $0.endedForUpdate)) 종료 뒤 \(Int(launchAt.timeIntervalSince($0.endedAt)))초" } ?? "없음")")
        await store.activateStoredSessionOnLaunch()?.value
        await drainRepro(store)
        let now = Date()
        let after = Array(zip(URLProtocolStub.requests(forHost: reproHost), URLProtocolStub.bodies(forHost: reproHost)).dropFirst(before))
        let statusWorking = after.contains { $0.0.url?.path == "/rest/v1/work_statuses" && $0.1.contains("\"working\"") }
        let table = URLProtocolStub.startConflictRows(forHost: reproHost)
        line("2단계: 근무 중=\(store.snapshot.isWorking) 세션 \(store.currentSessionID ?? "-") 시작 \(store.startedAt.map { iso.string(from: $0) } ?? "-") 오늘 \(Int(store.todayDuration(at: now)))초 안내 \"\(store.syncMessage ?? "")\"")
        line("2단계: 서버 표 \(table.map { "\($0.id) 열림=\($0.isOpen)" }) · 새로 연 행 \(after.filter { $0.0.url?.path == "/rest/v1/work_sessions" && $0.0.httpMethod == "POST" }.count) · 근무 중 상태 보냄=\(statusWorking)")
    }
}
