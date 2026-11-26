import Foundation

// 계정 · 가입 · 순위 스위치 · 신고 · 공지 — 공용 서비스(계약 판 1 §3-1 · §3-10~§3-12 · §13-6 · §13-7, 설계 정본 §4-1).
// 맥·아이폰·안드로이드가 같은 함수를 부른다(`setFocusMode` 는 폰만 — 맥은 지금처럼 profiles PATCH).
//
// 규칙(GroupService 머리말과 같다):
//  · 얇은 함수는 `T?` — nil = 이 서버에 그 함수가 없음(옛 서버 · 묶음 전, `ServerCapability.isMissingFunction`).
//    그때 화면이 할 일은 함수마다 아래 주석('없으면')에 적었다. 그 밖 오류(401 · 5xx · 426 · 네트워크)는 그대로 던진다.
//  · 아래 함수는 모두 **legacy 에서도 ok** 다(§13-6 A) — 모드로 가를 필요가 없다.
//  · 새 키는 값이 있을 때만 싣는다(§13-6 F). nil 인자는 키가 빠진다 = 서버 기본값.

extension SupabaseWorkService {
    // MARK: - 가입 (GoTrue)

    /// 판 1 이메일 가입. 메타 `{display_name, age_14:true, terms_version}` — **center 는 싣지 않는다**(계약 §3-1 · G06 부터 서버가 버림).
    /// 옛 서버도 같은 본문을 받는다(모르는 메타를 읽지 않을 뿐 가입은 된다). 지금 `signUp(…center:)` 는 남긴다 — 새 판 화면만 이것을 부른다.
    /// 응답 처리(세션 없음 = 확인 메일 · `identities: []` = 이미 있는 계정)는 지금 가입과 같다(`signUpSession(from:)`).
    package func signUp(email: String, password: String, displayName: String, termsVersion: String) async throws -> SupabaseSession? {
        let body = SignUpWithTermsRequest(
            email: email,
            password: password,
            data: SignUpMetadata(displayName: displayName, termsVersion: termsVersion)
        )
        let data = try await send(path: "/auth/v1/signup", method: "POST", body: body, accessToken: nil, prefer: nil)
        return try signUpSession(from: data)
    }

    // MARK: - 별명 · 나이 · 약관

    /// `check_display_name(p_name)` anon(문지기 허용 경로). status: ok·taken·forbidden_word·impersonation·invalid.
    /// 없으면 nil → 미리 거르지 않고 가입 결과로 본다.
    package func checkDisplayName(_ name: String) async throws -> DisplayNameCheckResponse? {
        try await checkDisplayName(name, accessToken: nil)
    }

    /// 같은 판정을 로그인한 사람으로(소셜 첫 로그인 별명 정하기) — 서버가 **내 지금 별명**을 taken 으로 치지 않고, 모드도 내 쪽으로 본다.
    /// `accessToken` 이 nil 이면 위와 같은 anon 요청이다.
    package func checkDisplayName(_ name: String, accessToken: String?) async throws -> DisplayNameCheckResponse? {
        try await optionalRPC("check_display_name", body: DisplayNameRequest(pName: name), accessToken: accessToken)
    }

    /// `complete_profile(p_display_name, p_age_confirmed, p_terms_version)` — 소셜 첫 로그인의 별명·나이·약관 한 단계.
    /// status: ok·taken·forbidden_word·impersonation·invalid·age_required·terms_required. 없으면 nil(소셜이 없는 서버 = 부를 일 없음).
    package func completeProfile(accessToken: String, displayName: String, ageConfirmed: Bool,
                                 termsVersion: String) async throws -> CompleteProfileResponse? {
        try await optionalRPC(
            "complete_profile",
            body: CompleteProfileRequest(pDisplayName: displayName, pAgeConfirmed: ageConfirmed, pTermsVersion: termsVersion),
            accessToken: accessToken
        )
    }

    /// `confirm_age(p_terms_version default null)` — 기존 사용자 한 번 확인(만 14세 + 새 약관 판).
    /// 띄우는 때: `app_bootstrap.release.terms_version` ≠ `me.terms_version`(계약 §13-7). `termsVersion` 이 nil 이면 키를 빼고 `{}` 를 싣는다.
    /// 없으면 nil → 확인 화면을 띄우지 않는다.
    package func confirmAge(accessToken: String, termsVersion: String?) async throws -> RPCStatusResponse? {
        try await optionalRPC("confirm_age", body: ConfirmAgeRequest(pTermsVersion: termsVersion), accessToken: accessToken)
    }

    /// `my_account()` — 계정 화면 · 삭제 안내 · 그룹 만들기 입구 · 순위 스위치 지금 값(`rank`).
    /// 없으면 nil → 계정 화면은 지금 값으로, 그룹 만들기 입구는 숨긴다.
    package func fetchMyAccount(accessToken: String) async throws -> MyAccount? {
        try await optionalRPC("my_account", body: EmptyRPCBody(), accessToken: accessToken)
    }

    // MARK: - 집중 모드 · 순위 스위치

    /// `set_focus_mode(p_on)` — **폰만**(맥은 지금 profiles PATCH `updateFocusMode` 그대로). status: ok·denied.
    /// 없으면 nil → 폰은 단추를 숨긴다(지금 길이 없음).
    package func setFocusMode(accessToken: String, on: Bool) async throws -> FocusModeResponse? {
        try await optionalRPC("set_focus_mode", body: OnOffRequest(pOn: on), accessToken: accessToken)
    }

    /// `set_rank_visibility(p_board, p_scope, p_on)` → `{status, rank}`(계약 §13-7). board ∈ token·minigame·duel, scope ∈ group·global.
    /// 그룹 스위치는 지금 PATCH(`updateTokenUsagePublic` · `updateMiniGamePublic`)와 같은 칸이다.
    /// 없으면 nil → 전체 스위치 행을 숨기고 그룹 스위치는 지금 PATCH 로.
    package func setRankVisibility(accessToken: String, board: RankBoardKind, scope: RankScope,
                                   on: Bool) async throws -> SetRankVisibilityResponse? {
        try await optionalRPC(
            "set_rank_visibility",
            body: SetRankVisibilityRequest(pBoard: board, pScope: scope, pOn: on),
            accessToken: accessToken
        )
    }

    // MARK: - 신고 · 공지

    /// `report_target(p_kind, p_reason, p_target_user, p_ref, p_team_id, p_detail)` → `{status, report_id}`(계약 §13-6 J).
    /// kind ∈ team_chat·team_name·profile·duel_match·duel_room. nil 인자는 키를 뺀다.
    /// 없으면 nil → 그 신고 단추를 숨긴다(1:1 메시지 신고는 지금 `report_content` 그대로).
    package func reportTarget(accessToken: String, kind: ReportTargetKind, reason: String, targetUserID: String? = nil,
                              ref: String? = nil, teamID: String? = nil, detail: String? = nil) async throws -> ReportTargetResponse? {
        try await optionalRPC(
            "report_target",
            body: ReportTargetRequest(pKind: kind, pReason: reason, pTargetUser: targetUserID, pRef: ref, pTeamId: teamID, pDetail: detail),
            accessToken: accessToken
        )
    }

    /// `app_notice_feed(p_platform)` → `{status, items}`(계약 §13-7). 인자는 `macos`·`ios`·`android` — **플랫폼을 직접 넘긴다**
    /// (폰 시험은 맥에서 돌아 `ClientPlatform.current` 가 macos 다). 없으면 nil → 맥은 지금 `app_current_notice`.
    package func fetchAppNoticeFeed(accessToken: String, platform: ClientPlatform) async throws -> AppNoticeFeed? {
        try await optionalRPC("app_notice_feed", body: PlatformRequest(pPlatform: platform.rawValue), accessToken: accessToken)
    }
}
