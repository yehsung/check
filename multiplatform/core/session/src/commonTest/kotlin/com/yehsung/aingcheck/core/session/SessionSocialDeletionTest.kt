// 계약: server-contract.md §3-1(my_account.providers · delete_my_account · Edge account-delete-apple) · §13-1 #4·#5 · ◇40 · WBS WP-16(계정 삭제 소셜 갈래)
// (Kotlin 전용 — Swift 골든 없음)
// 〔판 10 WP-16〕 계정 삭제 소셜 갈래: 'email' 없는 계정은 비밀번호 길이 요청 없이 SocialReauthRequired → 그 공급자 재로그인 → 같은 사람이면
//   (애플이면 연결 끊기 — 404 는 아직 없음) → 사진 둘 → delete_my_account(재로그인 토큰) → 로컬 정리. 다른 사람 · 취소 · 연결 끊기 실패면 지우지 않는다.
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
        fun route(r: RecordedRequest): Reply? = when {
            r.rpcName == "client_release" -> releaseOK
            r.rpcName == "register_device_fcm" -> registerOK
            r.path == "/rest/v1/memberships" -> membershipOK
            r.rpcName == "my_account" -> Reply.Json("""{"status":"ok","user_id":"user-1","providers":$providers}""")
            r.path == "/functions/v1/account-delete-apple" -> apple
            r.method == "DELETE" && r.path.startsWith("/storage/v1/object/avatars/") -> SessionFixtures.emptyObject
            r.method == "GET" && r.path == "/rest/v1/profiles" -> Reply.Json("""[{"avatar_url":"https://golden.invalid/storage/v1/object/public/avatars/user-1/0ld00000-0000-4000-8000-000000000000.jpg"}]""")
            r.rpcName == "delete_my_account" -> Reply.Json("null")
            r.path == "/auth/v1/logout" -> SessionFixtures.emptyObject
            r.path == "/auth/v1/token" && r.queryValue("grant_type") == "password" -> SessionFixtures.auth("pw-access", "pw-refresh")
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

    // 애플: 사진·RPC 앞에서 연결 끊기 · 404 = 아직 없음 → 그대로 · 503 = 지우지 않고(사진도 남김) 재로그인 세션만 닫는다.
    @Test
    fun appleRevokesFirstAndTreats404AsNotYet() = runTest {
        for ((reply, deleted) in listOf(
            Reply.Json("""{"status":"ok"}""") to true,
            Reply.Json("""{"code":"NOT_FOUND","message":"Requested function was not found"}""", 404) to true,
            SessionFixtures.serverDown to false,
        )) {
            val server = Server("""["apple"]""").also { it.apple = reply }
            val h = signedIn(server)
            assertEquals(AccountDeletionMethod.Social(SocialProvider.APPLE, revokesApple = true), h.store.loadAccountDeletionMethod())
            val before = h.server.requests.size
            val outcome = h.store.deleteSocialAccount(reauthAs("user-1"))
            advanceUntilIdle()
            val after = keys(h.server.requests.drop(before))
            assertEquals("POST /functions/v1/account-delete-apple", after.first())
            if (deleted) {
                assertEquals(AccountDeletionOutcome.Deleted, outcome)
                assertEquals("POST rpc/delete_my_account", after.last())
            } else {
                assertEquals(AccountDeletionOutcome.Failed(AccountDeletionFailure.Network), outcome)
                assertEquals(listOf("POST /functions/v1/account-delete-apple", "POST /auth/v1/logout"), after)
                assertEquals(SessionPhase.SignedIn, h.store.phase)
            }
            h.assertClean()
        }
    }

    // 없으면: 다른 구글 계정으로 들어온 세션의 토큰으로 delete_my_account 가 나가 **그 계정**이 지워진다.
    @Test
    fun anotherAccountOrCancelledReauthDeletesNothing() = runTest {
        val h = signedIn(Server("""["google"]"""))
        h.store.loadAccountDeletionMethod()
        val before = h.server.requests.size
        assertEquals(AccountDeletionOutcome.Failed(AccountDeletionFailure.SocialAccountMismatch), h.store.deleteSocialAccount(reauthAs("user-2")))
        advanceUntilIdle()
        assertEquals(listOf("POST /auth/v1/logout"), keys(h.server.requests.drop(before)))
        assertEquals("Bearer social-fresh", h.server.requests.last().authorization)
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

    // 메일 계정(소셜이 이어져 있어도)은 비밀번호 길 그대로 — 애플이 이어졌으면 그 길도 연결을 끊는다. my_account 가 없으면 JWT 로 가른다.
    @Test
    fun emailAccountsKeepThePasswordPath() = runTest {
        val h = signedIn(Server("""["email","apple"]"""))
        assertEquals(AccountDeletionMethod.Password, h.store.loadAccountDeletionMethod())
        val before = h.server.requests.size
        assertEquals(AccountDeletionOutcome.Deleted, h.store.deleteAccount("pw"))
        advanceUntilIdle()
        val after = keys(h.server.requests.drop(before))
        assertEquals(listOf("POST /auth/v1/token", "POST /functions/v1/account-delete-apple"), after.take(2))
        assertEquals("POST rpc/delete_my_account", after.last())
        assertEquals(AccountDeletionOutcome.Failed(AccountDeletionFailure.NotSignedIn), h.store.deleteSocialAccount(reauthAs("user-1")))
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
