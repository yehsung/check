import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.20 · 출시 전 · 권고안 social-reauth-delete-limits.md · 계약 §13-7 11-26 G11 줄〕 계정 삭제 본인 확인을 세 기기와 맞춘다.
///  - 비밀번호 재인증이 **다른 계정**을 가리키면 지우지 않는다(맥 `deleteMyAccount` · 안드로이드 a2236909 와 같은 구멍 막기).
///  - 대표 #d_HTFKRoLs8AMI "지울 때는 매번 새로 로그인하게 하기": 구글 다시 확인은 저장된 로그인을 쓰지 않는 창 + 계정 고르기. 평소 로그인은 그대로.
///  - 대표 #d_AA6lS3Yjfs7e: 다른 ID 로 다시 확인해 새 빈 계정이 생기면 그 세션 토큰으로 `discard_reauth_account()` → 그 세션만 닫음.
///  - 다시 확인 창이 떠 있어도 [✕] · 로그아웃 · 5분으로 언제든 그만둔다(그만둠 = 지우지 않음).
@MainActor
@Suite("계정 삭제 본인 확인 · 다른 계정 · 새 로그인 창 · 그만두기(1.0.20)", .serialized)
struct V1020DeletionReauthTests {
    nonisolated static let me = RankMeFixture.userID
    nonisolated static let freshAccess = "fresh-access-reauth-1126"
    nonisolated static let rightPassword = "correct-horse-1126"

    /// 창을 띄운 채 기다린다 — `cancel()` 이 와야 nil(취소)로 끝난다.
    @MainActor
    final class HangingWeb: MobileWebAuthenticating {
        private var continuation: CheckedContinuation<URL?, Error>?
        private(set) var opened: [(url: URL, ephemeral: Bool)] = []
        private(set) var cancels = 0
        var isShowing: Bool { continuation != nil }
        func callback(for url: URL, callbackScheme: String, ephemeral: Bool) async throws -> URL? {
            opened.append((url, ephemeral))
            return try await withCheckedThrowingContinuation { self.continuation = $0 }
        }
        func cancel() {
            cancels += 1
            continuation?.resume(returning: nil)
            continuation = nil
        }
    }

    @MainActor
    final class HangingApple: MobileAppleAuthorizing {
        private var continuation: CheckedContinuation<MobileAppleCredential?, Error>?
        private(set) var cancels = 0
        var isShowing: Bool { continuation != nil }
        func authorize(nonceSHA256: String) async throws -> MobileAppleCredential? {
            try await withCheckedThrowingContinuation { self.continuation = $0 }
        }
        func cancel() {
            cancels += 1
            continuation?.resume(returning: nil)
            continuation = nil
        }
    }

    nonisolated static func myAccount(_ providers: [String]) -> MobileStubResponse {
        let list = providers.map { "\"\($0)\"" }.joined(separator: ",")
        return .json(#"{"status":"ok","user_id":"\#(me)","providers":[\#(list)]}"#)
    }

    /// 다시 확인(비밀번호 · id_token · pkce)은 `reauthUser` 의 새 세션을 준다. `discard` 가 nil 이면 함수 없음(404).
    nonisolated static func responder(providers: [String], reauthUser: String = me, discard: MobileStubResponse? = nil)
        -> @Sendable (MobileStubRequest) -> MobileStubResponse? {
        { request in
            if request.rpcName == "my_account" { return myAccount(providers) }
            if request.path == "/auth/v1/token" {
                switch request.queryValue("grant_type") ?? "" {
                case "password":
                    guard request.jsonBody["password"] as? String == rightPassword else {
                        return .json(#"{"code":400,"error_code":"invalid_credentials","msg":"Invalid login credentials"}"#, status: 400)
                    }
                    return BaseStub.authResponse(access: freshAccess, refresh: "fresh-refresh", userID: reauthUser)
                case "id_token", "pkce":
                    return BaseStub.authResponse(access: freshAccess, refresh: "fresh-refresh", userID: reauthUser)
                default: break
                }
            }
            if request.rpcName == "discard_reauth_account", let discard { return discard }
            if request.rpcName == "delete_my_account" { return MobileStubResponse(status: 204, body: Data()) }
            if request.path == "/auth/v1/logout" { return .json("{}") }
            return nil
        }
    }

    private func paths(_ harness: RankMeHarness) -> [String] {
        harness.requests.map { $0.rpcName.map { "rpc/\($0)" } ?? $0.path }
    }

    private func expectSignedIn(_ harness: RankMeHarness, sourceLocation: SourceLocation = #_sourceLocation) {
        let session = harness.model.session
        #expect(session.isSignedIn && session.userID == Self.me, "지금 계정이 그대로여야 한다", sourceLocation: sourceLocation)
        #expect(harness.storage.defaults.string(forKey: AingSharedKeys.userID) == Self.me, sourceLocation: sourceLocation)
        #expect(!harness.me.isDeletingAccount && !session.isDeletingAccount && !harness.me.isReauthenticatingForDeletion,
                sourceLocation: sourceLocation)
    }

    // MARK: 1. 비밀번호 길 · 다른 계정

    @Test("비밀번호 재인증이 다른 계정을 가리키면 지우지 않는다: 재인증 세션만 닫고(새 토큰 · local) 맥 · 안드로이드와 같은 글 · 사진 · delete_my_account 없음")
    func passwordReauthOtherAccountStops() async throws {
        let harness = await RankMeHarness(label: "del-pw-other",
                                          responder: Self.responder(providers: ["email"], reauthUser: "someone-else-uid"))
        defer { harness.tearDown() }
        await harness.me.accountDeletionDidAppear()
        #expect(harness.me.accountDeletionMethod == .password)
        harness.me.accountDeletionPassword = Self.rightPassword
        await harness.barrier()
        MobileStubURLProtocol.clearRequests(host: harness.host)

        #expect(await harness.me.deleteAccount() == false)
        #expect(harness.me.accountDeletionNotice == "지금 로그인한 계정과 다른 계정이에요 — 로그아웃한 뒤 다시 시도해 주세요")
        await harness.barrier()
        #expect(paths(harness) == ["/auth/v1/token", "/auth/v1/logout"], "다른 계정이면 재인증 세션만 닫는다: \(paths(harness))")
        let logout = try #require(harness.requests.first { $0.path == "/auth/v1/logout" })
        #expect(BaseStub.bearer(logout) == "Bearer \(Self.freshAccess)" && logout.queryValue("scope") == "local",
                "닫는 것은 재인증 세션이지 앱 세션이 아니다")
        #expect(harness.requests(rpc: "discard_reauth_account").isEmpty, "메일 로그인은 새 계정을 만들지 않는다 — 지워 달라 하지 않는다")
        expectSignedIn(harness)
        #expect(MeText.deleteAccountFailure(.accountMismatch) == "지금 로그인한 계정과 다른 계정이에요 — 로그아웃한 뒤 다시 시도해 주세요")
    }

    @Test("소스 계약: 비밀번호 길도 같은 사람인지 본 뒤에만 지운다(재인증 → 같은 사람 → finishAccountDeletion)")
    func passwordPathChecksIdentityBeforeDeleting() throws {
        let session = try IntegrationContractTests.code("Sources/CheckMobileKit/Session/MobileSessionStore.swift")
        let start = try #require(session.range(of: "func deleteAccount(password: String)"))
        let end = try #require(session.range(of: "func deleteSocialAccount("))
        let body = session[start.upperBound..<end.lowerBound]
        let signIn = try #require(body.range(of: "service.signIn(email: email, password: password)"))
        let same = try #require(body.range(of: "guard reauth.userID == me else"))
        let finish = try #require(body.range(of: "return await finishAccountDeletion("))
        #expect(signIn.lowerBound < same.lowerBound && same.lowerBound < finish.lowerBound, "같은 사람인지 보기 전에 지운다")
        #expect(body.contains("return .failed(.accountMismatch)"))
    }

    // MARK: 2. 다른 소셜 ID → 빈 계정 지워 달라기

    @Test("다른 구글 ID 로 다시 확인: 그 세션 토큰으로 discard_reauth_account({}) → 그 세션만 닫음 → '다른 계정' · 지금 계정은 그대로 · 서버 답(지움 · 남김 · 없음)과 상관없이 같은 흐름")
    func otherSocialIDDiscardsThenSignsOut() async throws {
        let answers: [(String, MobileStubResponse?)] = [
            ("discarded", .json(#"{"status":"discarded"}"#)),
            ("kept", .json(#"{"status":"kept","reason":"not_fresh"}"#)),
            ("missing", nil),
        ]
        for (label, answer) in answers {
            let harness = await RankMeHarness(label: "del-google-other-\(label)",
                                              responder: Self.responder(providers: ["google"], reauthUser: "fresh-empty-uid", discard: answer))
            defer { harness.tearDown() }
            let web = V1020SocialAccountDeletionTests.FakeWeb()
            web.answer = URL(string: "aingcheck://auth/callback?code=other-google")
            harness.model.social.web = web
            await harness.me.accountDeletionDidAppear()
            await harness.barrier()
            MobileStubURLProtocol.clearRequests(host: harness.host)

            #expect(await harness.me.deleteAccount() == false, "\(label)")
            #expect(harness.me.accountDeletionNotice == "가입한 계정과 다른 계정으로 로그인했어요 · 이 계정을 만든 구글·애플 계정으로 다시 시도해 주세요", "\(label)")
            await harness.barrier()
            #expect(paths(harness) == ["/auth/v1/token", "rpc/discard_reauth_account", "/auth/v1/logout"], "\(label): \(paths(harness))")
            let discard = try #require(harness.requests(rpc: "discard_reauth_account").first)
            #expect(discard.method == "POST" && BaseStub.bearer(discard) == "Bearer \(Self.freshAccess)",
                    "\(label): 지워 달라는 것은 다른 ID 로 들어온 다시 확인 세션의 토큰으로(지금 계정 토큰이면 내 계정이 대상이 된다)")
            #expect(discard.bodyText.trimmingCharacters(in: .whitespacesAndNewlines) == "{}", "\(label): 본문은 {}")
            let logout = try #require(harness.requests.first { $0.path == "/auth/v1/logout" })
            #expect(BaseStub.bearer(logout) == "Bearer \(Self.freshAccess)" && logout.queryValue("scope") == "local")
            #expect(harness.requests(rpc: "delete_my_account").isEmpty)
            expectSignedIn(harness)
            harness.expectNoForbiddenCalls()
        }
    }

    @Test("같은 ID 면 discard_reauth_account 를 부르지 않는다 · 판정 · 답 읽기는 공용 층(AccountDeletionReauth · DiscardReauthAccountResponse)")
    func sameIDNeverDiscards() async throws {
        let harness = await RankMeHarness(label: "del-google-same", responder: Self.responder(providers: ["google"]))
        defer { harness.tearDown() }
        let web = V1020SocialAccountDeletionTests.FakeWeb()
        web.answer = URL(string: "aingcheck://auth/callback?code=same-google")
        harness.model.social.web = web
        await harness.me.accountDeletionDidAppear()
        #expect(await harness.me.deleteAccount())
        #expect(harness.requests(rpc: "discard_reauth_account").isEmpty, "내 계정으로 다시 확인했는데 지워 달라 했다")

        #expect(!AccountDeletionReauth.shouldDiscard(reauthUserID: Self.me, accountUserID: Self.me))
        #expect(AccountDeletionReauth.shouldDiscard(reauthUserID: "fresh-empty-uid", accountUserID: Self.me))
        let decode = { (json: String) in try JSONDecoder().decode(DiscardReauthAccountResponse.self, from: Data(json.utf8)) }
        #expect(try decode(#"{"status":"discarded"}"#).isDiscarded)
        #expect(try decode(#"{"status":"kept","reason":"activity"}"#) == DiscardReauthAccountResponse(status: "kept", reason: "activity"))
        #expect(try !decode(#"{"status":"unauthorized"}"#).isDiscarded && decode(#"{"status":7}"#).status == nil)
    }

    // MARK: 3. 새 로그인 창(대표 #d_HTFKRoLs8AMI)

    @Test("구글 다시 확인은 저장된 로그인을 쓰지 않는 창 + 계정 고르기(prompt=select_account) · 평소 구글 로그인은 그대로(저장된 로그인 · prompt 없음)")
    func googleReauthIsEphemeralWithAccountPicker() async throws {
        let harness = await RankMeHarness(label: "del-google-ephemeral", responder: Self.responder(providers: ["google"]))
        defer { harness.tearDown() }
        let web = V1020SocialAccountDeletionTests.FakeWeb()
        web.answer = URL(string: "aingcheck://auth/callback?code=g")
        harness.model.social.web = web
        await harness.me.accountDeletionDidAppear()
        #expect(await harness.me.deleteAccount())
        let opened = try #require(web.opened.first)
        #expect(web.opened.count == 1 && opened.ephemeral, "삭제 다시 확인 창이 저장된 로그인을 쓴다")
        let items = URLComponents(url: opened.url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        #expect(items.filter { $0.name == "prompt" }.map(\.value) == ["select_account"], "\(opened.url)")
        #expect(items.first { $0.name == "provider" }?.value == "google" && items.contains { $0.name == "code_challenge" })

        // 평소 로그인 주소에는 prompt 가 없고 다시 확인 주소에만 붙는다 — 덧붙일 칸은 공용 층(구글만 · 애플 없음 · 창은 저장 안 함).
        let service = harness.model.context.service
        let plain = try service.socialAuthorizeURL(provider: .google, redirectTo: MobileSocialSignInStore.redirectURL, codeChallenge: "c")
        #expect(!(plain.query ?? "").contains("prompt="))
        let reauthURL = AccountDeletionReauth.authorizeURL(plain, provider: .google)
        #expect(reauthURL.absoluteString == plain.absoluteString + "&prompt=select_account", "앞 칸은 평소 주소와 한 글자도 같아야 한다: \(reauthURL)")
        // 0312dba4 의 extraQueryItems 길과 같은 바이트 · 이미 있으면 바꿔 끼워 두 번 붙지 않는다 · 애플은 그대로.
        let viaExtra = try service.socialAuthorizeURL(provider: .google, redirectTo: MobileSocialSignInStore.redirectURL, codeChallenge: "c",
                                                      extraQueryItems: AccountDeletionReauth.authorizeQueryItems(.google))
        #expect(viaExtra == reauthURL)
        let twice = AccountDeletionReauth.authorizeURL(reauthURL, provider: .google)
        #expect((URLComponents(url: twice, resolvingAgainstBaseURL: false)?.queryItems ?? []).filter { $0.name == "prompt" }.count == 1)
        #expect(AccountDeletionReauth.authorizeURL(plain, provider: .apple) == plain)
        #expect(AccountDeletionReauth.authorizeQueryItems(.apple).isEmpty && AccountDeletionReauth.prefersEphemeralBrowser)

        let views = try IntegrationContractTests.code("Sources/CheckMobileKit/Session/MobileSocialViews.swift")
        #expect(views.contains("session.prefersEphemeralWebBrowserSession = ephemeral"), "창이 받은 값을 쓰지 않는다")
        let store = try IntegrationContractTests.code("Sources/CheckMobileKit/Session/MobileSocialSignIn.swift")
        let signIn = try #require(store.range(of: "func signInWithGoogle()"))
        let reauth = try #require(store.range(of: "func reauthenticate("))
        let signInBody = store[signIn.upperBound..<reauth.lowerBound]
        #expect(signInBody.contains("ephemeral: false") && !signInBody.contains("ephemeral: true"), "평소 로그인이 바뀌었다")
        #expect(store[reauth.upperBound...].contains("ephemeral: AccountDeletionReauth.prefersEphemeralBrowser"))
        #expect(store[reauth.upperBound...].contains("AccountDeletionReauth.authorizeURL(login, provider: .google)"))
        // 9물결: 잠금 판정 · '다른 계정' 글자도 공용 층 한 곳.
        #expect(MeText.deleteAccountMismatch == AccountDeletionCommonText.accountMismatch)
        #expect(!AccountDeletionReauth.closeLocked(isDeleting: true, reauthenticating: true)
                && AccountDeletionReauth.closeLocked(isDeleting: true, reauthenticating: false)
                && !AccountDeletionReauth.closeLocked(isDeleting: false, reauthenticating: false))
        let settings = try IntegrationContractTests.code("Sources/CheckMobileKit/Me/MeStoreSettings.swift").filter { !$0.isWhitespace }
        #expect(settings.contains("AccountDeletionReauth.closeLocked(isDeleting:isDeletingAccount,reauthenticating:isReauthenticatingForDeletion)"))
    }

    // MARK: 4. 언제든 그만두기

    @Test("구글 창이 떠 있는 동안 ✕ 는 잠기지 않고, 그만두면 창을 닫고 '마치지 않아' · 요청 0 · 지금 계정 그대로")
    func closeWhileGoogleWindowCancels() async throws {
        let harness = await RankMeHarness(label: "del-google-cancel", responder: Self.responder(providers: ["google"]))
        defer { harness.tearDown() }
        let web = HangingWeb()
        harness.model.social.web = web
        await harness.me.accountDeletionDidAppear()
        await harness.barrier()
        MobileStubURLProtocol.clearRequests(host: harness.host)

        let running = Task { await harness.me.deleteAccount() }
        #expect(await baseWaitUntil { web.isShowing })
        #expect(harness.me.isDeletingAccount && harness.me.isReauthenticatingForDeletion)
        #expect(!harness.me.accountDeletionLocksClose, "창이 떠 있는데 ✕ 가 잠겼다(서버엔 아직 아무것도 안 갔다)")
        harness.me.cancelAccountDeletionReauth()
        #expect(await running.value == false)
        #expect(web.cancels == 1)
        #expect(harness.me.accountDeletionNotice == "다시 로그인을 마치지 않아 계정을 지우지 않았어요")
        await harness.barrier()
        #expect(harness.requests.isEmpty, "그만뒀는데 요청이 나갔다: \(paths(harness))")
        expectSignedIn(harness)

        // 다시 열면 앞 '취소' 한 줄은 지운다.
        await harness.me.accountDeletionDidAppear()
        #expect(harness.me.accountDeletionNotice == nil)
    }

    @Test("애플 시트도 같다: 그만두기 = 시트 닫기 · 요청 0 · 로그아웃(세대 바뀜)도 떠 있는 창을 닫는다 · 창이 없을 때 그만두기는 아무 일도 없다")
    func appleCancelAndSignOutClose() async throws {
        let harness = await RankMeHarness(label: "del-apple-cancel", responder: Self.responder(providers: ["apple"]))
        defer { harness.tearDown() }
        let apple = HangingApple()
        harness.model.social.apple = apple
        harness.me.cancelAccountDeletionReauth()
        harness.model.social.cancelReauth()
        #expect(apple.cancels == 0, "창이 없는데 닫기를 불렀다")

        await harness.me.accountDeletionDidAppear()
        await harness.barrier()
        MobileStubURLProtocol.clearRequests(host: harness.host)
        let first = Task { await harness.me.deleteAccount() }
        #expect(await baseWaitUntil { apple.isShowing })
        #expect(!harness.me.accountDeletionLocksClose)
        harness.me.cancelAccountDeletionReauth()
        #expect(await first.value == false)
        #expect(harness.me.accountDeletionNotice == "다시 로그인을 마치지 않아 계정을 지우지 않았어요")
        #expect(harness.requests.isEmpty)
        expectSignedIn(harness)

        // 로그아웃: 앱 모델 reset → 소셜 스토어 reset → 떠 있던 다시 확인 창 닫기.
        let second = Task { await harness.me.deleteAccount() }
        #expect(await baseWaitUntil { apple.isShowing })
        await harness.me.signOut()
        #expect(await second.value == false)
        #expect(apple.cancels == 2, "로그아웃했는데 다시 확인 창이 남았다")
        #expect(!harness.model.session.isSignedIn)
        #expect(harness.requests(rpc: "delete_my_account").isEmpty)
    }

    @Test("코드 교환 중(창은 이미 닫힘)에 ✕ 로 그만두면 늦게 온 세션을 버린다: 구글 · 같은 계정 → 그 세션만 닫고 사진 · 삭제 없음 · 지금 계정 그대로")
    func cancelDuringGoogleExchangeDropsLateSession() async throws {
        let harness = await RankMeHarness(label: "del-google-exchange-cancel", responder: Self.responder(providers: ["google"]))
        defer { harness.tearDown() }
        let web = V1020SocialAccountDeletionTests.FakeWeb()
        web.answer = URL(string: "aingcheck://auth/callback?code=late-google")
        harness.model.social.web = web
        await harness.me.accountDeletionDidAppear()
        await harness.barrier()
        MobileStubURLProtocol.clearRequests(host: harness.host)
        let exchange = BaseHold.install(host: harness.host) { $0.path == "/auth/v1/token" && $0.queryValue("grant_type") == "pkce" }

        let running = Task { await harness.me.deleteAccount() }
        #expect(await exchange.waitHeld())
        #expect(harness.me.isReauthenticatingForDeletion && !harness.me.accountDeletionLocksClose, "교환 중에도 ✕ 는 그만두기여야 한다")
        harness.me.cancelAccountDeletionReauth()
        #expect(await exchange.releaseAndWaitDelivered())
        #expect(await running.value == false, "그만뒀는데 지웠다")
        #expect(harness.me.accountDeletionNotice == "다시 로그인을 마치지 않아 계정을 지우지 않았어요")
        await harness.barrier()
        #expect(paths(harness) == ["/auth/v1/token", "/auth/v1/logout"], "늦게 온 세션만 닫아야 한다: \(paths(harness))")
        let logout = try #require(harness.requests.first { $0.path == "/auth/v1/logout" })
        #expect(BaseStub.bearer(logout) == "Bearer \(Self.freshAccess)" && logout.queryValue("scope") == "local")
        #expect(harness.requests(rpc: "delete_my_account").isEmpty && harness.requests(rpc: "discard_reauth_account").isEmpty)
        expectSignedIn(harness)
    }

    @Test("교환 중 로그아웃 + 같은 사람의 늦은 세션: '다른 사람'은 지우려던 계정(시작할 때 id)으로 견준다 — 정리를 부르지 않고 그 세션만 닫음 · 삭제 없음")
    func signOutDuringExchangeComparesWithStartAccount() async throws {
        let harness = await RankMeHarness(label: "del-google-exchange-signout", responder: Self.responder(providers: ["google"]))
        defer { harness.tearDown() }
        let web = V1020SocialAccountDeletionTests.FakeWeb()
        web.answer = URL(string: "aingcheck://auth/callback?code=late-same")
        harness.model.social.web = web
        await harness.me.accountDeletionDidAppear()
        await harness.barrier()
        MobileStubURLProtocol.clearRequests(host: harness.host)
        let exchange = BaseHold.install(host: harness.host) { $0.path == "/auth/v1/token" && $0.queryValue("grant_type") == "pkce" }

        let running = Task { await harness.me.deleteAccount() }
        #expect(await exchange.waitHeld())
        await harness.me.signOut()   // 로그아웃 → 소셜 스토어 reset → 그만두기. 이제 session.userID 는 nil.
        #expect(await exchange.releaseAndWaitDelivered())
        #expect(await running.value == false, "로그아웃했는데 지웠다")
        await harness.barrier()
        #expect(harness.requests(rpc: "discard_reauth_account").isEmpty, "같은 사람의 늦은 세션에 정리를 불렀다: \(paths(harness))")
        #expect(harness.requests.contains { $0.path == "/auth/v1/logout" && BaseStub.bearer($0) == "Bearer \(Self.freshAccess)" },
                "늦게 온 세션을 닫지 않았다: \(paths(harness))")
        #expect(harness.requests(rpc: "delete_my_account").isEmpty)
        #expect(!harness.model.session.isSignedIn)
    }

    @Test("애플 교환 중 그만두기 + 다른 애플 ID 로 온 늦은 세션 → 빈 계정 지워 달라기 → 그 세션만 닫음 · 애플 연결 끊기 · 삭제 없음")
    func cancelDuringAppleExchangeDiscardsOtherAccount() async throws {
        let harness = await RankMeHarness(label: "del-apple-exchange-cancel",
                                          responder: Self.responder(providers: ["apple"], reauthUser: "late-empty-uid", discard: .json(#"{"status":"discarded"}"#)))
        defer { harness.tearDown() }
        let apple = V1020SocialAccountDeletionTests.FakeApple()
        apple.answer = MobileAppleCredential(idToken: "late-apple-id-token", authorizationCode: "late-code")
        harness.model.social.apple = apple
        await harness.me.accountDeletionDidAppear()
        await harness.barrier()
        MobileStubURLProtocol.clearRequests(host: harness.host)
        let exchange = BaseHold.install(host: harness.host) { $0.path == "/auth/v1/token" && $0.queryValue("grant_type") == "id_token" }

        let running = Task { await harness.me.deleteAccount() }
        #expect(await exchange.waitHeld())
        harness.me.cancelAccountDeletionReauth()
        #expect(await exchange.releaseAndWaitDelivered())
        #expect(await running.value == false)
        #expect(harness.me.accountDeletionNotice == "다시 로그인을 마치지 않아 계정을 지우지 않았어요")
        await harness.barrier()
        #expect(paths(harness) == ["/auth/v1/token", "rpc/discard_reauth_account", "/auth/v1/logout"], "\(paths(harness))")
        #expect(harness.requests.allSatisfy { $0.path != "/functions/v1/account-delete-apple" })
        expectSignedIn(harness)
    }

    @Test("그만두기는 교환 전에도 본다: 창이 결과를 준 뒤 교환 전에 그만뒀으면 교환 요청조차 없다")
    func cancelBeforeExchangeSendsNothing() async throws {
        let harness = await RankMeHarness(label: "del-google-before-exchange", responder: Self.responder(providers: ["google"]))
        defer { harness.tearDown() }
        // 창이 결과를 돌려주기 직전에 그만두기가 들어온 경우(사람이 ✕ 를 누른 순간 창이 닫히며 콜백이 온 경합).
        final class CancelThenAnswer: MobileWebAuthenticating {
            weak var social: MobileSocialSignInStore?
            func callback(for url: URL, callbackScheme: String, ephemeral: Bool) async throws -> URL? {
                social?.cancelReauth()
                return URL(string: "aingcheck://auth/callback?code=raced")
            }
            func cancel() {}
        }
        let web = CancelThenAnswer()
        web.social = harness.model.social
        harness.model.social.web = web
        await harness.me.accountDeletionDidAppear()
        await harness.barrier()
        MobileStubURLProtocol.clearRequests(host: harness.host)
        #expect(await harness.me.deleteAccount() == false)
        await harness.barrier()
        #expect(harness.requests.isEmpty, "그만둔 뒤 교환을 보냈다: \(paths(harness))")
        expectSignedIn(harness)
    }

    @Test("다시 확인 창은 시간이 지나면 저절로 닫힌다(권고 5분 · 시험은 짧게) — 그만둠과 같다")
    func reauthWindowTimesOut() async throws {
        let harness = await RankMeHarness(label: "del-google-timeout", responder: Self.responder(providers: ["google"]))
        defer { harness.tearDown() }
        #expect(harness.model.social.reauthTimeout == .seconds(300) && AccountDeletionReauth.timeoutSeconds == 300, "공용 값 5분")
        let web = HangingWeb()
        harness.model.social.web = web
        harness.model.social.reauthTimeout = .milliseconds(80)
        await harness.me.accountDeletionDidAppear()
        #expect(await harness.me.deleteAccount() == false)
        #expect(web.cancels == 1)
        #expect(harness.me.accountDeletionNotice == "다시 로그인을 마치지 않아 계정을 지우지 않았어요")
        #expect(harness.model.social.reauthRunning == nil)
        expectSignedIn(harness)
    }

    @Test("소스 계약: 시트 ✕ 는 서버 단계에서만 잠김 · 창이 떠 있으면 ✕ = 그만두기 · 앱 모델이 그만두기 길을 꽂음 · 실제 창 둘 다 cancel 을 가짐")
    func sourceContracts() throws {
        let sheet = try IntegrationContractTests.code("Sources/CheckMobileKit/Me/MeAccountDeletionView.swift")
        #expect(sheet.contains(".disabled(store.accountDeletionLocksClose)"))
        #expect(sheet.contains("store.cancelAccountDeletionReauth()"))
        #expect(sheet.contains(".interactiveDismissDisabled(store.isDeletingAccount)"), "쓸어내려 닫기는 지금처럼 잠근다(그만두기는 ✕ 로)")
        let model = try IntegrationContractTests.code("Sources/CheckMobileKit/App/MobileAppModel.swift")
        #expect(model.contains("me.socialReauthCancel = { [weak social] in social?.cancelReauth() }"))
        let views = try IntegrationContractTests.code("Sources/CheckMobileKit/Session/MobileSocialViews.swift")
        #expect(views.components(separatedBy: "func cancel()").count - 1 == 2, "구글 창 · 애플 시트 둘 다 닫기가 있어야 한다")
        #expect(views.contains("session?.cancel()") && views.contains("controller?.cancel()"))
        let social = try IntegrationContractTests.code("Sources/CheckMobileKit/Session/MobileSocialSignIn.swift")
        let reset = try #require(social.range(of: "package func reset()"))
        #expect(social[reset.upperBound...].prefix(400).contains("cancelReauth()"), "로그아웃 · 만료가 떠 있는 다시 확인 창을 닫지 않는다")
    }
}
