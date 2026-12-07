import AppKit
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 〔그룹 개편 · 12-01 · 심사 지침 5.1.1(v) · 계약 §3-1〕 구글 · 애플로만 든 계정(비밀번호 없음)을 맥에서 지운다.
//  · 공용 판정(CheckCore `AccountProviders`) — 아이폰 1.0.20 `MobileAccountProviders`(095904ec) · 안드로이드 판 10 과 같은 규칙 · 같은 시험.
//  · 맥 스토어: 비밀번호 대신 로그인과 같은 브라우저 PKCE 로 다시 로그인 → 같은 사람 → 사진 → `delete_my_account`(새 토큰) → 로컬 정리.
//    취소면 요청 0 · 다른 사람이면 그 세션만 닫음 · 애플이어도 `account-delete-apple` 은 부르지 않는다(맥은 코드를 GoTrue 가 먼저 쓴다).
//  · 대표 결정 반영(11-26, 권고 notes/social-reauth-delete-limits.md): ① 다시 확인 창만 저장된 로그인을 안 씀(ephemeral) · 구글은
//    prompt=select_account ② 다른 사람이면 그 세션으로 discard_reauth_account → 답과 상관없이 그 세션 로그아웃 ③ 창이 떠 있어도
//    [뒤로] · 덮개 [로그아웃] · [취소] · 로그아웃 · 시간 제한이 창을 닫고 그만둔다(지우지 않음).
//  · 이메일 계정의 비밀번호 길은 V0351MacAppStoreEditionTests 의 계정 삭제 시험이 그대로 지킨다(여기선 '안 바뀜'만 덧댄다).
// 렌더(CHECK_DELETE_RENDER_DIR 가 있으면 wave5-delete-social.png — 창은 안 띄운다).

private typealias P = AccountProviders
private let me = "00000000-0000-0000-0000-0000000000d1"
private let freshAccess = "fresh-access-after-social-reauth"
private let appleEdge = "/functions/v1/account-delete-apple"

private func b64url(_ text: String) -> String {
    Data(text.utf8).base64EncodedString()
        .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
}

/// 서명 없는 JWT(읽기만 하는 판정이라 서명은 보지 않는다).
private func jwt(_ payload: String) -> String { b64url(#"{"alg":"none"}"#) + "." + b64url(payload) + ".sig" }

/// GoTrue 가 싣는 모양 그대로(`app_metadata.provider` · `providers`).
private func providerToken(_ providers: [String]) -> String {
    let list = providers.map { "\"\($0)\"" }.joined(separator: ",")
    return jwt(#"{"sub":"\#(me)","exp":4102444800,"app_metadata":{"provider":"\#(providers.first ?? "")","providers":[\#(list)]}}"#)
}

@MainActor
private final class DeleteSocialPresenter: SocialAuthPresenting {
    var opened: [URL] = []
    var ephemeral: [Bool] = []
    var cancelCount = 0
    /// nil = 창이 떠 있는 채로 기다린다(`cancel()` 로만 끝난다 — 진짜 시트처럼 `CancellationError`).
    var reply: Result<URL, Error>?
    private var waiting: CheckedContinuation<URL, Error>?

    init(reply: Result<URL, Error>?) { self.reply = reply }

    func authenticate(url: URL, callbackScheme: String, ephemeral: Bool) async throws -> URL {
        opened.append(url)
        self.ephemeral.append(ephemeral)
        #expect(callbackScheme == "aingcheck")
        if let reply { return try reply.get() }
        return try await withCheckedThrowingContinuation { waiting = $0 }
    }

    func cancel() {
        cancelCount += 1
        waiting?.resume(throwing: CancellationError())
        waiting = nil
    }
}

/// 다시 확인 창이 뜰 때까지 기다린다(삭제 흐름은 따로 돈다).
@MainActor
private func waitForReauthWindow(_ store: WorkTimerStore, _ presenter: DeleteSocialPresenter) async {
    for _ in 0..<400 where !(store.accountDeletionReauthInFlight && presenter.opened.count > 0) {
        try? await Task.sleep(for: .milliseconds(5))
    }
}

@MainActor
private func socialDeletionStore(host: String, accessToken: String, function: String = #function) -> WorkTimerStore {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [MacSocialDeletionURLProtocol.self]
    let service = SupabaseWorkService(
        projectURL: URL(string: "http://\(host)")!, anonKey: "anon-test-key",
        session: URLSession(configuration: configuration)
    )
    // 소셜 계정은 로그인 이메일이 없다 — 비밀번호 길이었다면 '이메일을 알 수 없어요'로 멈췄을 자리.
    let store = WorkTimerStore(
        service: service,
        environment: ["CHECK_SUPABASE_ANON_KEY": "anon-test-key"],
        defaults: CheckTestScratch.defaults(host, function: function),
        workspaceNotifications: nil
    )
    store.session = SupabaseSession(accessToken: accessToken, refreshToken: "old-refresh", userID: me)
    store.displayName = "아잉이"
    return store
}

private func line(_ request: URLRequest) -> String { "\(request.httpMethod ?? "") \(request.url?.path ?? "")" }

@Suite(.serialized)
@MainActor
struct MacSocialAccountDeletionTests {
    // MARK: - 공용 판정(CheckCore)

    @Test("공용 판정 — email 만 · google 만 · apple 만 · email+google · 모름 · 애플 우선")
    func providerRules() {
        #expect(P.socialReauthProvider(accountProviders: ["email"], accessToken: nil) == nil, "이메일 계정이 소셜 길로 갔다")
        #expect(P.socialReauthProvider(accountProviders: ["google"], accessToken: nil) == .google)
        #expect(P.socialReauthProvider(accountProviders: ["apple"], accessToken: nil) == .apple)
        #expect(P.socialReauthProvider(accountProviders: ["email", "google"], accessToken: nil) == nil, "비밀번호가 있는 계정이 소셜 길로 갔다")
        #expect(P.socialReauthProvider(accountProviders: ["google", "apple"], accessToken: nil) == .apple, "애플이 있으면 애플")
        #expect(P.socialReauthProvider(accountProviders: nil, accessToken: nil) == nil, "모르면 비밀번호 길")
        #expect(P.socialReauthProvider(accountProviders: [], accessToken: nil) == nil)
        #expect(P.socialReauthProvider(accountProviders: ["kakao"], accessToken: nil) == nil, "모르는 공급자뿐이면 비밀번호 길")
        // 아이폰 `MobileAccountProviders` 시험(095904ec providerRules)과 같은 단언.
        #expect(P.isSocialOnly(["apple"]) && P.isSocialOnly(["google", "apple"]))
        #expect(!P.isSocialOnly(["email", "apple"]) && !P.isSocialOnly(nil))
        #expect(!P.isSocialOnly([]) && !P.isSocialOnly(["kakao"]))
        #expect(P.reauthProvider(["google", "apple"]) == .apple)
        #expect(P.reauthProvider(["google"]) == .google && P.reauthProvider(nil) == nil)
    }

    @Test("JWT 대비 값 — app_metadata.providers 읽기 · 정본(my_account)이 이긴다 · 깨진 JWT 는 모름")
    func tokenFallback() {
        let google = providerToken(["google"])
        #expect(P.fromAccessToken(google) == ["google"])
        #expect(P.fromAccessToken(providerToken(["email", "apple"])) == ["email", "apple"])
        #expect(P.socialReauthProvider(accountProviders: nil, accessToken: google) == .google, "정본이 없으면 토큰 값")
        #expect(P.socialReauthProvider(accountProviders: nil, accessToken: providerToken(["email"])) == nil)
        #expect(P.socialReauthProvider(accountProviders: ["email", "google"], accessToken: google) == nil, "정본이 토큰 값에 졌다")
        #expect(P.socialReauthProvider(accountProviders: ["apple"], accessToken: providerToken(["email"])) == .apple)
        #expect(P.socialReauthProvider(accountProviders: [], accessToken: google) == nil, "빈 목록도 정본이다")
        // 깨진 JWT · 모양이 다른 값 = 모름(nil) → 비밀번호 길.
        #expect(P.fromAccessToken("not-a-jwt") == nil)
        #expect(P.fromAccessToken("") == nil)
        #expect(P.fromAccessToken("head.@@@.sig") == nil, "base64url 이 아닌 가운데 조각")
        #expect(P.fromAccessToken(b64url(#"{"alg":"none"}"#) + "." + b64url("not json") + ".sig") == nil)
        #expect(P.fromAccessToken(jwt(#"{"sub":"x","exp":1}"#)) == nil, "app_metadata 가 없으면 모른다")
        #expect(P.fromAccessToken(jwt(#"{"app_metadata":{"providers":"google"}}"#)) == nil, "목록이 아니면 모른다")
        #expect(P.socialReauthProvider(accountProviders: nil, accessToken: "a.b.c") == nil)
    }

    @Test("문구 — 아이폰 1.0.20 글자 그대로(deleteAccountSocialHelp · Cancelled · Mismatch · providerName · reauthFailed)")
    func canonicalText() {
        #expect(AccountDeletionSocialText.providerName(.google) == "구글" && AccountDeletionSocialText.providerName(.apple) == "애플")
        #expect(AccountDeletionSocialText.reauthHelp(.google)
            == "[영구 삭제]를 누르면 구글 로그인 창이 열려요 · 가입한 구글 계정으로 다시 로그인하면 지워져요")
        #expect(AccountDeletionSocialText.reauthHelp(.apple)
            == "[영구 삭제]를 누르면 애플 로그인 창이 열려요 · 가입한 애플 계정으로 다시 로그인하면 지워져요")
        #expect(AccountDeletionSocialText.cancelled == "다시 로그인을 마치지 않아 계정을 지우지 않았어요")
        #expect(AccountDeletionSocialText.mismatch == "가입한 계정과 다른 계정으로 로그인했어요 · 이 계정을 만든 구글·애플 계정으로 다시 시도해 주세요")
        #expect(AccountDeletionSocialText.reauthFailed(.google) == "구글 로그인을 마치지 못했어요 · 다시 시도해 주세요")
    }

    // MARK: - 맥 스토어(스텁 서버 + 주입한 로그인 창)

    @Test("구글 성공 — 비밀번호 없이 켜짐 → 로그인 창(구글 · PKCE) → pkce 교환 한 번 → 사진 → delete_my_account(새 토큰) 한 번 → 로컬 정리")
    func googleSuccess() async throws {
        let host = "mac-del-social-google"
        let store = socialDeletionStore(host: host, accessToken: providerToken(["google"]))
        let presenter = DeleteSocialPresenter(reply: .success(URL(string: "aingcheck://auth/callback?code=reauth-code-1")!))
        store.groupAccount.presenter = presenter
        store.openAccountDeletionSettings()
        #expect(store.accountDeletionSocialProvider == .google)
        #expect(store.accountDeletionPassword.isEmpty && store.canDeleteAccount, "소셜 계정인데 비밀번호 없이 [영구 삭제]가 안 켜진다")
        // 지운 뒤 잊는지 재려면 먼저 채워 둔다(비어 있는 값을 '비었다'고 재면 늘 초록).
        store.email = "social@example.invalid"
        store.displayName = "소셜사람"
        store.defaults.set("social@example.invalid", forKey: WorkTimerStore.emailKey)
        store.defaults.set("소셜사람", forKey: WorkTimerStore.displayNameKey)

        let ok = await store.deleteMyAccount()
        #expect(ok)
        #expect(store.session == nil)
        #expect(store.displayName.isEmpty && store.email.isEmpty)
        #expect(store.defaults.string(forKey: WorkTimerStore.emailKey) == nil)
        #expect(store.defaults.string(forKey: WorkTimerStore.displayNameKey) == nil)
        #expect(store.syncMessage == WorkTimerStore.accountDeletedMessage)
        #expect(!store.showsAccountDeletionInSettings && store.accountDeletionNotice == nil && !store.isDeletingAccount)

        #expect(presenter.opened.count == 1)
        let opened = try #require(presenter.opened.first)
        let query = Dictionary(uniqueKeysWithValues: (URLComponents(url: opened, resolvingAgainstBaseURL: false)?.queryItems ?? [])
            .map { ($0.name, $0.value ?? "") })
        #expect(opened.path == "/auth/v1/authorize" && query["provider"] == "google")
        #expect(query["redirect_to"] == SocialLoginConfig.redirectURL && query["code_challenge_method"] == "s256")
        // ① 대표 #d_HTFKRoLs8AMI — 저장된 로그인을 안 쓰는 창 · 구글은 계정 고르기 화면을 늘 띄운다.
        #expect(presenter.ephemeral == [true], "삭제 다시 확인 창이 저장된 로그인을 쓴다")
        #expect(query["prompt"] == "select_account", "구글 다시 확인에 prompt=select_account 가 없다: \(query)")
        #expect(!store.accountDeletionReauthInFlight)

        let requests = MacSocialDeletionURLProtocol.requests(forHost: host)
        let paths = requests.map(line)
        let tokenIndexes = requests.indices.filter { requests[$0].url?.path == "/auth/v1/token" }
        #expect(tokenIndexes.count == 1, "다시 확인 교환이 한 번이 아니다: \(paths)")
        let token = try #require(tokenIndexes.first)
        #expect(requests[token].url?.query == "grant_type=pkce", "비밀번호 로그인(grant_type=password)으로 갔다: \(requests[token].url?.query ?? "")")
        let body = try #require(try JSONSerialization.jsonObject(with: MacSocialDeletionURLProtocol.bodies(forHost: host)[token]) as? [String: Any])
        #expect(body["auth_code"] as? String == "reauth-code-1" && body["password"] == nil)
        let verifier = try #require(body["code_verifier"] as? String)
        #expect(PKCE.challenge(for: verifier) == query["code_challenge"], "verifier 와 challenge 가 짝이 아니다")

        let rpcs = requests.indices.filter { requests[$0].url?.path == "/rest/v1/rpc/delete_my_account" }
        #expect(rpcs.count == 1, "delete_my_account 가 한 번이 아니다: \(paths)")
        let rpc = try #require(rpcs.first)
        #expect(requests[rpc].value(forHTTPHeaderField: "Authorization") == "Bearer \(freshAccess)", "삭제가 다시 확인으로 받은 새 토큰으로 가지 않았다")
        let avatar = try #require(paths.firstIndex { $0.hasPrefix("DELETE /storage/v1/object/avatars/") }, "사진 삭제가 없다: \(paths)")
        #expect(token < avatar && avatar < rpc, "순서가 다시 확인 → 사진 → RPC 가 아니다: \(paths)")
        #expect(!paths.contains("POST /auth/v1/logout"), "지운 계정의 세션으로 로그아웃을 또 불렀다")
        #expect(!paths.contains { $0.hasSuffix(appleEdge) })
        #expect(!paths.contains("POST /rest/v1/rpc/discard_reauth_account"), "같은 사람인데 빈 계정 정리를 불렀다")
    }

    @Test("애플 — 애플(구글 · 애플 둘이면 애플)로 다시 로그인 · account-delete-apple 요청 0 · delete_my_account 로 지움")
    func appleDoesNotCallRevokeEdge() async throws {
        let host = "mac-del-social-apple"
        let store = socialDeletionStore(host: host, accessToken: providerToken(["google", "apple"]))
        let presenter = DeleteSocialPresenter(reply: .success(URL(string: "aingcheck://auth/callback?code=apple-browser-code")!))
        store.groupAccount.presenter = presenter
        store.openAccountDeletionSettings()
        #expect(store.accountDeletionSocialProvider == .apple)
        #expect(await store.deleteMyAccount())
        #expect(store.session == nil)
        let opened = try #require(presenter.opened.first)
        #expect(URLComponents(url: opened, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "provider" }?.value == "apple")
        // 애플 웹 로그인도 저장된 로그인을 안 쓰는 창 · prompt 칸은 없다(애플엔 그런 칸이 없다).
        #expect(presenter.ephemeral == [true])
        #expect(URLComponents(url: opened, resolvingAgainstBaseURL: false)?.queryItems?.contains { $0.name == "prompt" } == false)
        let paths = MacSocialDeletionURLProtocol.requests(forHost: host).map(line)
        #expect(!paths.contains { $0.hasSuffix(appleEdge) }, "맥이 코드 없이 account-delete-apple 을 불렀다: \(paths)")
        #expect(paths.filter { $0 == "POST /rest/v1/rpc/delete_my_account" }.count == 1, "\(paths)")
        #expect(paths.filter { $0 == "POST /auth/v1/token" }.count == 1, "\(paths)")
    }

    @Test("취소 — 로그인 창을 닫으면 요청 0 · 아이폰 글 그대로 · 로그인 유지")
    func cancelSendsNothing() async {
        let host = "mac-del-social-cancel"
        let store = socialDeletionStore(host: host, accessToken: providerToken(["google"]))
        let presenter = DeleteSocialPresenter(reply: .failure(CancellationError()))
        store.groupAccount.presenter = presenter
        store.openAccountDeletionSettings()
        #expect(await store.deleteMyAccount() == false)
        #expect(presenter.opened.count == 1)
        #expect(store.accountDeletionNotice == AccountDeletionSocialText.cancelled)
        #expect(store.session?.userID == me && store.showsAccountDeletionInSettings && !store.isDeletingAccount)
        #expect(MacSocialDeletionURLProtocol.requests(forHost: host).isEmpty, "취소했는데 요청이 나갔다")

        // URLError.cancelled 로 닫혀도 같은 대접.
        presenter.reply = .failure(URLError(.cancelled))
        store.accountDeletionNotice = nil
        #expect(await store.deleteMyAccount() == false)
        #expect(store.accountDeletionNotice == AccountDeletionSocialText.cancelled)
        #expect(MacSocialDeletionURLProtocol.requests(forHost: host).isEmpty)

        // 돌아온 주소에 code 가 없음(공급자 거절) — 요청 0 · '마치지 못했어요'.
        presenter.reply = .success(URL(string: "aingcheck://auth/callback?error=access_denied")!)
        #expect(await store.deleteMyAccount() == false)
        #expect(store.accountDeletionNotice == AccountDeletionSocialText.reauthFailed(.google))
        #expect(MacSocialDeletionURLProtocol.requests(forHost: host).isEmpty)
        #expect(store.session != nil)

        // 로그인 창이 안 열림(ASWebAuthenticationSession.start 실패 → URLError.cannotOpenFile) — 망 문제가 아니라 아이폰과 같은 '마치지 못했어요'.
        presenter.reply = .failure(URLError(.cannotOpenFile))
        store.accountDeletionNotice = nil
        #expect(await store.deleteMyAccount() == false)
        #expect(store.accountDeletionNotice == AccountDeletionSocialText.reauthFailed(.google))
        #expect(store.accountDeletionNotice != AccountDeletionText.network)
        #expect(MacSocialDeletionURLProtocol.requests(forHost: host).isEmpty)
    }

    @Test("확인 줄 — 소셜이면 '<공급자>로 다시 로그인하면 바로 지워지고' · 비밀번호 계정은 지금 글 그대로")
    func confirmQuestionMatchesThePath() {
        #expect(AccountDeletionText.confirmQuestion(social: nil) == "정말 지울까요? 누르면 바로 지워지고 되돌릴 수 없어요.")
        #expect(AccountDeletionText.confirmQuestion(social: .google) == "정말 지울까요? 구글로 다시 로그인하면 바로 지워지고 되돌릴 수 없어요.")
        #expect(AccountDeletionText.confirmQuestion(social: .apple) == "정말 지울까요? 애플로 다시 로그인하면 바로 지워지고 되돌릴 수 없어요.")
    }

    @Test("다른 사람 — 그 세션으로 discard_reauth_account → 답과 상관없이(지움 · 남김 · 함수 없음) 그 세션만 로그아웃 · 사진 · delete 0 · 아이폰 글 그대로")
    func mismatchDiscardsThenSignsOutReauth() async throws {
        for (mode, label) in [(MacReauthDiscardMode.discarded, "discarded"), (.kept, "kept"), (.missing, "missing")] {
            let host = "mac-del-social-mismatch-\(label)"
            MacSocialDeletionURLProtocol.setReauthUser("99999999-0000-0000-0000-000000000009", forHost: host)
            MacSocialDeletionURLProtocol.setDiscard(mode, forHost: host)
            let store = socialDeletionStore(host: host, accessToken: providerToken(["google"]))
            store.groupAccount.presenter = DeleteSocialPresenter(reply: .success(URL(string: "aingcheck://auth/callback?code=c1")!))
            store.openAccountDeletionSettings()
            #expect(await store.deleteMyAccount() == false)
            #expect(store.session?.userID == me, "[\(label)] 지금 계정 세션이 바뀌었다")
            #expect(store.accountDeletionNotice == AccountDeletionSocialText.mismatch, "[\(label)]")
            let requests = MacSocialDeletionURLProtocol.requests(forHost: host)
            let paths = requests.map(line)
            #expect(paths == ["POST /auth/v1/token", "POST /rest/v1/rpc/discard_reauth_account", "POST /auth/v1/logout"],
                    "[\(label)] \(paths)")
            #expect(requests.dropFirst().allSatisfy { $0.value(forHTTPHeaderField: "Authorization") == "Bearer \(freshAccess)" },
                    "[\(label)] 정리 · 로그아웃이 다시 로그인 세션 토큰으로 가지 않았다")
            let body = MacSocialDeletionURLProtocol.bodies(forHost: host)[1]
            #expect((try? JSONSerialization.jsonObject(with: body) as? [String: Any])?.isEmpty == true, "[\(label)] 본문이 {} 가 아니다")
            #expect(requests.last?.url?.query == "scope=local", "[\(label)] 로그아웃이 이 세션만(local)이 아니다")
        }
    }

    @Test("공용 규칙 — 저장 안 하는 창 · 5분 · 구글만 prompt=select_account · 다른 사람일 때만 정리 · 답 읽기(모르는 값 · 깨진 칸)")
    func sharedReauthRules() throws {
        #expect(AccountDeletionReauth.prefersEphemeralBrowser)
        #expect(AccountDeletionReauth.timeoutSeconds == 300)
        #expect(AccountDeletionReauth.authorizeQueryItems(.google) == [URLQueryItem(name: "prompt", value: "select_account")])
        #expect(AccountDeletionReauth.authorizeQueryItems(.apple).isEmpty)
        #expect(AccountDeletionReauth.shouldDiscard(reauthUserID: "b", accountUserID: "a"))
        #expect(!AccountDeletionReauth.shouldDiscard(reauthUserID: "a", accountUserID: "a"))

        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        func read(_ json: String) throws -> DiscardReauthAccountResponse {
            try decoder.decode(DiscardReauthAccountResponse.self, from: Data(json.utf8))
        }
        #expect(try read(#"{"status":"discarded"}"#).isDiscarded)
        #expect(try read(#"{"status":"kept","reason":"not_fresh"}"#) == DiscardReauthAccountResponse(status: "kept", reason: "not_fresh"))
        #expect(try !read(#"{"status":"unauthorized"}"#).isDiscarded)
        #expect(try read(#"{"status":"someday_new"}"#).status == "someday_new")
        #expect(try read(#"{"status":7,"reason":"activity"}"#) == DiscardReauthAccountResponse(status: nil, reason: "activity"))

        // 평소 로그인 주소는 한 글자도 안 바뀐다 · 다시 확인 주소는 그 뒤에 prompt 한 칸(애플은 그대로).
        let service = SupabaseWorkService(projectURL: URL(string: "http://shared-reauth-url")!, anonKey: "anon-test-key")
        let plain = try service.socialAuthorizeURL(provider: .google, redirectTo: "aingcheck://auth/callback", codeChallenge: "abc")
        #expect(plain.absoluteString == "http://shared-reauth-url/auth/v1/authorize?provider=google&redirect_to=aingcheck://auth/callback"
                + "&code_challenge=abc&code_challenge_method=s256", "평소 로그인 주소가 바뀌었다: \(plain)")
        let reauth = AccountDeletionReauth.authorizeURL(plain, provider: .google)
        #expect(reauth.absoluteString == plain.absoluteString + "&prompt=select_account")
        let apple = try service.socialAuthorizeURL(provider: .apple, redirectTo: "aingcheck://auth/callback", codeChallenge: "abc")
        #expect(AccountDeletionReauth.authorizeURL(apple, provider: .apple) == apple, "애플 주소에 칸을 덧붙였다")
        // 이미 prompt 가 있으면 바꿔 끼운다(아이폰 reauthAuthorizeURL · 안드로이드 withSelectAccount 와 같은 규칙) — 두 번 씌워도 한 칸.
        let consent = URL(string: "http://h/auth/v1/authorize?provider=google&prompt=consent&code_challenge=abc")!
        #expect(AccountDeletionReauth.authorizeURL(consent, provider: .google).absoluteString
                == "http://h/auth/v1/authorize?provider=google&code_challenge=abc&prompt=select_account")
        #expect(AccountDeletionReauth.authorizeURL(reauth, provider: .google) == reauth, "두 번 씌우자 prompt 가 둘이 됐다")

        // ③ 잠금 규칙 — 지우는 중이면서 다시 확인(창 · 코드 교환) 중이 아닐 때만 잠긴다.
        #expect(!AccountDeletionReauth.closeLocked(isDeleting: false, reauthenticating: false))
        #expect(!AccountDeletionReauth.closeLocked(isDeleting: false, reauthenticating: true))
        #expect(!AccountDeletionReauth.closeLocked(isDeleting: true, reauthenticating: true), "다시 확인 중인데 잠갔다")
        #expect(AccountDeletionReauth.closeLocked(isDeleting: true, reauthenticating: false), "사진 · 서버 삭제 중인데 풀렸다")

        // 비밀번호 길 '다른 계정' 글자 — 아이폰 · 안드로이드 MeText.deleteAccountMismatch 와 같은 글.
        #expect(AccountDeletionCommonText.accountMismatch == "지금 로그인한 계정과 다른 계정이에요 — 로그아웃한 뒤 다시 시도해 주세요")
        #expect(AccountDeletionText.accountMismatch == AccountDeletionCommonText.accountMismatch)
    }

    @Test("③ 코드를 바꾸는 중 [뒤로] — 그만두고 화면을 떠남 · 늦게 온 다른 사람 세션은 정리 → 로그아웃 · 삭제 0 · 로그인 유지")
    func backDuringExchangeDiscardsLateSession() async {
        let host = "mac-del-social-exchange-back"
        let other = "99999999-0000-0000-0000-000000000009"
        MacSocialDeletionURLProtocol.setReauthUser(other, forHost: host)
        MacSocialDeletionURLProtocol.holdToken(forHost: host)
        let store = socialDeletionStore(host: host, accessToken: providerToken(["google"]))
        let presenter = DeleteSocialPresenter(reply: .success(URL(string: "aingcheck://auth/callback?code=late-code")!))
        store.groupAccount.presenter = presenter
        store.openAccountDeletionSettings()
        store.isConfirmingAccountDeletion = true
        let flow = Task { await store.deleteMyAccount() }
        for _ in 0..<400 where MacSocialDeletionURLProtocol.heldTokenCount(forHost: host) == 0 {
            try? await Task.sleep(for: .milliseconds(5))
        }
        #expect(MacSocialDeletionURLProtocol.heldTokenCount(forHost: host) == 1, "코드 교환이 나가지 않았다")
        #expect(store.isDeletingAccount && store.accountDeletionReauthInFlight, "창이 닫히자 다시 확인 중이 아니게 됐다")
        #expect(!AccountDeletionReauth.closeLocked(isDeleting: store.isDeletingAccount, reauthenticating: store.accountDeletionReauthInFlight),
                "코드를 바꾸는 중에 [뒤로]가 잠겼다")

        store.closeAccountDeletionSettings()
        #expect(!store.showsAccountDeletionInSettings, "코드를 바꾸는 중 [뒤로]가 화면을 떠나지 못했다")
        #expect(MacSocialDeletionURLProtocol.releaseToken(forHost: host))
        #expect(await flow.value == false)
        #expect(!store.isDeletingAccount && !store.accountDeletionReauthInFlight)
        #expect(store.session?.userID == me && store.accountDeletionNotice == nil)
        let paths = MacSocialDeletionURLProtocol.requests(forHost: host).map(line)
        #expect(paths == ["POST /auth/v1/token", "POST /rest/v1/rpc/discard_reauth_account", "POST /auth/v1/logout"],
                "그만둔 뒤 늦게 온 세션을 정리하지 않았거나 삭제가 이어졌다: \(paths)")
        #expect(MacSocialDeletionURLProtocol.requests(forHost: host).dropFirst()
            .allSatisfy { $0.value(forHTTPHeaderField: "Authorization") == "Bearer \(freshAccess)" })
    }

    @Test("③ 코드를 바꾸는 중 [취소] — 늦게 온 같은 사람 세션은 로그아웃만 · '마치지 않아' · 화면 그대로 · 삭제 0")
    func cancelChipDuringExchangeClosesSameSession() async {
        let host = "mac-del-social-exchange-cancel"
        MacSocialDeletionURLProtocol.holdToken(forHost: host)
        let store = socialDeletionStore(host: host, accessToken: providerToken(["google"]))
        store.groupAccount.presenter = DeleteSocialPresenter(reply: .success(URL(string: "aingcheck://auth/callback?code=late-same")!))
        store.openAccountDeletionSettings()
        let flow = Task { await store.deleteMyAccount() }
        for _ in 0..<400 where MacSocialDeletionURLProtocol.heldTokenCount(forHost: host) == 0 {
            try? await Task.sleep(for: .milliseconds(5))
        }
        #expect(store.cancelAccountDeletionReauth(), "코드를 바꾸는 중에 [취소]가 듣지 않았다")
        #expect(MacSocialDeletionURLProtocol.releaseToken(forHost: host))
        #expect(await flow.value == false)
        #expect(store.accountDeletionNotice == AccountDeletionSocialText.cancelled)
        #expect(store.showsAccountDeletionInSettings && store.session?.userID == me && !store.isDeletingAccount)
        let paths = MacSocialDeletionURLProtocol.requests(forHost: host).map(line)
        #expect(paths == ["POST /auth/v1/token", "POST /auth/v1/logout"], "같은 사람인데 정리를 불렀거나 삭제가 이어졌다: \(paths)")
    }

    @Test("공용 closeDeletionReauth — 다른 사람이면 정리 → 로그아웃, 같은 사람이면 로그아웃만 · 망 실패여도 로그아웃 · 던지지 않음")
    func sharedCloseDeletionReauth() async {
        let host = "mac-del-social-close"
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MacSocialDeletionURLProtocol.self]
        let service = SupabaseWorkService(projectURL: URL(string: "http://\(host)")!, anonKey: "anon-test-key",
                                          session: URLSession(configuration: configuration))
        let other = SupabaseSession(accessToken: "other-access", refreshToken: "r", userID: "99999999-0000-0000-0000-000000000009")
        let answer = await service.closeDeletionReauth(other, accountUserID: me)
        #expect(answer?.isDiscarded == true)
        #expect(MacSocialDeletionURLProtocol.requests(forHost: host).map(line)
                == ["POST /rest/v1/rpc/discard_reauth_account", "POST /auth/v1/logout"])

        let sameHost = "mac-del-social-close-same"
        let sameService = SupabaseWorkService(projectURL: URL(string: "http://\(sameHost)")!, anonKey: "anon-test-key",
                                              session: URLSession(configuration: configuration))
        let same = SupabaseSession(accessToken: "same-access", refreshToken: "r", userID: me)
        #expect(await sameService.closeDeletionReauth(same, accountUserID: me) == nil)
        #expect(MacSocialDeletionURLProtocol.requests(forHost: sameHost).map(line) == ["POST /auth/v1/logout"],
                "같은 사람인데 정리를 불렀다 — 지울 계정을 이 길로 지우면 안 된다")

        let failHost = "mac-del-social-close-fail"
        MacSocialDeletionURLProtocol.setDiscard(.serverError, forHost: failHost)
        let failService = SupabaseWorkService(projectURL: URL(string: "http://\(failHost)")!, anonKey: "anon-test-key",
                                              session: URLSession(configuration: configuration))
        #expect(await failService.closeDeletionReauth(other, accountUserID: me) == nil)
        #expect(MacSocialDeletionURLProtocol.requests(forHost: failHost).map(line)
                == ["POST /rest/v1/rpc/discard_reauth_account", "POST /auth/v1/logout"], "정리가 실패하자 로그아웃을 건너뛰었다")
    }

    @Test("③ 창이 떠 있어도 [뒤로] — 창을 닫고 화면을 떠남 · 요청 0 · 로그인 유지 · 남은 글 없음")
    func backClosesReauthWindow() async {
        let host = "mac-del-social-back"
        let store = socialDeletionStore(host: host, accessToken: providerToken(["google"]))
        let presenter = DeleteSocialPresenter(reply: nil)
        store.groupAccount.presenter = presenter
        store.openAccountDeletionSettings()
        store.isConfirmingAccountDeletion = true
        let flow = Task { await store.deleteMyAccount() }
        await waitForReauthWindow(store, presenter)
        #expect(store.isDeletingAccount && store.accountDeletionReauthInFlight, "창이 떠 있지 않다")

        store.closeAccountDeletionSettings()
        #expect(presenter.cancelCount == 1, "[뒤로]가 로그인 창을 닫지 않았다")
        #expect(!store.showsAccountDeletionInSettings, "창이 떠 있다고 [뒤로]가 잠겼다")
        #expect(await flow.value == false)
        #expect(!store.isDeletingAccount && !store.accountDeletionReauthInFlight)
        #expect(store.accountDeletionNotice == nil, "떠난 화면에 글을 남겼다")
        #expect(store.session?.userID == me)
        #expect(MacSocialDeletionURLProtocol.requests(forHost: host).isEmpty, "그만뒀는데 요청이 나갔다")

        // 창이 닫힌 뒤(사진 · RPC 단계)엔 [뒤로]가 지금처럼 잠긴다 — 창이 없으면 cancel 은 아무것도 안 한다.
        #expect(store.cancelAccountDeletionReauth() == false)
    }

    @Test("③ 창이 떠 있어도 덮개 [로그아웃] — 창을 먼저 닫고 로그아웃 · 다시 확인 교환 · 정리 · 삭제 0")
    func consentSignOutClosesReauthWindow() async {
        let host = "mac-del-social-consent-out"
        let store = socialDeletionStore(host: host, accessToken: providerToken(["google"]))
        let presenter = DeleteSocialPresenter(reply: nil)
        store.groupAccount.presenter = presenter
        store.openAccountDeletionSettings()
        let flow = Task { await store.deleteMyAccount() }
        await waitForReauthWindow(store, presenter)

        store.signOutFromConsent()
        #expect(presenter.cancelCount == 1)
        #expect(store.session == nil, "창이 떠 있다고 [로그아웃]이 잠겼다")
        #expect(!store.showsAccountDeletionInSettings)
        #expect(await flow.value == false)
        #expect(!store.isDeletingAccount)
        // 원래 세션의 로그아웃(평소 로그아웃 그대로)만 — 다시 확인 교환 · 정리 · 삭제는 없다.
        for _ in 0..<200 where MacSocialDeletionURLProtocol.requests(forHost: host).isEmpty {
            try? await Task.sleep(for: .milliseconds(5))
        }
        let paths = MacSocialDeletionURLProtocol.requests(forHost: host).map(line)
        #expect(paths == ["POST /auth/v1/logout"], "\(paths)")
    }

    @Test("③ [취소] · 시간 제한 — 떠 있는 창을 닫고 '마치지 않아 지우지 않았어요' · 화면은 그대로 · 요청 0")
    func cancelChipAndTimeoutCloseReauthWindow() async {
        let host = "mac-del-social-cancel-chip"
        let store = socialDeletionStore(host: host, accessToken: providerToken(["google"]))
        let presenter = DeleteSocialPresenter(reply: nil)
        store.groupAccount.presenter = presenter
        store.openAccountDeletionSettings()
        let flow = Task { await store.deleteMyAccount() }
        await waitForReauthWindow(store, presenter)
        #expect(store.cancelAccountDeletionReauth())
        #expect(await flow.value == false)
        #expect(store.accountDeletionNotice == AccountDeletionSocialText.cancelled)
        #expect(store.showsAccountDeletionInSettings && store.session?.userID == me && !store.isDeletingAccount)

        // 시간 제한(시험만 짧게) — 아무도 안 눌러도 창이 닫힌다.
        store.accountDeletionNotice = nil
        store.accountDeletionReauthTimeout = .milliseconds(60)
        #expect(await store.deleteMyAccount() == false)
        #expect(presenter.cancelCount == 2, "시간 제한이 창을 닫지 않았다")
        #expect(store.accountDeletionNotice == AccountDeletionSocialText.cancelled)
        #expect(!store.accountDeletionReauthInFlight && !store.isDeletingAccount)
        #expect(MacSocialDeletionURLProtocol.requests(forHost: host).isEmpty)

        // 제때 끝난 다시 확인은 시간 제한이 건드리지 않는다(지킴이가 남아 다음 창을 닫지 않게).
        presenter.reply = .failure(CancellationError())
        store.accountDeletionReauthTimeout = .milliseconds(30)
        #expect(await store.deleteMyAccount() == false)
        try? await Task.sleep(for: .milliseconds(120))
        #expect(presenter.cancelCount == 2, "끝난 다시 확인 뒤에 지킴이가 창 닫기를 또 불렀다")
    }

    @Test("화면이 열리면 my_account.providers 로 길을 고름 — 토큰이 모르면 묻고 · email 토큰이면 묻지 않음 · 정본이 이김 · 다른 계정 값은 안 씀")
    func loadsProvidersOnAppear() async {
        // A. 토큰이 모른다(옛 모양) → my_account 가 google → 소셜 길.
        let host = "mac-del-social-load"
        MacSocialDeletionURLProtocol.setAccount(providers: ["google"], forHost: host)
        let store = socialDeletionStore(host: host, accessToken: "opaque-access")
        store.openAccountDeletionSettings()
        #expect(store.accountDeletionSocialProvider == nil && !store.canDeleteAccount, "전제: 읽기 전엔 비밀번호 길")
        await store.loadAccountDeletionProviders()
        #expect(store.accountDeletionSocialProvider == .google && store.canDeleteAccount)
        #expect(MacSocialDeletionURLProtocol.requests(forHost: host).map(line) == ["POST /rest/v1/rpc/my_account"])
        // 다른 계정의 값은 쓰지 않는다 · 화면을 닫으면 잊는다.
        store.accountDeletionProviders = AccountDeletionProviders(userID: "someone-else", providers: ["google"])
        #expect(store.accountDeletionSocialProvider == nil)
        store.accountDeletionProviders = AccountDeletionProviders(userID: me, providers: ["google"])
        store.closeAccountDeletionSettings()
        #expect(store.accountDeletionProviders == nil && store.accountDeletionSocialProvider == nil)
        // 화면이 닫혀 있으면 묻지 않는다.
        await store.loadAccountDeletionProviders()
        #expect(MacSocialDeletionURLProtocol.requests(forHost: host).count == 1)

        // B. 이메일 토큰 — 묻지 않는다(지금 사용자 요청 0 · 서버가 무엇을 말하든 비밀번호 길).
        let emailHost = "mac-del-social-load-email"
        MacSocialDeletionURLProtocol.setAccount(providers: ["google"], forHost: emailHost)
        let email = socialDeletionStore(host: emailHost, accessToken: providerToken(["email"]))
        email.openAccountDeletionSettings()
        await email.loadAccountDeletionProviders()
        #expect(MacSocialDeletionURLProtocol.requests(forHost: emailHost).isEmpty, "이메일 계정이 삭제 화면에서 새 요청을 냈다")
        #expect(email.accountDeletionSocialProvider == nil && !email.canDeleteAccount)

        // C. 토큰은 google 이지만 정본(my_account)이 email+google → 비밀번호 길.
        let mixedHost = "mac-del-social-load-mixed"
        MacSocialDeletionURLProtocol.setAccount(providers: ["email", "google"], forHost: mixedHost)
        let mixed = socialDeletionStore(host: mixedHost, accessToken: providerToken(["google"]))
        mixed.openAccountDeletionSettings()
        #expect(mixed.accountDeletionSocialProvider == .google)
        await mixed.loadAccountDeletionProviders()
        #expect(mixed.accountDeletionSocialProvider == nil, "정본이 토큰 값에 졌다")

        // D. 함수가 없는 서버 → 토큰 값 그대로.
        let oldHost = "mac-del-social-load-old"
        let old = socialDeletionStore(host: oldHost, accessToken: providerToken(["apple"]))
        old.openAccountDeletionSettings()
        await old.loadAccountDeletionProviders()
        #expect(old.accountDeletionProviders == nil && old.accountDeletionSocialProvider == .apple)
    }

    @Test("비밀번호 계정 — 이메일 토큰이면 지금 길 그대로(비밀번호 로그인 · 로그인 창 안 열림)")
    func passwordAccountUnchanged() async throws {
        let host = "mac-del-social-password"
        let store = socialDeletionStore(host: host, accessToken: providerToken(["email"]))
        store.defaults.set("member@example.com", forKey: WorkTimerStore.emailKey)
        let presenter = DeleteSocialPresenter(reply: .failure(CancellationError()))
        store.groupAccount.presenter = presenter
        store.openAccountDeletionSettings()
        #expect(!store.canDeleteAccount, "이메일 계정이 비밀번호 없이 켜졌다")
        #expect(await store.deleteMyAccount() == false)
        #expect(store.accountDeletionNotice == AccountDeletionText.passwordRequired)
        store.accountDeletionPassword = "secret-pw"
        #expect(await store.deleteMyAccount())
        #expect(presenter.opened.isEmpty, "이메일 계정에 로그인 창을 열었다")
        let requests = MacSocialDeletionURLProtocol.requests(forHost: host)
        let token = try #require(requests.first { $0.url?.path == "/auth/v1/token" })
        #expect(token.url?.query == "grant_type=password")
        #expect(requests.map(line).filter { !$0.hasPrefix("DELETE /storage/") }
            == ["POST /auth/v1/token", "POST /rest/v1/rpc/delete_my_account"], "\(requests.map(line))")
    }

    // MARK: - 렌더(창 없이)

    @Test("렌더 — 소셜 전용 · 구글 삭제 화면(비밀번호 칸 대신 본인 확인 줄 · 설정 창 안에 든다)")
    func renderSocialPage() throws {
        let store = socialDeletionStore(host: "mac-del-social-render", accessToken: providerToken(["google"]))
        store.myCenterLoaded = true
        store.myCenter = CenterLabel.seoul
        store.openAccountDeletionSettings()
        #expect(store.accountDeletionSocialProvider == .google)
        let characters = CheckTestScratch.defaults("mac-del-social-render-chars")
        let view = CheckSettingsPaneView(store: store, pane: .account, launchAtLoginSeed: false, characterDefaults: characters)
            .frame(width: SettingsPaneTestKit.width)
            .fixedSize()
        let bitmap = try #require(CheckRenderSettle.bitmap(view, scale: 2), "삭제 화면을 못 그렸다")
        let height = CGFloat(bitmap.pixelsHigh) / 2
        // 맥 0.4.5: 삭제 화면은 '차단 · 계정' 칸의 하위 화면이고, 칸 높이 계약(432pt) 안에 들어야 한다(스크롤 없음).
        #expect(height > 200 && height <= SettingsPaneTestKit.budget, "삭제 화면 높이가 이상하다: \(height)")
        // 기준선: 같은 화면을 이메일 계정으로 그리면(비밀번호 칸) 다른 그림이어야 한다 — 소셜 갈래가 비밀번호 칸을 그대로 그리면 같아진다.
        let emailStore = socialDeletionStore(host: "mac-del-social-render-email", accessToken: providerToken(["email"]))
        emailStore.myCenterLoaded = true
        emailStore.myCenter = CenterLabel.seoul
        emailStore.openAccountDeletionSettings()
        #expect(emailStore.accountDeletionSocialProvider == nil)
        let emailView = CheckSettingsPaneView(store: emailStore, pane: .account, launchAtLoginSeed: false, characterDefaults: characters)
            .frame(width: SettingsPaneTestKit.width)
            .fixedSize()
        let emailBitmap = try #require(CheckRenderSettle.bitmap(emailView, scale: 2))
        #expect(emailBitmap.tiffRepresentation != bitmap.tiffRepresentation, "소셜 계정 삭제 화면이 비밀번호 화면과 같은 그림이다")
        if let dir = ProcessInfo.processInfo.environment["CHECK_DELETE_RENDER_DIR"] {
            let outDir = URL(fileURLWithPath: dir, isDirectory: true)
            try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
            let png = try #require(bitmap.representation(using: .png, properties: [:]))
            try png.write(to: outDir.appendingPathComponent("wave5-delete-social.png"))
        }
    }
}

// MARK: - 스텁

/// `discard_reauth_account` 의 답(G11): 지움 · 남김(not_fresh) · 함수 없음(G11 전 404) · 서버 오류.
enum MacReauthDiscardMode: Sendable {
    case discarded
    case kept
    case missing
    case serverError
}

/// 계정 삭제 왕복(다시 확인 교환 · 사진 · RPC · 로그아웃)과 `my_account` 만 답한다. 호스트별 응답(병렬 안전).
final class MacSocialDeletionURLProtocol: URLProtocol {
    private nonisolated(unsafe) static var recorded: [(host: String, request: URLRequest, body: Data)] = []
    private nonisolated(unsafe) static var reauthUsers: [String: String] = [:]
    private nonisolated(unsafe) static var accounts: [String: [String]] = [:]
    private nonisolated(unsafe) static var discards: [String: MacReauthDiscardMode] = [:]
    /// 코드 교환(`/auth/v1/token`)을 붙잡아 둘 호스트와 붙잡힌 요청(③ 교환 중 그만두기 시험 — `releaseToken` 으로 답한다).
    private nonisolated(unsafe) static var holdTokenHosts: Set<String> = []
    private nonisolated(unsafe) static var heldTokens: [String: [MacSocialDeletionURLProtocol]] = [:]
    private static let lock = NSLock()

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let host = request.url?.host ?? ""
        let path = request.url?.path ?? ""
        let body = Self.bodyData(request)
        Self.lock.lock()
        Self.recorded.append((host, request, body))
        let reauthUser = Self.reauthUsers[host] ?? me
        let providers = Self.accounts[host]
        let discard = Self.discards[host] ?? .discarded
        if path == "/auth/v1/token", Self.holdTokenHosts.contains(host) {
            Self.heldTokens[host, default: []].append(self)
            Self.lock.unlock()
            return
        }
        Self.lock.unlock()

        let (status, text): (Int, String)
        switch path {
        case "/auth/v1/token":
            (status, text) = (200, #"{"access_token":"\#(freshAccess)","refresh_token":"fresh-refresh","user":{"id":"\#(reauthUser)"}}"#)
        case "/rest/v1/rpc/delete_my_account":
            (status, text) = (204, "")
        case "/rest/v1/rpc/discard_reauth_account":
            switch discard {
            case .discarded: (status, text) = (200, #"{"status":"discarded"}"#)
            case .kept: (status, text) = (200, #"{"status":"kept","reason":"not_fresh"}"#)
            case .missing:
                (status, text) = (404, #"{"code":"PGRST202","message":"Could not find the function public.discard_reauth_account without parameters in the schema cache"}"#)
            case .serverError: (status, text) = (500, #"{"message":"boom"}"#)
            }
        case "/rest/v1/rpc/my_account":
            if let providers {
                let list = providers.map { "\"\($0)\"" }.joined(separator: ",")
                (status, text) = (200, #"{"status":"ok","user_id":"\#(me)","providers":[\#(list)]}"#)
            } else {
                (status, text) = (404, #"{"code":"PGRST202","message":"Could not find the function public.my_account without parameters in the schema cache"}"#)
            }
        case "/auth/v1/logout":
            (status, text) = (204, "")
        default:
            (status, text) = path.hasPrefix("/storage/") ? (200, "{}") : (200, "[]")
        }
        respond(status: status, text: text)
    }

    private func respond(status: Int, text: String) {
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil,
                                       headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(text.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    static func holdToken(forHost host: String) {
        lock.lock(); holdTokenHosts.insert(host); lock.unlock()
    }

    static func heldTokenCount(forHost host: String) -> Int {
        lock.lock(); defer { lock.unlock() }
        return heldTokens[host]?.count ?? 0
    }

    /// 붙잡힌 교환 하나에 답한다(그 호스트의 다시 확인 사람으로). 붙잡힌 것이 없으면 false.
    static func releaseToken(forHost host: String) -> Bool {
        lock.lock()
        guard var held = heldTokens[host], !held.isEmpty else { lock.unlock(); return false }
        let proto = held.removeFirst()
        heldTokens[host] = held
        let user = reauthUsers[host] ?? me
        lock.unlock()
        proto.respond(status: 200,
                      text: #"{"access_token":"\#(freshAccess)","refresh_token":"fresh-refresh","user":{"id":"\#(user)"}}"#)
        return true
    }

    static func setReauthUser(_ userID: String, forHost host: String) {
        lock.lock(); reauthUsers[host] = userID; lock.unlock()
    }

    static func setDiscard(_ mode: MacReauthDiscardMode, forHost host: String) {
        lock.lock(); discards[host] = mode; lock.unlock()
    }

    static func setAccount(providers: [String], forHost host: String) {
        lock.lock(); accounts[host] = providers; lock.unlock()
    }

    static func requests(forHost host: String) -> [URLRequest] {
        lock.lock(); defer { lock.unlock() }
        return recorded.filter { $0.host == host }.map(\.request)
    }

    static func bodies(forHost host: String) -> [Data] {
        lock.lock(); defer { lock.unlock() }
        return recorded.filter { $0.host == host }.map(\.body)
    }

    private static func bodyData(_ request: URLRequest) -> Data {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return Data() }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 1024)
        while stream.hasBytesAvailable {
            let n = stream.read(&buffer, maxLength: buffer.count)
            if n <= 0 { break }
            data.append(buffer, count: n)
        }
        return data
    }
}
