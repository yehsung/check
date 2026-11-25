// 계약: WBS WP-13(로그아웃이면 코드를 쥐고 로그인 · 가입을 지나 — 가입 초대 칸에 미리 채움 — 로그인 뒤 들어가기 시트) · A-21 · A-27
// 〔판 10 · WP-13 검토〕 가입 화면이 쥔 초대 링크 코드를 초대 칸에 채우는 판정(SignUpEntry 가 부른다).
package com.yehsung.aingcheck.android.screens.session

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class SignUpInvitePrefillTest {
    private val code = "K7Q2M9XA"

    /** 초대 칸이 보이는 가입 폼: 쥔 코드를 채운다(이미 같은 글자면 다시 채우지 않는다 — 사용자가 고친 칸을 덮지 않게 LaunchedEffect 가 키로만 다시 돈다). */
    @Test
    fun signUpFormGetsTheHeldCode() {
        assertEquals(code, SignUpInvitePrefill.code(confirmEmail = null, inviteCode = code, fieldCode = ""))
        assertEquals("NEWCODE1", SignUpInvitePrefill.code(confirmEmail = null, inviteCode = "NEWCODE1", fieldCode = code))
        assertNull(SignUpInvitePrefill.code(confirmEmail = null, inviteCode = code, fieldCode = code))
        assertNull(SignUpInvitePrefill.code(confirmEmail = null, inviteCode = null, fieldCode = ""))
        assertNull(SignUpInvitePrefill.code(confirmEmail = null, inviteCode = "", fieldCode = ""))
    }

    /**
     * 없으면: 로그인의 '이메일 확인 필요' 출구(코드 화면으로 바로 온 가입 — 초대 칸을 그리지 않는다)에 코드를 채워, 코드 확인 뒤 가입 마무리가
     * 보이지 않는 칸으로 미리보기 · 근무 공개 안내(A-27) 없이 그룹에 들어가고, 쥐고 있던 링크까지 지운다(로그인 뒤 들어가기 시트가 안 뜬다).
     */
    @Test
    fun confirmOnlyEntryNeverGetsTheCode() {
        assertNull(SignUpInvitePrefill.code(confirmEmail = "me@example.invalid", inviteCode = code, fieldCode = ""))
        assertNull(SignUpInvitePrefill.code(confirmEmail = "", inviteCode = code, fieldCode = ""))
    }
}
