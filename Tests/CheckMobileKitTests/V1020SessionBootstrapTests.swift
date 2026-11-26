import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.20 · 안드로이드 판 10 골든 D7〕 로그인 직후 `app_bootstrap` · `team_mine`(계약 판 1 §3-1 · §3-2 · §13-6) — 세션 스토어가 묻는다.
/// 안드로이드 `SessionStore`(enterSignedIn → refreshProfile + recheckServerGate(signedIn))와 같은 요청 · 같은 접기 규칙:
/// team_mine 이 없거나(404) `not_enabled` 면 **legacy 동안만** 옛 길(memberships), group 모드면 옛 길을 부르지 않는다.
/// 그리고 폰 근무 시작 응답의 `resumed`(§3-3 〔유지+〕 · §8 #3 — 5분 안 이어 가기).
@MainActor
@Suite(.serialized) struct V1020SessionBootstrapTests {
    nonisolated static let installation = "11111111-2222-4333-8444-555555555555"

    struct Harness {
        let host: String
        let storage: AingSharedStorage
        let session: MobileSessionStore

        var requests: [MobileStubRequest] { baseRequests(host: host) }
        func named(_ rpc: String) -> [MobileStubRequest] { requests.filter { $0.rpcName == rpc } }
        var memberships: [MobileStubRequest] { requests.filter { $0.path == "/rest/v1/memberships" } }

        /// 실행(키체인 복원) → 로그인 상태 → 기기 등록 · 소속 읽기 · 서버 문 읽기가 끝날 때까지.
        func launchAndSettle() async {
            await session.launch()
            await settle()
        }

        func settle() async {
            await session.pendingDeviceRegistration?.value
            await session.pendingProfileRefresh?.value
            await session.pendingBootstrap?.value
        }

        func tearDown() { BaseStub.tearDown(host: host, storage: storage) }
    }

    /// release · register · memberships 가 ok 이고 나머지는 함수 없음(404)인 서버에 RPC 덮어쓰기를 얹는다.
    func makeHarness(_ label: String, rpc: BaseLockedBox<[String: MobileStubResponse]> = BaseLockedBox([:])) -> Harness {
        let host = BaseStub.makeHost(label)
        MobileStubURLProtocol.register(host: host) { request in
            if let name = request.rpcName, let custom = rpc.get()[name] { return custom }
            switch request.rpcName {
            case "client_release": return BaseStub.releaseOK
            case "register_device": return BaseStub.registerOK
            case "unregister_device": return .json(#"{"status":"ok","removed":true}"#)
            default: break
            }
            if request.path == "/rest/v1/memberships" { return BaseStub.membershipOK }
            if request.path == "/auth/v1/logout" { return .json("{}") }
            return .missingFunction(request.path)
        }
        let storage = BaseStub.makeStorage()
        let vault = InMemoryTokenVault()
        vault.write(BaseStub.jwt(exp: MobileClock.demoInstant.addingTimeInterval(3600), salt: label), key: AingKeychain.accessTokenKey)
        vault.write("r1", key: AingKeychain.refreshTokenKey)
        storage.defaults.set("user-1", forKey: AingSharedKeys.userID)
        let session = MobileSessionStore(service: BaseStub.makeService(host: host), vault: vault, storage: storage,
                                         appInfo: BaseStub.appInfo, installationID: Self.installation, clock: BaseTestClock().clock)
        session.clientReleaseTimeoutSeconds = 0
        return Harness(host: host, storage: storage, session: session)
    }

    private static func json(_ text: String) -> NSDictionary? {
        (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? NSDictionary
    }

    // MARK: - 로그인 직후 두 요청

    @Test("로그인 직후 app_bootstrap(앱 판 번호 · 'ios') · team_mine({}) 을 한 번씩 — 함수 없는 서버면 memberships 로 접어 팀이 선다(판 9 와 같은 화면)")
    func signedInReadsBootstrapAndGroupsThenFoldsToMembership() async throws {
        let h = makeHarness("d7-missing")
        defer { h.tearDown() }
        await h.launchAndSettle()

        #expect(h.session.isSignedIn)
        let boot = try #require(h.named("app_bootstrap").first)
        #expect(h.named("app_bootstrap").count == 1)
        #expect(Self.json(boot.bodyText) == ["p_platform": "ios", "p_build": 1, "p_version": "0.1.0"],
                "판 번호는 앱 정보에서 — 시험 실행에서도 실려야 안드로이드와 같은 바이트다: \(boot.bodyText)")
        let mine = try #require(h.named("team_mine").first)
        #expect(h.named("team_mine").count == 1)
        #expect(mine.bodyText == "{}" && mine.method == "POST")
        #expect(h.memberships.count == 1, "team_mine 이 없는 서버인데 옛 길로 접지 않았다")
        #expect(h.session.profile?.teamName == "테스트팀" && h.session.profile?.teamID == "team-1")
        #expect(h.session.groupList?.mode == .legacy && h.session.groupList?.groups.map(\.teamId) == ["team-1"])
        #expect(h.session.bootstrap == nil, "함수 없는 서버의 부트는 '아직 모름'이어야 한다(legacy)")
    }

    @Test("team_mine 이 legacy 로 답하면 옛 길을 부르지 않고 첫 그룹으로 프로필을 채운다 · 빈 칸은 옛 길 기본값(팀 · 60시간 · member)")
    func legacyTeamMineFillsProfileWithoutMemberships() async {
        let rpc = BaseLockedBox<[String: MobileStubResponse]>([
            "team_mine": .json(#"{"status":"ok","mode":"legacy","teams":[{"team_id":"t-9","name":null,"role":null,"weekly_goal_hours":null}],"requests_out":[]}"#),
        ])
        let h = makeHarness("d7-legacy", rpc: rpc)
        defer { h.tearDown() }
        await h.launchAndSettle()

        #expect(h.memberships.isEmpty, "team_mine 이 ok 인데 옛 길을 또 읽었다")
        #expect(h.session.profile?.teamID == "t-9")
        #expect(h.session.profile?.teamName == "팀")
        #expect(h.session.profile?.teamGoalHours == TeamWeeklyGoal.defaultGoalHours)
        #expect(h.session.profile?.teamRole == "member")
    }

    @Test("부트가 group 이면 team_mine 이 ok 가 아닐 때 옛 길을 부르지 않고 앞 값을 지킨다 · legacy 의 not_enabled 는 옛 길로 접는다")
    func groupModeNeverFallsBackToMemberships() async {
        let rpc = BaseLockedBox<[String: MobileStubResponse]>([
            "app_bootstrap": .json(V1020GroupsSyncTests.groupBoot),
            "team_mine": .json(V1020GroupsSyncTests.teamMine),
        ])
        let h = makeHarness("d7-group", rpc: rpc)
        defer { h.tearDown() }
        await h.launchAndSettle()
        #expect(h.session.bootstrap?.resolvedMode == .group)
        #expect(h.session.profile?.teamID == "g-soma", "처음 든 그룹이 프로필 팀이어야 한다")

        rpc.mutate { $0["team_mine"] = .json(#"{"status":"not_enabled"}"#) }
        let before = h.memberships.count
        let list = await h.session.refreshProfile()
        #expect(list == nil)
        #expect(h.memberships.count == before, "group 모드인데 옛 길(memberships)로 접었다")
        #expect(h.session.profile?.teamID == "g-soma" && h.session.groupList?.mode == .group, "실패한 읽기가 앞 값을 지웠다")

        // 같은 답이 legacy 서버에서 오면(부트 legacy) 옛 길로 한 번 접는다(안드로이드 MyGroupsRules.foldsToMembership).
        let legacy = BaseLockedBox<[String: MobileStubResponse]>(["team_mine": .json(#"{"status":"not_enabled"}"#)])
        let l = makeHarness("d7-notenabled", rpc: legacy)
        defer { l.tearDown() }
        await l.launchAndSettle()
        #expect(l.memberships.count == 1 && l.session.profile?.teamName == "테스트팀")
    }

    @Test("부트 답은 onBootstrap 으로 한 번 · 로그아웃하면 부트 · 그룹 목록을 잊는다 · 도는 읽기에 합류하면 요청이 늘지 않는다")
    func bootstrapCallbackForgetAndJoin() async {
        let rpc = BaseLockedBox<[String: MobileStubResponse]>([
            "app_bootstrap": .json(V1020GroupsSyncTests.groupBoot),
            "team_mine": .json(V1020GroupsSyncTests.teamMine),
        ])
        let h = makeHarness("d7-callback", rpc: rpc)
        defer { h.tearDown() }
        var boots: [ServerMode] = []
        var lists = 0
        h.session.onBootstrap = { boots.append($0.resolvedMode) }
        h.session.onGroupsLoaded = { _ in lists += 1 }
        await h.launchAndSettle()
        #expect(boots == [.group] && lists == 1)

        // 합류(5분 박자 · 앞으로 올 때): 도는 바퀴가 있으면 새로 나가지 않는다. 바뀐 뒤 값이 필요한 쪽(app_config)은 한 바퀴 더.
        let first = h.session.refreshBootstrap()
        let joined = h.session.refreshBootstrap()
        await first?.value
        await joined?.value
        #expect(h.named("app_bootstrap").count == 2, "합류해야 할 읽기가 한 번 더 나갔다")
        // 요청이 아직 나가기 전에 온 app_config 는 곧 나갈 그 바퀴가 받는다(한 번).
        let queuedEarly = h.session.refreshBootstrap()
        h.session.refreshBootstrap(joinsRunning: false)
        await queuedEarly?.value
        #expect(h.named("app_bootstrap").count == 3)
        // 요청이 나가 있는 동안 온 app_config 는 그 답이 바뀌기 전 값일 수 있어 뒤따르는 한 바퀴를 만든다.
        rpc.mutate { $0["app_bootstrap"] = .json(V1020GroupsSyncTests.groupBoot, delay: 0.2) }
        let inFlight = h.session.refreshBootstrap()
        #expect(await baseWaitUntil { h.named("app_bootstrap").count == 4 })
        h.session.refreshBootstrap(joinsRunning: false)
        await inFlight?.value
        #expect(h.named("app_bootstrap").count == 5, "도는 중에 온 app_config 가 뒤따르는 한 바퀴를 만들지 않았다")

        await h.session.signOut()
        #expect(h.session.bootstrap == nil && h.session.groupList == nil, "앞 계정의 부트 · 그룹이 남았다")
    }

    // MARK: - 앱 모델: 그룹 연결은 같은 읽기에 합류한다

    @Test("앱이 앞에 있는 채 로그인하면 app_bootstrap · team_mine 이 한 번씩만 나가고, group 이면 그 한 번의 목록으로 그룹 화면이 선다")
    func appModelSignInReadsOnce() async {
        let harness = PushHarness(label: "d7-model")
        defer { harness.tearDown() }
        harness.rpc.mutate {
            $0["app_bootstrap"] = .json(V1020GroupsSyncTests.groupBoot)
            $0["team_mine"] = .json(V1020GroupsSyncTests.teamMine)
        }
        harness.push.attach(system: harness.system)
        harness.model.start()
        _ = await baseWaitUntil { harness.model.session.phase == .signedOut }
        harness.model.sceneDidBecomeActive()
        await harness.model.session.signIn(email: "push@aing-check.invalid", password: "pw")
        await harness.settle()
        await harness.model.session.pendingProfileRefresh?.value
        await harness.model.session.pendingBootstrap?.value
        #expect(await baseWaitUntil { harness.model.groups.items.count == 2 }, "부트가 group 인데 그룹 화면이 서지 않았다")
        harness.model.groupsSync?.deactivate()
        await baseYield(turns: 20)

        let requests = baseRequests(host: harness.host)
        #expect(requests.filter { $0.rpcName == "app_bootstrap" }.count == 1, "로그인 한 번에 부트를 두 번 물었다")
        #expect(requests.filter { $0.rpcName == "team_mine" }.count == 1, "로그인 한 번에 내 그룹을 두 번 읽었다(그룹 연결이 합류하지 않음)")
    }

    // MARK: - 폰 근무 resumed

    @Test("work_phone_start 의 resumed: true 면 '이어서 기록해요' · 칸이 없거나 모양이 틀려도 나머지는 산다")
    func phoneWorkResumedDecodes() throws {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let resumed = try decoder.decode(PhoneWorkResponse.self, from: Data(#"{"status":"ok","resumed":true,"session":{"id":"s1","started_at":"2026-11-26T01:00:00Z"}}"#.utf8))
        #expect(resumed.resumed == true)
        #expect(PhoneWorkOutcome.from(resumed) == .working(PhoneWorkSessionInfo(id: "s1", startedAt: "2026-11-26T01:00:00Z", endedAt: nil, origin: nil, reason: nil),
                                                          alreadyWorking: false), "새 status 없이 ok 그대로 — 근무 중")
        let old = try decoder.decode(PhoneWorkResponse.self, from: Data(#"{"status":"ok","session":{"id":"s2"}}"#.utf8))
        #expect(old.resumed == nil)
        let odd = try decoder.decode(PhoneWorkResponse.self, from: Data(#"{"status":"ok","resumed":"yes","session":{"id":"s3"}}"#.utf8))
        #expect(odd.resumed == nil && odd.session?.id == "s3")
        #expect(NowText.workResumed == "방금 끝낸 근무에 이어서 기록해요", "맥 0.3.89 quickResumeNotice 와 같은 글")
    }
}
