import CheckCore
import CryptoKit
import Foundation
import Observation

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
    package static let google = "구글로 계속하기"
    package static let emailDivider = "또는 이메일로"
    package static let failed = "로그인하지 못했어요 · 잠시 뒤 다시 시도해 주세요"
    /// 소셜 가입 화면(켜는 날부터 — 새 가입은 구글 · 애플로만, §13-5).
    package static let signUpTitle = "가입하기"
    package static let signUpLead = "구글이나 애플 계정으로 가입해요"
    /// 안드로이드 판 10 `SignUpText.existingEmailHelp` 와 같은 글.
    package static let existingEmailHelp = "이메일로 가입한 계정은 로그인 화면에서 그대로 로그인해요"
    package static let backToLogin = "로그인으로 돌아가기"
}

/// 브라우저 로그인 창(구글). 실제는 `ASWebAuthenticationSession`, 시험은 가짜. nil = 사람이 닫았다(취소).
@MainActor
package protocol MobileWebAuthenticating: AnyObject {
    func callback(for url: URL, callbackScheme: String) async throws -> URL?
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

    /// 도는 로그인(단추를 잠근다).
    package private(set) var working: SocialProvider?
    /// 실패 한 줄(취소는 아님).
    package var notice: String?

    @ObservationIgnored private let session: MobileSessionStore
    @ObservationIgnored package var web: MobileWebAuthenticating?
    /// 지금 띄운 애플 요청의 nonce(완료가 같은 값을 쓴다).
    @ObservationIgnored private var appleNonce: MobileAppleNonce?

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
        if error != nil {
            notice = MobileSocialText.failed
            return
        }
        guard let idToken, !idToken.isEmpty else { return }  // 취소
        let service = session.service
        do {
            let signedIn = try await service.exchangeIDToken(provider: .apple, idToken: idToken, nonce: nonce.raw)
            session.adoptSignedInSession(signedIn, email: "")
        } catch {
            notice = MobileSocialText.failed
        }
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
            guard let callback = try await web.callback(for: url, callbackScheme: Self.callbackScheme) else { return }  // 취소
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

    /// 돌아온 주소에서 `code`(쿼리) — 오류(`error=…`)나 code 가 없으면 nil.
    package nonisolated static func authCode(from callback: URL) -> String? {
        guard let components = URLComponents(url: callback, resolvingAgainstBaseURL: false) else { return nil }
        let items = components.queryItems ?? []
        if items.contains(where: { $0.name == "error" }) { return nil }
        guard let code = items.first(where: { $0.name == "code" })?.value, !code.isEmpty else { return nil }
        return code
    }

    package func reset() {
        working = nil
        notice = nil
        appleNonce = nil
    }
}
