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
        // 별명 화면이 없는 조립(셸 시험): 별명 단계로 사람을 가두지 않는다 — 다음 단계로.
        assertEquals(OnboardingStep.ageTerms, OnboardingGateRules.step(pendingName, "2026-12-01", hasDisplayNameStep = false))
        assertEquals(OnboardingStep.tabs, OnboardingGateRules.step(pendingName, null, hasDisplayNameStep = false))
        assertEquals(OnboardingStep.ageTerms, OnboardingGateRules.step(plain, "2026-12-01", hasDisplayNameStep = true))
        assertEquals(OnboardingStep.tabs, OnboardingGateRules.step(plain, null, hasDisplayNameStep = true))
        assertEquals("로그아웃 · 모름", OnboardingStep.tabs, OnboardingGateRules.step(ServerGateState(), null, hasDisplayNameStep = true))
        assertTrue(OnboardingGateRules.displayNamePending(pendingName))
        assertFalse(OnboardingGateRules.displayNamePending(plain))
    }

    /**
     * 〔판 10 WP-16〕 별명 단계를 마치면(스토어 '마침' — 서버 문 다시 읽기 전에도) 다음 단계로 · 별명 단계에서 동의한 판은 한 번 확인이 다시 묻지 않는다 ·
     * 별명 단계는 대결 미루기를 타지 않는다(탭에 못 들어가 이 기기에 판이 없다).
     */
    @Test
    fun displayNameThenAgeTermsThenTabs() {
        assertEquals(OnboardingStep.displayName, OnboardingGateRules.step(pendingName, "2026-12-01", hasDisplayNameStep = true, defersConfirm = true))
        assertEquals(
            "별명을 마쳤으면 서버가 아직 pending 이어도 다음 단계",
            OnboardingStep.ageTerms, OnboardingGateRules.step(pendingName, "2026-12-01", hasDisplayNameStep = true, needsProfile = false),
        )
        assertEquals(OnboardingStep.tabs, OnboardingGateRules.step(pendingName, null, hasDisplayNameStep = true, needsProfile = false))
        val fromProfile = OnboardingGateRules.confirmSettled(null, com.yehsung.aingcheck.core.session.onboarding.ProfileCompletionStore.Settled("u", "2026-12-01"))
        assertEquals(com.yehsung.aingcheck.core.session.onboarding.AgeTermsConfirmStore.Settled("u", "2026-12-01"), fromProfile)
        val own = com.yehsung.aingcheck.core.session.onboarding.AgeTermsConfirmStore.Settled("u", "2027-01-01")
        assertEquals("한 번 확인이 따로 마친 판이 먼저", own, OnboardingGateRules.confirmSettled(own, com.yehsung.aingcheck.core.session.onboarding.ProfileCompletionStore.Settled("u", "2026-12-01")))
        assertEquals(null, OnboardingGateRules.confirmSettled(null, null))
    }

    /** 방금 구글·애플로 들인 계정의 첫 서버 문을 기다리는 동안은 탭 대신 실행 중 화면(별명 단계를 아직 모른다). 다른 계정 · 받은 뒤는 아니다. */
    @Test
    fun freshSocialAccountWaitsForItsFirstBootstrap() {
        val noBoot = ServerGateState(accountID = "u")
        assertTrue(OnboardingGateRules.awaitingSocialBootstrap(noBoot, "u"))
        assertFalse(OnboardingGateRules.awaitingSocialBootstrap(noBoot, "other"))
        assertFalse(OnboardingGateRules.awaitingSocialBootstrap(noBoot, null))
        assertFalse("받았으면 그 값으로", OnboardingGateRules.awaitingSocialBootstrap(pendingName, "u"))
        assertEquals(OnboardingStep.loading, OnboardingGateRules.step(noBoot, null, hasDisplayNameStep = true, awaitingBootstrap = true))
        assertEquals(OnboardingStep.tabs, OnboardingGateRules.step(noBoot, null, hasDisplayNameStep = true, awaitingBootstrap = false))
        assertEquals(OnboardingStep.displayName, OnboardingGateRules.step(pendingName, null, hasDisplayNameStep = true))
    }

    /**
     * 〔판 10 WP-16 · 덧붙임 6 ②〕 대결이 흐르거나 대결 화면이 떠 있으면 한 번 확인을 세우지 않는다(탭 · 판 화면 그대로) — 판이 끝나면 선다.
     * 확인 화면이 이미 서 있으면 늦게 온 판 소식으로 탭으로 튀지 않는다.
     */
    @Test
    fun ageTermsWaitsForTheMatchToEnd() {
        assertEquals(OnboardingStep.tabs, OnboardingGateRules.step(plain, "2026-12-01", hasDisplayNameStep = true, defersConfirm = true))
        assertEquals(OnboardingStep.ageTerms, OnboardingGateRules.step(plain, "2026-12-01", hasDisplayNameStep = true, defersConfirm = false))
        assertEquals(
            OnboardingStep.ageTerms,
            OnboardingGateRules.step(plain, "2026-12-01", hasDisplayNameStep = true, defersConfirm = true, confirmShowing = true),
        )
        assertEquals(OnboardingStep.tabs, OnboardingGateRules.step(plain, null, hasDisplayNameStep = true, defersConfirm = true, confirmShowing = true))
    }

    /** B안: 지금 · 나 탭 뿌리에만. 다른 탭 · 하위 화면(제보 포함)에는 띠가 없다. 정지가 아니면 어디에도 없다. */
    /**
     * 〔판 14 · A04 · #d_L1GVZpIsbMRG〕 첫 안내는 별명 · 한 번 확인을 마친 **뒤**, 탭 **앞**. 표가 없으면(이미 있던 계정) 곧바로 탭.
     * 없으면: 별명을 정하기 전에 안내가 끼어들거나, 새 계정이 안내 없이 탭으로 가거나, 이미 쓰던 사람이 안내를 본다.
     */
    @Test
    fun firstRunGuideAfterNameAndTermsBeforeTabs() {
        assertEquals(OnboardingStep.firstRunGuide, OnboardingGateRules.step(plain, null, hasDisplayNameStep = true, firstRunGuidePending = true))
        assertEquals(OnboardingStep.tabs, OnboardingGateRules.step(plain, null, hasDisplayNameStep = true, firstRunGuidePending = false))
        assertEquals(
            "별명이 먼저",
            OnboardingStep.displayName, OnboardingGateRules.step(pendingName, null, hasDisplayNameStep = true, firstRunGuidePending = true),
        )
        assertEquals(
            "한 번 확인이 먼저",
            OnboardingStep.ageTerms, OnboardingGateRules.step(plain, "2026-12-01", hasDisplayNameStep = true, firstRunGuidePending = true),
        )
        assertEquals(
            "첫 서버 문을 기다리는 동안은 기다림 화면",
            OnboardingStep.loading,
            OnboardingGateRules.step(plain, null, hasDisplayNameStep = true, awaitingBootstrap = true, firstRunGuidePending = true),
        )
        assertEquals(
            "별명을 마치면 안내",
            OnboardingStep.firstRunGuide,
            OnboardingGateRules.step(pendingName, null, hasDisplayNameStep = true, needsProfile = false, firstRunGuidePending = true),
        )
    }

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
