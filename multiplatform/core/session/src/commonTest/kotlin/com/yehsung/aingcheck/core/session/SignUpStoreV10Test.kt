// 계약: server-contract.md §3-1(GoTrue signup data:{display_name, age_14:true, terms_version} · check_display_name) · §13-5(새 가입은 구글·애플로만)
//       §13-6 A(legacy 동안 옛 길) · §13-2 ◇39(team_preview) · WBS WP-04 · §1-3 '가입 초대 코드' · A-21 · A-23 (Kotlin 전용 — Swift 골든 없음)
// 〔판 10 WP-04〕 가입 = 계정만: 나이 체크 필수 · 본문에 center 없음 · age_14 는 JSON true · terms_version 실림 · 초대 실패해도 가입 · legacy/group 합류 호출 다름 ·
//   세션이 있으면 확인 메일 단계 없음 · 별명 미리 검사 이유 · social_login 문(false → 이메일 가입 / true → 구글·애플 자리만 + 기존 계정 확인 출구는 산다).
package com.yehsung.aingcheck.core.session

import com.yehsung.aingcheck.core.session.SessionFixtures.auth
import com.yehsung.aingcheck.core.session.SessionFixtures.membershipOK
import com.yehsung.aingcheck.core.session.SessionFixtures.registerOK
import com.yehsung.aingcheck.core.session.SessionFixtures.releaseOK
import com.yehsung.aingcheck.core.session.app.TermsVersion
import com.yehsung.aingcheck.core.session.context.SessionContext
import com.yehsung.aingcheck.core.session.signup.DisplayNameText
import com.yehsung.aingcheck.core.session.signup.SignUpStore
import com.yehsung.aingcheck.core.session.signup.SignUpText
import com.yehsung.aingcheck.core.session.team.TeamJoinForm
import com.yehsung.aingcheck.core.session.team.TeamJoinStore
import com.yehsung.aingcheck.core.wire.models.AppBootstrap
import com.yehsung.aingcheck.core.wire.models.ClientReleaseResponse
import com.yehsung.aingcheck.testkit.mock.PhoneForbiddenCalls
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertIs
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class SignUpStoreV10Test {
    private val legacyPreview = Reply.Json("""[{"team_id":"team-9","name":"구름팀","weekly_goal_hours":40,"member_count":3}]""")
    private val legacyJoin = Reply.Json("""[{"team_id":"team-9","name":"구름팀","weekly_goal_hours":40}]""")
    private val groupPreview = Reply.Json("""{"status":"ok","team":{"name":"구름","member_count":3,"weekly_goal_hours":40,"join_policy":"open","visibility":"public"}}""")

    private fun base(r: RecordedRequest): Reply? = when {
        r.rpcName == "client_release" -> releaseOK
        r.rpcName == "register_device_fcm" -> registerOK
        r.path == "/rest/v1/memberships" -> membershipOK
        else -> null
    }

    private fun SignUpStore.fill(name: String = "구름", age: Boolean = true, terms: Boolean = true) {
        displayName.value = name
        email.value = "new@b.co"
        password.value = "secret1"
        ageConfirmed.value = age
        termsAgreed.value = terms
    }

    /** 일반 쪽 서버 문(로그인 전 = client_release). [socialLogin] 은 features.social_login. */
    private fun SessionHarness.gate(mode: String, socialLogin: Boolean = false) {
        store.serverGate.applyRelease(
            ClientReleaseResponse(status = "ok", platform = "android", minBuild = 1, mode = mode, gate = "off",
                features = AppBootstrap.Features(groupsUi = mode == "group", socialLogin = socialLogin)),
        )
    }

    private fun signUpData(h: SessionHarness): JsonObject =
        Json.parseToJsonElement(h.server.requests.single { it.path == "/auth/v1/signup" }.bodyText).jsonObject["data"]!!.jsonObject

    /** 나이 체크 필수: 체크가 꺼져 있으면 단추가 꺼지고 키보드 제출도 막힌다 — 가입 요청 0. */
    @Test
    fun ageCheckIsRequired() = runTest {
        val h = SessionHarness(this) { r -> base(r) }
        val store = SignUpStore(h.store)
        store.fill(age = false)
        assertFalse(store.canSubmit)
        assertNull(store.submit())
        assertEquals(SignUpText.ageRequired, store.notice)
        store.ageConfirmed.value = true
        store.termsAgreed.value = false
        assertFalse(store.canSubmit)
        assertNull(store.submit())
        assertEquals(SignUpText.termsRequired, store.notice)
        assertEquals(0, h.server.count("/auth/v1/signup"))
    }

    /** 본문: data 는 정확히 {display_name, age_14, terms_version} — center 없음 · age_14 는 JSON 참(글자 "true" 아님) · 약관 판 = 상수(로그인 전). */
    @Test
    fun bodyCarriesAgeAndTermsWithoutCenter() = runTest {
        val h = SessionHarness(this) { r -> if (r.path == "/auth/v1/signup") auth("new-access", "new-refresh", "u-new") else base(r) }
        val store = SignUpStore(h.store)
        store.fill(name = "  구름  ")
        store.submit()!!.join()
        advanceUntilIdle()
        val data = signUpData(h)
        assertEquals(setOf("display_name", "age_14", "terms_version"), data.keys)
        val age = data["age_14"] as JsonPrimitive
        assertFalse(age.isString, "age_14 는 JSON 불(글자 아님)")
        assertEquals(true, age.booleanOrNull)
        assertEquals(TermsVersion.current, data["terms_version"]!!.jsonPrimitive.content)
        assertEquals("2026-12-01", TermsVersion.current)
        assertEquals("구름", data["display_name"]!!.jsonPrimitive.content, "별명은 앞뒤 공백을 뺀다")
        assertEquals(SessionPhase.SignedIn, h.store.phase)
        assertEquals(0, h.server.count("/rest/v1/rpc/join_team") + h.server.count("/rest/v1/rpc/team_join"), "코드가 없으면 합류를 부르지 않는다")
        h.assertClean()
    }

    /** 세션이 온 가입은 확인 메일 단계를 거치지 않는다(코드 화면 0 · 재전송 0). 세션이 없을 때만 코드 화면(SignUpResetTeamTest #8). */
    @Test
    fun sessionResponseSkipsConfirmStage() = runTest {
        val h = SessionHarness(this) { r -> if (r.path == "/auth/v1/signup") auth("new-access", "new-refresh", "u-new") else base(r) }
        val store = SignUpStore(h.store)
        val stages = mutableListOf<SignUpStore.Stage>()
        store.fill()
        store.submit()!!.join()
        stages += store.stage
        advanceUntilIdle()
        assertEquals(listOf<SignUpStore.Stage>(SignUpStore.Stage.Account), stages)
        assertEquals(0, h.server.count("/auth/v1/resend"))
        assertEquals(SessionPhase.SignedIn, h.store.phase)
    }

    /** 초대 실패는 가입을 실패시키지 않는다(A-21): 합류가 500 이어도 세션을 넘기고, 실패는 inviteOutcome 에만 남는다. */
    @Test
    fun inviteFailureStillSignsUp() = runTest {
        val h = SessionHarness(this) { r ->
            when {
                r.path == "/auth/v1/signup" -> auth("new-access", "new-refresh", "u-new")
                r.rpcName == "lookup_team_by_code" -> legacyPreview
                r.rpcName == "join_team" -> Reply.Json("""{"message":"boom"}""", 500)
                else -> base(r)
            }
        }
        val store = SignUpStore(h.store)
        store.teamForm.teamCode.value = "abc123"
        store.performPreviewTeamCode()
        store.fill()
        store.submit()!!.join()
        advanceUntilIdle()
        assertEquals(SessionPhase.SignedIn, h.store.phase)
        assertEquals("new-access", h.vaultAccess)
        assertIs<TeamJoinForm.Outcome.Failed>(store.inviteOutcome)
        assertNull(store.notice, "가입 화면은 이미 내려갔다 — 남길 문구가 없다")
        h.assertClean()
    }

    /**
     * 〔판 10 · WP-13〕 초대 링크로 채운 칸(prefillCode)으로 가입하면 합류를 해 본 **뒤, 로그인 상태가 되기 전에** 알린다(앱 모델이 쥔 링크를 지운다 —
     * 안 지우면 로그인 직후 같은 그룹의 들어가기 시트가 또 뜬다). 결과와 무관(실패해도 알린다). 칸이 비었으면 알리지 않는다(기준선).
     */
    @Test
    fun inviteCodeUseIsAnnouncedBeforeSignIn() = runTest {
        val h = SessionHarness(this) { r ->
            when {
                r.path == "/auth/v1/signup" -> auth("new-access", "new-refresh", "u-new")
                r.rpcName == "lookup_team_by_code" -> legacyPreview
                r.rpcName == "join_team" -> Reply.Json("""{"message":"boom"}""", 500)
                else -> base(r)
            }
        }
        val store = SignUpStore(h.store)
        val signedInWhenTold = mutableListOf<Boolean>()
        store.onInviteCodeUsed = { signedInWhenTold += h.store.isSignedIn }
        // 만들기 모드였어도 링크는 코드 입력으로 돌린다(앞 잔상 없이).
        store.teamForm.isCreateTeamMode.value = true
        store.teamForm.prefillCode("K7Q2M9XA")
        assertFalse(store.teamForm.isCreateTeamMode.value)
        assertEquals("K7Q2M9XA", store.teamForm.teamCode.value)
        assertEquals(1, store.teamForm.prefillSerial.value, "떠 있는 칸이 글을 갈아 끼울 신호")
        store.fill()
        store.submit()!!.join()
        advanceUntilIdle()
        assertEquals(SessionPhase.SignedIn, h.store.phase)
        assertEquals(listOf(false), signedInWhenTold, "합류를 해 본 뒤 · 로그인 전에 한 번")
        assertIs<TeamJoinForm.Outcome.Failed>(store.inviteOutcome)

        // 기준선: 칸이 비면 합류도 알림도 없다.
        val plain = SessionHarness(this) { r -> if (r.path == "/auth/v1/signup") auth("new-access", "new-refresh", "u-new") else base(r) }
        val bare = SignUpStore(plain.store)
        var told = 0
        bare.onInviteCodeUsed = { told += 1 }
        bare.fill()
        bare.submit()!!.join()
        advanceUntilIdle()
        assertEquals(SessionPhase.SignedIn, plain.store.phase)
        assertEquals(0, told)
    }

    /** 미리보기가 '못 찾음'이어도 가입은 된다(A-21 — 판 9 는 코드 미확인이면 가드가 막았다). 칸에 코드가 있으니 합류는 한 번 해 본다. */
    @Test
    fun previewMissDoesNotBlockSignUp() = runTest {
        val h = SessionHarness(this) { r ->
            when {
                r.path == "/auth/v1/signup" -> auth("new-access", "new-refresh", "u-new")
                r.rpcName == "lookup_team_by_code" -> Reply.Json("[]")
                r.rpcName == "join_team" -> Reply.Json("[]")
                else -> base(r)
            }
        }
        val store = SignUpStore(h.store)
        store.teamForm.teamCode.value = "zzzz9999"
        store.performPreviewTeamCode()
        assertEquals(SignUpText.previewMiss, store.previewLine?.text)
        store.fill()
        assertTrue(store.canSubmit)
        store.submit()!!.join()
        advanceUntilIdle()
        assertEquals(SessionPhase.SignedIn, h.store.phase)
        val outcome = assertIs<TeamJoinForm.Outcome.Settled>(store.inviteOutcome)
        assertIs<TeamJoinForm.Settled.Rejected>(outcome.settled)
        h.assertClean()
    }

    /** legacy(켜기 전): 초대 미리보기 · 합류는 옛 RPC(lookup_team_by_code · join_team) — 새 RPC 0회. */
    @Test
    fun legacyInviteUsesOldRpcs() = runTest {
        val h = SessionHarness(this) { r ->
            when {
                r.path == "/auth/v1/signup" -> auth("new-access", "new-refresh", "u-new")
                r.rpcName == "lookup_team_by_code" -> legacyPreview
                r.rpcName == "join_team" -> legacyJoin
                else -> base(r)
            }
        }
        h.gate("legacy")
        val store = SignUpStore(h.store)
        store.teamForm.teamCode.value = "abc-123"
        store.performPreviewTeamCode()
        assertEquals("팀 구름팀 · 3명 · 주 40시간", store.previewLine?.text)
        store.fill()
        store.submit()!!.join()
        advanceUntilIdle()
        assertEquals(1, h.server.count("/rest/v1/rpc/lookup_team_by_code"))
        assertEquals(1, h.server.count("/rest/v1/rpc/join_team"))
        assertEquals(0, h.server.count("/rest/v1/rpc/team_preview") + h.server.count("/rest/v1/rpc/team_join"))
        assertTrue(h.server.requests.single { it.rpcName == "join_team" }.bodyText.contains("ABC123"), "코드는 정규화해 싣는다")
        val outcome = assertIs<TeamJoinForm.Outcome.Settled>(store.inviteOutcome)
        assertIs<TeamJoinForm.Settled.Joined>(outcome.settled)
        h.assertClean()
    }

    /**
     * group(켜는 날부터 · 소셜 문은 아직 꺼진 서버): 초대 미리보기 · 합류는 새 RPC(team_preview anon · team_join) — **금지 그물: join_team ·
     * lookup_team_by_code 0회**(켜는 날 S7 에서 실행권이 거둬진다). 승인제면 requested — 그래도 가입은 이어 간다.
     */
    @Test
    fun groupInviteUsesNewRpcsOnly() = runTest {
        val h = SessionHarness(this) { r ->
            when {
                r.path == "/auth/v1/signup" -> auth("new-access", "new-refresh", "u-new")
                r.rpcName == "team_preview" -> groupPreview
                r.rpcName == "team_join" -> Reply.Json("""{"status":"requested","team_id":"team-9"}""")
                r.rpcName == "lookup_team_by_code" || r.rpcName == "join_team" -> Reply.Json("""{"message":"forbidden in group"}""", 403)
                else -> base(r)
            }
        }
        h.server.serverMode = TestServerMode.group
        h.gate("group")
        val store = SignUpStore(h.store)
        store.teamForm.teamCode.value = "abcd1234"
        store.performPreviewTeamCode()
        assertEquals("그룹 구름 · 3명 · 주 40시간", store.previewLine?.text)
        assertEquals(true, store.previewLine?.isSuccess)
        store.fill()
        store.submit()!!.join()
        advanceUntilIdle()
        assertEquals(SessionPhase.SignedIn, h.store.phase)
        assertEquals(0, h.server.count("/rest/v1/rpc/join_team"), "group 에서 옛 join_team 을 불렀다")
        assertEquals(0, h.server.count("/rest/v1/rpc/lookup_team_by_code"), "group 에서 옛 lookup_team_by_code 를 불렀다")
        val preview = h.server.requests.single { it.rpcName == "team_preview" }
        assertFalse(preview.authorization.contains("new-access"), "미리보기는 로그인 전(anon) — 사용자 토큰 없이")
        assertTrue(preview.bodyText.contains("\"p_code\":\"ABCD1234\""), preview.bodyText)
        val join = h.server.requests.single { it.rpcName == "team_join" }
        assertEquals("Bearer new-access", join.authorization, "합류는 방금 받은 세션으로")
        val outcome = assertIs<TeamJoinForm.Outcome.Settled>(store.inviteOutcome)
        assertEquals(TeamJoinForm.Settled.Requested("team-9"), outcome.settled)
        assertEquals(emptyList(), PhoneForbiddenCalls.violations(h.server.requests))
        h.assertClean()
    }

    /**
     * group 미리보기의 실패 이유(expired · used_up · full → 각자 · not_found · 함수 없음 → '코드를 확인해 주세요').
     * 〔WP-13〕 not_enabled 는 중립 '곧 열려요'(◇39 — 켜기 전엔 어떤 코드에도 not_enabled 라 초대 링크 코드를 틀렸다고 말하지 않는다).
     */
    @Test
    fun groupPreviewFailureReasons() = runTest {
        var reply: Reply = Reply.Json("""{"status":"expired"}""")
        val h = SessionHarness(this) { r -> if (r.rpcName == "team_preview") reply else base(r) }
        h.gate("group")
        val store = SignUpStore(h.store)
        store.teamForm.teamCode.value = "abcd1234"
        for ((r, want) in listOf(
            Reply.Json("""{"status":"expired"}""") to SignUpText.previewExpired,
            Reply.Json("""{"status":"used_up"}""") to SignUpText.previewUsedUp,
            Reply.Json("""{"status":"full"}""") to SignUpText.previewFull,
            Reply.Json("""{"status":"not_found"}""") to SignUpText.previewMiss,
            Reply.Json("""{"status":"not_enabled"}""") to SignUpText.previewNotEnabled,
            SessionFixtures.pgrst202 to SignUpText.previewMiss,
        )) {
            reply = r
            store.performPreviewTeamCode()
            assertEquals(want, store.previewLine?.text, r.toString())
            assertNull(store.teamForm.groupPreview.value)
        }
        // 이름을 가린 그룹(◇39) · 승인제 — 이름 없이 요약하고 한 마디를 단다.
        reply = Reply.Json("""{"status":"ok","team":{"name":null,"name_hidden":true,"member_count":12,"join_policy":"approval"}}""")
        store.performPreviewTeamCode()
        assertEquals("그룹 · 12명 · 승인 뒤 들어가요", store.previewLine?.text)
        assertEquals(0, h.server.count("/rest/v1/rpc/lookup_team_by_code"))
    }

    /** 별명 미리 검사: 이유는 단추 **전에** 선다(줄 · 단추 꺼짐 · 가드) — 금칙어는 가입 요청 0. 칸을 고치면 앞 결과는 사라진다. */
    @Test
    fun nameCheckReasonShowsBeforeButtonAndBlocks() = runTest {
        val h = SessionHarness(this) { r ->
            when {
                r.rpcName == "check_display_name" ->
                    if (r.bodyText.contains("나쁜말")) Reply.Json("""{"status":"forbidden_word"}""") else Reply.Json("""{"status":"ok"}""")
                r.path == "/auth/v1/signup" -> auth("new-access", "new-refresh", "u-new")
                else -> base(r)
            }
        }
        val store = SignUpStore(h.store)
        store.fill(name = "나쁜말 ")
        store.checkDisplayName().join()
        assertEquals(SignUpStore.NameLine(DisplayNameText.forbiddenWord, isError = true), store.nameLine)
        assertFalse(store.canSubmit, "이유가 서면 단추가 꺼진다")
        assertNull(store.submit())
        assertEquals(DisplayNameText.forbiddenWord, store.notice)
        assertEquals(0, h.server.count("/auth/v1/signup"))
        val check = h.server.requests.single { it.rpcName == "check_display_name" }
        assertTrue(check.bodyText.contains("\"p_name\":\"나쁜말\""), "가입 메타와 같은 글자(앞뒤 공백 뺌)로 묻는다: ${check.bodyText}")

        store.displayName.value = "구름"
        assertNull(store.nameLine, "칸을 고치면 앞 이름의 이유는 안 보인다")
        assertTrue(store.canSubmit)
        store.checkDisplayName().join()
        assertEquals(SignUpStore.NameLine(DisplayNameText.available, isError = false), store.nameLine)
        store.submit()!!.join()
        advanceUntilIdle()
        assertEquals(SessionPhase.SignedIn, h.store.phase)
    }

    /** 상태값 넷의 이유 문구(taken · forbidden_word · impersonation · invalid). 모르는 낱말 · 함수 없음 · 망 실패는 줄 없음(막지 않는다). */
    @Test
    fun nameCheckStatusTexts() = runTest {
        var reply: Reply = Reply.Json("{}")
        val h = SessionHarness(this) { r -> if (r.rpcName == "check_display_name") reply else base(r) }
        val store = SignUpStore(h.store)
        store.fill(name = "아잉")
        for ((r, want) in listOf(
            Reply.Json("""{"status":"taken"}""") to DisplayNameText.taken,
            Reply.Json("""{"status":"forbidden_word"}""") to DisplayNameText.forbiddenWord,
            Reply.Json("""{"status":"impersonation"}""") to DisplayNameText.impersonation,
            Reply.Json("""{"status":"invalid"}""") to DisplayNameText.invalid,
        )) {
            reply = r
            store.checkDisplayName().join()
            assertEquals(SignUpStore.NameLine(want, isError = true), store.nameLine, r.toString())
        }
        for (r in listOf(Reply.Json("""{"status":"brand_new"}"""), SessionFixtures.pgrst202, Reply.Offline)) {
            reply = r
            store.checkDisplayName().join()
            assertNull(store.nameLine, r.toString())
            assertTrue(store.canSubmit, "검사 못 함은 막지 않는다: $r")
        }
        assertEquals("이미 쓰고 있는 별명이에요", DisplayNameText.taken)
        assertEquals("쓸 수 없는 말이 들어 있어요", DisplayNameText.forbiddenWord)
        assertEquals("운영자로 오해할 수 있는 별명은 쓸 수 없어요", DisplayNameText.impersonation)
    }

    /** 늦게 온 별명 검사 답(앞 글자)은 최신 결과를 덮지 않는다(마지막 요청 우선). */
    @Test
    fun lateNameCheckIsDropped() = runTest {
        val gate = CompletableDeferred<Unit>()
        val h = SessionHarness(this) { r ->
            if (r.rpcName == "check_display_name") {
                if (r.bodyText.contains("먼저")) Reply.Gate(gate, Reply.Json("""{"status":"taken"}""")) else Reply.Json("""{"status":"ok"}""")
            } else base(r)
        }
        val store = SignUpStore(h.store)
        store.displayName.value = "먼저"
        val first = store.checkDisplayName()
        runCurrent()
        store.displayName.value = "나중"
        store.checkDisplayName().join()
        gate.complete(Unit)
        first.join()
        assertEquals(SignUpStore.NameCheck.Available("나중"), store.nameCheck)
    }

    /** social_login=false(켜기 전): 이메일 가입 화면 그대로 — 길 email, 머리 '별명과 이메일로'. */
    @Test
    fun socialGateOffKeepsEmailSignUp() = runTest {
        val h = SessionHarness(this) { r -> if (r.path == "/auth/v1/signup") auth("new-access", "new-refresh", "u-new") else base(r) }
        h.gate("legacy", socialLogin = false)
        val store = SignUpStore(h.store)
        assertEquals(SignUpStore.Path.email, store.path)
        assertEquals(SignUpText.subtitleAccount, store.headline)
        store.fill()
        assertTrue(store.canSubmit)
        store.submit()!!.join()
        assertEquals(1, h.server.count("/auth/v1/signup"))
    }

    /**
     * social_login=true(켜는 날부터 — §13-5): 길 social, 머리 '구글이나 애플로' · 이메일 가입은 단추가 없고 키보드 제출도 가드가 막는다(요청 0).
     * 기존 미확인 이메일 계정의 코드 확인 출구는 그대로 산다. 서버 문 값이 없으면(받은 적 없음) 켜기 전 화면.
     */
    @Test
    fun socialGateOnShowsOnlySocialPath() = runTest {
        val h = SessionHarness(this) { r -> if (r.path == "/auth/v1/resend") SessionFixtures.emptyObject else base(r) }
        val store = SignUpStore(h.store)
        assertEquals(SignUpStore.Path.email, store.path, "받은 적 없음 = 꺼짐")
        h.gate("group", socialLogin = true)
        assertEquals(SignUpStore.Path.social, store.path)
        assertEquals(SignUpStore.Path.social, SignUpStore.pathFor(h.store.serverGate.state))
        assertEquals(SignUpText.subtitleSocial, store.headline)
        store.fill()
        assertFalse(store.canSubmit, "이메일 가입 단추는 켜지지 않는다")
        assertNull(store.submit())
        assertEquals(SignUpText.emailSignUpClosed, store.notice)
        assertEquals(0, h.server.count("/auth/v1/signup"))

        store.beginConfirmation("old@b.co")
        assertEquals(SignUpStore.Stage.ConfirmCode, store.stage, "기존 미확인 계정의 출구는 산다")
        assertEquals(1, h.server.count("/auth/v1/resend"))

        // 되돌리기(switch_off)로 문이 다시 꺼지면 다음 읽기부터 이메일 가입.
        h.gate("legacy", socialLogin = false)
        assertEquals(SignUpStore.Path.email, store.path)
    }

    /** 최상위 `social_login`(◇42 전 초안 꼴)도 로그인 전 문으로 읽는다 — features 칸이 없을 때만. */
    @Test
    fun topLevelSocialLoginFallback() = runTest {
        val h = SessionHarness(this) { r -> base(r) }
        h.store.serverGate.applyRelease(ClientReleaseResponse(status = "ok", platform = "android", mode = "group", socialLogin = true))
        assertEquals(SignUpStore.Path.social, SignUpStore(h.store).path)
        assertNotNull(h.store.serverGate.state.release)
    }

    /**
     * group 의 '지금' 탭 무소속 카드(화면 문은 지금 탭 WP 몫 — 그 전의 안전망): 옛 팀 만들기는 왕복 없이 거절하고 **그 이유를 카드 줄에 세운다**
     * (만들기 칸에는 코드 줄이 없어 폼 줄만 바꾸면 단추가 아무 일도 안 한 것처럼 보인다). 승인 요청 보냄은 안내색(noticeIsError=false).
     */
    @Test
    fun groupNowCardCreateRefusalIsVisible() = runTest {
        val h = SessionHarness(this) { r ->
            when {
                r.rpcName == "team_preview" -> groupPreview
                r.rpcName == "team_join" -> Reply.Json("""{"status":"requested","team_id":"team-9"}""")
                else -> base(r)
            }
        }
        h.server.serverMode = TestServerMode.group
        h.seed(access = "access-0", refresh = "r0")
        h.store.launch()
        advanceUntilIdle()
        assertTrue(h.store.serverGate.state.isGroupMode)
        val team = TeamJoinStore(SessionContext(h.store))
        team.toggleCreateTeamMode()
        team.form.createTeamName.value = "새 그룹"
        team.submit()!!.join()
        assertEquals(SignUpText.createUnavailable, team.notice, "만들기 칸에서 거절 이유가 안 보인다")
        assertTrue(team.noticeIsError)
        assertEquals(0, h.server.count("/rest/v1/rpc/create_team") + h.server.count("/rest/v1/rpc/team_create"), "group 에서 옛 만들기 왕복이 나갔다")

        team.toggleCreateTeamMode()
        assertNull(team.notice)
        team.form.teamCode.value = "abcd1234"
        team.form.previewTeamCode().join()
        team.submit()!!.join()
        assertEquals(SignUpText.joinRequested, team.notice)
        assertFalse(team.noticeIsError, "승인 요청 보냄은 오류가 아니다")
        assertEquals(0, h.server.count("/rest/v1/rpc/join_team") + h.server.count("/rest/v1/rpc/lookup_team_by_code"))
    }

    /** 약관 판(A-23): 서버 값이 있으면 그 값, 비었거나 없으면 상수. */
    @Test
    fun termsVersionResolves() {
        assertEquals("2026-12-01", TermsVersion.resolve(null))
        assertEquals("2026-12-01", TermsVersion.resolve("  "))
        assertEquals("2026-12-15", TermsVersion.resolve(" 2026-12-15 "))
    }
}
