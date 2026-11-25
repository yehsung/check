// 원본: Tests/CheckMobileKitTests/BasePasswordResetTests.swift · MobileSignUpStore.swift · MobileTeamJoinForm.swift · NowTeamJoin.swift @ 1b8260d
//       + BaseSignUpTests.swift:159-187 · BasePasswordResetTests.swift:217-232 · BaseSignUpConfirmTests.swift:390-411 · NowTeamJoinTests.swift:182-211(늦은 응답)
// C§4 #8(가입 응답에 세션이 없으면 "메일 보냄", identities [] 면 이미 있는 계정) · 팀 칸 한 벌 · 재설정 3단 · 쿨다운.
// 〔판 10 WP-04〕 가입은 계정만(MV-03): 센터 칸 · 팀 코드 미리보기 필수 · 무소속(Teamless) 단계 · '다른 센터 팀이에요'가 없어졌다. 바뀐 기대는
//   각 시험 머리에 '판 10:' 으로 까닭을 적었다. 새 규칙 자체(나이·약관 · center 없음 · 두 모드 길 · 소셜 문)는 SignUpStoreV10Test 가 잰다.
package com.yehsung.aingcheck.core.session

import com.yehsung.aingcheck.core.foundation.platform.GraphemeCounter
import com.yehsung.aingcheck.core.session.SessionFixtures.auth
import com.yehsung.aingcheck.core.session.SessionFixtures.membershipOK
import com.yehsung.aingcheck.core.session.SessionFixtures.registerOK
import com.yehsung.aingcheck.core.session.SessionFixtures.releaseOK
import com.yehsung.aingcheck.core.session.context.SessionContext
import com.yehsung.aingcheck.core.session.reset.PasswordResetStore
import com.yehsung.aingcheck.core.session.reset.PasswordResetText
import com.yehsung.aingcheck.core.session.signup.SignUpStore
import com.yehsung.aingcheck.core.session.signup.SignUpText
import com.yehsung.aingcheck.core.session.team.TeamJoinStore
import com.yehsung.aingcheck.core.wire.codePointCountCompat
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class SignUpResetTeamTest {
    private val preview = Reply.Json("""[{"team_id":"team-9","name":"구름팀","weekly_goal_hours":40,"member_count":3}]""")

    private fun base(r: RecordedRequest): Reply? = when {
        r.rpcName == "client_release" -> releaseOK
        r.rpcName == "register_device_fcm" -> registerOK
        r.path == "/rest/v1/memberships" -> membershipOK
        r.rpcName == "lookup_team_by_code" -> preview
        else -> null
    }

    /** 코드 세기: 시험은 UTF-16 대리쌍을 하나로 세면 충분하다(그래핌 판정은 W1-c 골든 몫). */
    private val counter = object : GraphemeCounter {
        override fun count(text: String): Int = text.codePointCountCompat()
    }

    /** 판 10: 센터 칸이 없어지고 필수 체크 둘(만 14세 · 약관)이 생겼다 — 판 9 의 '센터 고름'이 서던 자리에 두 체크를 켠다. */
    private fun SignUpStore.fill(email: String = "new@b.co", age: Boolean = true, terms: Boolean = true) {
        displayName.value = "구름"
        this.email.value = email
        password.value = "secret1"
        ageConfirmed.value = age
        termsAgreed.value = terms
    }

    /** #8 ①: 세션 없는 200(가입 확인을 켠 서버) → 코드 화면 · 첫 메일은 다시 보내지 않는다 · 비밀번호는 비운다. */
    @Test
    fun signUpWithoutSessionOpensCodeScreen() = runTest {
        val h = SessionHarness(this) { r ->
            if (r.path == "/auth/v1/signup") Reply.Json("""{"user":{"id":"u-new","identities":[{"id":"i1"}]}}""") else base(r)
        }
        val store = SignUpStore(h.store)
        store.teamCode()
        store.fill()
        store.submit()!!.join()
        assertEquals(SignUpStore.Stage.ConfirmCode, store.stage)
        assertEquals(SignUpText.confirmSent, store.notice)
        assertEquals("", store.password.value)
        assertEquals(0, h.server.count("/auth/v1/resend"), "가입 요청이 첫 메일을 보냈다")
        assertEquals(5, store.resendSeconds, "첫 잠금 5초")
        advanceTimeBy(5_001)
        runCurrent()
        assertEquals(0, store.resendSeconds)
        assertEquals(SessionPhase.Launching, h.store.phase, "세션은 아직 넘기지 않는다")
    }

    /** #8 ②: `identities: []` 인 가짜 사용자 200 = 이미 있는 계정 → "이미 가입된 이메일" · 코드 화면 아님 · 출구 없음(INV 8b6a03d1). */
    @Test
    fun emptyIdentitiesMeansAlreadyRegistered() = runTest {
        val h = SessionHarness(this) { r ->
            if (r.path == "/auth/v1/signup") Reply.Json("""{"user":{"id":"u-fake","identities":[]}}""") else base(r)
        }
        val store = SignUpStore(h.store)
        store.teamCode()
        store.fill()
        store.submit()!!.join()
        assertEquals(SignUpStore.Stage.Account, store.stage)
        assertEquals("이미 가입된 이메일", store.notice)
        assertFalse(store.offersConfirmationExit, "인증된 계정엔 출구를 달지 않는다")
        assertTrue(SignUpStore.offersConfirmationExit("이메일 확인 필요"), "미확인 계정 문구엔 단다(대조)")
    }

    /**
     * 세션이 온 가입 → join_team → 세션 스토어로 넘긴다(로그인과 같은 길: 금고 · 이메일 · 기기 등록).
     * 판 10: 메타에 center 를 **싣지 않는다**(판 9 는 "센터는 메타 자리에"를 단언했다 — RG-01 · 계약 §3-1). 대신 age_14 · terms_version 이 실린다.
     */
    @Test
    fun signUpWithSessionJoinsTeamThenAdopts() = runTest {
        val h = SessionHarness(this) { r ->
            when {
                r.path == "/auth/v1/signup" -> auth("new-access", "new-refresh", "u-new")
                r.rpcName == "join_team" -> Reply.Json("""[{"team_id":"team-9","name":"구름팀","weekly_goal_hours":40}]""")
                else -> base(r)
            }
        }
        val store = SignUpStore(h.store)
        store.teamCode()
        store.fill()
        store.submit()!!.join()
        advanceUntilIdle()
        assertEquals(SessionPhase.SignedIn, h.store.phase)
        assertEquals("new-access", h.vaultAccess)
        assertEquals("new@b.co", h.store.storedEmail)
        assertEquals(1, h.server.count("/rest/v1/rpc/register_device_fcm"))
        val signup = h.server.requests.single { it.path == "/auth/v1/signup" }
        assertFalse(signup.bodyText.contains("center"), "판 10 새 가입은 center 를 싣지 않는다")
        assertTrue(signup.bodyText.contains("\"age_14\":true"), signup.bodyText)
        assertEquals(1, h.server.count("/rest/v1/rpc/join_team"), "초대 코드가 있으면 합류 한 번")
    }

    /**
     * 가드 순서: 입력 셋 → 만 14세 → 약관. 막히면 요청 0. 체크 미선택은 키보드 제출 경로에서도 막는다.
     * 판 10: 판 9 의 '팀 칸(코드 미확인)' · '센터' 가드는 없어졌다 — 초대 코드는 선택(A-21)이고 센터 칸이 없다(RG-01). 그 자리에 나이 · 약관 가드가 섰다.
     */
    @Test
    fun guardsRunInOrderWithoutRequests() = runTest {
        val h = SessionHarness(this) { r -> base(r) }
        val store = SignUpStore(h.store)
        assertNull(store.submit())
        assertEquals(SignUpText.missingFields, store.notice)
        store.fill(age = false, terms = false)
        assertNull(store.submit())
        assertEquals(SignUpText.ageRequired, store.notice)
        store.ageConfirmed.value = true
        assertNull(store.submit())
        assertEquals(SignUpText.termsRequired, store.notice)
        assertFalse(store.canSubmit)
        assertEquals(emptyList(), h.server.paths(), "판 10: 코드 칸이 비어도 가드가 미리보기를 부르지 않는다")
    }

    /**
     * join_team 0행 → 판 10: **가입은 그대로 이어 간다**(세션을 넘긴다) · 미리보기는 비우고 '받지 않았다' 줄. 판 9 는 0행을 센터 게이트로 읽어
     * 무소속 단계에 세션을 쥐고 머물렀다(INV d11a3161 — "다른 센터 팀이에요"). 새 가입은 센터가 없고 초대 실패가 가입을 실패시키면 안 된다(A-21) —
     * 팀 없는 사람은 지금 탭 카드에서 다시 든다.
     */
    @Test
    fun zeroRowJoinStillCompletesSignUp() = runTest {
        val h = SessionHarness(this) { r ->
            when {
                r.path == "/auth/v1/signup" -> auth("new-access", "new-refresh", "u-new")
                r.rpcName == "join_team" -> Reply.Json("[]")
                else -> base(r)
            }
        }
        val store = SignUpStore(h.store)
        store.teamCode()
        store.fill()
        store.submit()!!.join()
        advanceUntilIdle()
        assertEquals(SessionPhase.SignedIn, h.store.phase, "초대가 0행이어도 계정은 넘긴다")
        assertEquals("new-access", h.vaultAccess)
        assertNull(store.teamForm.joinPreview.value)
        assertEquals(SignUpText.joinRejected, store.previewLine?.text)
        assertEquals(false, store.previewLine?.isSuccess)
        assertEquals(1, h.server.count("/rest/v1/rpc/join_team"))
        assertNull(store.createdSession)
    }

    /** 재전송 안내: 출구(첫 발송)는 "보냈어요", 그 뒤는 "앞 코드는 이제 쓸 수 없어요"(INV 9dd2a9a0 · 65f4ca6b). 429 는 서버 초. */
    @Test
    fun resendCopyDistinguishesFirstSendAndRateLimit() = runTest {
        var resend = 0
        val h = SessionHarness(this) { r ->
            if (r.path == "/auth/v1/resend") {
                resend += 1
                if (resend == 3) Reply.Json("""{"msg":"For security purposes, you can only request this after 42 seconds."}""", 429) else SessionFixtures.emptyObject
            } else base(r)
        }
        val store = SignUpStore(h.store)
        store.beginConfirmation(" New@B.co ")
        assertEquals(SignUpText.confirmSent, store.notice)
        assertEquals("new@b.co", store.confirmSentEmail)
        advanceTimeBy(5_001)
        runCurrent()
        store.resendCode()
        assertEquals(SignUpText.confirmResent, store.notice)
        assertEquals(60, store.resendSeconds)
        store.resendCode()
        assertEquals(PasswordResetText.cooldown, store.notice, "잠금 중엔 왕복하지 않는다")
        assertEquals(2, resend)
        advanceTimeBy(60_001)
        runCurrent()
        store.resendCode()
        assertEquals(PasswordResetText.alreadySent, store.notice)
        assertEquals(42, store.resendSeconds, "남은 초는 서버가 진실")
        assertFalse(store.noticeIsError)
    }

    /** 재설정 3단: 코드 발송 → 6자리 검증(왕복 전 거름) → 새 비밀번호 → 로그인 상태로 잇는다. 발송 문구는 계정 유무를 흘리지 않는다. */
    @Test
    fun passwordResetThreeStepsThenSignsIn() = runTest {
        val h = SessionHarness(this) { r ->
            when {
                r.path == "/auth/v1/recover" -> SessionFixtures.emptyObject
                r.path == "/auth/v1/verify" -> auth("recovery-access", "recovery-refresh")
                r.path == "/auth/v1/user" -> SessionFixtures.emptyObject
                else -> base(r)
            }
        }
        val reset = PasswordResetStore(h.store, " A@B.co ", counter)
        reset.requestCode()
        assertEquals(PasswordResetStore.Step.code, reset.step)
        assertEquals(PasswordResetText.sent, reset.message)
        assertTrue(h.server.requests.single { it.path == "/auth/v1/recover" }.bodyText.contains("a@b.co"))
        reset.verifyCode("12-34")
        assertEquals(PasswordResetText.invalidCode, reset.message)
        assertEquals(0, h.server.count("/auth/v1/verify"), "6자리 미만은 왕복 전에 거른다")
        reset.verifyCode("123 456")
        assertEquals(PasswordResetStore.Step.newPassword, reset.step)
        reset.submitNewPassword("short")
        assertEquals(PasswordResetText.shortPassword, reset.message)
        reset.submitNewPassword("longer1")
        advanceUntilIdle()
        assertEquals(PasswordResetStore.Phase.done, reset.phase)
        assertEquals(SessionPhase.SignedIn, h.store.phase)
        assertEquals("recovery-access", h.vaultAccess)
        assertEquals("Bearer recovery-access", h.server.requests.single { it.path == "/auth/v1/user" }.authorization)
    }

    /** '지금' 탭 무소속 카드: 401 이면 세션 갱신 재시도를 거쳐 합류하고 onTeamSettled 를 부른다(역할은 지어내지 않는다 — 다시 읽는 쪽 몫). */
    @Test
    fun teamJoinStoreRetriesThroughSessionAndSettles() = runTest {
        val h = SessionHarness(this) { r ->
            when {
                r.rpcName == "join_team" ->
                    if (r.authorization == "Bearer access-0") SessionFixtures.jwtExpired
                    else Reply.Json("""[{"team_id":"team-9","name":"구름팀","weekly_goal_hours":40}]""")
                r.path == "/auth/v1/token" -> auth("access-1", "r1")
                else -> base(r)
            }
        }
        h.seed(access = "access-0", refresh = "r0")
        h.store.launch()
        advanceUntilIdle()
        val team = TeamJoinStore(SessionContext(h.store))
        var settled = 0
        team.onTeamSettled = { settled += 1 }
        assertNull(team.submit())
        assertEquals(SignUpText.codeUnverified, team.notice)
        team.form.teamCode.value = "abc-123"
        team.form.previewTeamCode().join()
        assertEquals("팀 구름팀 · 3명 · 주 40시간", team.previewLine?.text)
        team.submit()!!.join()
        assertEquals(1, settled)
        assertFalse(team.isSubmitting)
        assertEquals(1, h.server.count("/auth/v1/token"), "401 → 조정자 갱신 1회")
        assertTrue(h.server.requests.filter { it.rpcName == "join_team" }.all { it.bodyText.contains("ABC123") }, "코드는 정규화해 싣는다")
    }

    // ------------------------------------------------------------------ 늦은 응답 · 경합 가드(6차 검증 V20~V23)
    // 늦은 응답은 문(Gate)으로 붙잡고 runCurrent 로만 움직인다 — advanceUntilIdle 이면 붙잡힌 요청이 HttpTimeout(30초)에 죽어
    // 응답이 끝내 도착하지 않고, 가드를 지워도 초록이 된다(M2 실측과 같은 함정).

    /** BaseSignUpTests.previewRaceKeepsLatest: 먼저 보낸 미리보기의 늦은 응답이 최신 결과를 덮지 않는다(마지막 요청 우선). */
    @Test
    fun previewRaceKeepsLatest() = runTest {
        val gate = CompletableDeferred<Unit>()
        val h = SessionHarness(this) { r ->
            if (r.rpcName == "lookup_team_by_code") {
                if (r.bodyText.contains("AAAA1111")) {
                    Reply.Gate(gate, Reply.Json("""[{"team_id":"team-a","name":"A팀","weekly_goal_hours":40,"member_count":2}]"""))
                } else {
                    Reply.Json("""[{"team_id":"team-b","name":"B팀","weekly_goal_hours":50,"member_count":4}]""")
                }
            } else base(r)
        }
        val store = SignUpStore(h.store)
        store.teamForm.teamCode.value = "AAAA1111"
        val first = store.previewTeamCode()
        runCurrent()
        assertEquals(SignUpText.previewChecking, store.teamForm.joinPreviewMessage.value)
        assertFalse(first.isCompleted, "A 응답은 문에 붙잡혀 있다")

        store.teamForm.teamCode.value = "BBBB2222"
        store.previewTeamCode().join()
        assertEquals("B팀", store.teamForm.joinPreview.value?.name)
        assertEquals("", store.teamForm.joinPreviewMessage.value)

        gate.complete(Unit)
        first.join()
        assertEquals(2, h.server.count("/rest/v1/rpc/lookup_team_by_code"), "A 응답이 실제로 도착했다")
        assertEquals("B팀", store.teamForm.joinPreview.value?.name, "늦게 온 A 응답이 최신 B 를 덮었다")
        assertEquals("", store.teamForm.joinPreviewMessage.value)
    }

    /** BasePasswordResetTests.staleResponseIgnoredAfterCancel: 화면을 떠난(cancel) 뒤 도착한 발송 응답은 상태를 바꾸지 않는다. */
    @Test
    fun resetSendResponseAfterCancelChangesNothing() = runTest {
        val gate = CompletableDeferred<Unit>()
        val h = SessionHarness(this) { r -> if (r.path == "/auth/v1/recover") Reply.Gate(gate, SessionFixtures.emptyObject) else base(r) }
        val reset = PasswordResetStore(h.store, "a@b.co", counter)
        val request = launch { reset.requestCode() }
        runCurrent()
        assertEquals(PasswordResetStore.Phase.sending, reset.phase)
        reset.cancel()
        assertEquals(PasswordResetStore.Phase.enterEmail, reset.phase)
        gate.complete(Unit)
        request.join()
        runCurrent()
        assertEquals(1, h.server.count("/auth/v1/recover"), "발송 응답이 실제로 도착했다")
        assertEquals(PasswordResetStore.Phase.enterEmail, reset.phase)
        assertNull(reset.message)
        assertEquals(0, reset.resendSeconds)
    }

    /**
     * BaseSignUpConfirmTests.leavingScreenDropsPendingWorkNotTheAccount: 화면을 떠나도 계정은 미확인으로 남고(단계·주소 그대로)
     * 카운트다운만 끊긴다 · 늦게 온 verify 응답이 사용자를 로그인시키지 않는다(팀 합류도 하지 않는다).
     */
    @Test
    fun lateSignUpVerifyAfterLeavingDoesNotSignIn() = runTest {
        val gate = CompletableDeferred<Unit>()
        val h = SessionHarness(this) { r -> confirmRoutes(r, gate) }
        val store = SignUpStore(h.store)
        store.teamCode()
        store.fill(email = "Member@Example.com")
        store.submit()!!.join()
        assertEquals(SignUpStore.Stage.ConfirmCode, store.stage)

        val verifying = launch { store.verifyCode("123456") }
        runCurrent()
        assertEquals(1, h.server.count("/auth/v1/verify"))
        store.cancelPendingWork()
        assertEquals(SignUpStore.Stage.ConfirmCode, store.stage, "단계는 그대로")
        assertEquals("member@example.com", store.confirmSentEmail)

        gate.complete(Unit)
        verifying.join()
        runCurrent()
        assertFalse(h.store.isSignedIn, "닫은 화면의 늦은 응답이 그 사람을 로그인시켰다")
        assertNull(h.store.session)
        assertNull(store.createdSession)
        assertEquals(0, h.server.count("/rest/v1/rpc/join_team"))
        assertNull(h.vaultAccess)
    }

    /** 같은 가드의 둘째 조건: verify 가 떠 있는 사이 **다른 로그인**이 들어왔으면 늦게 온 세션을 버린다(팀 합류 0 · 들어온 세션 그대로). 원본 없음. */
    @Test
    fun lateSignUpVerifyAfterAnotherSignInIsDropped() = runTest {
        val gate = CompletableDeferred<Unit>()
        val h = SessionHarness(this) { r -> confirmRoutes(r, gate) }
        val store = SignUpStore(h.store)
        store.teamCode()
        store.fill(email = "Member@Example.com")
        store.submit()!!.join()
        val verifying = launch { store.verifyCode("123456") }
        runCurrent()
        h.store.signIn("other@b.co", "pw")
        assertEquals("u-other", h.store.userID)
        gate.complete(Unit)
        verifying.join()
        runCurrent()
        assertEquals("u-other", h.store.userID)
        assertEquals("other-access", h.vaultAccess)
        assertNull(store.createdSession, "늦게 온 가입 세션을 쥐었다")
        assertEquals(0, h.server.count("/rest/v1/rpc/join_team"), "버려야 할 세션으로 팀에 합류했다")
    }

    /**
     * NowTeamJoinTests.doubleTapAndLateJoinAfterReset: 도는 중에 또 누르면 왕복이 겹치지 않고, 세대가 바뀐 뒤(reset) 도착한 **성공** 응답도
     * 화면을 바꾸지 않는다(onTeamSettled 0). 둘째 판: reset 없이 로그아웃만 일어나도(계정 세대) 늦은 성공은 버린다.
     * (NowTeamJoinTests:148 의 '늦은 소속 조회' 는 지금 탭 스토어의 새로고침 세대라 W2-b 몫이다.)
     */
    @Test
    fun lateTeamJoinSuccessAfterResetOrSignOutIsDropped() = runTest {
        for (variant in listOf("reset", "signOut")) {
            val gate = CompletableDeferred<Unit>()
            val h = SessionHarness(this) { r ->
                when {
                    r.rpcName == "join_team" -> Reply.Gate(gate, Reply.Json("""[{"team_id":"team-9","name":"구름팀","weekly_goal_hours":40}]"""))
                    r.rpcName == "unregister_device" -> SessionFixtures.unregistered
                    r.path == "/auth/v1/logout" -> SessionFixtures.emptyObject
                    else -> base(r)
                }
            }
            h.seed(access = "access-0", refresh = "r0")
            h.store.launch()
            advanceUntilIdle()
            val team = TeamJoinStore(SessionContext(h.store))
            var settled = 0
            team.onTeamSettled = { settled += 1 }
            team.form.teamCode.value = "abc-123"
            team.form.previewTeamCode().join()
            val task = team.submit()!!
            runCurrent()
            assertEquals(1, h.server.count("/rest/v1/rpc/join_team"), variant)
            assertNull(team.submit(), "$variant: 도는 중에 또 눌러 왕복이 겹쳤다")
            assertTrue(team.isSubmitting, variant)
            when (variant) {
                "reset" -> {
                    team.reset()
                    assertFalse(team.isSubmitting)
                    assertEquals("", team.form.teamCode.value, "앞 사람이 친 코드가 남았다")
                    assertNull(team.form.joinPreview.value)
                }
                else -> {
                    launch { h.store.signOut() }
                    runCurrent()
                    assertEquals(1, h.store.generation)
                }
            }
            gate.complete(Unit)
            task.join()
            runCurrent()
            assertEquals(1, h.server.count("/rest/v1/rpc/join_team"), "$variant: 겹쳐 나간 합류가 있다")
            assertEquals(0, settled, "$variant: 세대가 바뀐 뒤 도착한 합류 성공이 화면을 팀으로 바꿨다")
            assertNull(team.notice, variant)
        }
    }

    /** 가입 확인 서버: 세션 없는 가입(코드 화면) · verify 는 문 뒤 · 다른 계정의 비밀번호 로그인. */
    private fun confirmRoutes(r: RecordedRequest, gate: CompletableDeferred<Unit>): Reply? = when {
        r.path == "/auth/v1/signup" -> Reply.Json("""{"user":{"id":"u-new","identities":[{"id":"i1"}]}}""")
        r.path == "/auth/v1/verify" -> Reply.Gate(gate, auth("verified-access", "verified-refresh", "u-new"))
        r.path == "/auth/v1/token" -> auth("other-access", "other-refresh", "u-other")
        r.rpcName == "join_team" -> Reply.Json("""[{"team_id":"team-9","name":"구름팀","weekly_goal_hours":40}]""")
        else -> base(r)
    }

    private suspend fun SignUpStore.teamCode() {
        teamForm.teamCode.value = "abc123"
        teamForm.performPreviewTeamCode()
    }
}
