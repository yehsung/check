import CryptoKit
import Foundation

// 구글·애플 로그인 — GoTrue 토큰 교환(그룹 개편 계약 판 1 §9 · §13-5 · §13-6 M). 맥·아이폰·안드로이드 공용 규칙:
//   · 브라우저 PKCE(맥 · 안드로이드 · 아이폰 구글): `socialAuthorizeURL` 로 브라우저를 열고, 돌아온 code 를 `exchangePKCE` 로 세션으로 바꾼다.
//   · 기기 안 애플 로그인(아이폰): 받은 id_token 을 `exchangeIDToken` 으로 바꾼다(애플은 nonce 를 쓴다 — 원문 nonce 를 싣는다).
// 반환은 비밀번호 로그인과 같은 `SupabaseSession` 이라 저장·갱신 경로는 그대로다. GoTrue 는 문지기 밖이라(§7-3 A) 머리글이 없어도 되지만
// `authorizedRequest` 를 지나므로 같은 호스트엔 실린다(해 없음 — §13-6 N Q39).
// 새 가입은 켜는 날부터 소셜로만(§13-5) — 단추를 보일지는 `features.social_login`(GroupGates.socialLogin)이 정한다.

package enum SocialProvider: String, Sendable, CaseIterable {
    case google
    case apple
}

/// `POST /auth/v1/token?grant_type=id_token` 본문(스네이크 케이스로 나간다: provider · id_token · nonce).
package struct IDTokenGrantRequest: Encodable, Sendable {
    package let provider: String
    package let idToken: String
    /// 원문 nonce(애플 로그인 요청에는 해시를 넣고, 여기엔 원문). 없으면 키를 싣지 않는다.
    package let nonce: String?
}

/// `POST /auth/v1/token?grant_type=pkce` 본문(auth_code · code_verifier).
package struct PKCEGrantRequest: Encodable, Sendable {
    package let authCode: String
    package let codeVerifier: String
}

/// PKCE(S256) — 브라우저 로그인 한 번마다 새 verifier 를 만들고, 그 SHA-256 을 base64url 로 challenge 에 싣는다.
package enum PKCE {
    /// 43~128자 무작위(RFC 7636). 32바이트 → base64url 43자.
    package static func makeVerifier() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return base64URL(Data(bytes))
    }

    package static func challenge(for verifier: String) -> String {
        base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))
    }

    package static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

extension SupabaseWorkService {
    /// 브라우저로 열 GoTrue 로그인 주소(구글·애플 공용). 돌아오는 주소(`redirectTo`)는 서버 허용 목록에 있어야 한다
    /// (안드로이드 `aingcheck://auth/callback` — §13-6 M · 맥·아이폰은 각자 등록한 주소).
    /// `extraQueryItems` = 공급자에게 넘길 칸(GoTrue 가 자기 칸이 아닌 것을 그대로 넘긴다). 평소 로그인은 비어 있다(주소가 지금과 한 글자도 같다).
    /// 계정 삭제 다시 확인 주소는 **`AccountDeletionReauth.authorizeURL(_:provider:)`** 을 씌운다(같은 칸이 있으면 바꿔 끼움 — 아이폰 · 안드로이드와
    /// 같은 규칙, 11-27). 이 인자는 0312dba4 를 받은 쪽을 위해 남겨 둔다(더하기만).
    /// `redirect_to` 의 `:` · `/` 는 싸지 않는다(URLComponents 그대로 — 쿼리 값에 써도 되는 글자). 안드로이드는 싸서 보낸다 — GoTrue 가 둘 다 같은
    /// 주소로 읽어 그대로 둔다(11-27 골든 3부 차이 ③ 결정: 바꾸지 않음 · 골든은 두 글자만 풀어 대조).
    package nonisolated func socialAuthorizeURL(provider: SocialProvider, redirectTo: String, codeChallenge: String,
                                                extraQueryItems: [URLQueryItem] = []) throws -> URL {
        // `url(path:queryItems:)` 은 액터 격리라 화면(메인 액터)에서 await 없이 부를 수 있게 같은 조립을 여기서 한다.
        var components = URLComponents(url: projectURL.appending(path: "/auth/v1/authorize"), resolvingAgainstBaseURL: false)
        components?.queryItems = [
            URLQueryItem(name: "provider", value: provider.rawValue),
            URLQueryItem(name: "redirect_to", value: redirectTo),
            URLQueryItem(name: "code_challenge", value: codeChallenge),
            URLQueryItem(name: "code_challenge_method", value: "s256"),
        ] + extraQueryItems
        guard let url = components?.url else { throw URLError(.badURL) }
        return url
    }

    /// 브라우저가 돌려준 code + 이 로그인의 verifier → 세션.
    package func exchangePKCE(authCode: String, codeVerifier: String) async throws -> SupabaseSession {
        let data = try await send(
            path: "/auth/v1/token",
            method: "POST",
            queryItems: [URLQueryItem(name: "grant_type", value: "pkce")],
            body: PKCEGrantRequest(authCode: authCode, codeVerifier: codeVerifier),
            accessToken: nil,
            prefer: nil
        )
        let response = try decoder.decode(SignInResponse.self, from: data)
        return SupabaseSession(accessToken: response.accessToken, refreshToken: response.refreshToken, userID: response.user.id)
    }

    /// 기기 안 로그인(아이폰 애플)의 id_token → 세션.
    package func exchangeIDToken(provider: SocialProvider, idToken: String, nonce: String?) async throws -> SupabaseSession {
        let data = try await send(
            path: "/auth/v1/token",
            method: "POST",
            queryItems: [URLQueryItem(name: "grant_type", value: "id_token")],
            body: IDTokenGrantRequest(provider: provider.rawValue, idToken: idToken, nonce: nonce),
            accessToken: nil,
            prefer: nil
        )
        let response = try decoder.decode(SignInResponse.self, from: data)
        return SupabaseSession(accessToken: response.accessToken, refreshToken: response.refreshToken, userID: response.user.id)
    }
}
