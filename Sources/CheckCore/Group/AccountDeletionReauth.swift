import Foundation

// 계정 삭제 '다시 확인'(구글 · 애플로만 든 계정) — 세 기기 같은 규칙(서버 안정화 2호 권고 `server-drafts/notes/social-reauth-delete-limits.md`).
//   ① 대표 #d_HTFKRoLs8AMI "지울 때는 매번 새로 로그인하게 하기"(11-26): **삭제 확인 때만** 저장된 로그인(쿠키)을 쓰지 않는 창.
//      평소 로그인은 지금 그대로(저장된 로그인을 쓴다). 구글은 계정 고르기 화면을 늘 띄운다(`prompt=select_account`).
//   ② 계약 §13-7 2026-11-26 G11 줄: 다시 확인 세션이 지울 계정과 **다른 사람**이면 그 새 세션의 토큰으로 `discard_reauth_account()` →
//      답과 상관없이(discarded · kept · 404 · 망 실패) 그 세션만 `logout?scope=local` → 지금처럼 '다른 계정' 안내 후 멈춤.
//      서버가 '15분 안에 생긴 · 손대지 않은 소셜 계정'일 때만 지운다(진짜 계정을 앱 실수로 지우지 않게 서버가 한 번 더 본다).
//      앱이 못 부르고 끝난 것은 서버가 7일 뒤 지운다(대표 #d_AA6lS3Yjfs7e — 앱 몫 없음).
//   ③ 다시 확인은 언제든 그만둘 수 있다(그만둠 = 지우지 않음): [뒤로] · [로그아웃] 이 떠 있는 창을 닫고, 오래 떠 있으면 시간 제한으로 닫는다.
//      창이 닫힌 뒤 코드를 바꾸는 동안에도 그만둘 수 있다 — 늦게 온 세션은 버리고 닫는다(`closeLocked` · 11-27 아이폰 · 안드로이드와 맞춤).
// 맥이 먼저 쓰고, 아이폰 · 안드로이드는 이 판정 · 순서 · 값을 따른다(안드로이드는 같은 값을 Kotlin 으로).

package enum AccountDeletionReauth {
    /// ① 다시 확인 창은 저장된 로그인을 쓰지 않는다(맥 · 아이폰 `ASWebAuthenticationSession.prefersEphemeralWebBrowserSession`,
    /// 안드로이드 Ephemeral Custom Tabs). 평소 로그인 창은 false 그대로다.
    package static let prefersEphemeralBrowser = true

    /// ③ '다시 확인 중'이 이만큼 이어지면 창을 닫고 '취소'로 끝낸다(5분 — 구글 · 애플 비밀번호 · 2단계를 넣기에 넉넉한 시간).
    package static let timeoutSeconds: TimeInterval = 300

    /// ① 다시 확인 로그인 주소에 덧붙일 칸. 구글은 `prompt=select_account`(GoTrue `/authorize` 가 구글로 넘긴다 — 계정 고르기 화면이
    /// 늘 떠서 다른 ID 로 잘못 넘어가는 일도 준다). 애플 웹 로그인엔 그런 칸이 없다.
    package static func authorizeQueryItems(_ provider: SocialProvider) -> [URLQueryItem] {
        switch provider {
        case .google: return [URLQueryItem(name: "prompt", value: "select_account")]
        case .apple: return []
        }
    }

    /// ① 다시 확인 주소 = 로그인 주소(`socialAuthorizeURL` 그대로) + `authorizeQueryItems`. 같은 이름 칸이 이미 있으면 **바꿔 끼운다**
    /// (아이폰 `MobileSocialSignInStore.reauthAuthorizeURL` · 안드로이드 `SocialReauthURL.withSelectAccount` 와 같은 규칙 — 11-27 맞춤).
    /// 애플은 덧붙일 칸이 없어 주소 그대로. 평소 로그인 주소는 이 함수를 지나지 않는다.
    package static func authorizeURL(_ loginURL: URL, provider: SocialProvider) -> URL {
        let extra = authorizeQueryItems(provider)
        guard !extra.isEmpty, var components = URLComponents(url: loginURL, resolvingAgainstBaseURL: false) else { return loginURL }
        let names = Set(extra.map(\.name))
        components.queryItems = (components.queryItems ?? []).filter { !names.contains($0.name) } + extra
        return components.url ?? loginURL
    }

    /// ② 다시 확인 세션으로 `discard_reauth_account()` 를 부를까 — 지울 계정과 **다른 사람**일 때만(같은 사람이면 그 세션은 닫기만 한다 —
    /// 지울 계정 자신을 이 길로 지우지 않는다).
    package static func shouldDiscard(reauthUserID: String, accountUserID: String) -> Bool {
        reauthUserID != accountUserID
    }

    /// ③ 삭제 화면의 [뒤로] · ✕ · 덮개 [로그아웃] 이 잠기는가 — **지우는 중이면서 다시 확인 중이 아닐 때만**(사진 · 서버 삭제가 도는 몇 초).
    /// '다시 확인 중' = 로그인 창이 떠 있는 동안 + 창이 닫힌 뒤 서버와 코드를 바꾸는 동안(안드로이드 70801eef · 아이폰 514b5fc2 와 같은 규칙).
    /// 그 사이 그만두면 늦게 온 세션은 쓰지 않고 `closeDeletionReauth` 로 닫는다.
    package static func closeLocked(isDeleting: Bool, reauthenticating: Bool) -> Bool {
        isDeleting && !reauthenticating
    }
}

/// 계정 삭제 문구 가운데 비밀번호 길의 것(소셜 길은 `AccountDeletionSocialText`). 세 기기 같은 글자 — 아이폰 `MeText.deleteAccountMismatch` ·
/// 안드로이드 `MeText.deleteAccountMismatch`(판 10 a2236909) 가 이 글자다.
package enum AccountDeletionCommonText {
    /// 비밀번호로 다시 로그인한 계정이 지금 계정과 다르다(그 세션만 닫았다 — 메일 로그인은 새 계정을 만들지 않아 정리 요청은 없다).
    package static let accountMismatch = "지금 로그인한 계정과 다른 계정이에요 — 로그아웃한 뒤 다시 시도해 주세요"
}

/// `discard_reauth_account()` 답(계약 §13-7 G11): `{status:'discarded'}` · `{status:'kept', reason}` · `{status:'unauthorized'}`.
/// 앱은 어느 답이든 넘어간다(그 세션 로그아웃 · 안내는 같다) — 읽는 것은 기록 · 시험용. 모르는 값은 글자 그대로 둔다.
package struct DiscardReauthAccountResponse: Decodable, Equatable, Sendable {
    /// discarded · kept · unauthorized.
    package var status: String?
    /// kept 의 까닭: not_fresh · not_social · profile_done · activity · no_user.
    package var reason: String?

    package init(status: String? = nil, reason: String? = nil) {
        self.status = status
        self.reason = reason
    }

    package init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        status = (try? c.decodeIfPresent(String.self, forKey: .status)) ?? nil
        reason = (try? c.decodeIfPresent(String.self, forKey: .reason)) ?? nil
    }

    private enum CodingKeys: String, CodingKey {
        case status
        case reason
    }

    package var isDiscarded: Bool { status == "discarded" }
}

extension SupabaseWorkService {
    /// `discard_reauth_account()`(authenticated, 인자 없음) — **다시 확인으로 방금 받은 세션의 토큰으로** 부른다. 없음(G11 전 · PGRST202) → nil.
    package func discardReauthAccount(accessToken: String) async throws -> DiscardReauthAccountResponse? {
        try await optionalRPC("discard_reauth_account", body: EmptyRPCBody(), accessToken: accessToken)
    }

    /// ② 지우지 않고 끝나는 다시 확인 세션을 닫는 한 벌(세 기기 같은 순서). 지울 계정과 다른 사람이면 먼저 `discard_reauth_account()`,
    /// 그다음 답과 상관없이 그 세션만 `logout?scope=local`(지금 기기의 원래 세션 · 다른 기기 세션은 그대로). 던지지 않는다.
    /// 돌려주는 값은 discard 답(부르지 않았거나 · 함수 없음 · 실패면 nil) — 앱은 이 값으로 길을 바꾸지 않는다.
    /// 쓰는 자리 셋(세 기기 같음): 다른 사람으로 들어옴 · 그 사이 로그아웃 · 계정 바뀜 · **그만둔 뒤에 늦게 온 세션**(코드 교환 중 ③).
    @discardableResult
    package func closeDeletionReauth(_ reauth: SupabaseSession, accountUserID: String) async -> DiscardReauthAccountResponse? {
        var answer: DiscardReauthAccountResponse?
        if AccountDeletionReauth.shouldDiscard(reauthUserID: reauth.userID, accountUserID: accountUserID) {
            answer = (try? await discardReauthAccount(accessToken: reauth.accessToken)) ?? nil
        }
        await signOut(accessToken: reauth.accessToken)
        return answer
    }
}
