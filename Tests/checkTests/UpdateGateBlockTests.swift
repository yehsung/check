import AppKit
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 그룹 개편 맥 M5 — 판 1 부트 주기 · 옛 판 막기(계약 판 1 §7-2 · §7-3 A · §13-2 ◇30·◇33·◇42, 설계 정본
// .claude/restructure-1125/mac/checkcore-group-layer.md §2-2·§2-3). 창 없이 스토어 · 뷰 모델만 잰다.
//
// 잰 것: (1) 막기 경계(내 판 < min_build · 같음 · 모름 · 로그인 전) (2) 426 → 걸쇠 → 막힘(로그아웃 안 함 · 판 정보는 허용 경로로)
// (3) 막힌 동안 근무 쓰기 · 폴링이 안 나간다(대기열은 남는다) — 풀면 같은 루프가 다시 나간다(대조) (4) 서버 함수가 없거나 응답이 없으면
// 안 막는다 (5) 부트 2xx 면 걸쇠가 풀린다(서버가 되돌림) (6) gate 'probe'·'block' 은 그 자체로 막지 않는다 (7) 다시 묻는 때
// (8) 막기 화면 문구 · 오프스크린 그림(CHECK_BLOCK_RENDER_DIR 이 있으면 PNG 를 거기 남긴다).
//
// 서버는 이 파일의 가짜(`BlockGateStub`, 호스트별 응답표)다 — 운영에 닿지 않는다. 공용 `URLProtocolStub` 은 건드리지 않는다.

// MARK: - 가짜 서버

final class BlockGateStub: URLProtocol {
    struct Reply {
        let status: Int
        let body: String
    }

    private nonisolated(unsafe) static var replies: [String: [String: Reply]] = [:]
    private nonisolated(unsafe) static var log: [String: [String]] = [:]
    private static let lock = NSLock()

    static func script(host: String, path: String, status: Int, body: String) {
        lock.lock(); defer { lock.unlock() }
        replies[host, default: [:]][path] = Reply(status: status, body: body)
    }

    static func paths(forHost host: String) -> [String] {
        lock.lock(); defer { lock.unlock() }
        return log[host] ?? []
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let host = request.url?.host ?? ""
        let path = request.url?.path ?? ""
        let reply: Reply = {
            Self.lock.lock(); defer { Self.lock.unlock() }
            Self.log[host, default: []].append(path)
            // 대본에 없는 길은 빈 성공(RPC 는 {} · 표는 []) — 막기와 상관없는 요청이 나갔는지 '센다'가 목적이다.
            return Self.replies[host]?[path] ?? Reply(status: 200, body: path.hasPrefix("/rest/v1/rpc/") ? "{}" : "[]")
        }()
        let response = HTTPURLResponse(url: request.url!, statusCode: reply.status, httpVersion: nil,
                                       headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(reply.body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

private let bootstrapPath = "/rest/v1/rpc/app_bootstrap"
private let clientReleasePath = "/rest/v1/rpc/client_release"
private let refusedBody = #"{"code":"AING_UPDATE_REQUIRED","message":"메뉴에서 새 버전으로 업데이트해 주세요","details":null,"hint":null}"#
private let missingBootstrapBody = #"{"code":"PGRST202","message":"Could not find the function public.app_bootstrap(p_build, p_platform, p_version) in the schema cache"}"#
private let missingReleaseBody = #"{"code":"PGRST202","message":"Could not find the function public.client_release(p_platform) in the schema cache"}"#

@MainActor
private func makeGateStore(host: String, build: Int? = 142, signedIn: Bool = true, userID: String = "me",
                           defaults sharedDefaults: UserDefaults? = nil,
                           function: String = #function) -> WorkTimerStore {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [BlockGateStub.self]
    let service = SupabaseWorkService(
        projectURL: URL(string: "http://\(host)")!,
        anonKey: "anon-test-key",
        session: URLSession(configuration: configuration),
        clientIdentity: build.map { AingClientIdentity(platform: .macos, build: $0, version: "0.4.0") }
    )
    let store = WorkTimerStore(
        service: service,
        environment: ["CHECK_SUPABASE_ANON_KEY": "anon-test-key"],
        // 같은 defaults 를 넘기면 '같은 맥에서 다시 켠 앱'이다(CheckTestScratch.defaults 는 만들 때 비운다 — 다시 부르지 않는다).
        defaults: sharedDefaults ?? CheckTestScratch.defaults(host, function: function),
        workspaceNotifications: nil
    )
    store.session = signedIn ? SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: userID) : nil
    return store
}

@MainActor
private func stopTasks(_ store: WorkTimerStore) {
    store.refreshTask?.cancel()
    store.tickerTask?.cancel()
    store.syncTask?.cancel()
    store.pokePollTask?.cancel()
    store.updateGate.refreshTask?.cancel()
    store.updateGate.cycleTask?.cancel()
}

private func blockOf(_ decision: UpdateGateDecision) -> UpdateBlock? {
    if case .blocked(let block) = decision { return block }
    return nil
}

/// 막기 판정을 되묻는 박자 한 번(서버를 치지 않는다).
@MainActor
private func beat(_ store: WorkTimerStore) -> UpdateBlock? {
    blockOf(store.reevaluateUpdateGate())
}

@Suite("맥 막기 — 판 1 부트 주기 · 옛 판 막기(M5)", .serialized)
@MainActor
struct UpdateGateBlockTests {
    // MARK: 1. 경계

    @Test func 내_판이_min_build_보다_낮을_때만_막는다() {
        let store = makeGateStore(host: "block-boundary")
        store.appBootstrap = AppBootstrap(status: .ok, contract: 1, mode: .legacy, gate: .off,
                                          release: .init(minBuild: 143, latestBuild: 143, latestVersion: "0.4.1"))
        let below = beat(store)
        #expect(below?.reason == .belowMinimumBuild)
        #expect(below?.minBuild == 143)
        #expect(store.isBlockedForUpdate)
        // 같음 = 통과(문지기도 '그 플랫폼 min_build 이상'을 통과시킨다 — 계약 §7-3 A).
        store.appBootstrap?.release?.minBuild = 142
        #expect(beat(store) == nil)
        #expect(!store.isBlockedForUpdate)
        store.appBootstrap?.release?.minBuild = 141
        #expect(beat(store) == nil)
    }

    @Test func 판을_모르면_판_비교로는_막지_않는다() {
        // 개발 빌드(CFBundleVersion 없음) = 정체 nil. min_build 가 아무리 높아도 판 비교로는 막지 않는다(설계 §2-3 ②).
        let store = makeGateStore(host: "block-unknown-build", build: nil)
        store.appBootstrap = AppBootstrap(status: .ok, release: .init(minBuild: 9_999))
        #expect(beat(store) == nil)
        store.updateGate.clientRelease = ClientRelease(status: "ok", platform: "macos", minBuild: 9_999)
        #expect(beat(store) == nil)
    }

    @Test func 로그인_전에는_client_release_로_판정하고_지난_사람의_부트는_쓰지_않는다() {
        let store = makeGateStore(host: "block-signed-out", signedIn: false)
        // 지난 사람의 부트(min_build 999)가 메모리에 남아 있어도 로그인 전 판정의 재료가 아니다.
        store.appBootstrap = AppBootstrap(status: .ok, release: .init(minBuild: 999))
        #expect(beat(store) == nil)
        store.updateGate.clientRelease = ClientRelease(status: "ok", platform: "macos", minBuild: 143)
        #expect(beat(store)?.reason == .belowMinimumBuild)
        store.updateGate.clientRelease = ClientRelease(status: "ok", platform: "macos", minBuild: 142)
        #expect(beat(store) == nil)
        // 옛 서버 — 'macos' 줄이 없다(unknown_platform) = 막지 않음.
        store.updateGate.clientRelease = ClientRelease(status: "unknown_platform", minBuild: 999)
        #expect(beat(store) == nil)
    }

    @Test func gate_probe_와_block_은_그_자체로는_막지_않는다() {
        // ◇42 '새 판은 gate=probe 를 off 로 본다'. block 이어도 내 판 ≥ min_build 면 문지기가 통과시킨다 — 판정은 min_build · 426 만.
        let store = makeGateStore(host: "block-gate-words")
        for gate in [GateMode.off, .probe, .block, GateMode(rawValue: "future")] {
            store.appBootstrap = AppBootstrap(status: .ok, contract: 1, mode: .group, gate: gate, release: .init(minBuild: 142))
            #expect(beat(store) == nil, "gate \(gate.rawValue) 만으로 막았다")
        }
    }

    // MARK: 2. 426 → 걸쇠 → 막힘

    @Test func 부트가_426_이면_막고_판_정보는_허용_경로로_읽고_로그아웃하지_않는다() async {
        let host = "block-426-bootstrap"
        BlockGateStub.script(host: host, path: bootstrapPath, status: 426, body: refusedBody)
        BlockGateStub.script(host: host, path: clientReleasePath, status: 200,
                             body: #"{"status":"ok","platform":"macos","min_build":150,"latest_build":150,"latest_version":"0.4.0","download_url":"https://example.invalid/a.dmg","contract":1,"mode":"group","gate":"block","server_bundle":9}"#)
        let store = makeGateStore(host: host)
        defer { stopTasks(store) }
        await store.refreshClientGate()

        #expect(store.service.updateRequiredLatch.snapshot?.message == "메뉴에서 새 버전으로 업데이트해 주세요")
        let block = store.updateGate.block
        #expect(block?.reason == .serverRefused)
        #expect(block?.serverMessage == "메뉴에서 새 버전으로 업데이트해 주세요")
        #expect(block?.latestVersion == "0.4.0", "426 직후 허용 경로(client_release)로 새 판 정보를 다시 읽지 않았다")
        // 로그아웃하지 않는다 — 세션 그대로(업데이트한 판이 같은 로그인으로 이어 쓴다).
        #expect(store.session?.userID == "me")
        #expect(BlockGateStub.paths(forHost: host) == [bootstrapPath, clientReleasePath])
    }

    @Test func 어느_요청이든_426_을_받으면_다음_박자에_막힌다() async {
        // 스토어마다 오류를 삼키는 자리가 많다 — 호출마다 잡지 않고 걸쇠를 박자에 읽는다(설계 §2-2).
        let host = "block-426-anywhere"
        BlockGateStub.script(host: host, path: "/rest/v1/rpc/my_team_invite_code", status: 426, body: refusedBody)
        let store = makeGateStore(host: host)
        #expect(beat(store) == nil)
        _ = try? await store.service.fetchMyInviteCode(accessToken: "access-token")
        #expect(store.updateGate.block == nil, "박자 전에는 화면 값이 그대로다(걸쇠만 섰다)")
        #expect(store.holdRefreshLoopForUpdateBlock(), "30초 박자가 걸쇠를 읽지 않았다")
        #expect(store.updateGate.block?.reason == .serverRefused)
        // 걸쇠는 판을 몰라도 막는다(서버가 실제로 거절 중 — 설계 §2-3 ①).
        let devStore = makeGateStore(host: "block-426-dev", build: nil)
        devStore.service.updateRequiredLatch.trip(message: nil)
        #expect(beat(devStore)?.serverMessage == nil)
        #expect(devStore.isBlockedForUpdate)
    }

    // MARK: 3. 막힌 동안 — 근무 쓰기 · 폴링 멈춤, 대기열은 남김

    @Test func 막힌_동안_근무를_열지_않고_대기열을_내보내지도_버리지도_않는다() async {
        let host = "block-work-writes"
        let store = makeGateStore(host: host)
        defer { stopTasks(store) }
        store.deviceID = "MAC-BLOCK-1126"
        store.currentTeamID = "10000000-0000-0000-0000-000000000001"
        store.membershipConfirmed = true
        let queued = PendingWorkItem(id: UUID(), operation: .stop(durationSeconds: 600),
                                     sessionID: "90000000-0000-0000-0000-0000000000b1",
                                     sessionStartedAt: Date(timeIntervalSince1970: 1_790_000_000),
                                     endedAt: Date(timeIntervalSince1970: 1_790_000_600), ownerUserID: "me")
        store.pendingItems = [queued]
        store.service.updateRequiredLatch.trip(message: "메뉴에서 새 버전으로 업데이트해 주세요")
        #expect(beat(store) != nil)

        store.start()
        #expect(store.startedAt == nil, "막힌 동안 근무가 열렸다(단축키 · 넛지 · 5분 이어 가기도 이 문을 지난다)")
        await store.retryPendingSync()
        await store.syncTask?.value
        #expect(store.pendingItems == [queued], "막힌 동안 대기열이 나갔거나 버려졌다")
        await store.localExpiryTick()
        store.membershipConfirmed = false       // 팀 재확정이 돌 조건 — 막힌 동안은 그래도 쉰다
        await store.confirmMembershipIfNeeded()
        #expect(BlockGateStub.paths(forHost: host).isEmpty, "막힌 동안 나간 요청: \(BlockGateStub.paths(forHost: host))")
        #expect(store.session != nil, "막기가 로그아웃시켰다")

        // 대조: 풀리면 **같은 부름**이 대기열을 내보낸다 — 위 '0건 · 그대로'가 막기 때문이지 시험 바닥이 죽어서가 아니다.
        store.service.updateRequiredLatch.clear()
        #expect(beat(store) == nil)
        await store.retryPendingSync()
        await store.syncTask?.value
        #expect(!BlockGateStub.paths(forHost: host).isEmpty, "풀린 뒤에도 대기열이 안 나간다")
    }

    @Test func 막힌_동안_30초_박자_본문이_통째로_쉬고_풀리면_다시_나간다() async {
        let host = "block-refresh-loop"
        let store = makeGateStore(host: host)
        defer { stopTasks(store) }
        store.deviceID = "MAC-BLOCK-LOOP"
        store.currentTeamID = "10000000-0000-0000-0000-000000000001"
        store.membershipConfirmed = true
        store.isMenuPresented = false           // 빠른 주기는 대기열이 켠다(아래 한 건) — 팝오버 경로의 토큰 업로드를 태우지 않게
        store.refreshLoopSliceSeconds = 0.02
        store.pendingItems = [PendingWorkItem(id: UUID(), operation: .stop(durationSeconds: 60),
                                              sessionID: "90000000-0000-0000-0000-0000000000b2",
                                              sessionStartedAt: Date(timeIntervalSince1970: 1_790_000_000),
                                              endedAt: Date(timeIntervalSince1970: 1_790_000_060), ownerUserID: "me")]
        store.service.updateRequiredLatch.trip(message: nil)

        store.startRefreshLoopTask(runBodyFirst: true)
        // 슬라이스 0.02초 — 0.4초면 본문 자리를 열 번 넘게 지난다.
        try? await Task.sleep(for: .milliseconds(400))
        #expect(store.isBlockedForUpdate)
        #expect(BlockGateStub.paths(forHost: host).isEmpty,
                "막힌 동안 박자 본문(대기열 · work_tick · 폴링)이 나갔다: \(BlockGateStub.paths(forHost: host))")
        #expect(store.pendingItems.count == 1)

        // 대조: 걸쇠가 풀리면(서버가 되돌림) **같은 루프**가 다음 박자부터 다시 나간다 — 위 '0건'이 루프가 죽어서가 아니다.
        store.service.updateRequiredLatch.clear()
        for _ in 0..<200 where BlockGateStub.paths(forHost: host).isEmpty {
            try? await Task.sleep(for: .milliseconds(20))
        }
        #expect(!store.isBlockedForUpdate)
        #expect(!BlockGateStub.paths(forHost: host).isEmpty, "풀린 뒤에도 박자 본문이 안 나간다")
    }

    // MARK: 4. 서버 함수가 없거나 응답이 없으면 막지 않는다

    @Test func 함수가_없는_옛_서버면_지금_화면_그대로고_막지_않는다() async {
        let host = "block-missing-functions"
        BlockGateStub.script(host: host, path: bootstrapPath, status: 404, body: missingBootstrapBody)
        BlockGateStub.script(host: host, path: clientReleasePath, status: 404, body: missingReleaseBody)
        let store = makeGateStore(host: host)
        defer { stopTasks(store) }
        await store.refreshClientGate()
        #expect(store.appBootstrap == .legacyFallback)
        #expect(store.groupGates == .legacy)
        #expect(!store.isBlockedForUpdate)

        let signedOut = makeGateStore(host: host, signedIn: false)
        await signedOut.refreshClientGate()
        #expect(signedOut.updateGate.clientRelease == nil)
        #expect(!signedOut.isBlockedForUpdate)
    }

    @Test func 응답이_없으면_새로_막지_않고_지난_값을_둔다() async {
        let host = "block-no-response"
        BlockGateStub.script(host: host, path: bootstrapPath, status: 503, body: #"{"message":"upstream"}"#)
        BlockGateStub.script(host: host, path: clientReleasePath, status: 503, body: #"{"message":"upstream"}"#)
        let store = makeGateStore(host: host)
        defer { stopTasks(store) }
        await store.refreshClientGate()
        #expect(store.appBootstrap == nil)
        #expect(!store.isBlockedForUpdate)
        // 앞서 받은 값(서버가 min_build 를 올림)이 있으면 그 값은 그대로 — 끊겼다고 풀거나 새로 막지 않는다.
        store.appBootstrap = AppBootstrap(status: .ok, release: .init(minBuild: 150))
        await store.refreshClientGate()
        #expect(store.appBootstrap?.release?.minBuild == 150)
        #expect(store.updateGate.block?.reason == .belowMinimumBuild)
    }

    // MARK: 5. 부트 2xx 면 걸쇠가 풀린다

    @Test func 부트가_2xx_로_오면_걸쇠가_풀리고_막기가_풀린다() async {
        let host = "block-bootstrap-ok"
        BlockGateStub.script(host: host, path: bootstrapPath, status: 200,
                             body: #"{"status":"ok","contract":1,"mode":"legacy","gate":"block","server_bundle":2,"release":{"min_build":100,"latest_build":142,"latest_version":"0.4.0"},"features":{"groups_ui":false,"person_work":true}}"#)
        let store = makeGateStore(host: host)
        defer { stopTasks(store) }
        store.service.updateRequiredLatch.trip(message: "메뉴에서 새 버전으로 업데이트해 주세요")
        // 로그인 전 · 426 직후에 받아 둔 판 정보(min_build 150)도 부트가 이긴다(◇42) — 남으면 되돌린 뒤에도 막힌다.
        store.updateGate.clientRelease = ClientRelease(status: "ok", platform: "macos", minBuild: 150)
        #expect(beat(store)?.reason == .serverRefused)

        await store.refreshClientGate()
        #expect(store.service.updateRequiredLatch.snapshot == nil, "2xx 부트가 걸쇠를 비우지 않았다")
        #expect(store.updateGate.clientRelease == nil)
        #expect(!store.isBlockedForUpdate)
        #expect(store.appBootstrap?.serverBundle == 2)
        #expect(store.groupGates.personWorkKeys)
        #expect(store.appBootstrap?.gate == .block, "gate block 인 서버라도 내 판이 min_build 이상이면 열린다")
    }

    // MARK: 6. 개발 빌드 · 로그아웃

    @Test func 개발_빌드는_서버에_묻지_않는다() async {
        let host = "block-dev-build"
        let store = makeGateStore(host: host, build: nil)
        defer { stopTasks(store) }
        await store.refreshClientGate()
        store.requestClientGateRefresh(.appConfigSignal)
        #expect(BlockGateStub.paths(forHost: host).isEmpty)
        #expect(store.updateGate.lastRefreshAt == nil)
    }

    @Test func 로그인_전_조회는_지난_사람의_부트를_지우고_client_release_를_묻는다() async {
        let host = "block-signed-out-refresh"
        BlockGateStub.script(host: host, path: clientReleasePath, status: 200,
                             body: #"{"status":"ok","platform":"macos","min_build":1,"latest_build":142,"contract":1,"mode":"legacy","gate":"off","server_bundle":0}"#)
        let store = makeGateStore(host: host, signedIn: false)
        defer { stopTasks(store) }
        store.appBootstrap = AppBootstrap(status: .ok, mode: .group, features: .init(groupsUi: true))
        await store.refreshClientGate()
        #expect(store.appBootstrap == nil, "로그아웃한 뒤에도 앞 사람의 그룹 문이 남았다")
        #expect(store.updateGate.clientRelease?.minBuild == 1)
        #expect(!store.isBlockedForUpdate)
        #expect(BlockGateStub.paths(forHost: host) == [clientReleasePath])
    }

    // MARK: 7. 다시 묻는 때

    @Test func 다시_묻는_때() {
        let store = makeGateStore(host: "block-due")
        let t0 = Date(timeIntervalSince1970: 1_790_000_000)
        #expect(store.clientGateRefreshDue(.beat, now: t0), "한 번도 안 물었으면 묻는다(실행 때)")
        store.updateGate.lastRefreshAt = t0
        store.updateGate.lastRefreshUserID = "me"
        #expect(!store.clientGateRefreshDue(.beat, now: t0.addingTimeInterval(299)))
        #expect(store.clientGateRefreshDue(.beat, now: t0.addingTimeInterval(300)), "5분마다")
        #expect(!store.clientGateRefreshDue(.foreground, now: t0.addingTimeInterval(59)))
        #expect(store.clientGateRefreshDue(.foreground, now: t0.addingTimeInterval(60)), "앞으로 올 때(1분 하한)")
        #expect(store.clientGateRefreshDue(.appConfigSignal, now: t0.addingTimeInterval(1)), "app_config 신호는 바로")
        #expect(!store.clientGateRefreshDue(.signedIn, now: t0.addingTimeInterval(10)), "같은 사람의 재로그인 박자는 5분 규칙")
        store.session = SupabaseSession(accessToken: "other", refreshToken: nil, userID: "someone-else")
        #expect(store.clientGateRefreshDue(.signedIn, now: t0.addingTimeInterval(10)), "계정이 바뀌면 바로")
        store.session = nil
        #expect(store.clientGateRefreshDue(.beat, now: t0.addingTimeInterval(10)), "로그아웃하면 바로(로그인 전 길로)")
    }

    // MARK: 7-2. 첫 답 전(검토 반영 — 부트는 메모리에만 있어, 실행 직후 첫 조회가 실패하면 5분 동안 legacy 로 돌았다)

    @Test func 첫_부트가_응답_없으면_5분을_기다리지_않고_다음_박자부터_다시_묻는다() async {
        let host = "block-first-answer-retry"
        BlockGateStub.script(host: host, path: bootstrapPath, status: 503, body: #"{"message":"upstream"}"#)
        let store = makeGateStore(host: host)
        defer { stopTasks(store) }
        let t0 = Date(timeIntervalSince1970: 1_790_000_000)
        let beatSeconds = WorkTimerStore.clientGateBeatInterval
        // 30초 박자 한 번(실제 길 — 때가 아니면 묻지 않는다). 건 조회가 끝날 때까지 기다린다.
        func beatAt(_ seconds: TimeInterval) async {
            store.requestClientGateRefresh(.beat, now: t0.addingTimeInterval(seconds))
            await store.updateGate.refreshTask?.value
        }
        func asked() -> Int { BlockGateStub.paths(forHost: host).filter { $0 == bootstrapPath }.count }

        #expect(store.clientGateRefreshIntervalNow == WorkTimerStore.clientGateRefreshInterval, "실패 전엔 5분 규칙")
        await beatAt(0)                 // 실행 때 첫 조회 — 망이 아직 안 붙었다
        #expect(asked() == 1)
        #expect(store.appBootstrap == nil)
        #expect(store.groupGates == .legacy)
        await beatAt(beatSeconds)       // 다음 박자 — 예전엔 5분 뒤까지 안 물었다
        #expect(asked() == 2, "첫 답 전 실패 뒤 다음 박자에 다시 안 물었다")
        // 이어 실패하면 두 배씩: 그다음 박자는 건너뛰고(50초 하한) 그다음에 묻는다.
        await beatAt(beatSeconds * 2)
        #expect(asked() == 2, "실패가 이어지는데 박자마다 두드린다")
        await beatAt(beatSeconds * 3)
        #expect(asked() == 3)
        #expect([1, 2, 3, 4, 5, 9, 40].map(WorkTimerStore.clientGateFirstAnswerRetryDelay(afterFailures:))
                    == [25, 50, 100, 200, 300, 300, 300], "늘어나는 간격 · 5분 위로는 안 간다")

        // 망이 붙어 답이 온다 → 문이 바뀐다.
        BlockGateStub.script(host: host, path: bootstrapPath, status: 200,
                             body: #"{"status":"ok","contract":1,"mode":"group","gate":"off","server_bundle":2,"features":{"groups_ui":true,"person_work":true}}"#)
        let answeredAt = beatSeconds * 3 + 100
        await beatAt(answeredAt)
        #expect(asked() == 4)
        #expect(store.groupGates.isGroupMode)
        #expect(store.groupGates.personWorkKeys)
        #expect(store.updateGate.unansweredFailures == 0)

        // 대조: 한 번 답을 받은 뒤의 실패는 지금처럼 5분 규칙이다(서버가 힘들 때 요청을 늘리지 않는다).
        BlockGateStub.script(host: host, path: bootstrapPath, status: 503, body: #"{"message":"upstream"}"#)
        await beatAt(answeredAt + WorkTimerStore.clientGateRefreshInterval)
        #expect(asked() == 5)
        #expect(store.groupGates.isGroupMode, "응답 없음이 받아 둔 문을 지웠다")
        await beatAt(answeredAt + WorkTimerStore.clientGateRefreshInterval + beatSeconds)
        #expect(asked() == 5, "답을 받은 뒤의 실패까지 짧게 다시 묻는다")
        #expect(store.clientGateRefreshIntervalNow == WorkTimerStore.clientGateRefreshInterval)

        // 사람이 바뀌면 첫 답을 다시 기다린다 — 새 사람의 실패는 다시 짧게.
        store.session = SupabaseSession(accessToken: "other", refreshToken: nil, userID: "someone-else")
        let switchedAt = answeredAt + WorkTimerStore.clientGateRefreshInterval + beatSeconds * 2
        await beatAt(switchedAt)
        #expect(asked() == 6, "계정이 바뀌었는데 바로 안 물었다")
        await beatAt(switchedAt + beatSeconds)
        #expect(asked() == 7, "새 사람의 첫 답 전 실패인데 짧게 다시 안 물었다")
    }

    @Test func 지난_문을_디스크에_남겨_다시_켠_직후_첫_답_전에도_쓴다() async {
        let host = "block-saved-gates"
        let groupAnswer = #"{"status":"ok","contract":1,"mode":"group","gate":"block","server_bundle":2,"release":{"min_build":150,"latest_build":150},"features":{"groups_ui":true,"team_chat":true,"person_work":true},"me":{"display_name_pending":true},"limits":{"teams_max":3}}"#
        BlockGateStub.script(host: host, path: bootstrapPath, status: 200, body: groupAnswer)
        let disk = CheckTestScratch.defaults(host)   // 한 맥의 설정 — 아래 '다시 켠 앱'들이 나눠 쓴다
        let first = makeGateStore(host: host, defaults: disk)
        await first.refreshClientGate()
        #expect(first.groupGates.isGroupMode)
        #expect(first.isBlockedForUpdate, "대조: 서버가 답한 min_build(150 > 142)는 막는다")
        stopTasks(first)

        // 같은 맥에서 다시 켬 — 망이 늦게 붙어 첫 조회가 응답 없음.
        BlockGateStub.script(host: host, path: bootstrapPath, status: 503, body: #"{"message":"upstream"}"#)
        let relaunched = makeGateStore(host: host, defaults: disk)
        defer { stopTasks(relaunched) }
        #expect(relaunched.groupGates.isGroupMode, "다시 켠 직후 첫 답 전에 그룹 모드 사람이 legacy 로 돈다")
        #expect(relaunched.groupGates.personWorkKeys, "첫 답 전 근무 쓰기가 팀 키로 떨어진다")
        #expect(relaunched.groupGates.groupsUI)
        #expect(relaunched.groupGates.teamChat)
        #expect(!relaunched.groupGates.globalRank, "서버가 안 연 문을 열었다")
        await relaunched.refreshClientGate()
        #expect(relaunched.groupGates.isGroupMode, "응답 없음 뒤 지난 문을 버렸다")
        // 디스크 값은 서버 답 자리에 넣지 않는다 — 내 상태(me) · 한도 · 막기 기준은 서버가 답할 때까지 모른다.
        #expect(relaunched.appBootstrap == nil)
        #expect(!relaunched.isBlockedForUpdate, "디스크에 남은 문으로 막았다(막기 기준은 남기지 않는다)")

        // 대조: 지난 문이 없는 맥(처음 실행)은 같은 서버에서 지금 화면이다 — 위 참이 디스크 덕이다.
        let fresh = makeGateStore(host: host, defaults: CheckTestScratch.defaults(host + "-fresh"))
        defer { stopTasks(fresh) }
        #expect(fresh.groupGates == .legacy)
        // 다른 사람 · 로그인 전 · 개발 빌드는 지난 문을 쓰지 않는다.
        let other = makeGateStore(host: host, userID: "someone-else", defaults: disk)
        let signedOut = makeGateStore(host: host, signedIn: false, defaults: disk)
        let devBuild = makeGateStore(host: host, build: nil, defaults: disk)
        defer { [other, signedOut, devBuild].forEach(stopTasks) }
        #expect(other.groupGates == .legacy, "앞 사람의 그룹 문이 다른 계정에 보인다")
        #expect(signedOut.groupGates == .legacy)
        #expect(devBuild.groupGates == .legacy)

        // 서버가 답하면 그 값이 이기고 디스크도 고친다 — 되돌림(switch_off)이 다음 실행에 남지 않게.
        BlockGateStub.script(host: host, path: bootstrapPath, status: 200,
                             body: #"{"status":"ok","contract":1,"mode":"legacy","gate":"off","server_bundle":2,"features":{"groups_ui":false,"person_work":true}}"#)
        await relaunched.refreshClientGate()
        #expect(!relaunched.groupGates.isGroupMode)
        #expect(!relaunched.groupGates.groupsUI)
        let third = makeGateStore(host: host, defaults: disk)
        defer { stopTasks(third) }
        #expect(!third.groupGates.isGroupMode, "되돌린 뒤 다시 켠 앱이 낡은 그룹 문을 읽는다")
        #expect(!third.groupGates.groupsUI)
        #expect(third.groupGates.personWorkKeys)
    }

    // MARK: 8. 막기 화면

    @Test func 막기_화면_문구() throws {
        let refused = try #require(blockOf(UpdateGate.decide(
            myBuild: 142, release: nil, bootstrap: nil,
            refusal: .init(message: "메뉴에서 새 버전으로 업데이트해 주세요", at: Date(timeIntervalSince1970: 0)))))
        #expect(UpdateRequiredText.message(for: refused) == "메뉴에서 새 버전으로 업데이트해 주세요")
        let below = try #require(blockOf(UpdateGate.decide(
            myBuild: 142, release: ClientRelease(status: "ok", platform: "macos", minBuild: 150), bootstrap: nil, refusal: nil)))
        // 서버 문구가 없으면 이 기기의 기본 문구(계약 ◇33 의 맥 문구와 같은 글자).
        #expect(UpdateRequiredText.message(for: below) == UpdateGate.defaultMessage(for: .macos))
        #expect(UpdateRequiredText.versionLine("v0.4.0") == "새 버전 0.4.0")
        #expect(UpdateRequiredText.versionLine("0.4.0") == "새 버전 0.4.0")
        #expect(UpdateRequiredText.versionLine(nil) == nil)
        #expect(UpdateRequiredText.versionLine("  ") == nil)
        // 영어 낱말 금지(대표 규칙) — 화면에 뜨는 글자 전부.
        let runner = UpdateRunner(fileExists: { _ in false }, isWritable: { _ in false }, bundlePath: "/Applications/aing-check.app",
                                  currentBuild: 141, clearState: { _ in }, spawn: { _ in false }, spawnDMG: { _ in false })
        var shown = [UpdateRequiredText.title, UpdateRequiredText.keepsData, UpdateRequiredText.update,
                     UpdateRequiredText.updating, UpdateRequiredText.quit, UpdateGate.defaultMessage(for: .macos),
                     UpdateRequiredText.versionLine("v0.4.0") ?? ""]
        runner.runUpgrade()
        shown.append(UpdateRequiredText.fallbackHint(runner) ?? "")
        for text in shown {
            #expect(text.range(of: "[A-Za-z]", options: .regularExpression) == nil, "영어 글자가 있다: \(text)")
        }
    }

    @Test func 막기_화면을_창_없이_그린다() throws {
        let refused = try #require(blockOf(UpdateGate.decide(
            myBuild: 142,
            release: {
                var release = ClientRelease(status: "ok", platform: "macos", minBuild: 150, latestBuild: 150)
                release.latestVersion = "0.4.0"
                return release
            }(),
            bootstrap: nil,
            refusal: .init(message: "메뉴에서 새 버전으로 업데이트해 주세요", at: Date(timeIntervalSince1970: 0)))))
        let below = try #require(blockOf(UpdateGate.decide(
            myBuild: 142, release: nil, bootstrap: AppBootstrap(status: .ok, release: .init(minBuild: 150)), refusal: nil)))
        func idleRunner() -> UpdateRunner {
            UpdateRunner(fileExists: { _ in false }, isWritable: { _ in true }, bundlePath: "/Applications/aing-check.app",
                         currentBuild: 142, clearState: { _ in }, spawn: { _ in false }, spawnDMG: { _ in false })
        }
        let failed = idleRunner()
        failed.runUpgrade()
        #expect(failed.status == .failed)

        let shots: [(String, CheckUpdateRequiredView)] = [
            ("block-server-refused", CheckUpdateRequiredView(block: refused, runner: idleRunner(), onQuit: {})),
            ("block-min-build", CheckUpdateRequiredView(block: below, runner: idleRunner(), onQuit: {})),
            ("block-update-failed", CheckUpdateRequiredView(block: refused, runner: failed, onQuit: {})),
        ]
        let outDir = ProcessInfo.processInfo.environment["CHECK_BLOCK_RENDER_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true) }
        if let outDir { try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true) }
        var heights: [String: CGFloat] = [:]
        for (name, view) in shots {
            let renderer = ImageRenderer(content: view.fixedSize(horizontal: false, vertical: true))
            renderer.scale = 2
            let image = try #require(renderer.nsImage, "\(name) 를 못 그렸다")
            let tiff = try #require(image.tiffRepresentation)
            let bitmap = try #require(NSBitmapImageRep(data: tiff))
            #expect(CGFloat(bitmap.pixelsWide) / 2 == CheckUpdateRequiredView.width, "\(name) 폭이 팝오버 폭과 다르다")
            heights[name] = CGFloat(bitmap.pixelsHigh) / 2
            if let outDir {
                let png = try #require(bitmap.representation(using: .png, properties: [:]))
                try png.write(to: outDir.appendingPathComponent("\(name).png"))
            }
        }
        // 맥 셋째 판(decl-20): 판 이름 줄은 [업데이트] 말풍선으로 가고, 서버 기본 문구('메뉴에서 …')는 제목과 같은 말이라 그리지 않는다 —
        // 두 막기는 같은 높이다. 실패했을 때만 [직접 받기] · 실패 안내 줄이 붙는다(빈 그림이 아님).
        let refusedHeight = try #require(heights["block-server-refused"])
        #expect(try #require(heights["block-min-build"]) == refusedHeight)
        #expect(try #require(heights["block-update-failed"]) > refusedHeight)
        #expect(refusedHeight < 400, "막기 화면이 팝오버 높이 예산을 넘는다: \(refusedHeight)")
    }

    // MARK: 9. 배선(소스) — 화면 · 박자 자리가 빠지면 시험 초록인 채 막기가 안 뜬다

    @Test func 팝오버_본문과_실행_배선이_막기를_지난다() throws {
        let root = CheckCoreSourceLayout.repoRoot.appendingPathComponent("Sources/check")
        func code(_ file: String) throws -> String {
            try String(contentsOf: root.appendingPathComponent(file), encoding: .utf8)
                .split(separator: "\n", omittingEmptySubsequences: false)
                .map { line -> String in
                    let s = String(line)
                    guard let range = s.range(of: "//") else { return s }
                    return String(s[..<range.lowerBound])
                }
                .joined(separator: "\n")
        }
        let app = try code("CheckApp.swift")
        #expect(app.contains("UpdateGatedMenuContent(store: appDelegate.store)"), "팝오버 본문이 막기 문지기를 안 지난다")
        #expect(app.contains("store.startClientGateCycle()"), "부트 주기가 실행 때 안 걸린다")
        #expect(app.contains("appDelegate.store.updateGate.isBlocked"), "메뉴바 점이 막기를 안 읽는다")
        let store = try code("WorkTimerStore.swift")
        #expect(store.contains("if self?.holdRefreshLoopForUpdateBlock() == true { continue }"), "30초 박자가 걸쇠를 안 읽는다")
        #expect(store.contains("requestClientGateRefresh(.signedIn)"), "로그인 · 실행 때 부트를 안 묻는다")
        #expect(try code("WorkTimerStoreSync.swift").contains("guard !isBlockedForUpdate else { return }"))
        #expect(try code("WorkTimerStorePoke.swift").contains("guard !isBlockedForUpdate else { return }"))
    }
}
