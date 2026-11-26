// 계약: server-contract.md §3-1(GoTrue `/authorize` · `token?grant_type=pkce` · Edge account-delete-apple) · §13-6 M · RFC 7636 부록 B ·
//       공용 층 restructure/mac-int:Sources/CheckCore/Group/SocialAuth.swift · 인계 android-social-login-handoff.md §2 (Kotlin 전용 — Swift 골든 없음)
// 〔판 10 WP-16〕 구글·애플 로그인 망 쪽: 로그인 주소 글자 그대로 · PKCE 시험 벡터 · 토큰 교환 요청 모양 · 애플 연결 끊기 응답 표(막는 값 없음) · JWT 로그인 수단 읽기.
package com.yehsung.aingcheck.core.net

import com.yehsung.aingcheck.core.wire.SupabaseSession
import com.yehsung.aingcheck.core.wire.SupabaseWorkServiceError
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.WireTextRules
import com.yehsung.aingcheck.testkit.mock.MockRouter
import com.yehsung.aingcheck.testkit.mock.StubResponse
import io.ktor.client.HttpClient
import io.ktor.http.HttpMethod
import kotlinx.coroutines.runBlocking
import kotlin.io.encoding.Base64
import kotlin.io.encoding.ExperimentalEncodingApi
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

class SocialAuthRequestTest {
    private object UnusedTextRules : WireTextRules {
        override fun sanitized(raw: String): String = error("unused")
        override fun hasVisibleContent(text: String): Boolean = error("unused")
        override fun statusMessageSanitized(raw: String): String = error("unused")
    }

    private fun service(router: MockRouter, projectURL: String = "https://golden.invalid"): SupabaseWorkService {
        val client = HttpClient(router.engine) { SupabaseWorkService.clientConfig(this) }
        return SupabaseWorkService(projectURL, ANON, client, { SwiftDate(1_796_083_200.0) }, UnusedTextRules, "android/10") { "ABCDEF12-0000-4000-8000-000000000000" }
    }

    // 없으면: 질의 차례 · s256 대소문자 · 복귀 주소 싸기가 CheckCore 와 달라도 초록이다(허용 목록 대조는 GoTrue 가 글자로 한다).
    @Test
    fun authorizeURLIsTheHandoffStringExactly() {
        val s = service(MockRouter(), "https://golden.invalid")
        assertEquals(
            "https://golden.invalid/auth/v1/authorize?provider=google&redirect_to=aingcheck%3A%2F%2Fauth%2Fcallback" +
                "&code_challenge=E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM&code_challenge_method=s256",
            s.socialAuthorizeURL(SocialProvider.GOOGLE, SocialAuthPaths.androidRedirect, RFC_CHALLENGE),
        )
        assertEquals(
            "https://golden.invalid/auth/v1/authorize?provider=apple&redirect_to=aingcheck%3A%2F%2Fauth%2Fcallback" +
                "&code_challenge=E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM&code_challenge_method=s256",
            s.socialAuthorizeURL(SocialProvider.APPLE, SocialAuthPaths.androidRedirect, RFC_CHALLENGE),
        )
    }

    // RFC 7636 부록 B: 이 32바이트 → verifier → challenge. 없으면: SHA-256 · base64url(패딩 · +/ 바꾸기) 하나만 틀려도 서버가 교환을 거절한다.
    @Test
    fun pkceMatchesRfc7636AppendixB() {
        val bytes = intArrayOf(
            116, 24, 223, 180, 151, 153, 224, 37, 79, 250, 96, 125, 216, 173, 187, 186,
            22, 212, 37, 77, 105, 214, 191, 240, 91, 88, 5, 88, 83, 132, 141, 121,
        ).map { it.toByte() }.toByteArray()
        val verifier = PKCE.verifier(bytes)
        assertEquals("dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk", verifier)
        assertEquals(43, verifier.length)
        assertEquals(RFC_CHALLENGE, PKCE.challenge(verifier))
        // 32바이트가 아니면 받지 않는다(약한 verifier 를 조용히 만들지 않는다).
        assertFailsWith<IllegalArgumentException> { PKCE.verifier(ByteArray(16)) }
        // 64바이트 경계를 넘는 입력도 플랫폼 계산과 같다(패딩 블록 둘).
        val long = "a".repeat(120)
        val jdk = java.security.MessageDigest.getInstance("SHA-256").digest(long.encodeToByteArray())
        assertEquals(PKCE.base64URL(jdk), PKCE.challenge(long))
    }

    // 없으면: 본문 키 이름 · 차례가 바뀌거나, anon 대신 옛 토큰이 실리거나, 판 머리글이 GoTrue 로 새도 초록이다.
    @Test
    fun exchangePostsAuthCodeAndVerifierWithAnonKey(): Unit = runBlocking {
        val router = MockRouter().on(
            HttpMethod.Post, SocialAuthPaths.token,
            StubResponse.Json("""{"access_token":"acc","refresh_token":"ref","token_type":"bearer","user":{"id":"u-1","email":"x@privaterelay.appleid.com","app_metadata":{}}}"""),
        )
        val grant = service(router).exchangePKCE("code-1", "verifier-1")
        assertEquals(SupabaseSession("acc", "ref", "u-1"), grant.session)
        assertEquals("x@privaterelay.appleid.com", grant.email)
        val r = router.requests.single()
        assertEquals("POST /auth/v1/token", r.key)
        assertEquals(listOf("grant_type" to "pkce"), r.query)
        assertEquals("""{"auth_code":"code-1","code_verifier":"verifier-1"}""", r.bodyText)
        assertEquals(listOf(ANON), r.headers["apikey"])
        assertEquals(listOf("Bearer $ANON"), r.headers["Authorization"])
        assertNull(r.headers.keys.firstOrNull { it.equals(SupabaseWorkService.clientHeaderName, ignoreCase = true) }, "GoTrue 에 판 머리글")
        router.assertAllRouted()
    }

    // 메일 없는 응답(애플이 메일을 안 준 계정)도 세션이 된다. 4xx 는 치명으로 던진다(비밀번호 로그인과 같은 분류).
    @Test
    fun exchangeWithoutEmailAndRejection(): Unit = runBlocking {
        val ok = MockRouter().on(HttpMethod.Post, SocialAuthPaths.token, StubResponse.Json("""{"access_token":"a","refresh_token":null,"user":{"id":"u"}}"""))
        val grant = service(ok).exchangePKCE("c", "v")
        assertNull(grant.email)
        assertEquals("u", grant.session.userID)
        val bad = MockRouter().on(
            HttpMethod.Post, SocialAuthPaths.token,
            StubResponse.Json("""{"code":400,"error_code":"bad_code_verifier","msg":"code challenge does not match previously saved code verifier"}""", 400),
        )
        val error = assertFailsWith<SupabaseWorkServiceError> { service(bad).exchangePKCE("c", "v") }
        assertEquals(AuthErrorDisposition.fatal, AuthErrorRules.classify(error))
    }

    // 서버 초안(edge/account-delete-apple README) 응답 표를 결과로 접는다 — HTTP 상태로 던지지 않는다(삭제를 막는 값이 없다).
    // 없으면: 함수가 올라간 날부터 `{}`(애플 코드 없음)에 400 invalid 가 와 애플 계정은 안드로이드에서 영영 못 지운다 · 함수가 탈퇴까지 마쳤는데
    // delete_my_account 를 또 불러 실패로 보인다 · 다른 토큰으로 나간다.
    @Test
    fun appleRevokeFoldsEveryStatusIntoAResult(): Unit = runBlocking {
        val router = MockRouter().on(
            HttpMethod.Post, SocialAuthPaths.accountDeleteApple,
            StubResponse.Json("""{"status":"ok","apple_revoked":true,"deleted":true}"""),
            StubResponse.Json("""{"status":"ok"}"""),
            StubResponse.Json("""{"status":"ok","deleted":"true"}"""),
            StubResponse.Json("""{"code":"NOT_FOUND","message":"Requested function was not found"}""", 404),
            StubResponse.Json("""{"status":"invalid"}""", 400),
            StubResponse.Json("""{"status":"not_apple"}""", 409),
            StubResponse.Json("""{"status":"unauthorized"}""", 401),
            StubResponse.Json("""{"status":"delete_failed","apple_revoked":true}""", 500),
            StubResponse.Json("""{"message":"upstream"}""", 503),
        )
        val s = service(router)
        val results = (1..9).map { s.revokeAppleBeforeDeletion("fresh") }
        assertEquals(
            listOf(
                AppleRevokeResult.DELETED,
                AppleRevokeResult.REVOKED,
                AppleRevokeResult.REVOKED, // 글자 "true" 는 bool 이 아니다 — 지웠다고 믿지 않고 delete_my_account 로 마저 지운다
                AppleRevokeResult.NOT_DEPLOYED,
                AppleRevokeResult.NOT_REVOKED,
                AppleRevokeResult.NOT_REVOKED,
                AppleRevokeResult.NOT_REVOKED,
                AppleRevokeResult.NOT_REVOKED,
                AppleRevokeResult.NOT_REVOKED,
            ),
            results,
        )
        assertEquals(9, router.requests.size)
        for (r in router.requests) {
            assertEquals("{}", r.bodyText, "애플 코드 · 토큰을 지어 싣지 않는다")
            assertEquals(listOf("Bearer fresh"), r.headers["Authorization"])
            assertEquals(listOf(ANON), r.headers["apikey"])
        }
    }

    // 〔대표 #d_HTFKRoLs8AMI · 아이폰 reauthAuthorizeURL〕 다시 확인 구글 주소에만 prompt=select_account(끝에 하나 · 이미 있으면 바꿔 끼움). 애플 · 평소 로그인은 그대로.
    // 없으면: 다시 확인이 계정 고르기 없이 저장된 구글 계정으로 곧장 넘어가거나 · 평소 로그인까지 매번 계정 고르기가 뜨거나 · prompt 가 두 번 실린다.
    @Test
    fun reauthURLAddsSelectAccountForGoogleOnly() {
        val s = service(MockRouter(), "https://golden.invalid")
        val google = s.socialAuthorizeURL(SocialProvider.GOOGLE, SocialAuthPaths.androidRedirect, RFC_CHALLENGE)
        val apple = s.socialAuthorizeURL(SocialProvider.APPLE, SocialAuthPaths.androidRedirect, RFC_CHALLENGE)
        assertFalse(google.contains("prompt="), "평소 로그인 주소에 prompt 가 붙었다")
        assertEquals("$google&prompt=select_account", SocialReauthURL.forProvider(SocialProvider.GOOGLE, google))
        assertEquals(apple, SocialReauthURL.forProvider(SocialProvider.APPLE, apple), "애플 다시 확인 주소는 바꾸지 않는다")
        val twice = SocialReauthURL.withSelectAccount(SocialReauthURL.withSelectAccount(google))
        assertEquals(1, Regex("[?&]prompt=").findAll(twice).count())
        assertEquals("https://x.invalid/a?b=1&c=2&prompt=select_account", SocialReauthURL.withSelectAccount("https://x.invalid/a?prompt=consent&b=1&c=2"))
        assertEquals("https://x.invalid/a?prompt=select_account#f", SocialReauthURL.withSelectAccount("https://x.invalid/a#f"))
        assertEquals("https://x.invalid/a?promptly=1&prompt=select_account", SocialReauthURL.withSelectAccount("https://x.invalid/a?promptly=1"), "이름이 prompt 로 시작하는 다른 칸은 그대로")
    }

    // 〔서버 G11 · 계약 §13-7 11-26 줄〕 discard_reauth_account: 다시 확인 세션 토큰 · 본문 {} · 판 머리글(/rest/v1 — 켜는 날 문지기) · 답 셋.
    // 없으면: 지금 계정 토큰으로 나가 내 계정이 대상이 되거나 · 문지기가 머리글 없는 요청을 막거나 · 모르는 답을 '지웠다'로 읽는다.
    @Test
    fun discardReauthAccountPostsEmptyBodyWithTheFreshToken(): Unit = runBlocking {
        val router = MockRouter().on(
            HttpMethod.Post, SocialAuthPaths.discardReauthAccount,
            StubResponse.Json("""{"status":"discarded"}"""),
            StubResponse.Json("""{"status":"kept","reason":"not_fresh"}"""),
            StubResponse.Json("""{"status":"unauthorized"}"""),
            StubResponse.Json("""[]"""),
            StubResponse.Json("""{"code":"PGRST202","message":"Could not find the function"}""", 404),
            StubResponse.TransportFailure(),
        )
        val s = service(router)
        assertEquals(
            listOf(ReauthDiscardResult.DISCARDED, ReauthDiscardResult.KEPT, ReauthDiscardResult.FAILED, ReauthDiscardResult.FAILED),
            (1..4).map { s.discardReauthAccount("fresh") },
        )
        assertFailsWith<SupabaseWorkServiceError> { s.discardReauthAccount("fresh") }
        assertFailsWith<Exception> { s.discardReauthAccount("fresh") }
        assertEquals(6, router.requests.size)
        for (r in router.requests) {
            assertEquals("POST /rest/v1/rpc/discard_reauth_account", r.key)
            assertEquals("{}", r.bodyText)
            assertEquals(listOf("Bearer fresh"), r.headers["Authorization"])
            assertEquals(listOf(ANON), r.headers["apikey"])
            assertEquals(listOf("android/10"), r.headers.entries.firstOrNull { it.key.equals(SupabaseWorkService.clientHeaderName, ignoreCase = true) }?.value)
        }
        assertEquals(ReauthDiscardResult.KEPT, ReauthDiscardBody.result("""{"status":"kept","reason":"activity"}""".encodeToByteArray()))
        assertEquals(ReauthDiscardResult.FAILED, ReauthDiscardBody.result("""{"status":true}""".encodeToByteArray()), "글자가 아닌 status 는 모르는 답")
        assertEquals(ReauthDiscardResult.FAILED, ReauthDiscardBody.result("not json".encodeToByteArray()))
    }

    @OptIn(ExperimentalEncodingApi::class)
    private fun jwt(payload: String): String =
        "hdr." + Base64.Default.encode(payload.encodeToByteArray()).replace('+', '-').replace('/', '_').replace("=", "") + ".sig"

    // my_account 가 없는 서버의 대비 값: JWT app_metadata.providers. 소셜만인지 · 재로그인 공급자(애플 먼저).
    @Test
    fun providersFromTokenAndSocialOnlyRule() {
        assertEquals(listOf("google"), SocialAccountProviders.fromAccessToken(jwt("""{"sub":"u","app_metadata":{"provider":"google","providers":["google"]}}""")))
        assertNull(SocialAccountProviders.fromAccessToken(jwt("""{"sub":"u"}""")))
        assertNull(SocialAccountProviders.fromAccessToken("not-a-jwt"))
        assertTrue(SocialAccountProviders.isSocialOnly(listOf("google")))
        assertTrue(SocialAccountProviders.isSocialOnly(listOf("apple", "google")))
        assertFalse(SocialAccountProviders.isSocialOnly(listOf("email", "google")), "메일 계정에 이어진 소셜은 비밀번호로 확인한다")
        assertFalse(SocialAccountProviders.isSocialOnly(listOf("email")))
        assertFalse(SocialAccountProviders.isSocialOnly(null), "모르면 지금처럼 비밀번호")
        assertFalse(SocialAccountProviders.isSocialOnly(listOf("kakao")), "모르는 공급자만이면 재로그인할 길이 없다 — 비밀번호 길")
        assertEquals(SocialProvider.APPLE, SocialAccountProviders.reauthProvider(listOf("google", "apple")))
        assertEquals(SocialProvider.GOOGLE, SocialAccountProviders.reauthProvider(listOf("google")))
        assertNull(SocialAccountProviders.reauthProvider(listOf("email")))
    }

    private companion object {
        const val ANON = "anon-key"
        const val RFC_CHALLENGE = "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM"
    }
}
