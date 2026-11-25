// 계약: server-contract.md §1-8 · §3-1 confirm_age(p_terms_version default null) · §13-6 A · §13-7(약관 판 글자) · checkcore-group-layer.md §4-1 · WBS WP-04 · A-22 · A-23
// (Kotlin 전용 — Swift 골든 없음) 기존 사용자 한 번 확인: group 에서 age_confirmed=false 거나 판이 다르면 한 번 · legacy 면 안 띄움 · 함수 없음 → 안 띄움 ·
//   ok 뒤 다시 띄우지 않음(서버 문 다시 읽기 전에도) · 실패는 머묾 · 늦은 답 버림.
// 〔대표 #d_OmMkwSxy2YaR〕 '만 14세가 안 됐어요' 단계(아이폰 GroupConsent.swift @ dcb32181 — chooseUnder14 · backFromUnder14 · 새 판이면 ask):
//   ask → under14 → 돌아가기 · confirm_age 0회 · 판이 바뀌면 ask · 로그아웃하면 풀리고 다시 로그인해도 확인 화면이 다시 선다 · 글자는 아이폰 정본 그대로.
package com.yehsung.aingcheck.core.session

import com.yehsung.aingcheck.core.session.SessionFixtures.membershipOK
import com.yehsung.aingcheck.core.session.SessionFixtures.registerOK
import com.yehsung.aingcheck.core.session.app.ServerGateState
import com.yehsung.aingcheck.core.session.app.TermsVersion
import com.yehsung.aingcheck.core.session.onboarding.AgeTermsConfirmRules
import com.yehsung.aingcheck.core.session.onboarding.AgeTermsConfirmStore
import com.yehsung.aingcheck.core.session.onboarding.AgeTermsText
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.core.wire.models.AppBootstrap
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class AgeTermsConfirmStoreTest {
    /** 고정 판 1 부트 본문 꼴(ServerModeFixtures 와 같은 칸)에서 모드 · 내 나이 확인 · 내 판 · 서버 판만 바꾼다. */
    private fun boot(mode: String, ageConfirmed: Boolean?, myTerms: String?, releaseTerms: String? = "2026-12-01"): String {
        fun q(v: String?) = v?.let { "\"$it\"" } ?: "null"
        return """{"status":"ok","contract":1,"mode":"$mode","gate":"off","switch_at":null,"server_bundle":1,""" +
            """"release":{"min_build":0,"latest_build":1,"latest_version":"0.1.0","download_url":null,"terms_version":${q(releaseTerms)}},""" +
            """"features":{"groups_ui":${mode == "group"},"team_chat":false,"global_rank":false,"social_login":false,"stake_free":false,"person_work":false,"avatar_folder":false},""" +
            """"me":{"can_create_team":true,"age_confirmed":${ageConfirmed ?: "null"},"display_name_pending":false,"token_consent_needed":false,""" +
            """"suspended":null,"is_admin":false,"terms_version":${q(myTerms)}},"limits":{"teams_max":5,"team_member_cap_default":50}}"""
    }

    private class Server(var bootstrap: String) {
        var confirm: Reply = Reply.Json("""{"status":"ok"}""")
        fun route(r: RecordedRequest): Reply? = when {
            r.rpcName == "client_release" -> Reply.Json("""{"status":"ok","platform":"android","min_build":1,"latest_build":3}""")
            r.rpcName == "app_bootstrap" -> Reply.Json(bootstrap)
            r.rpcName == "confirm_age" -> confirm
            r.rpcName == "register_device_fcm" -> registerOK
            r.rpcName == "unregister_device" -> SessionFixtures.unregistered
            r.path == "/auth/v1/logout" -> SessionFixtures.emptyObject
            r.path == "/rest/v1/memberships" -> membershipOK
            else -> null
        }
    }

    private suspend fun TestScope.signedIn(server: Server): SessionHarness {
        val h = SessionHarness(this, route = server::route)
        h.seed(access = h.jwtIn(3600.0, "a"), refresh = "r0")
        h.store.launch()
        advanceUntilIdle()
        assertEquals(SessionPhase.SignedIn, h.store.phase)
        return h
    }

    /** group · age_confirmed=false → 한 번 띄운다. 두 체크 필수 → confirm_age(p_terms_version=서버 판) → ok → 다시 읽기 전에도 내린다 · 재확인 한 바퀴. */
    @Test
    fun groupUnconfirmedShowsOnceAndConfirms() = runTest {
        val server = Server(boot("group", ageConfirmed = false, myTerms = null))
        val h = signedIn(server)
        val store = AgeTermsConfirmStore(h.store)
        assertEquals("2026-12-01", store.pendingTermsVersion())
        assertTrue(store.needsConfirm)
        assertFalse(store.canSubmit)
        // 체크가 덜 되면 단추가 꺼져 있다 — 눌려도 아무것도 안 나간다(아이폰처럼 따로 문구가 없다).
        assertNull(store.submit())
        assertNull(store.notice)
        store.ageConfirmed.value = true
        assertNull(store.submit())
        assertNull(store.notice)
        assertEquals(0, h.server.requests.count { it.rpcName == "confirm_age" })
        store.termsAgreed.value = true
        assertTrue(store.canSubmit)
        val boots = h.server.requests.count { it.rpcName == "app_bootstrap" }
        // 다시 읽기가 아직 옛 값(age_confirmed=false)을 주더라도 화면은 다시 서지 않아야 한다.
        store.submit()!!.join()
        assertNull(store.notice)
        assertFalse(store.needsConfirm, "마친 뒤 다시 띄웠다")
        val confirm = h.server.requests.single { it.rpcName == "confirm_age" }
        assertEquals("""{"p_terms_version":"2026-12-01"}""", confirm.bodyText)
        advanceUntilIdle()
        assertEquals(boots + 1, h.server.requests.count { it.rpcName == "app_bootstrap" }, "마친 뒤 서버 문을 한 번 다시 읽는다")
        assertFalse(store.needsConfirm)
        // 서버가 이제 확인됨을 준다 — 새 스토어(다음 실행)도 띄우지 않는다.
        server.bootstrap = boot("group", ageConfirmed = true, myTerms = "2026-12-01")
        h.store.recheckServerGate(ServerGateRecheckReason.foreground)?.join()
        assertNull(AgeTermsConfirmStore(h.store).pendingTermsVersion())
        h.assertClean()
    }

    /** A-22: legacy(켜기 전)에는 age_confirmed=false 여도 띄우지 않는다 — 옛 판과 같은 화면. confirm_age 0회. */
    @Test
    fun legacyNeverShows() = runTest {
        val h = signedIn(Server(boot("legacy", ageConfirmed = false, myTerms = null)))
        val store = AgeTermsConfirmStore(h.store)
        assertNull(store.pendingTermsVersion())
        store.ageConfirmed.value = true
        store.termsAgreed.value = true
        assertNull(store.submit())
        assertEquals(0, h.server.requests.count { it.rpcName == "confirm_age" })
    }

    /** §13-7: 나이는 확인됐지만 내 판이 서버 판과 다르면(옛 판 · null) 띄운다. 같으면 안 띄운다. 서버 판이 없으면 판 비교로는 안 띄운다. */
    @Test
    fun termsVersionMismatchShows() = runTest {
        val server = Server(boot("group", ageConfirmed = true, myTerms = "2026-09-01"))
        val h = signedIn(server)
        assertEquals("2026-12-01", AgeTermsConfirmStore(h.store).pendingTermsVersion())
        for ((bootstrap, want) in listOf(
            boot("group", ageConfirmed = true, myTerms = null) to "2026-12-01",
            boot("group", ageConfirmed = true, myTerms = "2026-12-01") to null,
            boot("group", ageConfirmed = true, myTerms = "2026-09-01", releaseTerms = "2026-12-15") to "2026-12-15",
            boot("group", ageConfirmed = true, myTerms = null, releaseTerms = null) to null,
            boot("group", ageConfirmed = false, myTerms = null, releaseTerms = null) to TermsVersion.current,
            boot("group", ageConfirmed = null, myTerms = "2026-12-01") to null,
        )) {
            server.bootstrap = bootstrap
            h.store.recheckServerGate(ServerGateRecheckReason.foreground)?.join()
            assertEquals(want, AgeTermsConfirmStore(h.store).pendingTermsVersion(), bootstrap)
        }
    }

    /** 판이 다른 사람이 마치면 그 판으로 싣는다. 마친 판보다 새 판이 오면(켜는 날이 밀려 판이 바뀜) 다시 띄운다. */
    @Test
    fun newerTermsAfterConfirmShowsAgain() = runTest {
        val server = Server(boot("group", ageConfirmed = true, myTerms = "2026-09-01"))
        val h = signedIn(server)
        val store = AgeTermsConfirmStore(h.store)
        store.ageConfirmed.value = true
        store.termsAgreed.value = true
        store.submit()!!.join()
        assertNull(store.pendingTermsVersion())
        server.bootstrap = boot("group", ageConfirmed = true, myTerms = "2026-12-01", releaseTerms = "2026-12-15")
        h.store.recheckServerGate(ServerGateRecheckReason.foreground)?.join()
        assertEquals("2026-12-15", store.pendingTermsVersion())
        // 새 판 동의는 다시 직접 체크해야 한다 — 앞 판의 체크가 남아 있으면 미리 체크된 동의다(SF-09).
        assertFalse(store.ageConfirmed.value, "앞 판 확인의 만 14세 체크가 남았다")
        assertFalse(store.termsAgreed.value, "앞 판 확인의 약관 체크가 남았다")
        assertFalse(store.canSubmit)
        assertNull(store.submit())
        assertEquals(1, h.server.requests.count { it.rpcName == "confirm_age" }, "체크 없이 새 판 확인이 나갔다")
    }

    /** checkcore §4-1: 함수 없는 서버(PGRST202 → null) → 이 계정에는 띄우지 않는다(사람을 막을 근거가 없다). */
    @Test
    fun missingFunctionStopsAsking() = runTest {
        val server = Server(boot("group", ageConfirmed = false, myTerms = null)).apply { confirm = SessionFixtures.pgrst202 }
        val h = signedIn(server)
        val store = AgeTermsConfirmStore(h.store)
        store.ageConfirmed.value = true
        store.termsAgreed.value = true
        store.submit()!!.join()
        assertNull(store.pendingTermsVersion())
        assertNull(store.notice)
    }

    /** ok 아닌 상태 · 망 실패: 화면에 머물고 한 줄(다시 누를 수 있다). */
    @Test
    fun failuresStayOnScreen() = runTest {
        val server = Server(boot("group", ageConfirmed = false, myTerms = null)).apply { confirm = Reply.Json("""{"status":"unauthorized"}""") }
        val h = signedIn(server)
        val store = AgeTermsConfirmStore(h.store)
        store.ageConfirmed.value = true
        store.termsAgreed.value = true
        store.submit()!!.join()
        assertEquals(AgeTermsText.failed, store.notice)
        assertTrue(store.needsConfirm)
        assertFalse(store.isSubmitting)
        // 망 실패도 아이폰처럼 같은 한 줄("확인하지 못했어요. 잠시 뒤 다시 눌러 주세요").
        server.confirm = Reply.Offline
        store.submit()!!.join()
        assertEquals(AgeTermsText.failed, store.notice)
        assertTrue(store.needsConfirm)
    }

    /** 늦은 답: 확인이 떠 있는 사이 로그아웃하면 도착한 ok 가 아무것도 바꾸지 않는다. */
    @Test
    fun lateConfirmAfterSignOutIsDropped() = runTest {
        val gate = CompletableDeferred<Unit>()
        val server = Server(boot("group", ageConfirmed = false, myTerms = null)).apply { confirm = Reply.Gate(gate, Reply.Json("""{"status":"ok"}""")) }
        val h = signedIn(server)
        val store = AgeTermsConfirmStore(h.store)
        store.ageConfirmed.value = true
        store.termsAgreed.value = true
        val job = store.submit()!!
        runCurrent()
        assertTrue(store.isSubmitting)
        launch { h.store.signOut() }
        runCurrent()
        gate.complete(Unit)
        job.join()
        runCurrent()
        assertNull(store.settledFlow.value, "로그아웃 뒤 도착한 ok 를 적었다")
    }

    /**
     * '만 14세가 안 됐어요': ask → under14 → [돌아가기] → ask. 어느 단계에서도 confirm_age 를 부르지 않는다 · 확인 화면은 그대로 떠 있다(띄울 판 그대로) ·
     * 체크는 남는다(아이폰 화면 상태) · 보내는 중에는 고를 수 없다(아이폰은 그 단추가 꺼진다).
     */
    @Test
    fun under14StageTransitionsWithoutConfirmAge() = runTest {
        val gate = CompletableDeferred<Unit>()
        val server = Server(boot("group", ageConfirmed = false, myTerms = null))
        val h = signedIn(server)
        val store = AgeTermsConfirmStore(h.store)
        val version = store.pendingTermsVersion()!!
        assertEquals(AgeTermsConfirmStore.Stage.ask, store.stage(version))
        store.ageConfirmed.value = true
        store.chooseUnder14(version)
        assertEquals(AgeTermsConfirmStore.Stage.under14, store.stage(version))
        assertEquals(version, store.pendingTermsVersion(), "확인 화면은 내려가지 않는다")
        advanceUntilIdle()
        assertEquals(0, h.server.requests.count { it.rpcName == "confirm_age" }, "만 14세 미만 길이 confirm_age 를 불렀다")
        store.backFromUnder14()
        assertEquals(AgeTermsConfirmStore.Stage.ask, store.stage(version))
        assertTrue(store.ageConfirmed.value, "체크 단계로 돌아와도 고르던 체크는 남는다")
        store.chooseUnder14(version)
        assertEquals(AgeTermsConfirmStore.Stage.under14, store.stage(version))
        store.backFromUnder14()
        // 보내는 중에는 고를 수 없다.
        server.confirm = Reply.Gate(gate, Reply.Json("""{"status":"unauthorized"}"""))
        store.termsAgreed.value = true
        val job = store.submit()!!
        runCurrent()
        assertTrue(store.isSubmitting)
        store.chooseUnder14(version)
        assertEquals(AgeTermsConfirmStore.Stage.ask, store.stage(version))
        gate.complete(Unit)
        job.join()
        assertEquals(1, h.server.requests.count { it.rpcName == "confirm_age" }, "[확인]만 confirm_age 를 부른다")
    }

    /** 새 판이 오면(켜는 날이 밀려 판이 바뀜) ask 부터 — 같은 판이면 그대로. 판이 내려가면(legacy 로 돌아감) 지운다(아이폰 applyConsent). */
    @Test
    fun under14ResetsWhenTermsVersionChanges() = runTest {
        val server = Server(boot("group", ageConfirmed = false, myTerms = null))
        val h = signedIn(server)
        val store = AgeTermsConfirmStore(h.store)
        store.chooseUnder14("2026-12-01")
        store.syncPending("2026-12-01")
        assertEquals(AgeTermsConfirmStore.Stage.under14, store.stage("2026-12-01"), "같은 판이면 고른 단계를 지킨다")
        server.bootstrap = boot("group", ageConfirmed = false, myTerms = null, releaseTerms = "2026-12-15")
        h.store.recheckServerGate(ServerGateRecheckReason.foreground)?.join()
        val next = store.pendingTermsVersion()
        assertEquals("2026-12-15", next)
        assertEquals(AgeTermsConfirmStore.Stage.ask, store.stage(next), "새 판인데 앞 판의 under14 단계가 남았다")
        store.chooseUnder14("2026-12-15")
        assertEquals(AgeTermsConfirmStore.Stage.under14, store.stage("2026-12-15"))
        store.syncPending(null)
        assertNull(store.under14Flow.value)
        assertEquals(AgeTermsConfirmStore.Stage.ask, store.stage("2026-12-15"), "판이 내려갔다 같은 판으로 다시 서면 ask 부터")
        assertEquals(0, h.server.requests.count { it.rpcName == "confirm_age" })
    }

    /**
     * under14 → [로그아웃](보통 로그아웃 — 계정은 남는다) → 단계가 풀린다 · 다시 로그인하면 서버의 age_confirmed 가 그대로 false 라 확인 화면이 **다시** 선다(ask 부터).
     * 그 사이 confirm_age 는 한 번도 나가지 않는다.
     */
    @Test
    fun under14ThenSignOutAndBackInStillAsks() = runTest {
        val server = Server(boot("group", ageConfirmed = false, myTerms = null))
        val routes = server::route
        val h = SessionHarness(this, route = { r ->
            when {
                r.path == "/auth/v1/token" -> SessionFixtures.auth("second", "r-second", "user-1")
                r.path == "/auth/v1/logout" -> SessionFixtures.emptyObject
                else -> routes(r)
            }
        })
        h.seed(access = h.jwtIn(3600.0, "a"), refresh = "r0")
        h.store.launch()
        advanceUntilIdle()
        val store = AgeTermsConfirmStore(h.store)
        val version = store.pendingTermsVersion()!!
        store.chooseUnder14(version)
        assertEquals(AgeTermsConfirmStore.Stage.under14, store.stage(version))
        h.store.signOut()
        advanceUntilIdle()
        assertEquals(SessionPhase.SignedOut, h.store.phase)
        assertNull(store.pendingTermsVersion(), "로그아웃하면 띄울 판이 없다")
        assertEquals(AgeTermsConfirmStore.Stage.ask, store.stage(version), "로그아웃하면 고른 단계가 풀린다")
        h.store.signIn("a@b.co", "pw")
        advanceUntilIdle()
        assertEquals(SessionPhase.SignedIn, h.store.phase)
        assertEquals(version, store.pendingTermsVersion(), "다시 로그인해도 확인 화면이 다시 선다(age_confirmed=false 그대로)")
        assertEquals(AgeTermsConfirmStore.Stage.ask, store.stage(version), "같은 스토어여도 다시 로그인하면 ask 부터")
        assertEquals(version, AgeTermsConfirmStore(h.store).pendingTermsVersion(), "새 스토어(셸은 계정마다 한 벌)도 띄운다")
        assertEquals(0, h.server.requests.count { it.rpcName == "confirm_age" }, "만 14세 미만 길이 confirm_age 를 불렀다")
    }

    /** 글자는 아이폰 정본(Sources/CheckMobileKit/Groups/GroupConsent.swift `GroupConsentText` @ dcb32181)과 한 글자도 다르지 않다. */
    @Test
    fun textsMatchIPhone() {
        val iphone = listOf(
            AgeTermsText.title to "한 가지만 확인할게요",
            AgeTermsText.ageCheck to "만 14세 이상입니다",
            AgeTermsText.termsCheck to "바뀐 이용약관과 개인정보 처리방침에 동의합니다",
            AgeTermsText.defaultNote to "12월 1일부터 '팀'이 '그룹'이 되면서 약관과 처리방침이 바뀌어요",
            AgeTermsText.confirm to "확인",
            AgeTermsText.failed to "확인하지 못했어요. 잠시 뒤 다시 눌러 주세요",
            AgeTermsText.under14 to "만 14세가 안 됐어요",
            AgeTermsText.under14Title to "만 14세 미만은 아잉체크를 쓸 수 없어요",
            AgeTermsText.under14Body to "로그아웃하거나 계정을 지울 수 있어요.",
            AgeTermsText.signOut to "로그아웃",
            AgeTermsText.deleteAccount to "계정 삭제",
            AgeTermsText.back to "돌아가기",
        )
        for ((android, want) in iphone) assertEquals(want, android)
        // 약관 줄의 두 낱말이 두 링크의 글자와 같다(링크가 그 낱말을 가리킨다).
        assertTrue(AgeTermsText.termsCheck.contains(AgeTermsText.termsLink))
        assertTrue(AgeTermsText.termsCheck.contains(AgeTermsText.privacyLink))
    }

    /** 순수 판정 표(로그아웃 · me 없음 · 모르는 모드). */
    @Test
    fun rulesTable() {
        val groupBoot = SwiftJson.decode(AppBootstrap.serializer(), boot("group", ageConfirmed = false, myTerms = null))
        assertNull(AgeTermsConfirmRules.pendingTermsVersion(ServerGateState()), "로그아웃")
        assertNull(AgeTermsConfirmRules.pendingTermsVersion(ServerGateState(bootstrap = groupBoot)), "계정 없는 저장본은 보지 않는다")
        assertEquals("2026-12-01", AgeTermsConfirmRules.pendingTermsVersion(ServerGateState(bootstrap = groupBoot, accountID = "u")))
        val unknownMode = groupBoot.copy(mode = "brand_new")
        assertNull(AgeTermsConfirmRules.pendingTermsVersion(ServerGateState(bootstrap = unknownMode, accountID = "u")), "모르는 모드 = legacy")
        assertNull(AgeTermsConfirmRules.pendingTermsVersion(ServerGateState(bootstrap = groupBoot.copy(me = null), accountID = "u")), "me 칸 없음")
    }
}
