import CheckCore
import Foundation

// 〔1.0.20〕 구글 · 애플로만 든 계정의 계정 삭제(앱스토어 5.1.1(v) — 비밀번호가 없는 계정도 앱 안에서 지울 수 있어야 한다).
// 계약: server-contract.md §3-1(`my_account.providers` · `delete_my_account` · Edge `account-delete-apple`) · 11-26 결정(애플 연결 끊기는
// 최선 노력 — 어떤 답이든 삭제를 막지 않는다) · 서버 초안 server-drafts/edge/account-delete-apple/README.md(응답 표) ·
// 안드로이드 판 10 WP-16(`SocialAccountProviders` · `revokeAppleBeforeDeletion` — 같은 규칙).
//
// 아이폰은 애플을 기기 안 로그인으로 하므로 다시 확인 때 애플이 준 `authorization_code` 를 그대로 가진다 — 안드로이드(브라우저 PKCE 라 코드를
// GoTrue 가 먼저 써 버림)와 달리 **실제로 철회할 수 있다**. 그래서 코드가 있을 때만 함수를 부르고, 코드 없이 빈 본문으로 부르지 않는다.

// 로그인 수단 판정(my_account.providers → JWT app_metadata.providers · email 없는 구글·애플만 · 애플 우선)의 정본은 공용 층
// `CheckCore/Group/AccountProviders.swift`(`AccountProviders` — 0966faf9, 이 파일의 옛 `MobileAccountProviders` 와 규칙 · 글자 같음).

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

// 〔1.0.20 · 서버 G11 · 계약 §13-7 11-26 줄 · 대표 #d_AA6lS3Yjfs7e〕 다시 확인을 가입 안 된 다른 구글 · 애플 ID 로 하면 GoTrue 가 그 ID 로
// **빈 계정을 먼저 만든다**. 앱은 그 자리에서 새 세션 토큰으로 `discard_reauth_account()` 를 불러 지워 달라고 하고(서버가 15분 안에 생김 ·
// 구글 · 애플뿐 · 가입 단계 안 끝냄 · 흔적 없음일 때만 지운다 — 앱 실수로 진짜 계정이 지워지지 않게 서버가 한 번 더 본다), 답과 상관없이
// 그 세션만 닫는다. 못 부르고 끝난 드문 경우는 서버가 7일 뒤 정리한다(G11 cron).

/// `discard_reauth_account` 한 번의 답. **흐름을 바꾸는 값은 없다** — 어느 답이든 그 세션만 닫고 '다른 계정' 안내로 멈춘다(시험 · 기록용).
package enum MobileReauthDiscardResult: Equatable, Sendable {
    /// `{status:'discarded'}` — 방금 생긴 빈 계정을 지웠다.
    case discarded
    /// `{status:'kept', reason}` — 지우지 않았다(오래된 계정 · 메일이 붙은 계정 · 가입을 마친 계정 · 흔적 있음).
    case kept
    /// 그 밖(404 함수 없음 · unauthorized · 망 실패 · 모르는 답).
    case failed
}

/// 본문 `{}`(함수 인자 없음 — 코어 `EmptyBody` 는 모듈 밖에서 못 만든다).
struct ReauthDiscardRequest: Encodable, Sendable {}

extension SupabaseWorkService {
    /// `POST /rest/v1/rpc/discard_reauth_account` `{}` — `accessToken` 은 **다른 계정으로 들어온 다시 확인 세션**의 토큰(지금 앱 세션이 아니다).
    /// HTTP 실패는 던지지 않고 `.failed` 로 접는다. 토큰은 로그에 남기지 않는다.
    package func discardReauthAccount(accessToken: String) async -> MobileReauthDiscardResult {
        do {
            let data = try await send(
                path: "/rest/v1/rpc/discard_reauth_account",
                method: "POST",
                body: ReauthDiscardRequest(),
                accessToken: accessToken,
                prefer: nil
            )
            return Self.reauthDiscardResult(data)
        } catch {
            return .failed
        }
    }

    /// 답 본문 `{"status":"discarded"|"kept"|"unauthorized", ...}`.
    nonisolated static func reauthDiscardResult(_ data: Data) -> MobileReauthDiscardResult {
        guard let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let status = object["status"] as? String
        else { return .failed }
        switch status {
        case "discarded": return .discarded
        case "kept": return .kept
        default: return .failed
        }
    }
}
