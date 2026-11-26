// 계약: server-contract.md §3-1(my_account.providers · delete_my_account · Edge account-delete-apple) · §13-1 #4·#5 · ◇40 · WBS WP-16(계정 삭제 소셜 갈래)
// (Kotlin 전용 — Swift 골든 없음)
// 〔판 10 WP-16〕 계정 삭제 소셜 갈래: 'email' 없는 계정은 비밀번호 길이 요청 없이 SocialReauthRequired → 그 공급자 재로그인 → 같은 사람이면
//   사진 둘 → (애플이면 연결 끊기 — 최선 노력, 막지 않음) → delete_my_account(재로그인 토큰) → 로컬 정리. 다른 사람 · 취소면 지우지 않는다.
package com.yehsung.aingcheck.core.session

import com.yehsung.aingcheck.core.net.SocialProvider
import com.yehsung.aingcheck.core.session.SessionFixtures.membershipOK
import com.yehsung.aingcheck.core.session.SessionFixtures.registerOK
import com.yehsung.aingcheck.core.session.SessionFixtures.releaseOK
import com.yehsung.aingcheck.core.session.social.SocialReauthOutcome
import com.yehsung.aingcheck.core.wire.SupabaseSession
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class SessionSocialDeletionTest {
    private val folderURL = "https://golden.invalid/storage/v1/object/public/avatars/user-1/0ld00000-0000-4000-8000-000000000000.jpg"

    private class Server(var providers: String) {
        var apple: Reply = Reply.Json("""{"status":"ok"}""")
        /** 〔서버 G11〕 discard_reauth_account 답(null = 경로 없음 — 부르면 '경로 없는 요청'으로 빨강). */
        var discard: Reply? = null
        /** 비밀번호 재인증이 돌려주는 계정(기본 = 지금 계정). */
        var passwordUser: String = "user-1"
        fun route(r: RecordedRequest): Reply? = when {
            r.rpcName == "client_release" -> releaseOK
            r.rpcName == "register_device_fcm" -> registerOK
            r.path == "/rest/v1/memberships" -> membershipOK
            r.rpcName == "my_account" -> Reply.Json("""{"status":"ok","user_id":"user-1","providers":$providers}""")
            r.path == "/functions/v1/account-delete-apple" -> apple
            r.rpcName == "discard_reauth_account" -> discard
            r.method == "DELETE" && r.path.startsWith("/storage/v1/object/avatars/") -> SessionFixtures.emptyObject
            r.method == "GET" && r.path == "/rest/v1/profiles" -> Reply.Json("""[{"avatar_url":"https://golden.invalid/storage/v1/object/public/avatars/user-1/0ld00000-0000-4000-8000-000000000000.jpg"}]""")
            r.rpcName == "delete_my_account" -> Reply.Json("null")
            r.path == "/auth/v1/logout" -> SessionFixtures.emptyObject
            r.path == "/auth/v1/token" && r.queryValue("grant_type") == "password" -> SessionFixtures.auth("pw-access", "pw-refresh", passwordUser)
            else -> null
        }
    }

    private suspend fun TestScope.signedIn(server: Server): SessionHarness {
        val h = SessionHarness(this, route = server::route)
        h.server.serverMode = TestServerMode.group
        h.seed(access = "access-0", refresh = "r0")
        h.store.launch()
        advanceUntilIdle()
        return h
    }

    private fun keys(requests: List<RecordedRequest>): List<String> = requests.map { r -> "${r.method} ${r.rpcName?.let { "rpc/$it" } ?: r.path}" }

    private val reauthAs: (String) -> suspend (SocialProvider) -> SocialReauthOutcome = { user ->
        { _ -> SocialReauthOutcome.Reauthenticated(SupabaseSession("social-fresh", "social-refresh", user)) }
    }

    // 없으면: 소셜만 계정이 비밀번호 칸에 막혀 계정을 못 지운다(Play 계정 삭제 정책) · 비밀번호 로그인이 헛나간다.
    @Test
    fun socialOnlyAccountSkipsThePasswordPathAndDeletesWithTheFreshToken() = runTest {
        val h = signedIn(Server("""["google"]"""))
        assertEquals(AccountDeletionMethod.Password, h.store.accountDeletionMethod, "읽기 전에는 판 9 그대로")
        assertEquals(AccountDeletionMethod.Social(SocialProvider.GOOGLE, revokesApple = false), h.store.loadAccountDeletionMethod())
        val before = h.server.requests.size
        assertEquals(AccountDeletionOutcome.Failed(AccountDeletionFailure.SocialReauthRequired), h.store.deleteAccount("pw"))
        assertEquals(before, h.server.requests.size, "비밀번호 재인증이 나가지 않는다")
        var asked: SocialProvider? = null
        val outcome = h.store.deleteSocialAccount { p -> asked = p; reauthAs("user-1")(p) }
        advanceUntilIdle()
        assertEquals(AccountDeletionOutcome.Deleted, outcome)
        assertEquals(SocialProvider.GOOGLE, asked)
        val after = h.server.requests.drop(before)
        assertEquals(
            listOf(
                "DELETE /storage/v1/object/avatars/user-1.jpg",
                "GET /rest/v1/profiles",
                "DELETE /storage/v1/object/avatars/user-1/0ld00000-0000-4000-8000-000000000000.jpg",
                "POST rpc/delete_my_account",
            ),
            keys(after),
        )
        assertEquals(listOf("Bearer social-fresh"), after.map { it.authorization }.distinct(), "모두 재로그인 토큰")
        assertEquals(SessionPhase.SignedOut, h.store.phase)
        h.assertClean()
    }

    // 애플: 사진 둘 → 연결 끊기(최선 노력) → delete_my_account. 함수의 어떤 답도 삭제를 막지 않는다 — 안드로이드는 함수가 요구하는 애플 코드가 없어
    // 운영 함수는 `{}` 에 400 invalid 를 준다(서버 초안 README). 함수가 탈퇴까지 마쳤다고 하면(deleted:true) delete_my_account 를 다시 부르지 않는다.
    // 없으면: 함수가 올라간 날부터 애플 계정은 안드로이드에서 영영 못 지운다(Play 계정 삭제 정책) · 지워진 계정에 RPC 가 나가 실패로 보인다.
    @Test
    fun appleRevokeIsBestEffortAndNeverBlocksDeletion() = runTest {
        val photos = listOf(
            "DELETE /storage/v1/object/avatars/user-1.jpg",
            "GET /rest/v1/profiles",
            "DELETE /storage/v1/object/avatars/user-1/0ld00000-0000-4000-8000-000000000000.jpg",
            "POST /functions/v1/account-delete-apple",
        )
        for ((reply, callsRpc) in listOf(
            Reply.Json("""{"status":"ok","apple_revoked":true,"deleted":true}""") to false,
            Reply.Json("""{"status":"ok"}""") to true,
            Reply.Json("""{"code":"NOT_FOUND","message":"Requested function was not found"}""", 404) to true,
            Reply.Json("""{"status":"invalid"}""", 400) to true,
            Reply.Json("""{"status":"not_configured"}""", 500) to true,
            SessionFixtures.serverDown to true,
        )) {
            val server = Server("""["apple"]""").also { it.apple = reply }
            val h = signedIn(server)
            assertEquals(AccountDeletionMethod.Social(SocialProvider.APPLE, revokesApple = true), h.store.loadAccountDeletionMethod())
            val before = h.server.requests.size
            val outcome = h.store.deleteSocialAccount(reauthAs("user-1"))
            advanceUntilIdle()
            val after = h.server.requests.drop(before)
            assertEquals(AccountDeletionOutcome.Deleted, outcome, "$reply")
            assertEquals(if (callsRpc) photos + "POST rpc/delete_my_account" else photos, keys(after), "$reply")
            assertEquals(listOf("Bearer social-fresh"), after.map { it.authorization }.distinct(), "모두 재로그인 토큰")
            assertEquals("{}", after.single { it.path == "/functions/v1/account-delete-apple" }.bodyText)
            assertEquals(SessionPhase.SignedOut, h.store.phase)
            h.assertClean()
        }
    }

    // 없으면: 다른 구글 계정으로 들어온 세션의 토큰으로 delete_my_account 가 나가 **그 계정**이 지워진다.
    @Test
    fun anotherAccountOrCancelledReauthDeletesNothing() = runTest {
        val server = Server("""["google"]""").also { it.discard = Reply.Json("""{"status":"discarded"}""") }
        val h = signedIn(server)
        h.store.loadAccountDeletionMethod()
        val before = h.server.requests.size
        assertEquals(AccountDeletionOutcome.Failed(AccountDeletionFailure.SocialAccountMismatch), h.store.deleteSocialAccount(reauthAs("user-2")))
        advanceUntilIdle()
        assertEquals(listOf("POST rpc/discard_reauth_account", "POST /auth/v1/logout"), keys(h.server.requests.drop(before)))
        assertEquals(listOf("Bearer social-fresh"), h.server.requests.drop(before).map { it.authorization }.distinct())
        val mid = h.server.requests.size
        assertEquals(
            AccountDeletionOutcome.Failed(AccountDeletionFailure.SocialReauthCancelled),
            h.store.deleteSocialAccount { SocialReauthOutcome.Cancelled },
        )
        assertEquals(
            AccountDeletionOutcome.Failed(AccountDeletionFailure.ReauthRejected("애플 로그인을 마치지 못했어요 · 다시 시도해 주세요")),
            h.store.deleteSocialAccount { SocialReauthOutcome.Failed("애플 로그인을 마치지 못했어요 · 다시 시도해 주세요") },
        )
        assertEquals(mid, h.server.requests.size)
        assertEquals(SessionPhase.SignedIn, h.store.phase)
        h.assertClean()
    }

    // 〔서버 G11 · 대표 #d_AA6lS3Yjfs7e · 아이폰 31765aef otherSocialIDDiscardsThenSignsOut〕 다른 구글 · 애플 ID 로 다시 확인하면 그 세션 토큰으로
    // discard_reauth_account({}) → 답과 상관없이(지움 · 남김 · unauthorized · 404 함수 없음 · 5xx · 망 끊김) 그 세션만 logout?scope=local → '다른 계정'.
    // 애플이어도 account-delete-apple 은 부르지 않는다(다른 ID 의 토큰으로 철회하지 않는다). 지금 계정 · 그 계정 둘 다 지우지 않는다.
    // 없으면: GoTrue 가 방금 만든 빈 계정이 가입 대기 사람으로 남거나 · 서버 답에 따라 세션이 안 닫히거나 · 다른 ID 의 애플 연결을 끊는다.
    @Test
    fun otherSocialIDAsksTheServerToDiscardThenClosesOnlyThatSession() = runTest {
        val answers = listOf(
            Reply.Json("""{"status":"discarded"}"""),
            Reply.Json("""{"status":"kept","reason":"not_fresh"}"""),
            Reply.Json("""{"status":"unauthorized"}"""),
            SessionFixtures.pgrst202,
            SessionFixtures.serverDown,
            Reply.Offline,
        )
        for (providers in listOf("""["google"]""", """["apple"]""")) for (answer in answers) {
            val server = Server(providers).also { it.discard = answer }
            val h = signedIn(server)
            h.store.loadAccountDeletionMethod()
            val before = h.server.requests.size
            val outcome = h.store.deleteSocialAccount(reauthAs("fresh-empty-uid"))
            advanceUntilIdle()
            val after = h.server.requests.drop(before)
            assertEquals(AccountDeletionOutcome.Failed(AccountDeletionFailure.SocialAccountMismatch), outcome, "$providers $answer")
            assertEquals(listOf("POST rpc/discard_reauth_account", "POST /auth/v1/logout"), keys(after), "$providers $answer")
            assertEquals(listOf("Bearer social-fresh"), after.map { it.authorization }.distinct(), "지워 달라는 것도 닫는 것도 다시 확인 세션 토큰으로")
            assertEquals("{}", after.first().bodyText.trim())
            assertEquals("local", after.last().queryValue("scope"))
            assertEquals(SessionPhase.SignedIn, h.store.phase, "지금 계정은 그대로")
            assertTrue(after.none { it.rpcName == "delete_my_account" || it.path.startsWith("/functions/") || it.method == "DELETE" })
            h.assertClean()
        }
    }

    // 다시 확인 중에 세대가 바뀌어도(그 사이 만료 · 로그아웃) 다른 ID 면 지워 달라기는 한다(아이폰과 같다) — 그 뒤 '다시 로그인해 주세요'.
    @Test
    fun otherSocialIDAfterTheSessionEndedStillDiscards() = runTest {
        val server = Server("""["google"]""").also { it.discard = Reply.Json("""{"status":"discarded"}""") }
        val h = signedIn(server)
        h.store.loadAccountDeletionMethod()
        val before = h.server.requests.size
        val outcome = h.store.deleteSocialAccount { _ ->
            h.store.expireSession()
            SocialReauthOutcome.Reauthenticated(SupabaseSession("social-fresh", "social-refresh", "fresh-empty-uid"))
        }
        advanceUntilIdle()
        assertEquals(AccountDeletionOutcome.Failed(AccountDeletionFailure.NotSignedIn), outcome)
        assertEquals(listOf("POST rpc/discard_reauth_account", "POST /auth/v1/logout"), keys(h.server.requests.drop(before).filter { it.authorization == "Bearer social-fresh" }))
        assertTrue(h.server.requests.drop(before).none { it.rpcName == "delete_my_account" })
        h.assertClean()
    }

    // 메일 계정(소셜이 이어져 있어도)은 비밀번호 길 그대로 — 애플이 이어졌으면 그 길도 연결을 끊는다. my_account 가 없으면 JWT 로 가른다.
    @Test
    fun emailAccountsKeepThePasswordPath() = runTest {
        val h = signedIn(Server("""["email","apple"]"""))
        assertEquals(AccountDeletionMethod.Password, h.store.loadAccountDeletionMethod())
        val before = h.server.requests.size
        assertEquals(AccountDeletionOutcome.Deleted, h.store.deleteAccount("pw"))
        advanceUntilIdle()
        val after = keys(h.server.requests.drop(before))
        assertEquals("POST /auth/v1/token", after.first())
        assertEquals(listOf("POST /functions/v1/account-delete-apple", "POST rpc/delete_my_account"), after.takeLast(2), "사진 뒤 · RPC 앞에서 한 번")
        assertEquals(AccountDeletionOutcome.Failed(AccountDeletionFailure.NotSignedIn), h.store.deleteSocialAccount(reauthAs("user-1")))
        h.assertClean()
    }

    // 〔WP-20 다시 뽑기 3 · 안전〕 메일 + 구글이 이어진 계정(진짜 메일 계정)은 소셜 길로 가지 않는다(공용 층 `AccountProviders.isSocialOnly`), 그리고
    // 비밀번호 재인증이 **다른 계정**을 가리키면(로그인 칸에 남은 다른 메일) 지우지 않는다 — 재인증 세션만 닫는다(맥 deleteMyAccount 와 같다).
    // 없으면: 그 다른 계정의 새 토큰으로 사진 · delete_my_account 가 나가 **그 계정**이 지워진다(지금 로그인한 계정은 그대로).
    @Test
    fun passwordReauthForAnotherAccountDeletesNothing() = runTest {
        val server = Server("""["email","google"]""").also { it.passwordUser = "user-2" }
        val h = signedIn(server)
        assertEquals(AccountDeletionMethod.Password, h.store.loadAccountDeletionMethod(), "메일 + 구글 = 비밀번호 길")
        val before = h.server.requests.size
        assertEquals(AccountDeletionOutcome.Failed(AccountDeletionFailure.AccountMismatch), h.store.deleteAccount("pw"))
        advanceUntilIdle()
        val after = h.server.requests.drop(before)
        // 〔11-27〕 discard_reauth_account 도 부르지 않는다 — 메일 로그인은 새 계정을 만들지 않는다(아이폰 31765aef 와 같다 · 경로가 없어 부르면 빨강).
        assertEquals(listOf("POST /auth/v1/token", "POST /auth/v1/logout"), keys(after), "사진 · RPC · 애플 끊기 · 지워 달라기 없이 재인증 세션만 닫는다")
        assertEquals("Bearer pw-access", after.last().authorization)
        assertEquals(SessionPhase.SignedIn, h.store.phase, "지금 계정은 그대로")
        // 기준선: 같은 계정이면 그대로 지운다(이 시험이 비밀번호 길 자체를 막아 초록이 되지 않게).
        server.passwordUser = "user-1"
        assertEquals(AccountDeletionOutcome.Deleted, h.store.deleteAccount("pw"))
        advanceUntilIdle()
        assertEquals(SessionPhase.SignedOut, h.store.phase)
        h.assertClean()
    }

    @Test
    fun missingMyAccountFallsBackToTheTokenClaim() = runTest {
        val server = object {
            fun route(r: RecordedRequest): Reply? = when {
                r.rpcName == "client_release" -> releaseOK
                r.rpcName == "register_device_fcm" -> registerOK
                r.path == "/rest/v1/memberships" -> membershipOK
                r.rpcName == "my_account" -> SessionFixtures.pgrst202
                else -> null
            }
        }
        val h = SessionHarness(this, route = server::route)
        @OptIn(kotlin.io.encoding.ExperimentalEncodingApi::class)
        val payload = kotlin.io.encoding.Base64.Default.encode("""{"sub":"user-1","exp":4102444800,"app_metadata":{"providers":["apple"]}}""".encodeToByteArray())
            .replace('+', '-').replace('/', '_').replace("=", "")
        h.seed(access = "hdr.$payload.sig", refresh = "r0")
        h.store.launch()
        advanceUntilIdle()
        assertEquals(AccountDeletionMethod.Social(SocialProvider.APPLE, revokesApple = true), h.store.loadAccountDeletionMethod())
        assertTrue(h.server.requests.any { it.rpcName == "my_account" })
        h.assertClean()
    }
}
