import CheckCore
import Foundation

// 〔1.0.20〕 구글 · 애플로만 든 계정의 계정 삭제(앱스토어 5.1.1(v) — 비밀번호가 없는 계정도 앱 안에서 지울 수 있어야 한다).
// 계약: server-contract.md §3-1(`my_account.providers` · `delete_my_account` · Edge `account-delete-apple`) · 11-26 결정(애플 연결 끊기는
// 최선 노력 — 어떤 답이든 삭제를 막지 않는다) · 서버 초안 server-drafts/edge/account-delete-apple/README.md(응답 표) ·
// 안드로이드 판 10 WP-16(`SocialAccountProviders` · `revokeAppleBeforeDeletion` — 같은 규칙).
//
// 아이폰은 애플을 기기 안 로그인으로 하므로 다시 확인 때 애플이 준 `authorization_code` 를 그대로 가진다 — 안드로이드(브라우저 PKCE 라 코드를
// GoTrue 가 먼저 써 버림)와 달리 **실제로 철회할 수 있다**. 그래서 코드가 있을 때만 함수를 부르고, 코드 없이 빈 본문으로 부르지 않는다.

/// 로그인 수단 목록 읽기 · 판정(안드로이드 `SocialAccountProviders` 와 같은 규칙).
package enum MobileAccountProviders {
    /// access token(JWT)의 `app_metadata.providers` — 서명 검증 없이 **읽기만**. 정본은 `my_account.providers`, 이것은 그 전의 대비 값.
    /// 못 읽으면 nil(모름 = 비밀번호 길).
    package static func fromAccessToken(_ accessToken: String) -> [String]? {
        let parts = accessToken.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count >= 2, let payload = JWTClaims.base64URLDecode(String(parts[1])),
              let object = (try? JSONSerialization.jsonObject(with: payload)) as? [String: Any],
              let meta = object["app_metadata"] as? [String: Any],
              let list = meta["providers"] as? [Any]
        else { return nil }
        return list.compactMap { $0 as? String }
    }

    /// 비밀번호로 다시 확인할 수 없는 계정인가 — 목록을 알고 · 'email' 이 없고 · 구글이나 애플이 하나는 있다.
    package static func isSocialOnly(_ providers: [String]?) -> Bool {
        guard let providers else { return false }
        return !providers.contains("email") && providers.contains { SocialProvider(rawValue: $0) != nil }
    }

    /// 다시 확인에 쓸 공급자 — 애플이 있으면 애플(삭제 때 애플 연결도 끊어야 한다), 없으면 구글.
    package static func reauthProvider(_ providers: [String]?) -> SocialProvider? {
        let known = (providers ?? []).compactMap(SocialProvider.init(rawValue:))
        return known.contains(.apple) ? .apple : known.first
    }
}

/// `account-delete-apple` 한 번의 결과. **삭제를 막는 값은 없다** — `.deleted` 만 `delete_my_account` 를 건너뛴다.
package enum MobileAppleRevokeResult: Equatable, Sendable {
    /// 2xx + `"deleted":true` — 함수가 철회하고 탈퇴(`account__delete` — `delete_my_account` 와 같은 길)까지 마쳤다.
    case deleted
    /// 2xx(지웠다는 표시 없음) — 철회만 됐다. `delete_my_account` 로 마저 지운다.
    case revoked
    /// 그 밖 전부(404 함수 없음 · 400 코드 낡음 · 409 애플 아님 · 5xx · 망 실패). 철회는 못 했다 — `delete_my_account` 로 그대로 간다.
    case notRevoked
}

/// 함수 본문(`{"authorization_code", "client_id"}`). 인코더가 뱀 글자로 바꾼다.
struct AppleAccountDeletionRequest: Encodable, Sendable {
    let authorizationCode: String
    let clientId: String
}

extension SupabaseWorkService {
    /// Edge `account-delete-apple`(애플 가입자 삭제 직전 — 애플 토큰 철회). `accessToken` 은 **방금 다시 확인으로 받은 새 토큰**,
    /// `authorizationCode` 는 그 다시 확인에서 애플이 준 코드(5분 · 한 번). HTTP 실패는 던지지 않고 `.notRevoked` 로 접는다.
    /// 코드 · 토큰은 로그에 남기지 않는다.
    package func revokeAppleBeforeDeletion(accessToken: String, authorizationCode: String, clientID: String) async -> MobileAppleRevokeResult {
        do {
            let data = try await send(
                path: "/functions/v1/account-delete-apple",
                method: "POST",
                body: AppleAccountDeletionRequest(authorizationCode: authorizationCode, clientId: clientID),
                accessToken: accessToken,
                prefer: nil
            )
            return Self.appleRevokeSaysDeleted(data) ? .deleted : .revoked
        } catch {
            return .notRevoked
        }
    }

    /// 응답 본문(초안 README: 200 `{"status":"ok","apple_revoked":true,"deleted":true}`) — JSON 불 `true` 만 '지웠다'로 본다.
    nonisolated static func appleRevokeSaysDeleted(_ data: Data) -> Bool {
        guard let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let flag = object["deleted"] as? NSNumber,
              CFGetTypeID(flag) == CFBooleanGetTypeID()
        else { return false }
        return flag.boolValue
    }
}
