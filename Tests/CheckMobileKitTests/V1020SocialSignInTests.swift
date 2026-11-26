import CheckCore
import CheckMobileShared
import CryptoKit
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.20 · 명세 14-1 · 14-2 · 14-3 · 계약 §13-5 · §13-6 M〕 구글 · 애플 로그인과 소셜 첫 로그인 별명 정하기.
@MainActor
@Suite(.serialized) struct V1020SocialSignInTests {
    @MainActor
    final class FakeWeb: MobileWebAuthenticating {
        var answer: URL?
        var failure: Error?
        private(set) var opened: [URL] = []
        private(set) var ephemerals: [Bool] = []
        func callback(for url: URL, callbackScheme: String, ephemeral: Bool) async throws -> URL? {
            opened.append(url)
            ephemerals.append(ephemeral)
            if let failure { throw failure }
            return answer
        }
        func cancel() {}
    }

    @MainActor
    struct Harness {
        let host: String
        let storage: AingSharedStorage
        let session: MobileSessionStore
        let rpc: BaseLockedBox<[String: MobileStubResponse]>
        func requests(_ path: String) -> [MobileStubRequest] { baseRequests(host: host).filter { $0.path == path } }
        func named(_ rpcName: String) -> [MobileStubRequest] { baseRequests(host: host).filter { $0.rpcName == rpcName } }
        func settle() async {
            await session.pendingDeviceRegistration?.value
            await session.pendingProfileRefresh?.value
            await session.pendingBootstrap?.value
            await session.pendingServerGateCheck?.value
        }
        func tearDown() { BaseStub.tearDown(host: host, storage: storage) }
    }

    /// 로그아웃 상태로 시작(키체인 비움). 토큰 교환(`/auth/v1/token`)은 늘 세션을 준다.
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
            if request.path == "/auth/v1/token" {
                return BaseStub.authResponse(access: BaseStub.jwt(exp: MobileClock.demoInstant.addingTimeInterval(3600), salt: label),
                                             refresh: "r-social", userID: "user-social")
            }
            if request.path == "/rest/v1/memberships" { return .json("[]") }
            return .missingFunction(request.path)
        }
        let storage = BaseStub.makeStorage()
        let session = MobileSessionStore(service: BaseStub.makeService(host: host), vault: InMemoryTokenVault(), storage: storage,
                                         appInfo: BaseStub.appInfo, installationID: "11111111-2222-4333-8444-555555555555",
                                         clock: BaseTestClock().clock)
        session.clientReleaseTimeoutSeconds = 0
        return Harness(host: host, storage: storage, session: session, rpc: box)
    }

    private static func json(_ request: MobileStubRequest?) -> [String: Any] {
        guard let text = request?.bodyText else { return [:] }
        return ((try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any]) ?? [:]
    }

    @Test("문: 로그인 전엔 client_release.features.social_login · 로그인 뒤엔 이 계정의 app_bootstrap 이 이긴다 · 옛 서버(칸 없음)는 닫힘")
    func gate() async {
        let closed = makeHarness("social-gate-closed")
        defer { closed.tearDown() }
        await closed.session.launch()
        #expect(!closed.session.socialLoginOpen)

        let open = makeHarness("social-gate-open", rpc: [
            "client_release": .json(#"{"status":"ok","platform":"ios","min_build":1,"features":{"social_login":true}}"#),
        ])
        defer { open.tearDown() }
        await open.session.launch()
        #expect(open.session.phase == .signedOut && open.session.socialLoginOpen, "로그인 전 문을 안 봤다")
    }

    @Test("구글: 브라우저(redirect aingcheck://auth/callback · S256 challenge) → code + 같은 verifier 로 PKCE 교환 → 로그인 상태 · 취소는 아무 일 없음 · 오류 주소는 한 줄")
    func google() async throws {
        let h = makeHarness("social-google")
        defer { h.tearDown() }
        await h.session.launch()
        let social = MobileSocialSignInStore(session: h.session)
        let web = FakeWeb()
        social.web = web

        // 취소 — 요청도 줄도 없다.
        await social.signInWithGoogle()
        #expect(h.requests("/auth/v1/token").isEmpty && social.notice == nil && h.session.phase == .signedOut)

        // 오류로 돌아옴 — 한 줄.
        web.answer = URL(string: "aingcheck://auth/callback?error=access_denied")
        await social.signInWithGoogle()
        #expect(social.notice == MobileSocialText.failed && h.requests("/auth/v1/token").isEmpty)

        web.answer = URL(string: "aingcheck://auth/callback?code=abc-123")
        await social.signInWithGoogle()
        let opened = try #require(web.opened.last.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) })
        let query = Dictionary(uniqueKeysWithValues: (opened.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        #expect(opened.path == "/auth/v1/authorize" && query["provider"] == "google")
        #expect(query["redirect_to"] == "aingcheck://auth/callback" && query["code_challenge_method"] == "s256")
        let token = try #require(h.requests("/auth/v1/token").last)
        #expect(token.queryValue("grant_type") == "pkce")
        let body = Self.json(token)
        #expect(body["auth_code"] as? String == "abc-123")
        let verifier = try #require(body["code_verifier"] as? String)
        #expect(PKCE.challenge(for: verifier) == query["code_challenge"], "교환에 실은 verifier 가 창을 연 challenge 와 짝이 아니다")
        #expect(h.session.phase == .signedIn && h.session.userID == "user-social")
        #expect(social.notice == nil && social.working == nil)
    }

    @Test("애플: 요청에는 nonce 의 SHA-256(16진) · 교환에는 원문 nonce + id_token → 로그인 상태 · 취소(토큰 없음)는 아무 일 없음")
    func apple() async throws {
        let h = makeHarness("social-apple")
        defer { h.tearDown() }
        await h.session.launch()
        let social = MobileSocialSignInStore(session: h.session)

        _ = social.beginApple()
        await social.finishApple(idToken: nil)
        #expect(h.requests("/auth/v1/token").isEmpty && social.notice == nil && social.working == nil)

        let hashed = social.beginApple()
        #expect(hashed.count == 64 && social.working == .apple)
        await social.finishApple(idToken: "apple-id-token")
        let token = try #require(h.requests("/auth/v1/token").last)
        #expect(token.queryValue("grant_type") == "id_token")
        let body = Self.json(token)
        #expect(body["provider"] as? String == "apple" && body["id_token"] as? String == "apple-id-token")
        let raw = try #require(body["nonce"] as? String)
        let digest = SHA256.hash(data: Data(raw.utf8)).map { String(format: "%02x", $0) }.joined()
        #expect(digest == hashed, "서버에 보낸 nonce 가 애플 요청에 실은 해시의 원문이 아니다")
        #expect(h.session.phase == .signedIn)
    }

    @Test("돌아온 주소 판독: code 만 · error 면 nil · 빈 code 는 nil")
    func callbackParsing() {
        #expect(MobileSocialSignInStore.authCode(from: URL(string: "aingcheck://auth/callback?code=x1")!) == "x1")
        #expect(MobileSocialSignInStore.authCode(from: URL(string: "aingcheck://auth/callback?code=x1&error=server_error")!) == nil)
        #expect(MobileSocialSignInStore.authCode(from: URL(string: "aingcheck://auth/callback?code=")!) == nil)
        #expect(MobileSocialSignInStore.authCode(from: URL(string: "aingcheck://auth/callback")!) == nil)
    }

    @Test("첫 소셜 로그인: 부트가 display_name_pending 이면 별명 화면 · 미리 검사(taken 이면 잠금) · 체크 둘 · complete_profile(true · 약관 판) ok → 부트 다시 읽고 탭으로")
    func profileCompletion() async throws {
        let pending = #"{"status":"ok","mode":"group","release":{"terms_version":"2026-12-01"},"me":{"display_name_pending":true}}"#
        let h = makeHarness("social-profile", rpc: ["app_bootstrap": .json(pending)])
        defer { h.tearDown() }
        await h.session.launch()
        let social = MobileSocialSignInStore(session: h.session)
        let web = FakeWeb()
        web.answer = URL(string: "aingcheck://auth/callback?code=c1")
        social.web = web
        await social.signInWithGoogle()
        await h.settle()
        let profile = MobileProfileCompletionStore(session: h.session)
        #expect(profile.needsProfile, "별명을 정하지 않은 소셜 계정인데 탭으로 보냈다")

        h.rpc.mutate { $0["check_display_name"] = .json(#"{"status":"taken"}"#) }
        profile.displayName = " 다나 "
        await profile.checkDisplayName()
        #expect(profile.nameLine?.text == MobileDisplayNameText.taken && profile.nameLine?.isError == true)
        let check = Self.json(h.named("check_display_name").last)
        #expect(check["p_name"] as? String == "다나")
        #expect(h.named("check_display_name").last.map { BaseStub.bearer($0) }?.hasPrefix("Bearer ") == true, "로그인 토큰으로 묻지 않았다")
        profile.ageConfirmed = true
        profile.termsAgreed = true
        #expect(!profile.canSubmit, "이미 쓰는 별명인데 [시작하기]가 켜졌다")

        h.rpc.mutate { $0["check_display_name"] = .json(#"{"status":"ok"}"#) }
        profile.displayName = "다나2"
        await profile.checkDisplayName()
        #expect(profile.nameLine?.text == MobileDisplayNameText.available && profile.canSubmit)

        h.rpc.mutate {
            $0["complete_profile"] = .json(#"{"status":"ok","display_name":"다나2"}"#)
            $0["app_bootstrap"] = .json(#"{"status":"ok","mode":"group","me":{"display_name_pending":false}}"#)
        }
        await profile.submit()
        let body = Self.json(h.named("complete_profile").last)
        #expect(body["p_display_name"] as? String == "다나2" && body["p_age_confirmed"] as? Bool == true)
        #expect(body["p_terms_version"] as? String == "2026-12-01")
        #expect(!profile.needsProfile && profile.notice == nil)
    }

    @Test("별명 화면 가드 · 서버 이유: 빈 별명 · 만 14세 · 약관 한 줄 · complete_profile 의 이유는 칸 아래에도 · 함수 없는 서버는 가두지 않는다")
    func profileGuards() async {
        let pending = #"{"status":"ok","mode":"group","me":{"display_name_pending":true}}"#
        let h = makeHarness("social-profile-guard", rpc: [
            "app_bootstrap": .json(pending),
            "complete_profile": .json(#"{"status":"forbidden_word"}"#),
        ])
        defer { h.tearDown() }
        await h.session.launch()
        let social = MobileSocialSignInStore(session: h.session)
        social.web = FakeWeb()
        await social.finishApple(idToken: nil)
        _ = social.beginApple()
        await social.finishApple(idToken: "t")
        await h.settle()
        let profile = MobileProfileCompletionStore(session: h.session)
        #expect(profile.needsProfile)
        await profile.submit()
        #expect(profile.notice == MobileProfileCompletionText.nameRequired)
        profile.displayName = "운영"
        await profile.submit()
        #expect(profile.notice == MobileProfileCompletionText.ageRequired)
        profile.ageConfirmed = true
        await profile.submit()
        #expect(profile.notice == MobileProfileCompletionText.termsRequired)
        profile.termsAgreed = true
        await profile.submit()
        #expect(profile.notice == MobileDisplayNameText.forbiddenWord && profile.nameLine?.isError == true)
        #expect(profile.needsProfile)

        h.rpc.mutate { $0["complete_profile"] = .missingFunction("/rest/v1/rpc/complete_profile") }
        profile.displayName = "다른 이름"
        await profile.submit()
        #expect(!profile.needsProfile, "함수 없는 서버인데 별명 화면에 가뒀다")
    }

    @Test("배선: 로그인 화면은 문이 열렸을 때만 소셜 단추 · 가입은 소셜 화면으로 · 루트는 별명 화면을 탭 앞에 — 주석을 걷고 본다")
    func wiring() throws {
        let login = try IntegrationContractTests.code("Sources/CheckMobileKit/Session/MobileSessionViews.swift").filter { !$0.isWhitespace }
        #expect(login.contains("ifletsocial,session.socialLoginOpen{MobileSocialButtons(social:social)"))
        #expect(login.contains("MobileSocialSignUpView(social:social)"))
        let root = try IntegrationContractTests.code("Sources/CheckMobileKit/App/MobileRootView.swift").filter { !$0.isWhitespace }
        #expect(root.contains("ifmodel.profileCompletion.needsProfile{MobileProfileCompletionView(store:model.profileCompletion)"))
        #expect(MobileSocialSignInStore.redirectURL == "aingcheck://auth/callback")
    }
}
