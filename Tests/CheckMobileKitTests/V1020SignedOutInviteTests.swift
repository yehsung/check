import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.20 · DV-14 · 명세 10 '앱 있음 · 로그인 전'〕 로그아웃 상태에서 초대 링크를 열면: 링크 보관(로그인 뒤 같은 초대 시트) · 로그인 화면 위 띠
/// (그룹 이름은 anon `team_preview` — 켜는 날 전엔 not_enabled 라 이름 없는 띠) · 가입 화면 '초대 코드' 칸 미리 채움 ·
/// 가입하며 그 코드로 들어갔으면 로그인 뒤 시트를 다시 띄우지 않는다.
@MainActor
@Suite("1.0.20 — 로그인 전 초대 링크 · 로그인 화면 띠", .serialized)
struct V1020SignedOutInviteTests {
    nonisolated static let code = "K7Q2M9XA"
    nonisolated static let link = URL(string: "https://aing-check.vercel.app/g/k7q2-m9xa")!

    private func makeSignedOut(_ label: String, preview: MobileStubResponse?) async -> (MobileAppModel, String, AingSharedStorage) {
        let host = BaseStub.makeHost(label)
        let fresh = BaseStub.jwt(exp: MobileClock.demoInstant.addingTimeInterval(3600))
        MobileStubURLProtocol.register(host: host) { request in
            switch request.rpcName {
            case "client_release": return BaseStub.releaseOK
            case "register_device": return BaseStub.registerOK
            case "team_preview": return preview ?? .missingFunction(request.path)
            default: break
            }
            if request.path == "/auth/v1/token" { return BaseStub.authResponse(access: fresh, refresh: "r", userID: "u-invite") }
            if request.path == "/auth/v1/logout" { return .json("{}") }
            if request.path == "/rest/v1/memberships" { return BaseStub.membershipOK }
            return .missingFunction(request.path)
        }
        let storage = BaseStub.makeStorage()
        let environment = MobileEnvironment(
            service: BaseStub.makeService(host: host),
            vault: InMemoryTokenVault(),
            storage: storage,
            appInfo: BaseStub.appInfo,
            clock: BaseTestClock().clock,
            installationID: "11111111-2222-4333-8444-555555555555",
            realtimeTransport: nil,
            runsTimers: false,
            reloadWidgetTimelines: {}
        )
        let model = MobileAppModel(environment: environment)
        model.session.clientReleaseTimeoutSeconds = 0
        model.start()
        _ = await baseWaitUntil { model.session.phase == .signedOut }
        return (model, host, storage)
    }

    @Test("로그아웃 상태 초대 링크(group 서버): 보관 · anon team_preview(다듬은 코드 · 로그인 토큰 없음) · 띠 '<그룹>' 초대 · 가입 칸 미리 채움")
    func bannerNamesGroup() async throws {
        let (model, host, storage) = await makeSignedOut("invite-named", preview: .json(#"{"status":"ok","team":{"name":"주말 스터디","member_count":4}}"#))
        defer { BaseStub.tearDown(host: host, storage: storage) }
        #expect(model.handleOpenURL(Self.link), "로그아웃 상태 초대 링크를 버렸다")
        #expect(model.pendingLaunchRoute == .groupInvite(code: "k7q2-m9xa"))
        #expect(model.session.signedOutInvite?.code == Self.code, "코드를 다듬지 않았다")
        #expect(model.session.signedOutInvite?.bannerText == MobileInviteBannerText.generic, "답이 오기 전엔 이름 없는 띠")
        _ = await baseWaitUntil { model.session.signedOutInvite?.groupName != nil }
        #expect(model.session.signedOutInvite?.bannerText == "'주말 스터디' 초대를 받았어요 · 로그인하거나 가입하면 이어서 볼 수 있어요")
        let preview = try #require(MobileStubURLProtocol.requests(host: host).first { $0.rpcName == "team_preview" })
        #expect(preview.jsonBody["p_code"] as? String == Self.code)
        #expect(!(BaseStub.bearer(preview).contains("u-invite")), "로그인 전 미리보기에 사용자 토큰이 실렸다")

        let signUp = MobileSignUpStore(session: model.session)
        #expect(signUp.teamCode == Self.code, "가입 화면 초대 코드 칸이 비어 있다")

        // 같은 링크를 다시 열어도 다시 묻지 않는다.
        _ = model.handleOpenURL(Self.link)
        await baseYield()
        #expect(MobileStubURLProtocol.requests(host: host).filter { $0.rpcName == "team_preview" }.count == 1)
    }

    @Test("켜는 날 전(not_enabled) · 함수 없음 → 이름 없는 띠 · 없는 코드 · 만료 · 가득 → 그 까닭 한 줄")
    func bannerFallbacks() async throws {
        let cases: [(String, MobileStubResponse?, String)] = [
            ("off", .json(#"{"status":"not_enabled"}"#), MobileInviteBannerText.generic),
            ("missing", nil, MobileInviteBannerText.generic),
            ("notfound", .json(#"{"status":"not_found"}"#), "없는 초대 코드예요"),
            ("expired", .json(#"{"status":"expired"}"#), "만료된 코드예요 · 그룹장에게 새 코드를 받아 주세요"),
            ("full", .json(#"{"status":"full"}"#), "인원이 다 찬 그룹이에요"),
        ]
        for (label, answer, expected) in cases {
            let (model, host, storage) = await makeSignedOut("invite-\(label)", preview: answer)
            defer { BaseStub.tearDown(host: host, storage: storage) }
            #expect(model.handleOpenURL(Self.link))
            await model.session.noteSignedOutInvite(code: "other")?.value   // 다른 코드로 한 번 더(늦은 답 버림 확인 겸)
            await model.session.noteSignedOutInvite(code: Self.code)?.value
            #expect(model.session.signedOutInvite?.code == Self.code, "\(label)")
            #expect(model.session.signedOutInvite?.bannerText == expected, "\(label): \(model.session.signedOutInvite?.bannerText ?? "nil")")
        }
    }

    @Test("로그인하면 띠를 내리고 보관한 초대를 연다 · 가입하며 같은 코드로 들어갔으면 시트를 다시 띄우지 않는다 · 로그인 상태에선 띠를 세우지 않는다")
    func signInOpensOrSkips() async throws {
        let (model, host, storage) = await makeSignedOut("invite-signin", preview: .json(#"{"status":"not_enabled"}"#))
        defer { BaseStub.tearDown(host: host, storage: storage) }
        #expect(model.handleOpenURL(Self.link))
        let before = model.router.routeSerial
        await model.session.signIn(email: "a@b.c", password: "pw")
        #expect(model.session.isSignedIn)
        #expect(model.session.signedOutInvite == nil && model.session.inviteJoinedAtSignUp == nil, "로그인했는데 띠가 남았다")
        #expect(model.pendingLaunchRoute == nil && model.router.routeSerial != before, "보관한 초대를 열지 않았다")
        #expect(model.session.noteSignedOutInvite(code: Self.code) == nil && model.session.signedOutInvite == nil, "로그인 상태에서 띠를 세웠다")

        await model.session.signOut()
        #expect(model.handleOpenURL(Self.link))
        model.session.noteInviteJoinedAtSignUp(code: "k7q2 m9xa")
        let skipped = model.router.routeSerial
        await model.session.signIn(email: "a@b.c", password: "pw")
        #expect(model.pendingLaunchRoute == nil && model.router.routeSerial == skipped, "가입하며 이미 든 초대 시트를 다시 띄웠다")
        #expect(model.session.signedOutInvite == nil && model.session.inviteJoinedAtSignUp == nil)
    }

    @Test("소스 계약: 로그인 화면 맨 위 띠 · 가입 스토어 미리 채움 · 합류 성공 표시 · 앱 모델 세 자리")
    func wiring() throws {
        let login = try IntegrationContractTests.code("Sources/CheckMobileKit/Session/MobileSessionViews.swift").filter { !$0.isWhitespace }
        // 〔1.0.25 · GGL §3-2〕 띠 아래 막힌 게임 한 줄(문제 있는 초대면 값이 없다 — `MobileSignedOutInvite.resolved`).
        #expect(login.contains("ifletinvite=session.signedOutInvite{MobileInviteBanner(text:invite.bannerText,badgeName:invite.badgeName,photoURL:invite.photoURL,gameBlocksLine:invite.gameBlocksLine)"))
        let signUp = try IntegrationContractTests.code("Sources/CheckMobileKit/Session/MobileSignUpStore.swift").filter { !$0.isWhitespace }
        #expect(signUp.contains("ifletinvite=session.signedOutInvite{teamForm.teamCode=invite.code}"))
        #expect(signUp.contains("session.noteInviteJoinedAtSignUp(code:code)"))
        let model = try IntegrationContractTests.code("Sources/CheckMobileKit/App/MobileAppModel.swift").filter { !$0.isWhitespace }
        #expect(model.components(separatedBy: "session.noteSignedOutInvite(code:code)").count - 1 == 2, "복원 실패 갈래 · 로그아웃 링크 갈래 두 곳")
        #expect(model.contains("letjoinedAtSignUp=session.takeSignedOutInvite(route:inviteCode)") && model.contains("if!joinedAtSignUp{router.open(route)}"))
    }
}
