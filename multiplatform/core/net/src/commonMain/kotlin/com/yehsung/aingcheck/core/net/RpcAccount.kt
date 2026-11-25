// 계약: server-contract.md §3-1 · §3-12 · §13-2 ◇31 · §13-5 (g1, 계약서로 먼저 짬 — Swift 골든이 생기면 대조) · checkcore-group-layer.md §4-1
package com.yehsung.aingcheck.core.net

import com.yehsung.aingcheck.core.wire.SupabaseSession
import com.yehsung.aingcheck.core.wire.SupabaseWorkServiceError
import com.yehsung.aingcheck.core.wire.models.AppNoticeFeed
import com.yehsung.aingcheck.core.wire.models.CompleteProfileRequest
import com.yehsung.aingcheck.core.wire.models.CompleteProfileResponse
import com.yehsung.aingcheck.core.wire.models.ConfirmAgeRequest
import com.yehsung.aingcheck.core.wire.models.DisplayNameCheckResponse
import com.yehsung.aingcheck.core.wire.models.DisplayNameRequest
import com.yehsung.aingcheck.core.wire.models.FocusModeResponse
import com.yehsung.aingcheck.core.wire.models.MyAccount
import com.yehsung.aingcheck.core.wire.models.OnOffRequest
import com.yehsung.aingcheck.core.wire.models.PlatformRequest
import com.yehsung.aingcheck.core.wire.models.RPCStatusResponse
import com.yehsung.aingcheck.core.wire.models.SetRankVisibilityRequest
import com.yehsung.aingcheck.core.wire.models.SetRankVisibilityResponse
import com.yehsung.aingcheck.core.wire.models.SignUpMetadata
import com.yehsung.aingcheck.core.wire.models.SignUpResponse
import com.yehsung.aingcheck.core.wire.models.SignUpWithTermsRequest

// 계정 · 가입 · 별명 · 나이·약관 · 집중 모드(폰) · 순위 스위치 · 공지(얇은 함수 — null = 함수 없는 서버).
// 이 WP 밖: client_release · app_bootstrap(WP-01) · register_device(이미 RpcExtras.kt) · 맥 전용 set_token_collection.

/** 계정 RPC 경로(계약 §3-1 · §3-12). */
object AccountRPCPaths {
    const val signUp = "/auth/v1/signup"
    const val checkDisplayName = "/rest/v1/rpc/check_display_name"
    const val completeProfile = "/rest/v1/rpc/complete_profile"
    const val confirmAge = "/rest/v1/rpc/confirm_age"
    const val myAccount = "/rest/v1/rpc/my_account"
    const val setFocusMode = "/rest/v1/rpc/set_focus_mode"
    const val setRankVisibility = "/rest/v1/rpc/set_rank_visibility"
    const val appNoticeFeed = "/rest/v1/rpc/app_notice_feed"
}

/**
 * 이메일 가입(새 판) — 메타 `{display_name, age_14:true, terms_version}`, **center 를 싣지 않는다**. 켜기 전 이메일 가입용(§13-5 — 켜는 날부터
 * 새 가입은 구글·애플). 결과 규칙은 지금 [signUp] 과 같다: 세션이 없으면 확인 메일(null), `identities: []` 면 이미 있는 계정.
 * checkcore 는 `signUp(email:password:displayName:termsVersion:)` 겹침이지만, Kotlin 에서 같은 이름을 쓰면 지금 `signUp(…, center: String?)`
 * 호출이 글자 인자일 때 이쪽으로 붙는다 — 그래서 이름을 달리했다.
 */
suspend fun SupabaseWorkService.signUpWithTerms(email: String, password: String, displayName: String, termsVersion: String): SupabaseSession? {
    val body = SignUpWithTermsRequest(email, password, SignUpMetadata(displayName = displayName, termsVersion = termsVersion))
    val data = send(AccountRPCPaths.signUp, "POST", emptyList(), encode(SignUpWithTermsRequest.serializer(), body), null, null)
    val r = decode(SignUpResponse.serializer(), data)
    val access = r.accessToken
    if (access == null) {
        val identities = r.user.identities
        if (identities != null && identities.isEmpty()) throw SupabaseWorkServiceError.EmailAlreadyRegistered
        return null
    }
    return SupabaseSession(access, r.refreshToken, r.user.id)
}

/**
 * `check_display_name(p_name)` — 가입 단추 전에 이유 보여 주기(**anon 가능** · 문지기 허용 경로). 이름은 손대지 않고 보낸다(판정은 서버 한 곳).
 * [accessToken] 은 checkcore 서명에 더한 기본값 인자(로그인 뒤 별명 바꾸기에서 쓸 때).
 */
suspend fun SupabaseWorkService.checkDisplayName(name: String, accessToken: String? = null): DisplayNameCheckResponse? =
    groupLayerRPC(
        AccountRPCPaths.checkDisplayName, encode(DisplayNameRequest.serializer(), DisplayNameRequest(name)),
        accessToken, DisplayNameCheckResponse.serializer(),
    )

/** `complete_profile(p_display_name, p_age_confirmed, p_terms_version)` — 소셜 첫 로그인. 세 키 늘 싣는다(기본값 없음). */
suspend fun SupabaseWorkService.completeProfile(
    accessToken: String,
    displayName: String,
    ageConfirmed: Boolean,
    termsVersion: String,
): CompleteProfileResponse? =
    groupLayerRPC(
        AccountRPCPaths.completeProfile,
        encode(CompleteProfileRequest.serializer(), CompleteProfileRequest(displayName, ageConfirmed, termsVersion)),
        accessToken, CompleteProfileResponse.serializer(),
    )

/** `confirm_age(p_terms_version default null)` — 기존 사용자 한 번 확인. [termsVersion] null 이면 `{}`. */
suspend fun SupabaseWorkService.confirmAge(accessToken: String, termsVersion: String? = null): RPCStatusResponse? =
    groupLayerRPC(
        AccountRPCPaths.confirmAge, encode(ConfirmAgeRequest.serializer(), ConfirmAgeRequest(termsVersion)),
        accessToken, RPCStatusResponse.serializer(),
    )

/** `my_account()` — 없음 → 계정 화면은 지금 값으로, 그룹 만들기 입구 숨김. */
suspend fun SupabaseWorkService.fetchMyAccount(accessToken: String): MyAccount? =
    groupLayerRPC(AccountRPCPaths.myAccount, groupLayerEmptyBody(), accessToken, MyAccount.serializer())

/** `set_focus_mode(p_on)` — **폰만**(맥은 PATCH profiles). 없음 → 단추 숨김. */
suspend fun SupabaseWorkService.setFocusMode(accessToken: String, on: Boolean): FocusModeResponse? =
    groupLayerRPC(AccountRPCPaths.setFocusMode, encode(OnOffRequest.serializer(), OnOffRequest(on)), accessToken, FocusModeResponse.serializer())

/**
 * `set_rank_visibility(p_board, p_scope, p_on)` — board ∈ token · minigame · duel, scope ∈ group · global. 없음 → 전체 스위치 숨김
 * (그룹 스위치는 지금 PATCH `updateTokenUsagePublic` · `updateMiniGamePublic` 그대로).
 */
suspend fun SupabaseWorkService.setRankVisibility(accessToken: String, board: String, scope: String, on: Boolean): SetRankVisibilityResponse? =
    groupLayerRPC(
        AccountRPCPaths.setRankVisibility, encode(SetRankVisibilityRequest.serializer(), SetRankVisibilityRequest(board, scope, on)),
        accessToken, SetRankVisibilityResponse.serializer(),
    )

/** `app_notice_feed(p_platform)` — 안드로이드는 `"android"`. 반환 모양 미정(Q32). */
suspend fun SupabaseWorkService.fetchAppNoticeFeed(accessToken: String, platform: String): AppNoticeFeed? =
    groupLayerRPC(AccountRPCPaths.appNoticeFeed, encode(PlatformRequest.serializer(), PlatformRequest(platform)), accessToken, AppNoticeFeed.serializer())
