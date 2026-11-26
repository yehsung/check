import Foundation

// 계정 삭제 전 본인 확인 길 — 구글 · 애플로만 든 계정(비밀번호 없음)을 가르는 판정 한 곳(심사 지침 5.1.1(v) — 앱 안에서 지울 수 있어야 한다).
// 켜는 날(12-01)부터 새 가입은 구글 · 애플로만 받는다(계약 §13-5) — 그 계정은 비밀번호로 다시 확인할 수 없다.
//
// 계약: server-contract.md §3-1(`my_account.providers` · `delete_my_account` · Edge `account-delete-apple`).
// 규칙은 아이폰 1.0.20 `MobileAccountProviders`(095904ec) · 안드로이드 판 10 `SocialAccountProviders` 와 같다(같은 시험):
//   ① 정본은 `my_account.providers` → 없으면 access token(JWT) `app_metadata.providers`(서명 검증 없이 읽기만) → 둘 다 모르면 비밀번호 길.
//   ② 'email' 이 없고 구글이나 애플이 하나라도 있으면 소셜 전용.
//   ③ 다시 확인할 공급자 = 애플이 있으면 애플, 없으면 구글.
// 이름은 일부러 CheckMobileKit 의 `MobileAccountProviders` 와 겹치지 않게 했다 — 아이폰이 이 공용 타입으로 옮겨 올 때 두 모듈을 같이
// import 하는 시험에서 모호해지지 않게(GroupConsent 를 옮길 때 겪은 일).

package enum AccountProviders {
    /// access token(JWT)의 `app_metadata.providers` — 서명 검증 없이 **읽기만**(`JWTClaims` 와 같은 원칙 — 권한 판정은 서버가 한다).
    /// 정본은 `my_account.providers`, 이것은 그 전의 대비 값. 못 읽으면 nil(모름 = 비밀번호 길).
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

    /// 다시 확인에 쓸 공급자 — 애플이 있으면 애플, 없으면 구글. 구글 · 애플이 하나도 없으면 nil.
    package static func reauthProvider(_ providers: [String]?) -> SocialProvider? {
        let known = (providers ?? []).compactMap(SocialProvider.init(rawValue:))
        return known.contains(.apple) ? .apple : known.first
    }

    /// 판정 한 곳(①②③). `accountProviders` = 이미 들고 있는 `my_account.providers`(목록이 있으면 빈 목록이어도 그것이 정본),
    /// 없으면 `accessToken` 의 대비 값. 소셜 전용이면 다시 확인할 공급자, 아니면(이메일 계정 · 모름) nil = 비밀번호 길.
    package static func socialReauthProvider(accountProviders: [String]?, accessToken: String?) -> SocialProvider? {
        let providers = accountProviders ?? accessToken.flatMap(fromAccessToken)
        guard isSocialOnly(providers) else { return nil }
        return reauthProvider(providers)
    }
}

/// 소셜 전용 계정의 계정 삭제 문구. **아이폰 1.0.20 글자 그대로**(`MeText.deleteAccountSocialHelp` · `deleteAccountSocialCancelled` ·
/// `deleteAccountSocialMismatch` · `MobileSocialText.providerName` · `reauthFailed` — 안드로이드 판 10 과 같은 글).
package enum AccountDeletionSocialText {
    /// 공급자 이름(아이폰 `MobileSocialText.providerName` · 안드로이드 `SocialText.providerName` 과 같은 글자).
    package static func providerName(_ provider: SocialProvider) -> String {
        switch provider {
        case .google: return "구글"
        case .apple: return "애플"
        }
    }

    /// 비밀번호 칸 자리의 본인 확인 줄.
    package static func reauthHelp(_ provider: SocialProvider) -> String {
        let name = providerName(provider)
        return "[영구 삭제]를 누르면 \(name) 로그인 창이 열려요 · 가입한 \(name) 계정으로 다시 로그인하면 지워져요"
    }

    /// 다시 로그인 창을 닫았다(아무것도 지우지 않았다).
    package static let cancelled = "다시 로그인을 마치지 않아 계정을 지우지 않았어요"
    /// 다시 로그인이 다른 사람이었다(그 세션만 닫았다).
    package static let mismatch = "가입한 계정과 다른 계정으로 로그인했어요 · 이 계정을 만든 구글·애플 계정으로 다시 시도해 주세요"

    /// 다시 로그인을 마치지 못함(공급자 거절 · 돌아온 주소에 code 없음 · 교환 실패).
    package static func reauthFailed(_ provider: SocialProvider) -> String {
        "\(providerName(provider)) 로그인을 마치지 못했어요 · 다시 시도해 주세요"
    }
}
