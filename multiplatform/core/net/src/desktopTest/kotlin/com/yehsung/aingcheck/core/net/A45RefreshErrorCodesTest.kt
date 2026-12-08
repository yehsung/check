// 〔판 14 · A45 앱 몫 6〕 다른 기기에서 이 기기를 빼면 서버가 세션 줄을 지운다 — GoTrue 가 새로 고침 · 사용자 조회에 오류 코드로 답한다.
// 글자에 'refresh token' 이 없어도 '세션 만료'(→ 갱신 실패면 로그아웃)로 접어야 한다. 기존 분류 골든(classify.json)은 그대로다.
package com.yehsung.aingcheck.core.net

import com.yehsung.aingcheck.core.wire.SupabaseWorkServiceError
import kotlin.test.Test
import kotlin.test.assertEquals

class A45RefreshErrorCodesTest {
    private fun classify(status: Int, body: String) = ServiceErrorClassifier.classify(status, body.encodeToByteArray())

    @Test
    fun sessionGoneCodesAreSessionExpired() {
        assertEquals(
            SupabaseWorkServiceError.SessionExpired,
            classify(403, """{"code":403,"error_code":"session_not_found","msg":"Session from session_id claim in JWT does not exist"}"""),
        )
        assertEquals(
            SupabaseWorkServiceError.SessionExpired,
            classify(400, """{"code":400,"error_code":"session_expired","msg":"Session expired"}"""),
        )
        assertEquals(
            SupabaseWorkServiceError.SessionExpired,
            classify(400, """{"code":400,"error_code":"refresh_token_not_found","msg":"Invalid Refresh Token: Refresh Token Not Found"}"""),
        )
        // 같은 400 이라도 다른 코드는 그대로(비밀번호 · 이미 있음 갈래를 삼키지 않는다).
        assertEquals(SupabaseWorkServiceError.WeakPassword, classify(422, """{"code":422,"error_code":"weak_password","msg":"Password should be at least 6 characters"}"""))
    }

    /** 처분이 '치명'(로그아웃)이다 — 갱신 경로에서 이 코드가 오면 앱이 로그아웃한다. */
    @Test
    fun dispositionIsFatal() {
        assertEquals(AuthErrorDisposition.fatal, AuthErrorRules.classify(classify(403, """{"error_code":"session_not_found","msg":"x"}""")))
    }
}
