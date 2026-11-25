// 계약: server-contract.md §3-1 app_bootstrap.me(display_name_pending · suspended) · WBS WP-04 · WP-16 · layout-B.md (Kotlin 전용)
// 〔판 10 WP-04〕 온보딩 문 차례(별명 정하기[WP-16 화면이 붙었을 때만] → 한 번 확인 → 탭)와 정지 띠 자리(지금 · 나 탭 뿌리만).
package com.yehsung.aingcheck.android.shell

import com.yehsung.aingcheck.android.nav.Dest
import com.yehsung.aingcheck.core.session.app.ServerGateState
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.core.wire.models.AppBootstrap
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class OnboardingGateRulesTest {
    private fun state(bootstrap: String) =
        ServerGateState(bootstrap = SwiftJson.decode(AppBootstrap.serializer(), bootstrap), accountID = "u", bootstrapIsFresh = true)

    private val pendingName = state(ServerModeFixtures.appBootstrapGroup.replace("\"display_name_pending\":false", "\"display_name_pending\":true"))
    private val plain = state(ServerModeFixtures.appBootstrapGroup)

    @Test
    fun stepOrder() {
        // 별명 화면(WP-16)이 붙었으면 별명이 먼저, 나이·약관은 그 다음.
        assertEquals(OnboardingStep.displayName, OnboardingGateRules.step(pendingName, "2026-12-01", hasDisplayNameStep = true))
        // WP-16 전(화면 없음): 별명 단계로 사람을 가두지 않는다 — 다음 단계로.
        assertEquals(OnboardingStep.ageTerms, OnboardingGateRules.step(pendingName, "2026-12-01", hasDisplayNameStep = false))
        assertEquals(OnboardingStep.tabs, OnboardingGateRules.step(pendingName, null, hasDisplayNameStep = false))
        assertEquals(OnboardingStep.ageTerms, OnboardingGateRules.step(plain, "2026-12-01", hasDisplayNameStep = true))
        assertEquals(OnboardingStep.tabs, OnboardingGateRules.step(plain, null, hasDisplayNameStep = true))
        assertEquals("로그아웃 · 모름", OnboardingStep.tabs, OnboardingGateRules.step(ServerGateState(), null, hasDisplayNameStep = true))
        assertTrue(OnboardingGateRules.displayNamePending(pendingName))
        assertFalse(OnboardingGateRules.displayNamePending(plain))
    }

    /** B안: 지금 · 나 탭 뿌리에만. 다른 탭 · 하위 화면(제보 포함)에는 띠가 없다. 정지가 아니면 어디에도 없다. */
    @Test
    fun suspendedBannerOnlyOnNowAndMeRoots() {
        assertTrue(OnboardingGateRules.showsSuspendedBanner(Dest.NowHome, suspended = true))
        assertTrue(OnboardingGateRules.showsSuspendedBanner(Dest.MeHome, suspended = true))
        for (other in listOf(Dest.MessagesList, Dest.GamesHome, Dest.Settings, Dest.Shop, null)) {
            assertFalse("$other", OnboardingGateRules.showsSuspendedBanner(other, suspended = true))
        }
        assertFalse(OnboardingGateRules.showsSuspendedBanner(Dest.NowHome, suspended = false))
        assertFalse(OnboardingGateRules.showsSuspendedBanner(Dest.MeHome, suspended = false))
    }
}
