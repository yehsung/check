// 계약: server-contract.md §1-8(age_confirmed_at · terms_version) · §3-1 confirm_age · §13-7(2026-11-26 약관 판 글자) · WBS WP-04 · A-22
// 〔판 10 WP-04〕 기존 사용자 한 번 확인(만 14세 + 새 약관 판) 화면 문구. 체크 두 칸의 글자는 가입 화면과 **같은 문장**(SignUpText)을 쓴다.
package com.yehsung.aingcheck.core.session.onboarding

import com.yehsung.aingcheck.core.session.signup.SignUpText

object AgeTermsText {
    const val title: String = "한 번만 확인해 주세요"
    const val body: String = "아잉체크는 만 14세 이상만 쓸 수 있어요 · 바뀐 이용약관과 개인정보 처리방침을 읽고 동의해 주세요"

    /** 확인할 약관 판 한 줄(서버 `release.terms_version` — 없으면 상수 판). */
    fun versionLine(version: String): String = "약관 판 $version"

    const val ageCheck: String = SignUpText.ageCheck
    const val termsCheck: String = SignUpText.termsCheck
    const val termsLink: String = SignUpText.termsLink
    const val privacyLink: String = SignUpText.privacyLink
    const val termsURL: String = SignUpText.termsURL
    const val privacyURL: String = SignUpText.privacyURL

    const val confirm: String = "확인했어요"
    const val signOut: String = "로그아웃"

    const val ageRequired: String = SignUpText.ageRequired
    const val termsRequired: String = SignUpText.termsRequired
    const val failed: String = "확인을 저장하지 못했어요 · 잠시 뒤 다시 시도해 주세요"
}
