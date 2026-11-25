// 계약: server-contract.md §3-1(`/authorize` + `token?grant_type=pkce` → adoptSignedInSession) · §13-6 M · 인계 android-social-login-handoff.md §2 ·
//       WBS WP-16 시험 줄(verifier 한 번 · 늦은 복귀 버림 · 교환 → adopt) (Kotlin 전용 — Swift 골든 없음)
// 〔판 10 WP-16〕 구글·애플 브라우저 로그인 한 번: 로그인마다 새 verifier · 기다리는 로그인 없는 복귀는 버림 · 두 번째 복귀 버림 · 브라우저를 닫으면 단추 그대로 ·
//   오류 복귀 한 줄 · 교환 → 비밀번호 로그인과 같은 adopt · 덮인 교환은 들이지 않고 닫음 · 삭제 재로그인은 세션을 돌려주기만.
package com.yehsung.aingcheck.core.session

import com.yehsung.aingcheck.core.net.PKCE
import com.yehsung.aingcheck.core.net.SocialProvider
import com.yehsung.aingcheck.core.session.SessionFixtures.membershipOK
import com.yehsung.aingcheck.core.session.SessionFixtures.registerOK
import com.yehsung.aingcheck.core.session.SessionFixtures.releaseOK
import com.yehsung.aingcheck.core.session.social.SocialAuthCallback
import com.yehsung.aingcheck.core.session.social.SocialBrowserLauncher
import com.yehsung.aingcheck.core.session.social.SocialReauthOutcome
import com.yehsung.aingcheck.core.session.social.SocialSignInStore
import com.yehsung.aingcheck.core.session.social.SocialText
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.async
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class SocialSignInStoreTest {
    private class Launcher(var opens: Boolean = true) : SocialBrowserLauncher {
        val urls = mutableListOf<String>()
        override fun open(url: String): Boolean {
            urls += url
            return opens
        }
    }

    /** 로그인마다 다른 32바이트(시험용 — 운영은 SecureRandom). */
    private class Bytes {
        var calls = 0
        fun next(size: Int): ByteArray {
            calls += 1
            return ByteArray(size) { (it * 7 + calls * 31).toByte() }
        }
    }

    private class Server {
        var token: Reply = SessionFixtures.auth("social-access", "social-refresh", userID = "user-9")
        var tokenGate: CompletableDeferred<Unit>? = null
        fun route(r: RecordedRequest): Reply? = when {
            r.rpcName == "client_release" -> releaseOK
            r.rpcName == "register_device_fcm" -> registerOK
            r.rpcName == "unregister_device" -> SessionFixtures.unregistered
            r.path == "/rest/v1/memberships" -> membershipOK
            r.path == "/auth/v1/logout" -> SessionFixtures.emptyObject
            r.path == "/auth/v1/token" && r.queryValue("grant_type") == "pkce" -> tokenGate?.let { Reply.Gate(it, token) } ?: token
            else -> null
        }
    }

    private class Rig(val h: SessionHarness, val launcher: Launcher, val bytes: Bytes, val social: SocialSignInStore)

    private suspend fun TestScope.signedOut(server: Server = Server(), launcher: Launcher = Launcher()): Rig {
        val h = SessionHarness(this, route = server::route)
        h.store.launch()
        advanceUntilIdle()
        assertEquals(SessionPhase.SignedOut, h.store.phase)
        val bytes = Bytes()
        return Rig(h, launcher, bytes, SocialSignInStore(h.store, launcher, bytes::next))
    }

    private fun tokenRequests(h: SessionHarness) = h.server.requests.filter { it.path == "/auth/v1/token" && it.queryValue("grant_type") == "pkce" }

    private fun challengeOf(url: String): String = url.substringAfter("code_challenge=").substringBefore('&')

    // 없으면: 로그인 두 번이 같은 verifier 를 쓰거나(재사용) · 로그인 주소가 서비스 주소가 아닌 박힌 주소로 나간다.
    @Test
    fun eachStartMakesAFreshVerifierAndOpensTheServiceAuthorizeURL() = runTest {
        val r = signedOut()
        assertTrue(r.social.start(SocialProvider.GOOGLE))
        assertTrue(r.social.start(SocialProvider.APPLE))
        assertEquals(2, r.launcher.urls.size)
        assertTrue(r.launcher.urls[0].startsWith("https://golden.invalid/auth/v1/authorize?provider=google&redirect_to=aingcheck%3A%2F%2Fauth%2Fcallback&code_challenge="))
        assertTrue(r.launcher.urls[1].startsWith("https://golden.invalid/auth/v1/authorize?provider=apple&"))
        assertTrue(r.launcher.urls.all { it.endsWith("&code_challenge_method=s256") })
        assertNotEquals(challengeOf(r.launcher.urls[0]), challengeOf(r.launcher.urls[1]))
        assertEquals(2, r.bytes.calls)
        assertEquals(SocialSignInStore.Phase.awaitingBrowser, r.social.phase)
        assertFalse(r.social.isBusy, "브라우저를 기다리는 동안 단추는 켜 둔다")
        r.h.assertClean()
    }

    // 교환 → 비밀번호 로그인과 같은 adopt(금고 · 메일 · 기기 등록). 없으면: 다른 verifier 를 싣거나 세션이 금고에 안 남는다.
    @Test
    fun codeCallbackExchangesOnceWithThatAttemptsVerifierAndAdopts() = runTest {
        val r = signedOut()
        r.social.start(SocialProvider.GOOGLE)
        val expectedVerifier = PKCE.verifier(ByteArray(32) { (it * 7 + 31).toByte() })
        assertEquals(PKCE.challenge(expectedVerifier), challengeOf(r.launcher.urls.single()))
        assertTrue(r.social.handleCallback("aingcheck://auth/callback?code=abc-123"))
        assertTrue(r.social.isBusy)
        // 같은 복귀가 두 번 와도(브라우저 다시 열기 · 중복 Intent) 교환은 한 번.
        assertTrue(r.social.handleCallback("aingcheck://auth/callback?code=abc-123"))
        advanceUntilIdle()
        val token = tokenRequests(r.h).single()
        assertEquals("""{"auth_code":"abc-123","code_verifier":"$expectedVerifier"}""", token.bodyText)
        assertEquals(SessionPhase.SignedIn, r.h.store.phase)
        assertEquals("user-9", r.h.store.userID)
        assertEquals("social-access", r.h.vaultAccess)
        assertEquals("user-9", r.social.signedInAccountFlow.value, "셸이 첫 서버 문을 기다릴 계정")
        assertEquals(SocialSignInStore.Phase.idle, r.social.phase)
        assertNull(r.social.notice)
        // 교환이 끝난 뒤 온 복귀도 버린다(기다리는 로그인이 없다).
        assertTrue(r.social.handleCallback("aingcheck://auth/callback?code=abc-123"))
        advanceUntilIdle()
        assertEquals(1, tokenRequests(r.h).size)
        r.h.assertClean()
    }

    // 없으면: 남이 지어낸 코드로 로그인 CSRF · 브라우저를 닫은 뒤 늦게 온 복귀가 모르는 사이 로그인시킨다.
    @Test
    fun callbacksWithoutAPendingAttemptAreDropped() = runTest {
        val r = signedOut()
        assertTrue(r.social.handleCallback("aingcheck://auth/callback?code=forged"), "복귀 주소는 소비한다(다른 라우트로 넘기지 않는다)")
        r.social.start(SocialProvider.GOOGLE)
        r.social.browserDidReturn()
        assertEquals(SocialSignInStore.Phase.idle, r.social.phase, "브라우저를 닫으면 단추 화면 그대로")
        assertNull(r.social.notice)
        assertTrue(r.social.handleCallback("aingcheck://auth/callback?code=late"))
        advanceUntilIdle()
        assertEquals(0, tokenRequests(r.h).size)
        assertEquals(SessionPhase.SignedOut, r.h.store.phase)
        // 로그인 복귀가 아닌 aingcheck:// 는 넘긴다(지금 탭 · 대결 링크가 그대로 산다).
        assertFalse(r.social.handleCallback("aingcheck://now"))
        assertFalse(r.social.handleCallback("aingcheck://auth/other?code=x"))
        r.h.assertClean()
    }

    // 오류 복귀 한 줄: 사용자 취소 · 서버 한국어 문구 · 그 밖(영어 원문은 안 보인다).
    @Test
    fun errorCallbackShowsOneLine() = runTest {
        val r = signedOut()
        r.social.start(SocialProvider.GOOGLE)
        r.social.handleCallback("aingcheck://auth/callback?error=access_denied&error_description=User+denied")
        assertEquals(SocialText.cancelled(SocialProvider.GOOGLE), r.social.notice)
        assertEquals(SocialSignInStore.Phase.idle, r.social.phase)
        r.social.start(SocialProvider.APPLE)
        assertNull(r.social.notice, "새로 누르면 앞 줄을 지운다")
        r.social.handleCallback("aingcheck://auth/callback#error=server_error&error_description=%EA%B0%80%EC%9E%85%EC%9D%84+%EB%A7%89%EC%95%98%EC%96%B4%EC%9A%94")
        assertEquals("가입을 막았어요", r.social.notice)
        r.social.start(SocialProvider.APPLE)
        r.social.handleCallback("aingcheck://auth/callback?error=server_error&error_description=Unverified+email")
        assertEquals(SocialText.failed(SocialProvider.APPLE), r.social.notice)
        advanceUntilIdle()
        assertEquals(0, tokenRequests(r.h).size)
        r.h.assertClean()
    }

    @Test
    fun noBrowserShowsALineAndKeepsNothingPending() = runTest {
        val r = signedOut(launcher = Launcher(opens = false))
        assertFalse(r.social.start(SocialProvider.GOOGLE))
        assertEquals(SocialText.noBrowser, r.social.notice)
        assertEquals(SocialSignInStore.Phase.idle, r.social.phase)
        r.social.handleCallback("aingcheck://auth/callback?code=x")
        advanceUntilIdle()
        assertEquals(0, tokenRequests(r.h).size)
    }

    // 교환 실패: 4xx = 공급자 문구 · 5xx = 연결 문구. 로그인 상태가 되지 않는다.
    @Test
    fun exchangeFailureLines() = runTest {
        val server = Server()
        val r = signedOut(server)
        server.token = Reply.Json("""{"error_code":"bad_code_verifier","msg":"code challenge does not match"}""", 400)
        r.social.start(SocialProvider.GOOGLE)
        r.social.handleCallback("aingcheck://auth/callback?code=c1")
        advanceUntilIdle()
        assertEquals(SocialText.failed(SocialProvider.GOOGLE), r.social.notice)
        server.token = SessionFixtures.serverDown
        r.social.start(SocialProvider.GOOGLE)
        r.social.handleCallback("aingcheck://auth/callback?code=c2")
        advanceUntilIdle()
        assertEquals(SessionText.network, r.social.notice)
        assertEquals(SessionPhase.SignedOut, r.h.store.phase)
        assertFalse(r.social.isBusy)
    }

    // 없으면: 교환을 기다리는 사이 화면을 떠났는데(취소) 늦게 온 세션이 로그인시킨다 · 받은 서버 세션이 열린 채 남는다.
    @Test
    fun cancelledExchangeIsNotAdoptedAndItsSessionIsClosed() = runTest {
        val server = Server().also { it.tokenGate = CompletableDeferred() }
        val r = signedOut(server)
        r.social.start(SocialProvider.GOOGLE)
        r.social.handleCallback("aingcheck://auth/callback?code=c1")
        runCurrent()
        r.social.cancel()
        server.tokenGate!!.complete(Unit)
        advanceUntilIdle()
        assertEquals(SessionPhase.SignedOut, r.h.store.phase)
        assertNull(r.h.vaultAccess)
        val logout = r.h.server.requests.single { it.path == "/auth/v1/logout" }
        assertEquals("Bearer social-access", logout.authorization)
        r.h.assertClean()
    }

    // 계정 삭제 재로그인: 세션을 돌려주기만 한다(지금 세션은 그대로) · 브라우저를 닫으면 '취소'.
    @Test
    fun reauthenticateReturnsTheSessionWithoutAdopting() = runTest {
        val server = Server()
        val h = SessionHarness(this, route = server::route)
        h.seed(access = h.jwtIn(3600.0, "a", subject = "user-9"), refresh = "r0", userID = "user-9")
        h.store.launch()
        advanceUntilIdle()
        val launcher = Launcher()
        val bytes = Bytes()
        val social = SocialSignInStore(h.store, launcher, bytes::next)
        assertFalse(social.start(SocialProvider.GOOGLE), "로그인 상태의 로그인 단추는 아무것도 안 한다")
        val before = h.store.session

        val pending = async { social.reauthenticate(SocialProvider.APPLE) }
        runCurrent()
        assertTrue(launcher.urls.single().contains("provider=apple"))
        social.handleCallback("aingcheck://auth/callback?code=re-1")
        val outcome = pending.await()
        assertEquals(SocialReauthOutcome.Reauthenticated(com.yehsung.aingcheck.core.wire.SupabaseSession("social-access", "social-refresh", "user-9")), outcome)
        assertEquals(before, h.store.session, "재로그인 세션을 들이지 않는다")

        val closed = async { social.reauthenticate(SocialProvider.GOOGLE) }
        runCurrent()
        social.browserDidReturn()
        assertEquals(SocialReauthOutcome.Cancelled, closed.await())
        h.assertClean()
    }

    // 복귀 주소 표(성공 · 실패 · 조각 · 대소문자 · 다른 주소).
    @Test
    fun callbackParserTable() {
        assertEquals(SocialAuthCallback.Code("a b"), SocialAuthCallback.parse("aingcheck://auth/callback?code=a+b"))
        assertEquals(SocialAuthCallback.Code("x"), SocialAuthCallback.parse("AINGCHECK://Auth/callback/?code=x"))
        assertEquals(SocialAuthCallback.Code("q"), SocialAuthCallback.parse("aingcheck://auth/callback?code=q#code=f"))
        assertEquals(SocialAuthCallback.Failure("access_denied", "취소"), SocialAuthCallback.parse("aingcheck://auth/callback?error=access_denied&error_description=%EC%B7%A8%EC%86%8C"))
        assertEquals(SocialAuthCallback.Failure(null, null), SocialAuthCallback.parse("aingcheck://auth/callback"))
        assertEquals(SocialAuthCallback.Failure(null, null), SocialAuthCallback.parse("aingcheck://auth/callback?code="))
        assertNull(SocialAuthCallback.parse("aingcheck://now"))
        assertNull(SocialAuthCallback.parse("aingcheck://auth"))
        assertNull(SocialAuthCallback.parse("https://auth/callback?code=x"))
        assertNull(SocialAuthCallback.parse("aingcheck://auth/callbackx?code=x"))
        assertNull(SocialAuthCallback.decode("%E"), "깨진 % 는 버린다")
    }
}
