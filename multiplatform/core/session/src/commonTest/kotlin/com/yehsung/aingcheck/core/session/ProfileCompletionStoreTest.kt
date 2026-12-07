// 계약: server-contract.md §3-1 complete_profile(ok · taken · forbidden_word · impersonation · invalid · age_required · terms_required) · check_display_name ·
//       §13-5 · §13-7(p_terms_version = release.terms_version) · 인계 android-social-login-handoff.md §2-5 (Kotlin 전용 — Swift 골든 없음)
// 〔판 10 WP-16〕 구글·애플 첫 로그인 별명 단계: display_name_pending 일 때만 · 가드 넷 · 일곱 상태 한 줄씩 · ok 면 다시 읽기 전에도 내린다 · 미리 검사는 로그인 토큰.
package com.yehsung.aingcheck.core.session

import com.yehsung.aingcheck.core.session.SessionFixtures.membershipOK
import com.yehsung.aingcheck.core.session.SessionFixtures.registerOK
import com.yehsung.aingcheck.core.session.SessionFixtures.releaseOK
import com.yehsung.aingcheck.core.session.onboarding.ProfileCompletionStore
import com.yehsung.aingcheck.core.session.onboarding.ProfileCompletionText
import com.yehsung.aingcheck.core.session.signup.DisplayNameText
import com.yehsung.aingcheck.core.session.signup.SignUpText
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class ProfileCompletionStoreTest {
    private val pendingBoot = ServerModeFixtures.appBootstrapGroup
        .replace("\"display_name_pending\":false", "\"display_name_pending\":true")
        .replace("\"age_confirmed\":true", "\"age_confirmed\":false")
        .replace("\"terms_version\":\"2026-12-01\"},\"limits\"", "\"terms_version\":null},\"limits\"")

    private class Server(var bootstrap: String) {
        var complete: Reply = Reply.Json("""{"status":"ok","display_name":"새별명"}""")
        var check: Reply = Reply.Json("""{"status":"ok"}""")
        fun route(r: RecordedRequest): Reply? = when {
            r.rpcName == "client_release" -> releaseOK
            r.rpcName == "app_bootstrap" -> Reply.Json(bootstrap)
            r.rpcName == "complete_profile" -> complete
            r.rpcName == "check_display_name" -> check
            r.rpcName == "register_device_fcm" -> registerOK
            r.path == "/rest/v1/memberships" -> membershipOK
            else -> null
        }
    }

    private suspend fun TestScope.signedIn(server: Server): SessionHarness {
        val h = SessionHarness(this, route = server::route)
        h.server.serverMode = com.yehsung.aingcheck.testkit.mock.TestServerMode.group
        h.seed(access = h.jwtIn(3600.0, "a"), refresh = "r0")
        h.store.launch()
        advanceUntilIdle()
        assertEquals(SessionPhase.SignedIn, h.store.phase)
        return h
    }

    // 없으면: 별명을 안 정한 소셜 계정이 임시 별명(아잉이-xxxx)으로 탭에 들어가거나, 다 정한 계정이 다시 묻힌다.
    @Test
    fun showsOnlyForPendingAccountsAndSettlesOnOk() = runTest {
        val server = Server(pendingBoot)
        val h = signedIn(server)
        val store = ProfileCompletionStore(h.store)
        assertTrue(store.needsProfile())
        // 가드: 별명 → 만 14세 → 약관(요청 없음).
        assertNull(store.submit())
        assertEquals(ProfileCompletionText.nameRequired, store.notice)
        store.displayName.value = "  새별명 "
        assertNull(store.submit())
        assertEquals(SignUpText.ageRequired, store.notice)
        store.ageConfirmed.value = true
        assertNull(store.submit())
        assertEquals(SignUpText.termsRequired, store.notice)
        store.termsAgreed.value = true
        assertTrue(store.canSubmit)
        assertEquals(0, h.server.requests.count { it.rpcName == "complete_profile" })
        val boots = h.server.requests.count { it.rpcName == "app_bootstrap" }
        assertFalse(h.store.firstRunGuide.isPending("user-1"))
        store.submit()!!.join()
        advanceUntilIdle()
        // 〔판 14 · A04〕 구글·애플 첫 로그인을 마친 새 계정 — 첫 안내를 한 번 본다.
        assertTrue(h.store.firstRunGuide.isPending("user-1"), "별명 단계를 마친 새 계정에 첫 안내 표")
        val sent = h.server.requests.single { it.rpcName == "complete_profile" }
        assertEquals("""{"p_display_name":"새별명","p_age_confirmed":true,"p_terms_version":"2026-12-01"}""", sent.bodyText)
        assertFalse(store.needsProfile(), "다시 읽기가 아직 pending 이어도 마친 계정은 내린다")
        assertEquals(ProfileCompletionStore.Settled("user-1", "2026-12-01"), store.settledFlow.value)
        assertTrue(h.server.requests.count { it.rpcName == "app_bootstrap" } > boots, "ok 뒤 서버 문을 다시 읽는다")
        h.assertClean()
    }

    // 일곱 상태 한 줄씩(ok = 줄 없음). 없으면: 거절된 이유가 '저장 못 함' 하나로 뭉개진다.
    @Test
    fun everyCompleteProfileStatusHasItsLine() = runTest {
        val cases = listOf(
            "ok" to null,
            "taken" to DisplayNameText.taken,
            "forbidden_word" to DisplayNameText.forbiddenWord,
            "impersonation" to DisplayNameText.impersonation,
            "invalid" to DisplayNameText.invalid,
            "age_required" to SignUpText.ageRequired,
            "terms_required" to SignUpText.termsRequired,
            "weird_new_word" to ProfileCompletionText.failed,
        )
        for ((status, line) in cases) assertEquals(line, ProfileCompletionText.line(status), status)
        for ((status, line) in cases.drop(1)) {
            val server = Server(pendingBoot).also { it.complete = Reply.Json("""{"status":"$status"}""") }
            val h = signedIn(server)
            val store = ProfileCompletionStore(h.store)
            store.displayName.value = "새별명"
            store.ageConfirmed.value = true
            store.termsAgreed.value = true
            store.submit()!!.join()
            advanceUntilIdle()
            assertEquals(line, store.notice, status)
            assertTrue(store.needsProfile(), "$status: ok 가 아니면 탭을 막은 채")
            assertFalse(h.store.firstRunGuide.isPending("user-1"), "$status: 마치지 못했으면 첫 안내 표도 없다")
            assertFalse(store.isSubmitting)
            if (status in setOf("taken", "forbidden_word", "impersonation", "invalid")) {
                assertEquals(line, store.nameLine?.text, "$status: 별명 칸 아래 줄도")
                assertFalse(store.canSubmit, "$status: 같은 별명으로 다시 누르지 않게")
            }
        }
    }

    // 미리 검사는 로그인 토큰으로(로그인 뒤 단계) · 이유가 칸 아래에 · 칸을 고치면 사라진다.
    @Test
    fun displayNamePrecheckUsesTheSessionToken() = runTest {
        val server = Server(pendingBoot).also { it.check = Reply.Json("""{"status":"impersonation"}""") }
        val h = signedIn(server)
        val store = ProfileCompletionStore(h.store)
        store.displayName.value = "운영자"
        store.checkDisplayName().join()
        val check = h.server.requests.single { it.rpcName == "check_display_name" }
        assertEquals("""{"p_name":"운영자"}""", check.bodyText)
        assertTrue(check.authorization.startsWith("Bearer hdr."), "로그인 토큰")
        assertEquals(DisplayNameText.impersonation, store.nameLine?.text)
        assertFalse(store.canSubmit)
        store.displayName.value = "아잉"
        assertNull(store.nameLine)
        h.assertClean()
    }

    // 별명을 정한 계정 · 함수 없는 서버: 단계를 세우지 않거나(pending=false) 사람을 가두지 않는다(null → 마침).
    @Test
    fun notPendingOrMissingFunction() = runTest {
        val plain = signedIn(Server(ServerModeFixtures.appBootstrapGroup))
        assertFalse(ProfileCompletionStore(plain.store).needsProfile())

        val server = Server(pendingBoot).also { it.complete = SessionFixtures.pgrst202 }
        val h = signedIn(server)
        val store = ProfileCompletionStore(h.store)
        store.displayName.value = "새별명"
        store.ageConfirmed.value = true
        store.termsAgreed.value = true
        store.submit()!!.join()
        advanceUntilIdle()
        assertFalse(store.needsProfile())
        assertEquals(ProfileCompletionStore.Settled("user-1", null), store.settledFlow.value)
        assertTrue(h.store.firstRunGuide.isPending("user-1"), "옛 서버라도 별명 단계를 지난 새 계정은 첫 안내를 본다")
    }
}
