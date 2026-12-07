import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 폰 가입(w16 · SPEC 작업 B → 1.0.20 계정만 · MV-03 · 안드로이드 판 10 WP-04 와 같은 규칙): 가드(입력 셋 → 별명 이유 → 만 14세 → 약관) ·
/// 별명 미리 검사(anon) · 초대 코드는 선택(합류 실패는 가입을 막지 않는다 — A-21) · 모드별 합류 길(legacy join_team · group team_join) ·
/// 가입 성공이 로그인 성공과 **같은 길**을 탄다 · 데모 라우트·픽스처 · 소스 계약(가입·재설정 화면이 맥 전용 API 를 부르지 않는다).
@MainActor
@Suite struct BaseSignUpTests {
    struct Harness {
        let host: String
        let storage: AingSharedStorage
        let vault: InMemoryTokenVault
        let clock: BaseTestClock
        let service: SupabaseWorkService
        let session: MobileSessionStore
        let store: MobileSignUpStore

        var requests: [MobileStubRequest] { baseRequests(host: host) }

        func paths() -> [String] {
            requests.map { $0.rpcName.map { "rpc/\($0)" } ?? $0.path }
        }

        func count(rpc: String) -> Int { requests.filter { $0.rpcName == rpc }.count }
        func count(path: String) -> Int { requests.filter { $0.path == path }.count }
        func body(path: String) -> String { requests.first { $0.path == path }?.bodyText ?? "" }

        func tearDown() { BaseStub.tearDown(host: host, storage: storage) }
    }

    nonisolated static let freshAccess = BaseStub.jwt(exp: MobileClock.demoInstant.addingTimeInterval(3600), subject: "user-new")
    nonisolated static let previewRow = #"[{"team_id":"team-1","name":"아잉팀","weekly_goal_hours":40,"member_count":3}]"#
    nonisolated static let joinRow = #"[{"team_id":"team-1","name":"아잉팀","weekly_goal_hours":40}]"#
    nonisolated static let createRow = #"[{"team_id":"team-9","name":"새로운 팀","invite_code":"X7K2M9Q4","weekly_goal_hours":50}]"#

    /// 흔한 서버 + 가입 넷(lookup · signup · join · create). 바꾸고 싶은 답만 넘긴다.
    static func server(
        signup: MobileStubResponse? = nil,
        join: MobileStubResponse? = nil,
        create: MobileStubResponse? = nil,
        lookup: MobileStubResponse? = nil,
        extra: @escaping @Sendable (MobileStubRequest) -> MobileStubResponse? = { _ in nil }
    ) -> MobileStubURLProtocol.Responder {
        let signupResponse = signup ?? BaseStub.authResponse(access: freshAccess, refresh: "refresh-new", userID: "user-new")
        return BaseSessionTests.happyServer(extra: { request in
            if let custom = extra(request) { return custom }
            switch request.rpcName {
            case "lookup_team_by_code": return lookup ?? .json(previewRow)
            case "join_team": return join ?? .json(joinRow)
            case "create_team": return create ?? .json(createRow)
            default: break
            }
            if request.path == "/auth/v1/signup" { return signupResponse }
            return nil
        })
    }

    /// 로그아웃 상태까지 띄운 세션 + 가입 스토어.
    func makeHarness(responder: @escaping MobileStubURLProtocol.Responder) async -> Harness {
        let host = BaseStub.makeHost("signup")
        MobileStubURLProtocol.register(host: host, responder: responder)
        let storage = BaseStub.makeStorage()
        let vault = InMemoryTokenVault()
        let clock = BaseTestClock()
        let service = BaseStub.makeService(host: host)
        let session = MobileSessionStore(
            service: service,
            vault: vault,
            storage: storage,
            appInfo: BaseStub.appInfo,
            installationID: "11111111-2222-4333-8444-555555555555",
            clock: clock.clock
        )
        session.clientReleaseTimeoutSeconds = 0
        await session.launch()
        MobileStubURLProtocol.clearRequests(host: host)
        let store = MobileSignUpStore(session: session)
        return Harness(host: host, storage: storage, vault: vault, clock: clock, service: service, session: session, store: store)
    }

    /// 맥 테스트(`signUpAutoJoinsWithTeamCodeAfterAccount`)와 같은 입력 + 1.0.20 체크 둘(기본은 둘 다 켬).
    func fillAccount(_ h: Harness, age: Bool = true, terms: Bool = true) {
        h.store.displayName = "영식"
        h.store.email = "member@example.com"
        h.store.password = "team-password"
        h.store.ageConfirmed = age
        h.store.termsAgreed = terms
    }

    private static func json(_ text: String) -> [String: Any] {
        ((try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any]) ?? [:]
    }

    // MARK: - 가드(입력 셋 → 별명 이유 → 만 14세 → 약관 · 버튼 비활성과 제출 가드 둘 다)

    @Test("입력 셋 공백: 별명·이메일·비밀번호 중 하나라도 비면 체크보다 먼저 막는다(요청 0)")
    func rejectsMissingCredentials() async {
        let h = await makeHarness(responder: Self.server())
        defer { h.tearDown() }
        #expect(h.store.submit() == nil)
        #expect(h.store.notice == MobileSignUpText.missingFields)
        fillAccount(h)
        for blank in ["displayName", "email", "password"] {
            let saved = (h.store.displayName, h.store.email, h.store.password)
            switch blank {
            case "displayName": h.store.displayName = "  "
            case "email": h.store.email = " "
            default: h.store.password = ""
            }
            #expect(h.store.submit() == nil, "\(blank) 이 비었는데 가입이 시작됐다")
            #expect(h.store.notice == MobileSignUpText.missingFields)
            (h.store.displayName, h.store.email, h.store.password) = saved
        }
        await baseBarrier(h.service)
        #expect(h.requests.isEmpty)
    }

    @Test("만 14세 · 약관: 기본 꺼짐 · 둘 다 켜야 버튼이 켜지고, 키보드 제출로 새도 스토어가 막고 이유를 말한다(요청 0)")
    func rejectsWithoutAgeOrTerms() async {
        let h = await makeHarness(responder: Self.server())
        defer { h.tearDown() }
        #expect(!h.store.ageConfirmed && !h.store.termsAgreed, "체크는 기본 꺼짐이어야 한다(사람이 직접 체크)")
        fillAccount(h, age: false, terms: false)
        #expect(!h.store.canSubmit)
        #expect(h.store.submit() == nil)
        #expect(h.store.notice == "만 14세 이상만 가입할 수 있어요")
        h.store.ageConfirmed = true
        #expect(!h.store.canSubmit)
        #expect(h.store.submit() == nil)
        #expect(h.store.notice == "이용약관과 개인정보 처리방침에 동의해 주세요")
        h.store.termsAgreed = true
        #expect(h.store.canSubmit, "초대 코드 없이도 가입할 수 있어야 한다(선택 칸)")
        await baseBarrier(h.service)
        #expect(h.count(path: "/auth/v1/signup") == 0, "나이·동의 기록 없는 계정이 생긴다")
        #expect(h.session.phase == .signedOut)
    }

    @Test("별명 미리 검사: anon check_display_name · 거절이면 칸 아래 이유 + 버튼 잠금 + 가드 · 쓸 수 있으면 안내 · 함수 없음·망 실패는 막지 않는다")
    func displayNameCheck() async throws {
        let answer = BaseLockedBox(#"{"status":"taken"}"#)
        let h = await makeHarness(responder: Self.server(extra: { request in
            request.rpcName == "check_display_name" ? .json(answer.get()) : nil
        }))
        defer { h.tearDown() }
        fillAccount(h)
        h.store.displayName = " 영식 "
        await h.store.checkDisplayName()
        let check = try #require(h.requests.last { $0.rpcName == "check_display_name" })
        #expect(BaseStub.bearer(check) == "Bearer stub-anon-key", "가입 전이라 anon 으로 묻는다")
        #expect(Self.json(check.bodyText)["p_name"] as? String == "영식", "앞뒤 공백을 떼고 묻는다")
        #expect(h.store.nameLine?.text == MeText.displayNameTaken && h.store.nameLine?.isError == true)
        #expect(!h.store.canSubmit)
        #expect(h.store.submit() == nil)
        #expect(h.store.notice == MeText.displayNameTaken)

        h.store.displayName = "영식2"
        #expect(h.store.nameLine == nil, "칸을 고치면 앞 결과는 사라진다")
        #expect(h.store.canSubmit, "다른 글자에 대한 옛 거절로 막지 않는다")
        answer.mutate { $0 = #"{"status":"ok"}"# }
        await h.store.checkDisplayName()
        #expect(h.store.nameLine?.text == "쓸 수 있는 별명이에요" && h.store.nameLine?.isError == false)

        answer.mutate { $0 = #"{"status":"impersonation"}"# }
        await h.store.checkDisplayName()
        #expect(h.store.nameLine?.text == "운영자로 오해할 수 있는 별명은 쓸 수 없어요")

        // 함수 없는 서버(옛 묶음) — 줄 없음 · 막지 않는다.
        let old = await makeHarness(responder: Self.server())
        defer { old.tearDown() }
        fillAccount(old)
        await old.store.checkDisplayName()
        #expect(old.store.nameLine == nil && old.store.canSubmit)
    }

    @Test("켜는 날(social_login 열림): 이메일 새 가입은 버튼 · 가드 둘 다 닫힌다(요청 0)")
    func emailSignUpClosedWhenSocialOpens() async {
        let h = await makeHarness(responder: Self.server(extra: { request in
            request.rpcName == "client_release"
                ? .json(#"{"status":"ok","platform":"ios","min_build":1,"latest_build":1,"features":{"social_login":true}}"#) : nil
        }))
        defer { h.tearDown() }
        fillAccount(h)
        #expect(!h.store.canSubmit)
        #expect(h.store.submit() == nil)
        #expect(h.store.notice == MobileSignUpText.emailSignUpClosed)
        await baseBarrier(h.service)
        #expect(h.count(path: "/auth/v1/signup") == 0)
    }

    // MARK: - 초대 코드 미리보기(legacy)

    @Test("미리보기 경합: 먼저 보낸 요청의 늦은 응답이 최신 결과를 덮지 않는다(마지막 요청 우선)")
    func previewRaceKeepsLatest() async {
        let h = await makeHarness(responder: Self.server())
        defer { h.tearDown() }
        MobileStubURLProtocol.register(host: h.host, responder: BaseSessionTests.happyServer(extra: { request in
            guard request.rpcName == "lookup_team_by_code" else { return nil }
            if request.bodyText.contains("AAAA1111") {
                return .json(#"[{"team_id":"team-a","name":"A팀","weekly_goal_hours":40,"member_count":2}]"#)
            }
            return .json(#"[{"team_id":"team-b","name":"B팀","weekly_goal_hours":50,"member_count":4}]"#)
        }))
        let hold = BaseHold.install(host: h.host) { $0.rpcName == "lookup_team_by_code" && $0.bodyText.contains("AAAA1111") }

        h.store.teamCode = "AAAA1111"
        let first = h.store.previewTeamCode()
        #expect(await hold.waitHeld())
        #expect(h.store.joinPreviewMessage == MobileSignUpText.previewChecking)

        h.store.teamCode = "BBBB2222"
        let second = h.store.previewTeamCode()
        await second.value
        #expect(h.store.joinPreview?.name == "B팀")
        #expect(h.store.joinPreviewMessage == "")

        #expect(await hold.releaseAndWaitDelivered())
        await first.value
        await baseBarrier(h.service)
        #expect(h.store.joinPreview?.name == "B팀", "늦게 온 A 응답이 최신 B 를 덮었다")
    }

    @Test("미리보기: 못 찾으면(0행·오류) '코드를 확인해 주세요' · 빈 코드는 요청 없이 비운다 · 코드는 정규화해 보낸다 · legacy 칸 이름은 팀 코드(선택)")
    func previewMissAndEmpty() async {
        let h = await makeHarness(responder: Self.server(lookup: .json("[]")))
        defer { h.tearDown() }
        #expect(!h.store.isGroupMode)
        #expect(h.store.inviteCodeLabel == "팀 코드 (선택)" && h.store.inviteCodeHelp.contains("없어도 가입할 수 있어요"))
        h.store.teamCode = "nosuch-xx"
        await h.store.previewTeamCode().value
        #expect(h.store.joinPreview == nil)
        #expect(h.store.joinPreviewMessage == MobileSignUpText.previewMiss)
        #expect(h.body(path: "/rest/v1/rpc/lookup_team_by_code").contains(#""code":"NOSUCHXX""#))
        let bearer = h.requests.first { $0.rpcName == "lookup_team_by_code" }.map(BaseStub.bearer) ?? ""
        #expect(bearer == "Bearer stub-anon-key", "미리보기는 anon 으로 부른다(가입 전이라 로그인 토큰이 없다)")

        MobileStubURLProtocol.register(host: h.host, responder: Self.server(lookup: .networkFailure()))
        await h.store.previewTeamCode().value
        #expect(h.store.joinPreviewMessage == MobileSignUpText.previewMiss)

        h.store.teamCode = " - "
        await h.store.previewTeamCode().value
        #expect(h.store.joinPreview == nil && h.store.joinPreviewMessage == "")
        #expect(h.count(rpc: "lookup_team_by_code") == 2, "빈 코드로 왕복하지 않는다")
    }

    // MARK: - 성공 경로

    @Test("코드 가입 성공: signup(별명 · age_14 · 약관 판 · center 없음) → join_team → 로그인 성공과 같은 길(키체인 · 이메일 · 기기 등록 · 소속) · 금지 호출 0")
    func signUpWithCodeEntersLikeSignIn() async throws {
        let h = await makeHarness(responder: Self.server())
        defer { h.tearDown() }
        fillAccount(h)
        h.store.teamCode = "aing-team"
        await h.store.previewTeamCode().value
        #expect(h.store.joinPreview?.name == "아잉팀")
        #expect(h.store.canSubmit)

        let task = try #require(h.store.submit())
        #expect(h.store.isSubmitting)
        await task.value
        #expect(!h.store.isSubmitting)
        #expect(h.session.phase == .signedIn)
        #expect(h.session.session?.userID == "user-new")
        #expect(h.session.session?.accessToken == Self.freshAccess)
        #expect(h.vault.read(AingKeychain.accessTokenKey) == Self.freshAccess, "키체인에 저장됐다(로그인과 같은 길)")
        #expect(h.session.storedEmail == "member@example.com")
        #expect(h.session.signedInViaForm, "폼 제출로 들어온 로그인이다(암호 저장 창 대기 규칙이 같다)")
        #expect(h.store.createdSession == nil)
        #expect(h.store.inviteOutcome == .joined)
        #expect(h.store.password == "", "비밀번호는 비운다(맥과 같다)")
        await h.session.pendingDeviceRegistration?.value
        #expect(await baseWaitUntil { h.session.profile?.teamName == "테스트팀" })
        #expect(h.count(rpc: "register_device") == 1)

        // 요청 순서: 계정 가입(/auth/v1/signup) 이 먼저, 그 다음 자동 합류(/rest/v1/rpc/join_team).
        let paths = h.paths()
        let signupIndex = try #require(paths.firstIndex(of: "/auth/v1/signup"))
        let joinIndex = try #require(paths.firstIndex(of: "rpc/join_team"))
        #expect(signupIndex < joinIndex)
        let signup = Self.json(h.body(path: "/auth/v1/signup"))
        let data = try #require(signup["data"] as? [String: Any])
        #expect(data["display_name"] as? String == "영식")
        #expect(data["age_14"] as? Bool == true, "만 14세 확인이 가입 메타에 실린다")
        #expect(data["terms_version"] as? String == MobileProfileCompletionText.fallbackTermsVersion, "로그인 전에는 게시한 약관 판")
        #expect(data["center"] == nil, "센터는 더 싣지 않는다(그룹 개편 · 서버도 버린다)")
        #expect(signup["team_id"] == nil)
        #expect(h.body(path: "/rest/v1/rpc/join_team").contains(#""code":"AINGTEAM""#), "합류 본문에 정규화된 코드")
        let joinBearer = h.requests.first { $0.rpcName == "join_team" }.map(BaseStub.bearer) ?? ""
        #expect(joinBearer == "Bearer \(Self.freshAccess)", "합류는 방금 받은 세션 토큰으로")
        #expect(MobileForbiddenCalls.violations(in: h.requests).isEmpty)

        // 대조: 비밀번호 로그인이 세션을 얻은 **뒤** 내는 요청 꼬리가 가입과 같은 요청들이다(순서는 계약이 아니다 — 정렬해서 견준다).
        let s = await makeHarness(responder: BaseSessionTests.happyServer(extra: { request in
            request.path == "/auth/v1/token" ? BaseStub.authResponse(access: Self.freshAccess, refresh: "refresh-new", userID: "user-new") : nil
        }))
        defer { s.tearDown() }
        await s.session.signIn(email: "member@example.com", password: "team-password")
        await s.session.pendingDeviceRegistration?.value
        #expect(await baseWaitUntil { s.session.profile?.teamName == "테스트팀" })
        let signInTail = s.paths().drop { $0 != "/auth/v1/token" }.dropFirst().sorted()
        let signUpTail = paths.drop { $0 != "rpc/join_team" }.dropFirst().sorted()
        #expect(!signInTail.isEmpty && signInTail == signUpTail, "가입 뒤 경로 \(signUpTail) ≠ 로그인 뒤 경로 \(signInTail)")
    }

    @Test("초대 코드 없음: 합류 요청 없이 바로 로그인 상태(팀은 '지금' 탭 카드에서)")
    func signUpWithoutCode() async throws {
        let h = await makeHarness(responder: Self.server())
        defer { h.tearDown() }
        fillAccount(h)
        await h.store.submit()?.value
        #expect(h.session.phase == .signedIn)
        #expect(h.store.inviteOutcome == nil)
        await baseBarrier(h.service)
        #expect(h.count(rpc: "join_team") == 0 && h.count(rpc: "team_join") == 0 && h.count(rpc: "lookup_team_by_code") == 0)
    }

    @Test("초대 합류가 안 돼도 가입은 이어 간다(A-21): join_team 0행 · 500 · 망 실패 모두 로그인 상태 · 계정은 한 번만 만든다")
    func inviteFailureNeverBlocksSignUp() async throws {
        let cases: [(String, MobileStubResponse, MobileSignUpStore.InviteOutcome)] = [
            ("zero-rows", .json("[]"), .notJoined("not_found")),
            ("server-error", .json(#"{"message":"boom"}"#, status: 500), .failed),
            ("offline", .networkFailure(), .failed),
        ]
        for (label, join, expected) in cases {
            let h = await makeHarness(responder: Self.server(join: join))
            defer { h.tearDown() }
            fillAccount(h)
            h.store.teamCode = "AINGTEAM"
            await h.store.submit()?.value
            #expect(h.session.phase == .signedIn, "[\(label)] 합류 실패로 가입이 멈췄다")
            #expect(h.store.inviteOutcome == expected, "[\(label)] \(String(describing: h.store.inviteOutcome))")
            #expect(h.store.notice == nil, "[\(label)] 가입은 됐는데 실패 줄이 남았다")
            #expect(h.count(path: "/auth/v1/signup") == 1 && h.count(rpc: "join_team") == 1, "[\(label)]")
        }
    }

    @Test("group 모드 서버: 칸 이름은 초대 코드(선택) · 옛 미리보기(lookup_team_by_code)를 부르지 않음 · 합류는 team_join")
    func groupModeUsesTeamJoin() async throws {
        let h = await makeHarness(responder: Self.server(extra: { request in
            switch request.rpcName {
            case "client_release": return .json(#"{"status":"ok","platform":"ios","min_build":1,"latest_build":1,"mode":"group"}"#)
            case "team_join": return .json(#"{"status":"ok","team_id":"team-g"}"#)
            default: return nil
            }
        }))
        defer { h.tearDown() }
        #expect(h.store.isGroupMode)
        #expect(h.store.inviteCodeLabel == "초대 코드 (선택)")
        fillAccount(h)
        h.store.teamCode = "grp-code1"
        await h.store.previewTeamCode().value
        #expect(h.store.previewLine == nil)
        await h.store.submit()?.value
        #expect(h.session.phase == .signedIn)
        #expect(h.store.inviteOutcome == .joined)
        await baseBarrier(h.service)
        #expect(h.count(rpc: "lookup_team_by_code") == 0 && h.count(rpc: "join_team") == 0)
        let join = try #require(h.requests.first { $0.rpcName == "team_join" })
        #expect(Self.json(join.bodyText)["p_code"] as? String == "GRPCODE1")
        #expect(BaseStub.bearer(join) == "Bearer \(Self.freshAccess)")
    }

    /// 세션 없는 200 = 가입 확인을 켠 서버. 여기서는 **합류로 새지 않는다**는 것만 본다 —
    /// 코드 화면의 규칙(두 서버 모드 · 재전송 · 출구)은 `BaseSignUpConfirmTests` 가 통째로 덮는다.
    @Test("세션 없는 200(가입 확인을 켠 서버): 코드 화면으로 가고 합류 호출·세션은 없다 · 비밀번호는 비운다")
    func confirmEmailRequired() async {
        let h = await makeHarness(responder: Self.server(signup: .json(#"{"user":{"id":"user-new"}}"#)))
        defer { h.store.cancelPendingWork(); h.tearDown() }
        fillAccount(h)
        h.store.teamCode = "AINGTEAM"
        await h.store.previewTeamCode().value
        await h.store.submit()?.value
        #expect(h.store.stage == .confirmCode)
        #expect(h.store.notice == MobileSignUpText.confirmSent)
        #expect(!h.store.noticeIsError)
        #expect(h.store.password == "")
        #expect(h.session.phase == .signedOut)
        #expect(h.count(rpc: "join_team") == 0)
    }

    @Test("실패 문구: 중복 가입은 맥과 같은 매핑 · 네트워크는 연결 안내 · 둘 다 계정 칸에 머문다")
    func failureMessages() async {
        let duplicate = await makeHarness(responder: Self.server(
            signup: .json(#"{"code":422,"msg":"User already registered"}"#, status: 422)
        ))
        defer { duplicate.tearDown() }
        fillAccount(duplicate)
        await duplicate.store.submit()?.value
        #expect(duplicate.store.notice == AuthErrorRules.message(for: SupabaseWorkServiceError.emailAlreadyRegistered, fallback: ""))
        #expect(duplicate.store.stage == .account)
        #expect(duplicate.session.phase == .signedOut)

        let offline = await makeHarness(responder: Self.server(signup: .networkFailure()))
        defer { offline.tearDown() }
        fillAccount(offline)
        await offline.store.submit()?.value
        #expect(offline.store.notice == MobileSessionText.network)
        #expect(offline.store.stage == .account)
    }

    // MARK: - 데모 라우트 · 픽스처

    /// 전역 데모 호스트로 실제 조립을 띄우는 검사는 `BaseAppModelTests.demoEnvironments` 에 있다(그 호스트를 두 스위트가 병렬로 쓰면 서로의
    /// 응답기를 내린다 — 실측). 여기서는 라우트 해석만 본다.
    @Test("데모 라우트 해석: signup · signup/create · reset 은 로그아웃으로 시작해 로그인 아래 화면을 연다 · 그 밖은 아니다")
    func demoRoutes() throws {
        #expect(MobileAuthRoute.demo("signup") == .signUp(createTeam: false))
        #expect(MobileAuthRoute.demo("signup/create") == .signUp(createTeam: true))
        #expect(MobileAuthRoute.demo("Signup/Create") == .signUp(createTeam: true))
        #expect(MobileAuthRoute.demo("reset") == .passwordReset)
        #expect(MobileAuthRoute.demo("reset/code") == nil)
        #expect(MobileAuthRoute.demo("login") == nil)
        #expect(MobileAuthRoute.demo("now") == nil)
        #expect(MobileAuthRoute.demo(nil) == nil)
        for signedOut in ["login", "signup", "signup/create", "reset"] {
            #expect(MobileAuthRoute.startsSignedOut(demoRoute: signedOut), "\(signedOut)")
        }
        for signedIn in ["now", "me/settings", "update", "rankings/tokens"] {
            #expect(!MobileAuthRoute.startsSignedOut(demoRoute: signedIn), "\(signedIn)")
        }
        #expect(MobileDemo.launchRoute(arguments: ["app", "-AingCheckDemo", "YES", "-AingCheckDemoRoute", "signup/create"]) == "signup/create")
        #expect(MobileAuthRoute.demo(MobileDemo.launchRoute(arguments: ["app", "-AingCheckDemo", "YES"])) == nil)
    }

    @Test("데모 픽스처(session/): 실제 서비스 디코드를 지나 가입 → 합류 → 로그인 상태가 된다(고유 호스트)")
    func demoFixturesDriveSignUp() async throws {
        let host = BaseStub.makeHost("signup-demo")
        let index = MobileDemoFixtures.load()
        #expect(index.duplicateKeys.isEmpty, "\(index.duplicateKeys)")
        MobileStubURLProtocol.register(host: host) { index.response(for: $0, scenario: "signup") }
        let storage = BaseStub.makeStorage()
        defer { BaseStub.tearDown(host: host, storage: storage) }
        let session = MobileSessionStore(
            service: BaseStub.makeService(host: host),
            vault: InMemoryTokenVault(),
            storage: storage,
            appInfo: BaseStub.appInfo,
            installationID: MobileDemo.installationID,
            clock: .fixed(MobileClock.demoInstant)
        )
        session.clientReleaseTimeoutSeconds = 0
        await session.launch()
        #expect(session.phase == .signedOut)

        let store = MobileSignUpStore(session: session)
        store.displayName = "민트"
        store.email = MobileDemo.email
        store.password = "demo-password"
        store.ageConfirmed = true
        store.termsAgreed = true
        store.teamCode = "AING7K2Q"
        await store.previewTeamCode().value
        #expect(store.joinPreview?.name == "아잉 데모팀")
        #expect(store.joinPreview?.memberCount == 6)
        await store.submit()?.value
        #expect(session.phase == .signedIn)
        #expect(session.session?.userID == MobileDemo.userID)
        await session.pendingDeviceRegistration?.value
        #expect(await baseWaitUntil { session.profile?.teamName == "아잉 데모팀" })
        #expect(MobileForbiddenCalls.violations(in: MobileStubURLProtocol.requests(host: host)).isEmpty)
    }

    // MARK: - 소스 계약

    @Test("소스 계약: 가입·재설정 화면과 스토어는 맥 전용 API 를 부르지 않고, 세션은 adoptSignedInSession 한 길로만 잇는다")
    func sourceContract() throws {
        let files = [
            "Sources/CheckMobileKit/Session/MobileSignUpStore.swift",
            "Sources/CheckMobileKit/Session/MobileSignUpView.swift",
            "Sources/CheckMobileKit/Session/MobilePasswordResetStore.swift",
            "Sources/CheckMobileKit/Session/MobilePasswordResetView.swift",
            "Sources/CheckMobileKit/Session/MobileSessionViews.swift",
        ]
        let banned = ["WorkTimerStore", "takePokes", "workTick", "work_tick", "closeAbandonedSessions", "syncUltraWallet", "buyUltra",
                      "updateAppVersion", "updateFocusMode", "heartbeat(", "startWork(", "stopWork(", "sendPoke", "upsertTokenUsage",
                      "reportDeviceInput", "upsertStatusDevice", "reopenSession", "MacOnly"]
        for file in files {
            let code = stripComments(try IntegrationContractTests.code(file))
            #expect(!code.isEmpty, "\(file) 이 비었다")
            for word in banned {
                #expect(!code.contains(word), "\(file) 이 \(word) 를 참조한다")
            }
        }
        // 세션을 잇는 길은 세션 스토어의 adoptSignedInSession 하나 — 스토어 둘이 키체인·기기 등록을 따로 하지 않는다.
        for store in ["Sources/CheckMobileKit/Session/MobileSignUpStore.swift", "Sources/CheckMobileKit/Session/MobilePasswordResetStore.swift"] {
            let code = stripComments(try IntegrationContractTests.code(store))
            #expect(code.contains("adoptSignedInSession("), "\(store) 가 로그인 성공과 같은 길을 타지 않는다")
            for direct in ["vault.write(", "AingSharedKeys.userID", "registerDevice(", "requestDeviceRegistration("] {
                #expect(!code.contains(direct), "\(store) 가 \(direct) 를 직접 한다(길이 갈린다)")
            }
        }
        let session = stripComments(try IntegrationContractTests.code("Sources/CheckMobileKit/Session/MobileSessionStore.swift"))
        #expect(session.components(separatedBy: "enterSignedIn(registrationReason: .signIn)").count == 2, "폼 로그인 마무리는 adoptSignedInSession 한 곳")
        // 화면: 재디자인 B 부품만 · 채운 버튼은 화면당 하나 · 새 색을 만들지 않는다.
        for view in ["Sources/CheckMobileKit/Session/MobileSignUpView.swift", "Sources/CheckMobileKit/Session/MobilePasswordResetView.swift"] {
            let code = stripComments(try IntegrationContractTests.code(view))
            #expect(code.components(separatedBy: "kind: .filled").count - 1 == 1, "\(view) 에 채운 버튼이 하나가 아니다")
            for part in ["MobileCenteredScreen", "MobileBrandHeader", "InsetGroup", "GroupRow", "AingButton", "InlineNotice"] {
                #expect(code.contains(part), "\(view) 가 \(part) 를 쓰지 않는다")
            }
            #expect(!code.contains("Color(red:") && !code.contains("Color(hex") && !code.contains(".shadow("), "\(view) 가 새 색·그림자를 만든다")
        }
        // 1.0.20 가입 화면(MV-03): 센터 칸 · 팀 만들기가 없고, 별명 줄 · 초대 코드(선택) · 체크 둘이 있다.
        let signUpView = stripComments(try IntegrationContractTests.code("Sources/CheckMobileKit/Session/MobileSignUpView.swift"))
        #expect(!signUpView.contains("CenterLabel") && !signUpView.contains("createTeam"), "가입 화면에 센터 · 팀 만들기가 남았다")
        #expect(signUpView.components(separatedBy: "MobileCheckToggleStyle()").count - 1 == 2, "만 14세 · 약관 체크가 둘이 아니다")
        #expect(signUpView.contains("store.nameLine") && signUpView.contains("await store.checkDisplayName()"), "별명 미리 검사 줄이 없다")
        #expect(signUpView.contains("store.inviteCodeLabel"), "초대 코드 칸 이름이 모드를 따르지 않는다")
        let login = stripComments(try IntegrationContractTests.code("Sources/CheckMobileKit/Session/MobileSessionViews.swift"))
        #expect(!login.contains("맥 앱에서"), "로그인 화면이 아직 맥 앱 안내를 한다")
        #expect(login.contains(".signUp(createTeam: false)") && login.contains(".passwordReset"), "로그인 화면에서 가입·재설정으로 가는 길이 없다")
    }
}
