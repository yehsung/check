import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.20 · 명세 15 · 계약 §7-2 · §7-3 A〕 옛 판 막기 — 426 `AING_UPDATE_REQUIRED` 걸쇠 · 최소 빌드(client_release · app_bootstrap.release) ·
/// 다시 확인(앞으로 올 때 · 5분 · app_config · 426 직후 · [다시 확인]). 로그아웃하지 않는다.
@MainActor
@Suite(.serialized) struct V1020UpdateGateTests {
    static let refusal = #"{"code":"AING_UPDATE_REQUIRED","message":"새 버전으로 업데이트해야 쓸 수 있어요. 앱스토어에서 업데이트해 주세요."}"#

    @MainActor
    struct Harness {
        let host: String
        let storage: AingSharedStorage
        let vault: InMemoryTokenVault
        let service: SupabaseWorkService
        let session: MobileSessionStore
        let rpc: BaseLockedBox<[String: MobileStubResponse]>

        func count(_ name: String) -> Int { baseRequests(host: host).filter { $0.rpcName == name }.count }
        func settle() async {
            await session.pendingDeviceRegistration?.value
            await session.pendingProfileRefresh?.value
            await session.pendingBootstrap?.value
            await session.pendingServerGateCheck?.value
        }
        func tearDown() { BaseStub.tearDown(host: host, storage: storage) }
    }

    func makeHarness(_ label: String, rpc: [String: MobileStubResponse] = [:]) -> Harness {
        let host = BaseStub.makeHost(label)
        let box = BaseLockedBox(rpc)
        MobileStubURLProtocol.register(host: host) { request in
            if let name = request.rpcName, let custom = box.get()[name] { return custom }
            switch request.rpcName {
            case "client_release": return BaseStub.releaseOK
            case "register_device": return BaseStub.registerOK
            default: break
            }
            if request.path == "/rest/v1/memberships" { return BaseStub.membershipOK }
            return .missingFunction(request.path)
        }
        let storage = BaseStub.makeStorage()
        let vault = InMemoryTokenVault()
        vault.write(BaseStub.jwt(exp: MobileClock.demoInstant.addingTimeInterval(3600), salt: label), key: AingKeychain.accessTokenKey)
        vault.write("r1", key: AingKeychain.refreshTokenKey)
        storage.defaults.set("user-1", forKey: AingSharedKeys.userID)
        let service = BaseStub.makeService(host: host)
        let session = MobileSessionStore(service: service, vault: vault, storage: storage, appInfo: BaseStub.appInfo,
                                         installationID: "11111111-2222-4333-8444-555555555555", clock: BaseTestClock().clock)
        session.clientReleaseTimeoutSeconds = 0
        return Harness(host: host, storage: storage, vault: vault, service: service, session: session, rpc: box)
    }

    @Test("로그인 상태에서 요청 하나가 426 을 받으면 곧바로 막는다(서버 문구) · 로그아웃하지 않는다 · 426 직후 바퀴는 풀지 않는다 · [다시 확인]으로 서버가 되돌렸으면 풀린다")
    func refusalBlocksWithoutSigningOut() async throws {
        let h = makeHarness("gate-426")
        defer { h.tearDown() }
        var blocked = 0
        var signedIn = 0
        h.session.onUpdateBlocked = { blocked += 1 }
        h.session.onSignedIn = { signedIn += 1 }
        await h.session.launch()
        await h.settle()
        #expect(h.session.phase == .signedIn && signedIn == 1)

        h.rpc.mutate {
            $0["my_team_invite_code"] = .json(Self.refusal, status: 426)
            $0["app_bootstrap"] = .json(Self.refusal, status: 426)
        }
        await #expect(throws: SupabaseWorkServiceError.self) {
            try await h.session.withMobileSessionRetry { current in try await h.service.fetchMyInviteCode(accessToken: current.accessToken) }
        }
        #expect(h.session.phase == .needsUpdate(minBuild: 1) || h.session.phase == .needsUpdate(minBuild: 0))
        #expect(h.session.updateMessage == "새 버전으로 업데이트해야 쓸 수 있어요. 앱스토어에서 업데이트해 주세요.")
        #expect(blocked == 1)
        #expect(h.session.session != nil && h.vault.read(AingKeychain.accessTokenKey) != nil, "막기가 로그아웃했다")
        await h.settle()
        #expect(h.count("client_release") >= 2, "426 직후 판 정보를 다시 읽지 않았다")
        #expect(h.session.phase != .signedIn && h.service.updateRequiredLatch.snapshot != nil, "426 직후 바퀴가 막기를 풀었다")

        // 서버가 되돌렸다(문지기 끔) — [다시 확인]: app_bootstrap 이 ok 로 오면 걸쇠를 비우고 로그인 상태로 돌아온다.
        h.rpc.mutate { $0["app_bootstrap"] = .json(#"{"status":"ok","contract":1,"mode":"legacy","gate":"off"}"#) }
        await h.session.recheckServerGate(.manual)?.value
        #expect(h.session.phase == .signedIn, "\(h.session.phase)")
        #expect(h.session.updateMessage == nil && h.service.updateRequiredLatch.snapshot == nil)
        #expect(signedIn == 2, "풀린 뒤 앱 모델이 스토어를 다시 깨우지 못한다")
        #expect(!h.session.isRecheckingServerGate)
    }

    @Test("로그인 뒤 app_bootstrap.release.min_build 가 내 빌드보다 크면 막는다(지금 글 · 필요한 빌드) — 서버 문구 없음")
    func bootstrapMinimumBuildBlocks() async {
        let h = makeHarness("gate-boot-min", rpc: ["app_bootstrap": .json(#"{"status":"ok","mode":"legacy","release":{"min_build":9}}"#)])
        defer { h.tearDown() }
        await h.session.launch()
        await h.settle()
        #expect(h.session.phase == .needsUpdate(minBuild: 9))
        #expect(h.session.updateMessage == nil)
    }

    @Test("실행이 최소 빌드로 막혔다가 [다시 확인] 때 서버가 내렸으면 키체인 복원부터 이어 로그인한다 · 앞으로 올 때는 client_release 를 다시 묻는다")
    func launchBlockRecovers() async {
        let h = makeHarness("gate-launch", rpc: ["client_release": .json(#"{"status":"ok","platform":"ios","min_build":5,"latest_build":6}"#)])
        defer { h.tearDown() }
        await h.session.launch()
        #expect(h.session.phase == .needsUpdate(minBuild: 5))
        #expect(h.session.session == nil, "막힌 실행이 키체인을 열었다")
        h.session.appDidBecomeActive()
        await h.settle()
        #expect(h.count("client_release") == 2, "앞으로 올 때 판 정보를 다시 묻지 않았다")
        #expect(h.session.phase == .needsUpdate(minBuild: 5))

        h.rpc.mutate { $0["client_release"] = BaseStub.releaseOK }
        await h.session.recheckServerGate(.manual)?.value
        await h.settle()
        #expect(h.session.phase == .signedIn, "\(h.session.phase)")
        #expect(h.session.profile?.teamName == "테스트팀")
    }

    @Test("배선: 막기 화면이 서버 문구 · [다시 확인]을 받는다 · 앱 모델이 막힐 때 실시간 · 폴링을 멈춘다 · 5분 박자와 app_config 는 서버 문 다시 확인 — 주석을 걷고 본다")
    func wiring() throws {
        let root = try IntegrationContractTests.code("Sources/CheckMobileKit/App/MobileRootView.swift").filter { !$0.isWhitespace }
        #expect(root.contains("serverMessage:model.session.updateMessage") && root.contains("model.session.recheckServerGate(.manual)"))
        let model = try IntegrationContractTests.code("Sources/CheckMobileKit/App/MobileAppModel.swift").filter { !$0.isWhitespace }
        #expect(model.contains("session.onUpdateBlocked={[weakself]inself?.sessionDidBlockForUpdate()}"))
        #expect(model.contains("privatefuncsessionDidBlockForUpdate(){realtime.sessionDidSignOut()groupsSync?.deactivate()"))
        let sync = try IntegrationContractTests.code("Sources/CheckMobileKit/Groups/GroupsSync.swift").filter { !$0.isWhitespace }
        #expect(sync.contains("context.session.recheckServerGate(joinsRunning?.periodic:.appConfig)"))
        #expect(MobileSessionText.updateRecheck == "다시 확인")
        #expect(UpdateGate.defaultMessage(for: .ios) == "앱스토어에서 새 버전으로 업데이트해 주세요.")
    }
}
