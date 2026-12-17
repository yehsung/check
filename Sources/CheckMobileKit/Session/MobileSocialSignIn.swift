import CheckCore
import CryptoKit
import Foundation
import Observation
import OSLog

// 구글 · 애플 로그인(1.0.20 · 명세 14-1 · 14-2 · 계약 §13-5 · §13-6 M · 공용 층 `SocialAuth.swift`).
//
// - 애플: 기기 안 로그인(시스템 단추) — 요청에 nonce 의 SHA-256(16진 소문자)을 싣고, 받은 id_token + 원문 nonce 를 `exchangeIDToken` 으로 세션으로.
// - 구글: 브라우저 창(ASWebAuthenticationSession) PKCE — `socialAuthorizeURL(redirectTo: aingcheck://auth/callback)` → 돌아온 code +
//   verifier 를 `exchangePKCE` 로 세션으로.
// - 받은 세션은 비밀번호 로그인과 같은 길(`adoptSignedInSession`)을 탄다. 취소는 아무 일도 없다. 실패면 한 줄(명세 14-1).
// - 단추를 보일지는 `features.social_login`(로그인 전 `client_release`, 로그인 뒤 `app_bootstrap`) — 세션 스토어의 `socialLoginOpen`.
// - 첫 소셜 로그인(`me.display_name_pending`)은 별명 정하기 화면(`MobileProfileCompletionStore`)이 탭 앞에 선다.
// - 토큰 · 코드 · nonce 는 로그에 남기지 않는다.

package enum MobileSocialText {
    /// 시스템 애플 단추가 그리는 글(.continue)과 같은 뜻 — 접근성 · 시험용.
    package static let apple = "애플로 계속하기"
    /// 〔1.0.25 출시 전 R07〕 애플 'Apple로 계속하기'와 같은 꼴 · 안드로이드와 같은 글(전엔 '구글로 계속하기').
    package static let google = "Google로 계속하기"
    package static let emailDivider = "또는 이메일로"
    package static let failed = "로그인하지 못했어요 · 잠시 뒤 다시 시도해 주세요"
    /// 소셜 가입 화면(켜는 날부터 — 새 가입은 구글 · 애플로만, §13-5).
    package static let signUpTitle = "가입하기"
    package static let signUpLead = "구글이나 애플 계정으로 가입해요"
    /// 안드로이드 판 10 `SignUpText.existingEmailHelp` 와 같은 글.
    package static let existingEmailHelp = "이메일로 가입한 계정은 로그인 화면에서 그대로 로그인해요"
    package static let backToLogin = "로그인으로 돌아가기"

    /// 공급자 이름 · 다시 확인 실패 한 줄 — 정본은 공용 층 `AccountDeletionSocialText`(세 기기 같은 글자).
    package static func providerName(_ provider: SocialProvider) -> String { AccountDeletionSocialText.providerName(provider) }

    package static func reauthFailed(_ provider: SocialProvider) -> String { AccountDeletionSocialText.reauthFailed(provider) }
}

/// 브라우저 로그인 창(구글). 실제는 `ASWebAuthenticationSession`, 시험은 가짜. nil = 사람이 닫았다(취소).
/// `ephemeral` = 저장된 로그인(쿠키)을 쓰지 않는 창 — 계정 삭제 전 다시 확인에서만 켠다(대표 #d_HTFKRoLs8AMI). 평소 로그인은 끈다.
@MainActor
package protocol MobileWebAuthenticating: AnyObject {
    func callback(for url: URL, callbackScheme: String, ephemeral: Bool) async throws -> URL?
    /// 떠 있는 창을 닫는다(기다리던 쪽은 nil = 취소를 받는다). 떠 있지 않으면 아무 일도 없다.
    func cancel()
}

/// 애플 기기 안 로그인 한 번이 준 값. `authorizationCode` 는 계정 삭제 때 애플 연결 끊기(`account-delete-apple`)에 쓴다(5분 · 한 번).
package struct MobileAppleCredential: Equatable, Sendable {
    package let idToken: String
    package let authorizationCode: String?

    package init(idToken: String, authorizationCode: String?) {
        self.idToken = idToken
        self.authorizationCode = authorizationCode
    }
}

/// 애플 기기 안 로그인을 단추 없이 띄운다(계정 삭제 전 다시 확인). 실제는 `ASAuthorizationController`, 시험은 가짜. nil = 사람이 닫았다(취소).
@MainActor
package protocol MobileAppleAuthorizing: AnyObject {
    func authorize(nonceSHA256: String) async throws -> MobileAppleCredential?
    /// 떠 있는 시트를 닫는다(기다리던 쪽은 nil = 취소를 받는다). 떠 있지 않으면 아무 일도 없다.
    func cancel()
}

/// 계정 삭제 전 다시 확인(구글 · 애플 재로그인)의 결과. 받은 세션은 **들이지 않는다** — 삭제 단계만 그 토큰을 쓴다.
package enum MobileSocialReauthOutcome {
    case reauthenticated(SupabaseSession, appleAuthorizationCode: String?)
    /// 창을 닫았다(아무것도 지우지 않는다).
    case cancelled
    /// 공급자 거절 · 교환 실패 — 한 줄.
    case failed(String)
}

/// 애플 로그인 한 번의 nonce(원문 · SHA-256 16진). 원문은 서버로, 해시는 애플 요청으로 간다.
package struct MobileAppleNonce: Equatable, Sendable {
    package let raw: String
    package let sha256: String

    package static func make() -> MobileAppleNonce {
        let raw = PKCE.makeVerifier()
        let hash = SHA256.hash(data: Data(raw.utf8)).map { String(format: "%02x", $0) }.joined()
        return MobileAppleNonce(raw: raw, sha256: hash)
    }
}

@MainActor
@Observable
package final class MobileSocialSignInStore {
    /// 브라우저 로그인이 돌아올 주소(서버 허용 목록 · 안드로이드 · 맥과 같은 주소 — §13-6 M).
    package nonisolated static let redirectURL = "aingcheck://auth/callback"
    package nonisolated static let callbackScheme = "aingcheck"
    /// 애플 연결 끊기에 실을 client_id — 기기 안 로그인의 코드는 앱 번들 id 로 발급된다(서버 `APPLE_CLIENT_IDS` 첫째와 같은 값).
    package nonisolated static let appleClientID = "com.yehsung.aingcheck"

    /// 도는 로그인(단추를 잠근다).
    package private(set) var working: SocialProvider?
    /// 실패 한 줄(취소는 아님).
    package var notice: String?

    @ObservationIgnored private let session: MobileSessionStore
    @ObservationIgnored package var web: MobileWebAuthenticating?
    /// 계정 삭제 전 애플 다시 확인(단추 없이 띄우는 시스템 시트).
    @ObservationIgnored package var apple: MobileAppleAuthorizing?
    /// 지금 띄운 애플 요청의 nonce(완료가 같은 값을 쓴다).
    @ObservationIgnored private var appleNonce: MobileAppleNonce?
    /// 계정 삭제 전 다시 확인이 창을 띄워 둔 공급자(nil = 없음). `cancelReauth` 는 이때만 창을 닫는다(평소 로그인 창은 건드리지 않는다).
    @ObservationIgnored package private(set) var reauthRunning: SocialProvider?
    @ObservationIgnored private var reauthSerial = 0
    /// 그만두기(`cancelReauth`)를 받은 다시 확인의 번호. 창이 이미 닫히고 서버와 코드를 바꾸는 중에 그만둬도, 늦게 온 세션을 버리고 `.cancelled` 로 끝낸다.
    @ObservationIgnored private var reauthCancelledSerial: Int?
    /// 다시 확인 창을 이만큼 두면 저절로 닫는다(취소 — 지우지 않음). 공용 값 `AccountDeletionReauth.timeoutSeconds`(세 기기 5분). 시험은 짧게 바꾼다.
    @ObservationIgnored package var reauthTimeout: Duration = .seconds(AccountDeletionReauth.timeoutSeconds)

    package init(session: MobileSessionStore) {
        self.session = session
    }

    package var isWorking: Bool { working != nil || session.isSigningIn }

    // MARK: 애플(시스템 단추 — 요청 · 완료 두 고리)

    /// 시스템 애플 단추의 요청 고리: 새 nonce 를 만들고 그 해시를 돌려준다(요청의 `nonce` 칸).
    package func beginApple() -> String {
        let nonce = MobileAppleNonce.make()
        appleNonce = nonce
        notice = nil
        working = .apple
        return nonce.sha256
    }

    /// 완료 고리: id_token(성공) · nil(취소) · 오류.
    package func finishApple(idToken: String?, error: Error? = nil) async {
        defer { if working == .apple { working = nil } }
        guard let nonce = appleNonce else { return }
        appleNonce = nil
        if let error {
            Self.logFailure("apple-authorize", error)
            notice = MobileSocialText.failed
            return
        }
        guard let idToken, !idToken.isEmpty else { return }  // 취소
        let service = session.service
        do {
            let signedIn = try await service.exchangeIDToken(provider: .apple, idToken: idToken, nonce: nonce.raw)
            session.adoptSignedInSession(signedIn, email: "")
        } catch {
            Self.logFailure("apple-exchange", error)
            notice = MobileSocialText.failed
        }
    }

    nonisolated static let logger = Logger(subsystem: "com.yehsung.aingcheck", category: "social")

    /// 실패 한 줄의 원인(오류 갈래 · 번호와 그 밑 오류 갈래 · 번호만 — 토큰 · 코드 · 메일은 싣지 않는다). 실기기 시험에서 애플이 준 오류를 가리려고(11-27).
    nonisolated static func logFailure(_ stage: String, _ error: Error) {
        let ns = error as NSError
        let under = ns.userInfo[NSUnderlyingErrorKey] as? NSError
        let underText = under.map { "\($0.domain)#\($0.code)" } ?? "-"
        let service = (error as? SupabaseWorkServiceError).map { "\($0)" } ?? "-"
        logger.error("social failed stage=\(stage, privacy: .public) error=\(ns.domain, privacy: .public)#\(ns.code, privacy: .public) under=\(underText, privacy: .public) service=\(service, privacy: .public)")
    }

    // MARK: 구글(브라우저 PKCE)

    package func signInWithGoogle() async {
        guard working == nil, let web else { return }
        working = .google
        notice = nil
        defer { working = nil }
        let verifier = PKCE.makeVerifier()
        let service = session.service
        do {
            let url = try service.socialAuthorizeURL(provider: .google, redirectTo: Self.redirectURL,
                                                     codeChallenge: PKCE.challenge(for: verifier))
            guard let callback = try await web.callback(for: url, callbackScheme: Self.callbackScheme, ephemeral: false) else { return }  // 취소
            guard let code = Self.authCode(from: callback) else {
                notice = MobileSocialText.failed
                return
            }
            let signedIn = try await service.exchangePKCE(authCode: code, codeVerifier: verifier)
            session.adoptSignedInSession(signedIn, email: "")
        } catch {
            notice = MobileSocialText.failed
        }
    }

    // MARK: 계정 삭제 전 다시 확인(나 탭 → 계정 삭제 · 구글 · 애플로만 든 계정)

    /// 그 공급자로 한 번 더 로그인해 **새 토큰**만 받는다(세션을 바꾸지 않는다 — 같은 사람인지는 세션 스토어가 본다).
    /// 애플은 기기 안 시트(nonce 해시 → id_token + 원문 nonce 교환)이고 받은 `authorizationCode` 를 함께 돌려준다(애플 연결 끊기용).
    /// 구글은 로그인과 같은 브라우저 PKCE 이되 **저장된 로그인을 쓰지 않는 창**(`ephemeral`) + 계정 고르기(`prompt=select_account`) —
    /// 대표 #d_HTFKRoLs8AMI "지울 때는 매번 새로 로그인하게 하기"(잠금 풀린 폰을 집은 사람이 저장된 구글 로그인만으로 못 지운다). 애플은 기기 안
    /// 시트 그대로(시스템이 매번 Face ID · 기기 암호를 묻는다). 창을 닫거나 `cancelReauth`(삭제 시트 ✕ · 로그아웃) · 5분이 지나면 `.cancelled`.
    /// 토큰 · 코드는 로그에 남기지 않는다.
    package func reauthenticate(_ provider: SocialProvider) async -> MobileSocialReauthOutcome {
        let service = session.service
        // 늦게 온 세션이 '다른 사람'인지는 **지우려던 계정**(시작할 때 id)으로 견준다 — 그 사이 로그아웃해도 같은 사람에게 정리를 부르지 않는다.
        let accountUserID = session.userID
        reauthSerial &+= 1
        let serial = reauthSerial
        reauthRunning = provider
        let timeout = reauthTimeout
        let watchdog = Task { @MainActor [weak self] in
            try? await Task.sleep(for: timeout)
            guard !Task.isCancelled, let self, self.reauthSerial == serial else { return }
            self.cancelReauth()
        }
        defer {
            watchdog.cancel()
            if reauthSerial == serial { reauthRunning = nil }
        }
        switch provider {
        case .apple:
            guard let apple else { return .failed(MobileSocialText.reauthFailed(.apple)) }
            let nonce = MobileAppleNonce.make()
            do {
                guard let credential = try await apple.authorize(nonceSHA256: nonce.sha256) else { return .cancelled }
                guard reauthCancelledSerial != serial else { return .cancelled }
                guard !credential.idToken.isEmpty else { return .failed(MobileSocialText.reauthFailed(.apple)) }
                let signedIn = try await service.exchangeIDToken(provider: .apple, idToken: credential.idToken, nonce: nonce.raw)
                if reauthCancelledSerial == serial { return await discardLateReauth(signedIn, accountUserID: accountUserID) }
                return .reauthenticated(signedIn, appleAuthorizationCode: credential.authorizationCode)
            } catch {
                Self.logFailure("apple-reauth", error)
                return .failed(MobileSocialText.reauthFailed(.apple))
            }
        case .google:
            guard let web else { return .failed(MobileSocialText.reauthFailed(.google)) }
            let verifier = PKCE.makeVerifier()
            do {
                let login = try service.socialAuthorizeURL(provider: .google, redirectTo: Self.redirectURL,
                                                           codeChallenge: PKCE.challenge(for: verifier))
                let url = AccountDeletionReauth.authorizeURL(login, provider: .google)   // 공용 층 한 곳(9물결) — 같은 칸이면 바꿔 끼움
                guard let callback = try await web.callback(for: url, callbackScheme: Self.callbackScheme,
                                                            ephemeral: AccountDeletionReauth.prefersEphemeralBrowser) else { return .cancelled }
                guard reauthCancelledSerial != serial else { return .cancelled }
                guard let code = Self.authCode(from: callback) else { return .failed(MobileSocialText.reauthFailed(.google)) }
                let signedIn = try await service.exchangePKCE(authCode: code, codeVerifier: verifier)
                if reauthCancelledSerial == serial { return await discardLateReauth(signedIn, accountUserID: accountUserID) }
                return .reauthenticated(signedIn, appleAuthorizationCode: nil)
            } catch {
                return .failed(MobileSocialText.reauthFailed(.google))
            }
        }
    }

    /// 떠 있는 다시 확인 창을 닫는다(삭제 시트 ✕ · 로그아웃 · 5분). 기다리던 `reauthenticate` 는 `.cancelled` 로 끝난다 — 아무것도 지우지 않는다.
    /// 다시 확인이 아닐 때(평소 로그인 창)는 아무 일도 하지 않는다.
    package func cancelReauth() {
        guard let provider = reauthRunning else { return }
        // 창이 이미 닫히고 코드 교환 중이어도 그만둔 것으로 적는다(창 닫기만으로는 교환이 끝난 뒤 삭제가 이어진다 — 11-27 안드로이드 인계).
        reauthCancelledSerial = reauthSerial
        switch provider {
        case .apple: apple?.cancel()
        case .google: web?.cancel()
        }
    }

    /// 그만둔 뒤에 도착한 다시 확인 세션은 들이지도 쓰지도 않는다: 공용 층 `closeDeletionReauth` 한 벌 — 지우려던 계정과 다른 사람(방금 생긴
    /// 빈 계정일 수 있다)이면 서버에 지워 달라 하고(G11), 답과 상관없이 그 세션만 `logout?scope=local` 로 닫은 뒤 `.cancelled`(삭제 단계로 가지 않는다).
    private func discardLateReauth(_ late: SupabaseSession, accountUserID: String?) async -> MobileSocialReauthOutcome {
        let service = session.service
        if let accountUserID {
            await service.closeDeletionReauth(late, accountUserID: accountUserID)
        } else {
            // 시작할 때 이미 로그인이 아니었다(삭제 화면은 로그인 상태에서만 열리니 드물다) — 견줄 계정이 없으면 지워 달라 하지 않고 닫기만 한다.
            await service.signOut(accessToken: late.accessToken)
        }
        return .cancelled
    }

    /// 돌아온 주소에서 `code`(쿼리) — 오류(`error=…`)나 code 가 없으면 nil.
    package nonisolated static func authCode(from callback: URL) -> String? {
        guard let components = URLComponents(url: callback, resolvingAgainstBaseURL: false) else { return nil }
        let items = components.queryItems ?? []
        if items.contains(where: { $0.name == "error" }) { return nil }
        guard let code = items.first(where: { $0.name == "code" })?.value, !code.isEmpty else { return nil }
        return code
    }

    package func reset() {
        // 로그아웃 · 만료(세대가 바뀜) — 떠 있던 계정 삭제 다시 확인 창도 닫는다(그 흐름은 `.cancelled` 로 끝나 지우지 않는다).
        cancelReauth()
        working = nil
        notice = nil
        appleNonce = nil
    }
}
