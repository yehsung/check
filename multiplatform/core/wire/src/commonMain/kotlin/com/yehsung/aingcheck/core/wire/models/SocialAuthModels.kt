// 계약: server-contract.md §3-1(GoTrue `token?grant_type=pkce`) · §9 '구글·애플' · §13-6 M(안드로이드 = 브라우저 PKCE) ·
//       공용 층 restructure/mac-int:Sources/CheckCore/Group/SocialAuth.swift(`PKCEGrantRequest`) · 모바일 개발 인계 android-social-login-handoff.md §2
// 〔판 10 WP-16〕 구글·애플 브라우저 로그인의 토큰 교환 본문 · 응답. 비밀번호 로그인 응답([SignInResponse])과 같은 꼴에 메일 칸만 더 읽는다
// (AuthUser 는 판 9 골든이 잰다 — 손대지 않고 따로 둔다).
package com.yehsung.aingcheck.core.wire.models

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

/** `POST /auth/v1/token?grant_type=pkce` 본문 — 키 차례 그대로 `{"auth_code":…,"code_verifier":…}`(CheckCore `PKCEGrantRequest` 와 같은 글자). */
@Serializable
data class PKCEGrantRequest(
    @SerialName("auth_code") val authCode: String,
    @SerialName("code_verifier") val codeVerifier: String,
)

/** 토큰 교환 응답(`{access_token, refresh_token, user:{id, email, …}}`). 모르는 칸은 버린다(SwiftJson ignoreUnknownKeys). */
@Serializable
data class PKCEGrantResponse(
    @SerialName("access_token") val accessToken: String,
    @SerialName("refresh_token") val refreshToken: String? = null,
    @SerialName("user") val user: SocialAuthUser,
)

/** 소셜 로그인 사용자. [email] 은 애플 '메일 가리기'(…@privaterelay.appleid.com)여도 정상 값이고, 없을 수도 있다. */
@Serializable
data class SocialAuthUser(
    @SerialName("id") val id: String,
    @SerialName("email") val email: String? = null,
)
