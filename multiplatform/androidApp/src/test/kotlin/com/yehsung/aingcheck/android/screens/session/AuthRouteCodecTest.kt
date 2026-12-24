// 원본: Sources/CheckMobileKit/Session/MobileAuthRoute.swift @ 3bd04bd (로그인 아래 화면 경로)
package com.yehsung.aingcheck.android.screens.session

import com.yehsung.aingcheck.core.session.AuthRoute
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class AuthRouteCodecTest {
    @Test
    fun routesRoundTrip() {
        for (route in listOf(AuthRoute.EmailSignIn, AuthRoute.SignUp, AuthRoute.SignUpConfirm("me@x.invalid"), AuthRoute.PasswordReset)) {
            assertEquals(route, AuthRouteCodec.decode(AuthRouteCodec.encode(route)))
        }
    }

    /**
     * 〔판 10 WP-04〕 팀 만들기 모드 가입(`SignUp(createTeam=true)` → "signup:create")은 없어졌다(가입은 계정만 — MV-03). 판 9 가 프로세스 복원 칸에
     * 남긴 그 글자는 막다른 길(null = 로그인 화면으로 튕김) 대신 그냥 가입 화면으로 연다. 데모 경로 `signup/create` 도 같다.
     */
    @Test
    fun legacyCreateTeamRouteOpensPlainSignUp() {
        assertEquals(AuthRoute.SignUp, AuthRouteCodec.decode("signup:create"))
        assertEquals("signup", AuthRouteCodec.encode(AuthRoute.SignUp))
        assertEquals(AuthRoute.SignUp, AuthRoute.demo("signup/create"))
        assertEquals(AuthRoute.SignUpConfirm(AuthRoute.demoEmail), AuthRoute.demo("signup/confirm"))
    }

    @Test
    fun resetCarriesTypedEmail() {
        val raw = AuthRouteCodec.resetWith("typed@x.invalid")
        assertEquals(AuthRoute.PasswordReset, AuthRouteCodec.decode(raw))
        assertEquals("typed@x.invalid", AuthRouteCodec.resetEmail(raw))
        assertNull(AuthRouteCodec.resetEmail("signup"))
        assertNull(AuthRouteCodec.decode("tabs"))
    }
}
