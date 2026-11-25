// 계약: server-contract.md §1-8(age_confirmed_at · terms_version) · §3-1 confirm_age · §13-7(2026-11-26 약관 판 글자) · WBS WP-04 · A-22
// 원본(문구 정본): Sources/CheckMobileKit/Groups/GroupConsent.swift `GroupConsentText` @ dcb32181(ios-1020-restructure) — 세 기기 같은 글자.
// 〔판 10 WP-04〕 기존 사용자 한 번 확인(만 14세 + 새 약관 판) 화면 문구. 가입 화면(SignUpText)과는 다른 문장이다(아이폰 정본 그대로).
// '만 14세가 안 됐어요' → 쓸 수 없다는 안내 + [로그아웃] [계정 삭제] [돌아가기](대표 #d_OmMkwSxy2YaR "쓸 수 없다고 알리고 로그아웃·계정 삭제 단추를 보여 주기").
package com.yehsung.aingcheck.core.session.onboarding

import com.yehsung.aingcheck.core.session.signup.SignUpText

object AgeTermsText {
    const val title: String = "한 가지만 확인할게요"
    const val ageCheck: String = "만 14세 이상입니다"
    const val termsCheck: String = "바뀐 이용약관과 개인정보 처리방침에 동의합니다"

    /** 서버가 다른 글을 주지 않을 때의 작은 글(켜는 날이 밀리면 서버 글로 바뀐다 — 명세 14-4. 지금 app_bootstrap 에는 그 칸이 없다). */
    const val defaultNote: String = "12월 1일부터 '팀'이 '그룹'이 되면서 약관과 처리방침이 바뀌어요"
    const val confirm: String = "확인"
    const val failed: String = "확인하지 못했어요. 잠시 뒤 다시 눌러 주세요"

    const val under14: String = "만 14세가 안 됐어요"
    const val under14Title: String = "만 14세 미만은 아잉체크를 쓸 수 없어요"
    const val under14Body: String = "로그아웃하거나 계정을 지울 수 있어요."
    const val signOut: String = "로그아웃"
    const val deleteAccount: String = "계정 삭제"
    const val back: String = "돌아가기"

    // 두 링크(체크 칸 아래 한 줄 — 가입 화면과 같은 낱말 · 주소).
    const val termsLink: String = SignUpText.termsLink
    const val privacyLink: String = SignUpText.privacyLink
    const val termsURL: String = SignUpText.termsURL
    const val privacyURL: String = SignUpText.privacyURL
}
