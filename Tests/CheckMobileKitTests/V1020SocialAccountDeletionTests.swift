import CheckCore
import CheckMobileShared
import CryptoKit
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.20 · 앱스토어 5.1.1(v) · 계약 §3-1 `my_account.providers` · `delete_my_account` · Edge `account-delete-apple`〕
/// 구글 · 애플로만 든 계정(비밀번호 없음)의 계정 삭제. 비밀번호 칸 대신 그 공급자로 다시 로그인 → 같은 사람 → 사진 → 애플이면 애플 연결 끊기
/// (기기 안 로그인이 준 코드) → `delete_my_account`(함수가 탈퇴까지 마쳤으면 건너뜀) → 로컬 정리. 애플 연결 끊기는 삭제의 조건이 아니다.
@MainActor
@Suite("계정 삭제 · 구글 · 애플(1.0.20)", .serialized)
struct V1020SocialAccountDeletionTests {
    nonisolated static let me = RankMeFixture.userID
    nonisolated static let freshAccess = "fresh-access-after-social-reauth"
    nonisolated static let edgePath = "/functions/v1/account-delete-apple"

    @MainActor
    final class FakeApple: MobileAppleAuthorizing {
        var answer: MobileAppleCredential?
        var failure: Error?
        private(set) var nonces: [String] = []
        func authorize(nonceSHA256: String) async throws -> MobileAppleCredential? {
            nonces.append(nonceSHA256)
            if let failure { throw failure }
            return answer
        }
        func cancel() {}
    }

    @MainActor
    final class FakeWeb: MobileWebAuthenticating {
        var answer: URL?
        private(set) var opened: [(url: URL, ephemeral: Bool)] = []
        func callback(for url: URL, callbackScheme: String, ephemeral: Bool) async throws -> URL? {
            opened.append((url, ephemeral))
            return answer
        }
        func cancel() {}
    }

    nonisolated static func myAccount(_ providers: [String]) -> MobileStubResponse {
        let list = providers.map { "\"\($0)\"" }.joined(separator: ",")
        return .json(#"{"status":"ok","user_id":"\#(me)","providers":[\#(list)]}"#)
    }

    /// 다시 확인 교환(`/auth/v1/token` id_token · pkce)은 `reauthUser` 의 새 세션을 준다.
    nonisolated static func responder(providers: [String], reauthUser: String = me, edge: MobileStubResponse? = nil)
        -> @Sendable (MobileStubRequest) -> MobileStubResponse? {
        { request in
            if request.rpcName == "my_account" { return myAccount(providers) }
            if request.path == "/auth/v1/token", ["id_token", "pkce"].contains(request.queryValue("grant_type") ?? "") {
                return BaseStub.authResponse(access: freshAccess, refresh: "fresh-refresh", userID: reauthUser)
            }
            if request.path == edgePath, let edge { return edge }
            if request.rpcName == "delete_my_account" { return MobileStubResponse(status: 204, body: Data()) }
            if request.path == "/auth/v1/logout" { return .json("{}") }
            return nil
        }
    }

    private func paths(_ harness: RankMeHarness) -> [String] {
        harness.requests.map { $0.rpcName.map { "rpc/\($0)" } ?? $0.path }
    }

    private func expectSignedOut(_ harness: RankMeHarness, sourceLocation: SourceLocation = #_sourceLocation) {
        let session = harness.model.session
        #expect(!session.isSignedIn && session.phase == .signedOut && session.session == nil, sourceLocation: sourceLocation)
        #expect(harness.storage.defaults.string(forKey: AingSharedKeys.userID) == nil, sourceLocation: sourceLocation)
        #expect(!session.hasPendingSignOutCleanup, "지운 계정의 토큰이 정리 장부에 남았다", sourceLocation: sourceLocation)
    }

    private func expectSignedIn(_ harness: RankMeHarness, sourceLocation: SourceLocation = #_sourceLocation) {
        let session = harness.model.session
        #expect(session.isSignedIn && session.userID == Self.me, sourceLocation: sourceLocation)
        #expect(harness.storage.defaults.string(forKey: AingSharedKeys.userID) == Self.me, sourceLocation: sourceLocation)
        #expect(!harness.me.isDeletingAccount && !session.isDeletingAccount, sourceLocation: sourceLocation)
    }

    private static func json(_ request: MobileStubRequest?) -> [String: Any] {
        guard let text = request?.bodyText else { return [:] }
        return ((try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any]) ?? [:]
    }

    // MARK: 판정

    @Test("로그인 수단 판정: 'email' 없이 구글 · 애플만이면 재로그인(애플 우선) · email 이 있거나 모르면 비밀번호 · 토큰 app_metadata 읽기")
    func providerRules() {
        #expect(AccountProviders.isSocialOnly(["apple"]) && AccountProviders.isSocialOnly(["google", "apple"]))
        #expect(!AccountProviders.isSocialOnly(["email", "apple"]) && !AccountProviders.isSocialOnly(nil))
        #expect(!AccountProviders.isSocialOnly([]) && !AccountProviders.isSocialOnly(["kakao"]))
        #expect(AccountProviders.reauthProvider(["google", "apple"]) == .apple)
        #expect(AccountProviders.reauthProvider(["google"]) == .google && AccountProviders.reauthProvider(nil) == nil)

        func b64(_ text: String) -> String {
            Data(text.utf8).base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
                .replacingOccurrences(of: "=", with: "")
        }
        let token = b64(#"{"alg":"none"}"#) + "." + b64(#"{"sub":"x","app_metadata":{"provider":"google","providers":["google"]}}"#) + ".sig"
        #expect(AccountProviders.fromAccessToken(token) == ["google"])
        #expect(AccountProviders.fromAccessToken(BaseStub.jwt(exp: .now)) == nil, "app_metadata 가 없으면 모른다(nil)")
        #expect(AccountProviders.fromAccessToken("not-a-jwt") == nil)

        #expect(SupabaseWorkService.appleRevokeSaysDeleted(Data(#"{"status":"ok","apple_revoked":true,"deleted":true}"#.utf8)))
        #expect(!SupabaseWorkService.appleRevokeSaysDeleted(Data(#"{"status":"ok","deleted":"true"}"#.utf8)), "글자 'true' 는 지웠다는 표시가 아니다")
        #expect(!SupabaseWorkService.appleRevokeSaysDeleted(Data(#"{"status":"ok","deleted":1}"#.utf8)), "숫자 1 은 지웠다는 표시가 아니다")
        #expect(!SupabaseWorkService.appleRevokeSaysDeleted(Data(#"{"status":"ok","apple_revoked":true}"#.utf8)))
    }

    // MARK: 애플

    @Test("애플만 계정: 시트가 열리면 my_account 로 길을 고름 → 비밀번호 칸 대신 안내 한 줄 → [영구 삭제] = 애플 재로그인 → 사진 → 애플 연결 끊기(코드 · client_id · 새 토큰) · 함수가 탈퇴까지 마치면 delete_my_account 없음")
    func appleRevokesAndDeletes() async throws {
        let harness = await RankMeHarness(label: "social-del-apple",
                                          responder: Self.responder(providers: ["apple"], edge: .json(#"{"status":"ok","apple_revoked":true,"deleted":true}"#)))
        defer { harness.tearDown() }
        let store = harness.me
        let apple = FakeApple()
        apple.answer = MobileAppleCredential(idToken: "apple-reauth-id-token", authorizationCode: "apple-auth-code-1")
        harness.model.social.apple = apple

        #expect(store.accountDeletionMethod == .password, "전제: 토큰에 로그인 수단이 없으면 시트를 열기 전엔 비밀번호 길")
        await store.accountDeletionDidAppear()
        #expect(store.accountDeletionMethod == .social(.apple, revokesApple: true))
        #expect(store.accountDeletionIsSocial)
        #expect(store.accountDeletionSocialHelp == "[영구 삭제]를 누르면 애플 로그인 창이 열려요 · 가입한 애플 계정으로 다시 로그인하면 지워져요")
        #expect(store.accountDeletionPassword.isEmpty && store.canDeleteAccount, "비밀번호 없이 누를 수 있어야 한다")

        await harness.barrier()
        MobileStubURLProtocol.clearRequests(host: harness.host)
        #expect(await store.deleteAccount(), "삭제가 실패로 끝났다: \(store.accountDeletionNotice ?? "-")")
        expectSignedOut(harness)

        #expect(paths(harness) == ["/auth/v1/token", "/storage/v1/object/avatars/\(Self.me).jpg", Self.edgePath],
                "순서: 애플 재로그인 교환 → 사진 → 애플 연결 끊기, 그 뒤 delete_my_account 없음: \(paths(harness))")
        let token = try #require(harness.requests.first { $0.path == "/auth/v1/token" })
        #expect(token.queryValue("grant_type") == "id_token")
        let tokenBody = Self.json(token)
        #expect(tokenBody["provider"] as? String == "apple" && tokenBody["id_token"] as? String == "apple-reauth-id-token")
        let raw = try #require(tokenBody["nonce"] as? String)
        let digest = SHA256.hash(data: Data(raw.utf8)).map { String(format: "%02x", $0) }.joined()
        #expect(apple.nonces == [digest], "애플에 보낸 nonce 해시와 서버에 보낸 원문이 짝이 아니다")

        let edge = try #require(harness.requests.first { $0.path == Self.edgePath })
        #expect(edge.method == "POST" && BaseStub.bearer(edge) == "Bearer \(Self.freshAccess)", "애플 연결 끊기는 다시 확인한 새 토큰으로")
        let body = Self.json(edge)
        #expect(body["authorization_code"] as? String == "apple-auth-code-1")
        #expect(body["client_id"] as? String == "com.yehsung.aingcheck")
        #expect(body.count == 2, "본문은 코드 · client_id 둘뿐: \(body.keys.sorted())")
        let avatar = try #require(harness.requests.first { $0.path.hasPrefix("/storage/v1/object/avatars/") })
        #expect(BaseStub.bearer(avatar) == "Bearer \(Self.freshAccess)")
        harness.expectNoForbiddenCalls()
    }

    @Test("애플 연결 끊기는 삭제의 조건이 아니다: 함수 없음(404) · 철회만(deleted 없음) · 서버 오류(5xx) 모두 delete_my_account 로 마저 지운다")
    func appleRevokeNeverBlocks() async throws {
        let cases: [(String, MobileStubResponse?)] = [
            ("missing", nil),
            ("revoked-only", .json(#"{"status":"ok","apple_revoked":true}"#)),
            ("server-error", .json(#"{"status":"apple_unavailable"}"#, status: 502)),
        ]
        for (label, edge) in cases {
            let harness = await RankMeHarness(label: "social-del-apple-\(label)", responder: Self.responder(providers: ["apple"], edge: edge))
            defer { harness.tearDown() }
            let apple = FakeApple()
            apple.answer = MobileAppleCredential(idToken: "apple-id", authorizationCode: "code-\(label)")
            harness.model.social.apple = apple
            await harness.me.accountDeletionDidAppear()
            await harness.barrier()
            MobileStubURLProtocol.clearRequests(host: harness.host)
            #expect(await harness.me.deleteAccount(), "[\(label)] 삭제 실패: \(harness.me.accountDeletionNotice ?? "-")")
            #expect(paths(harness) == ["/auth/v1/token", "/storage/v1/object/avatars/\(Self.me).jpg", Self.edgePath, "rpc/delete_my_account"],
                    "[\(label)] \(paths(harness))")
            let rpc = try #require(harness.requests(rpc: "delete_my_account").first)
            #expect(BaseStub.bearer(rpc) == "Bearer \(Self.freshAccess)")
            expectSignedOut(harness)
        }
    }

    @Test("애플 코드가 없으면 함수를 부르지 않는다(빈 본문 금지) · 애플 창을 닫으면 아무것도 지우지 않음 · 다른 애플 계정이면 그 세션만 닫고 멈춤")
    func appleCancelMismatchAndNoCode() async throws {
        // 창 닫기.
        let cancel = await RankMeHarness(label: "social-del-apple-cancel", responder: Self.responder(providers: ["apple"]))
        defer { cancel.tearDown() }
        let apple = FakeApple()
        cancel.model.social.apple = apple
        await cancel.me.accountDeletionDidAppear()
        await cancel.barrier()
        MobileStubURLProtocol.clearRequests(host: cancel.host)
        #expect(await cancel.me.deleteAccount() == false)
        #expect(cancel.me.accountDeletionNotice == "다시 로그인을 마치지 않아 계정을 지우지 않았어요")
        await cancel.barrier()
        #expect(cancel.requests.isEmpty, "창을 닫았는데 요청이 나갔다: \(paths(cancel))")
        expectSignedIn(cancel)

        // 다른 사람.
        let other = await RankMeHarness(label: "social-del-apple-other",
                                        responder: Self.responder(providers: ["apple"], reauthUser: "someone-else"))
        defer { other.tearDown() }
        let otherApple = FakeApple()
        otherApple.answer = MobileAppleCredential(idToken: "apple-id", authorizationCode: "code")
        other.model.social.apple = otherApple
        await other.me.accountDeletionDidAppear()
        await other.barrier()
        MobileStubURLProtocol.clearRequests(host: other.host)
        #expect(await other.me.deleteAccount() == false)
        #expect(other.me.accountDeletionNotice == "가입한 계정과 다른 계정으로 로그인했어요 · 이 계정을 만든 구글·애플 계정으로 다시 시도해 주세요")
        await other.barrier()
        #expect(paths(other) == ["/auth/v1/token", "rpc/discard_reauth_account", "/auth/v1/logout"],
                "다른 사람이면 방금 생긴 빈 계정을 지워 달라 하고 그 세션만 닫는다(애플 연결 끊기 없음): \(paths(other))")
        let logout = try #require(other.requests.first { $0.path == "/auth/v1/logout" })
        #expect(BaseStub.bearer(logout) == "Bearer \(Self.freshAccess)" && logout.queryValue("scope") == "local", "닫는 것은 다시 확인 세션이지 앱 세션이 아니다")
        expectSignedIn(other)

        // 코드 없음 — 함수 없이 delete_my_account.
        let noCode = await RankMeHarness(label: "social-del-apple-nocode",
                                         responder: Self.responder(providers: ["apple"], edge: .json(#"{"deleted":true}"#)))
        defer { noCode.tearDown() }
        let noCodeApple = FakeApple()
        noCodeApple.answer = MobileAppleCredential(idToken: "apple-id", authorizationCode: nil)
        noCode.model.social.apple = noCodeApple
        await noCode.me.accountDeletionDidAppear()
        await noCode.barrier()
        MobileStubURLProtocol.clearRequests(host: noCode.host)
        #expect(await noCode.me.deleteAccount())
        #expect(paths(noCode) == ["/auth/v1/token", "/storage/v1/object/avatars/\(Self.me).jpg", "rpc/delete_my_account"], "\(paths(noCode))")
        expectSignedOut(noCode)
    }

    // MARK: 구글

    @Test("구글만 계정: 브라우저 재로그인(PKCE) → 같은 사람 → 사진 → delete_my_account · 애플 함수는 부르지 않음")
    func googleDeletes() async throws {
        let harness = await RankMeHarness(label: "social-del-google", responder: Self.responder(providers: ["google"]))
        defer { harness.tearDown() }
        let web = FakeWeb()
        web.answer = URL(string: "aingcheck://auth/callback?code=google-reauth-code")
        harness.model.social.web = web
        await harness.me.accountDeletionDidAppear()
        #expect(harness.me.accountDeletionMethod == .social(.google, revokesApple: false))
        #expect(harness.me.accountDeletionSocialHelp?.contains("구글 로그인 창") == true)
        await harness.barrier()
        MobileStubURLProtocol.clearRequests(host: harness.host)
        #expect(await harness.me.deleteAccount(), "\(harness.me.accountDeletionNotice ?? "-")")
        #expect(paths(harness) == ["/auth/v1/token", "/storage/v1/object/avatars/\(Self.me).jpg", "rpc/delete_my_account"], "\(paths(harness))")
        let token = try #require(harness.requests.first { $0.path == "/auth/v1/token" })
        #expect(token.queryValue("grant_type") == "pkce" && Self.json(token)["auth_code"] as? String == "google-reauth-code")
        expectSignedOut(harness)
        harness.expectNoForbiddenCalls()
    }

    // MARK: 비밀번호 길은 그대로

    @Test("메일 계정(애플이 이어져 있어도)은 지금처럼 비밀번호 · 소셜만 계정에 비밀번호 길로 오면 요청 없이 재로그인 안내 · my_account 가 없는 서버면 비밀번호")
    func passwordPathUnchanged() async throws {
        let linked = await RankMeHarness(label: "social-del-linked", responder: Self.responder(providers: ["email", "apple"]))
        defer { linked.tearDown() }
        await linked.me.accountDeletionDidAppear()
        #expect(linked.me.accountDeletionMethod == .password && !linked.me.accountDeletionIsSocial)
        #expect(linked.me.accountDeletionSocialHelp == nil && !linked.me.canDeleteAccount, "비밀번호를 안 쳤는데 누를 수 있다")

        let social = await RankMeHarness(label: "social-del-pw", responder: Self.responder(providers: ["apple"]))
        defer { social.tearDown() }
        await social.me.accountDeletionDidAppear()
        await social.barrier()
        MobileStubURLProtocol.clearRequests(host: social.host)
        #expect(await social.model.session.deleteAccount(password: "whatever") == .failed(.socialReauthRequired))
        await social.barrier()
        #expect(social.requests.isEmpty, "비밀번호 없는 계정에 비밀번호 로그인을 보냈다: \(paths(social))")
        #expect(MeText.deleteAccountFailure(.socialReauthRequired) == "구글·애플로 가입한 계정이에요 · 가입한 계정으로 다시 로그인하면 지워져요")

        let old = await RankMeHarness(label: "social-del-old") { _ in nil }
        defer { old.tearDown() }
        await old.me.accountDeletionDidAppear()
        #expect(old.me.accountDeletionMethod == .password, "my_account 가 없는 서버(옛 묶음)에서 길이 바뀌었다")
    }

    @Test("소스 계약: 시트가 열릴 때 로그인 수단을 읽음 · 소셜이면 비밀번호 칸 자리에 안내 · 앱 모델이 다시 확인 길을 꽂음 · 실제 애플 시트 설치")
    func sourceContracts() throws {
        let sheet = try IntegrationContractTests.code("Sources/CheckMobileKit/Me/MeAccountDeletionView.swift")
        #expect(sheet.contains(".task { await store.accountDeletionDidAppear() }"))
        #expect(sheet.contains("if let socialHelp = store.accountDeletionSocialHelp"))
        let model = try IntegrationContractTests.code("Sources/CheckMobileKit/App/MobileAppModel.swift")
        #expect(model.contains("me.socialReauth = {") && model.contains("social?.reauthenticate(provider)"))
        let root = try IntegrationContractTests.code("Sources/CheckMobileKit/App/MobileRootView.swift")
        #expect(root.contains("model.social.apple = MobileAppleAuthorizer()"))
        let views = try IntegrationContractTests.code("Sources/CheckMobileKit/Session/MobileSocialViews.swift")
        #expect(views.contains("ASAuthorizationController(authorizationRequests: [request])") && views.contains("request.nonce = nonceSHA256"))
        #expect(views.contains("authorizationCode"), "애플이 준 코드를 버린다(연결 끊기를 못 한다)")
        #expect(views.components(separatedBy: "request.requestedScopes = [.email]").count - 1 == 2,
                "애플 로그인 단추 · 삭제 전 다시 확인 둘 다 메일 범위를 묻지 않는다(브라우저 흐름과 갈리고, 메일 없는 토큰은 서버가 안 받을 수 있다)")
        let session = try IntegrationContractTests.code("Sources/CheckMobileKit/Session/MobileSessionStore.swift")
        let social = try #require(session.range(of: "func deleteSocialAccount("))
        let body = session[social.upperBound...]
        let mismatch = try #require(body.range(of: "guard reauth.userID == me else"))
        let finish = try #require(body.range(of: "return await finishAccountDeletion("))
        #expect(mismatch.lowerBound < finish.lowerBound, "같은 사람인지 보기 전에 지운다")
    }
}
