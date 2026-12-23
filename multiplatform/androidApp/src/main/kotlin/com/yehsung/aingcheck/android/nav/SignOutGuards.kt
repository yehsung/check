// 〔판 16 · 12-18 9번〕 로그아웃 확인이 묻는 근무 재료 — 폰 근무 문(PhoneWorkController)을 그대로 쓴다(서버 그대로).
package com.yehsung.aingcheck.android.nav

import com.yehsung.aingcheck.android.screens.settings.SignOutWorkGuard
import com.yehsung.aingcheck.core.stores.me.MeText
import com.yehsung.aingcheck.feature.phone.app.PhoneAppModel

object SignOutGuards {
    fun of(p: PhoneAppModel): SignOutWorkGuard = SignOutWorkGuard(
        // 근무 중이면 어느 기기가 연 근무든 묻는다(아이폰과 같다) — [근무도 끝내고]는 지금 쓰는 근무 종료(내 열린 근무 하나 — 맥이 연 것도)를 부른다.
        isWorkOpen = { p.work.isMyWorkOpen },
        endWork = {
            p.work.clockOut()
            if (p.work.isMyWorkOpen) MeText.signOutEndWorkFailed else null
        },
    )
}
