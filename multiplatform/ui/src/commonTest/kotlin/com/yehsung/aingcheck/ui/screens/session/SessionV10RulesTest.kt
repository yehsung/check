// 계약: server-contract.md §3-1 app_bootstrap.me.suspended{until, reason} · §13-5 · WBS WP-04 (Kotlin 전용)
// 〔판 10 WP-04〕 화면 규칙(순수): 정지 띠 문구(KST · 없는 칸 접기) · 구글·애플 단추 켜짐(WP-16 이 동작을 넘길 때만).
package com.yehsung.aingcheck.ui.screens.session

import com.yehsung.aingcheck.core.wire.models.Suspension
import com.yehsung.aingcheck.ui.components.SuspendedBannerText
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

class SessionV10RulesTest {
    @Test
    fun suspendedBannerText() {
        assertEquals("이용이 정지됐어요", SuspendedBannerText.title)
        // 05:00Z = 14:00 KST. 소수초 · 다른 오프셋 꼴도 같은 시각.
        assertEquals("12월 3일 14:00까지", SuspendedBannerText.untilLine("2026-12-03T05:00:00+00:00"))
        assertEquals("12월 3일 14:05까지", SuspendedBannerText.untilLine("2026-12-03T05:05:30.123456Z"))
        assertEquals("1월 1일 0:00까지", SuspendedBannerText.untilLine("2026-12-31T15:00:00Z"))
        assertEquals(SuspendedBannerText.noEnd, SuspendedBannerText.untilLine(null))
        assertNull(SuspendedBannerText.untilLine("다음 주"), "못 읽는 시각은 줄을 뺀다")
        assertEquals("이유: 욕설", SuspendedBannerText.reasonLine(" 욕설 "))
        assertNull(SuspendedBannerText.reasonLine("  "))
        assertEquals("12월 3일 14:00까지 · 이유: 욕설", SuspendedBannerText.detail(Suspension("2026-12-03T05:00:00+00:00", "욕설")))
        assertEquals(SuspendedBannerText.noEnd, SuspendedBannerText.detail(Suspension(null, null)))
        assertNull(SuspendedBannerText.detail(Suspension("엉뚱", "")))
        assertTrue(SuspendedBannerText.scope.contains("제보"), "제보는 연다는 말이 있어야 한다")
        // 〔WP-19〕 legacy 줄은 '그룹' 낱말이 없고(DV-09) 제보는 그대로 말한다.
        assertTrue(SuspendedBannerText.scope(group = false).contains("제보"))
        assertFalse(SuspendedBannerText.scope(group = false).contains("그룹"))
        assertEquals(SuspendedBannerText.scope, SuspendedBannerText.scope(group = true))
    }

    @Test
    fun socialButtonsEnableOnlyWhenWired() {
        val none = SocialSignInActions.None
        assertTrue(none.isUnwired)
        assertFalse(SocialSignInRules.googleEnabled(none))
        assertFalse(SocialSignInRules.appleEnabled(none))
        val google = SocialSignInActions(google = {})
        assertFalse(google.isUnwired)
        assertTrue(SocialSignInRules.googleEnabled(google))
        assertFalse(SocialSignInRules.appleEnabled(google))
        val busy = SocialSignInActions(google = {}, apple = {}, isBusy = true)
        assertFalse(SocialSignInRules.googleEnabled(busy), "브라우저에서 돌아오기를 기다리는 동안은 끈다")
        assertFalse(SocialSignInRules.appleEnabled(busy))
    }
}
