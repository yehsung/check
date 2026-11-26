import Foundation
import Testing
@testable import check
@testable import CheckCore

// 그룹 개편 — 맥 기기 등록(계약 판 1 §3-1 `register_device(…, p_platform)` 'macos' 허용 · §9 '기기 등록: 맥 macos').
// 검토 11-26(core · low ③): 커밋 0b13c60f 는 "맥 'macos' 등록"이라 했지만 맥에서 `registerDevice(platform: .macos)` 를 부르는 곳이
// 없었다 — 판 분포 · 푸시 판정에 새 맥이 안 잡힌다. 이 묶음은 부르는 자리(로그인 마무리)와 거르기(옛 서버 · 빌드 모름)를 결과로 잰다.
//
// 서버는 스텁(`GomokuStubProtocol` — 시험마다 고유 호스트). 시험 실행에서는 서비스의 정체(`clientIdentity`)가 nil 이라
// 머리글 · 등록이 없다 — 등록을 재는 시험은 정체를 **직접 주입**한다(기준선: 주입하지 않은 같은 흐름은 0건).

private let mdMe = "00000000-0000-0000-0000-0000000000d1"
private let mdOther = "00000000-0000-0000-0000-0000000000d2"
private let mdIdentity = AingClientIdentity(platform: .macos, build: 142, version: "0.4.0")

@MainActor
private func mdStore(_ label: String, identity: AingClientIdentity? = mdIdentity, signedIn: Bool = true,
                     function: String = #function,
                     handler: @escaping GomokuStubProtocol.Handler) -> (store: WorkTimerStore, host: String) {
    let host = "md-\(label)-\(UUID().uuidString.prefix(8))".lowercased()
    GomokuStubProtocol.register(host: host, handler: handler)
    let service = SupabaseWorkService(projectURL: URL(string: "http://\(host)")!, anonKey: "anon-test-key",
                                      session: GomokuStubProtocol.session(), clientIdentity: identity)
    let store = WorkTimerStore(service: service, environment: ["CHECK_SUPABASE_ANON_KEY": "anon-test-key"],
                               defaults: CheckTestScratch.defaults("md-" + label, function: function))
    if signedIn {
        store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: mdMe)
    }
    return (store, host)
}

private func mdCount(_ host: String) -> Int { GomokuStubProtocol.count(host: host, rpc: "register_device") }

private let mdOK = GomokuStubProtocol.Reply(body: #"{"status":"ok","device_id":"dev-1","push_prefs":{"message":true}}"#)

/// 요청이 **안 나갔음**을 말하기 전의 짧은 여유(나갔다면 이 사이에 스텁에 기록된다).
private func mdQuiet() async {
    try? await Task.sleep(for: .milliseconds(150))
}

@MainActor
@Suite("그룹 개편 — 맥 기기 등록('macos', 토큰 없음)", .serialized)
struct MacDeviceRegistrationTests {

    // 없으면: 맥이 등록을 안 하거나(판 분포에 새 맥이 0) · 토큰 키를 싣거나 · 근무 기기 id 가 아닌 값을 싣거나 · 같은 실행에서 몇 번이고
    // 다시 부르는 결함이 초록.
    @Test("등록: 'macos' · 근무 기기 id · 판 번호 · 토큰 키 없음 · 같은 사람은 다시 안 부른다 · 계정을 바꾸면 그 사람으로 한 번")
    func registersOncePerPerson() async throws {
        let rig = mdStore("once") { rpc, _, _ in rpc == "register_device" ? mdOK : nil }
        let store = rig.store
        #expect(store.hasDeviceIdentity && UUID(uuidString: store.deviceID) != nil, "전제: 근무 기기 id 가 없다")
        await store.registerMacDeviceIfDue()?.value
        #expect(mdCount(rig.host) == 1)
        let sent = try #require(GomokuStubProtocol.calls(host: rig.host, rpc: "register_device").first)
        #expect(sent.json["p_platform"] as? String == "macos")
        #expect(sent.json["p_installation_id"] as? String == store.deviceID, "설치 id 가 근무 기기 id 가 아니다")
        #expect(sent.json["p_app_build"] as? Int == 142 && sent.json["p_app_version"] as? String == "0.4.0")
        #expect(Set(sent.json.keys) == ["p_installation_id", "p_platform", "p_app_build", "p_app_version"], "맥 등록에 토큰 키가 실렸다")

        #expect(store.registerMacDeviceIfDue() == nil, "같은 사람을 이 실행에서 또 등록하려 했다")
        await mdQuiet()
        #expect(mdCount(rig.host) == 1)

        store.session = SupabaseSession(accessToken: "access-token-2", refreshToken: nil, userID: mdOther)
        await store.registerMacDeviceIfDue()?.value
        #expect(mdCount(rig.host) == 2, "기준선: 다른 사람은 자기 등록을 한 번 한다")
        #expect(store.registerMacDeviceIfDue() == nil)
    }

    // 없으면: 옛 서버(맥을 모름)가 거절할 때마다 다시 부르거나 · 화면 문구 · 로그아웃으로 번지거나, 반대로 연결 실패 한 번으로
    // 이 실행 내내 등록을 포기하는 결함이 초록.
    @Test("옛 서버: status invalid · 23514 · 함수 없음은 조용히 끝 · 연결 실패(5xx)는 10분 안에는 안 묻고 지나면 다시 묻는다")
    func oldServersSettleQuietlyTransientRetries() async throws {
        let replies: [(String, GomokuStubProtocol.Reply)] = [
            ("invalid", .init(body: #"{"status":"invalid"}"#)),
            ("check", .init(status: 400, body: #"{"code":"23514","message":"new row for relation \"client_devices\" violates check constraint \"client_devices_platform_valid\""}"#)),
            ("missing", .init(status: 404, body: #"{"code":"PGRST202","message":"Could not find the function public.register_device in the schema cache"}"#)),
        ]
        for (label, reply) in replies {
            let rig = mdStore("old-\(label)") { rpc, _, _ in rpc == "register_device" ? reply : nil }
            let before = rig.store.syncMessage
            await rig.store.registerMacDeviceIfDue()?.value
            #expect(mdCount(rig.host) == 1)
            #expect(rig.store.registerMacDeviceIfDue(now: Date().addingTimeInterval(3_600)) == nil, "\(label): 같은 답이 올 것을 다시 물었다")
            #expect(rig.store.session != nil && rig.store.syncMessage == before, "\(label): 등록 거절이 화면 · 로그인으로 번졌다")
        }

        let flaky = mdStore("flaky") { rpc, _, index in
            guard rpc == "register_device" else { return nil }
            return index == 0 ? .init(status: 503, body: #"{"message":"upstream"}"#) : mdOK
        }
        let start = Date()
        await flaky.store.registerMacDeviceIfDue(now: start)?.value
        #expect(mdCount(flaky.host) == 1)
        #expect(flaky.store.registerMacDeviceIfDue(now: start.addingTimeInterval(599)) == nil, "10분 안에 다시 물었다")
        await flaky.store.registerMacDeviceIfDue(now: start.addingTimeInterval(601))?.value
        #expect(mdCount(flaky.host) == 2, "연결 실패 한 번으로 등록을 포기했다")
        #expect(flaky.store.registerMacDeviceIfDue(now: start.addingTimeInterval(3_600)) == nil, "성공 뒤에 또 물었다")

        #expect(!WorkTimerStore.macDeviceRegistrationSettles(after: URLError(.notConnectedToInternet)))
        #expect(!WorkTimerStore.macDeviceRegistrationSettles(after: SupabaseWorkServiceError.rateLimited(retryAfterSeconds: nil)))
        #expect(WorkTimerStore.macDeviceRegistrationSettles(after: SupabaseWorkServiceError.updateRequired(message: nil)))
    }

    // 없으면: 판을 모르는 개발 빌드가 판 분포를 더럽히거나 · 로그인 전에 부르거나 · 저장을 못 한 유령 기기 id 로 행을 짓는 결함이 초록.
    @Test("0건: 빌드를 모름(개발 빌드 · 시험 실행) · 로그인 전 · 기기 신원 없음 · uuid 모양이 아님")
    func gatesSendNothing() async {
        let unknownBuild = mdStore("no-build", identity: nil) { _, _, _ in mdOK }
        #expect(unknownBuild.store.registerMacDeviceIfDue() == nil)
        let signedOut = mdStore("signed-out", signedIn: false) { _, _, _ in mdOK }
        #expect(signedOut.store.registerMacDeviceIfDue() == nil)
        let ghost = mdStore("ghost") { _, _, _ in mdOK }
        ghost.store.deviceID = ""
        #expect(ghost.store.registerMacDeviceIfDue() == nil)
        let oddID = mdStore("odd-id") { _, _, _ in mdOK }
        oddID.store.deviceID = "mac-not-a-uuid"
        #expect(oddID.store.registerMacDeviceIfDue() == nil)
        await mdQuiet()
        for host in [unknownBuild.host, signedOut.host, ghost.host, oddID.host] {
            #expect(mdCount(host) == 0)
        }
    }

    // 없으면: 등록 함수는 있는데 로그인 흐름이 부르지 않아(검토가 본 바로 그 모양) 새 맥이 어디에도 안 잡히는 결함이 초록.
    @Test("부르는 자리: 로그인 마무리가 등록을 한 번 낸다 · 기준선: 빌드를 모르는 같은 흐름은 0건")
    func signInCompletionRegisters() async {
        for (label, identity, expected) in [("signin", Optional(mdIdentity), 1), ("signin-base", nil, 0)] {
            let rig = mdStore(label, identity: identity, signedIn: false) { rpc, _, _ in rpc == "register_device" ? mdOK : nil }
            let store = rig.store
            await store.completeSignIn(SupabaseSession(accessToken: "signed-in", refreshToken: "r", userID: mdMe), email: "a@example.com")
            await store.macDeviceRegistration.task?.value
            await mdQuiet()
            store.tickerTask?.cancel()
            store.refreshTask?.cancel()
            store.pokePollTask?.cancel()
            #expect(mdCount(rig.host) == expected, "\(label): 로그인 마무리의 등록 수가 \(expected) 가 아니다")
            if expected == 1 {
                #expect(store.macDeviceRegistration.settledUserID == mdMe)
            }
        }
    }
}
