// 계약: 대표 #d_HTFKRoLs8AMI "지울 때는 매번 새로 로그인하게 하기" · 권고안 server-drafts/notes/social-reauth-delete-limits.md ①③ ·
//       아이폰 31765aef V1020DeletionReauthTests(같은 동작 — 공용 층엔 아직 없음) (Kotlin 전용 — Swift 골든 없음)
// 〔판 10 · 11-27〕 계정 삭제 다시 확인 창: 저장된 로그인을 쓰지 않는 창 → 안 되면 기기 잠금 한 번 뒤 일반 브라우저 · 구글만 prompt=select_account ·
//   평소 로그인은 그대로 · 언제든 그만둠(cancelReauth · 세대 바뀜 · 5분) — 그만두면 아무 창도 안 열리거나 늦은 복귀 · 교환을 버린다.
package com.yehsung.aingcheck.core.session

import com.yehsung.aingcheck.core.net.SocialProvider
import com.yehsung.aingcheck.core.session.SessionFixtures.membershipOK
import com.yehsung.aingcheck.core.session.SessionFixtures.registerOK
import com.yehsung.aingcheck.core.session.SessionFixtures.releaseOK
import com.yehsung.aingcheck.core.session.social.DeviceLockResult
import com.yehsung.aingcheck.core.session.social.SocialBrowserLauncher
import com.yehsung.aingcheck.core.session.social.SocialReauthOutcome
import com.yehsung.aingcheck.core.session.social.SocialReauthWindow
import com.yehsung.aingcheck.core.session.social.SocialSignInStore
import com.yehsung.aingcheck.core.wire.SupabaseSession
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitCancellation
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class SocialReauthWindowTest {
    /** 사건 기록 하나에 창 · 잠금 · 브라우저를 차례로 적는다. */
    private class Events {
        val list = mutableListOf<String>()
    }

    private class Launcher(private val events: Events) : SocialBrowserLauncher {
        val urls = mutableListOf<String>()
        override fun open(url: String): Boolean {
            urls += url
            events.list += "browser"
            return true
        }
    }

    /** [ephemeral] = 저장된 로그인을 쓰지 않는 창을 열 수 있나 · [lock] = 잠금 확인 답(null 이면 그만둘 때까지 매달린다). */
    private class Window(private val events: Events, var ephemeral: Boolean, var lock: DeviceLockResult?) : SocialReauthWindow {
        val urls = mutableListOf<String>()
        var lockAsks = 0
        var lockCancelled = 0
        val lockProviders = mutableListOf<SocialProvider>()

        override fun openEphemeral(url: String): Boolean {
            if (!ephemeral) return false
            urls += url
            events.list += "ephemeral"
            return true
        }

        override suspend fun confirmDeviceLock(provider: SocialProvider): DeviceLockResult {
            lockAsks += 1
            lockProviders += provider
            events.list += "lock"
            lock?.let { return it }
            try {
                awaitCancellation()
            } finally {
                lockCancelled += 1
            }
        }
    }

    private class Server {
        var tokenGate: CompletableDeferred<Unit>? = null
        fun route(r: RecordedRequest): Reply? = when {
            r.rpcName == "client_release" -> releaseOK
            r.rpcName == "register_device_fcm" -> registerOK
            r.rpcName == "unregister_device" -> SessionFixtures.unregistered
            r.path == "/rest/v1/memberships" -> membershipOK
            r.path == "/auth/v1/logout" -> SessionFixtures.emptyObject
            r.path == "/auth/v1/token" && r.queryValue("grant_type") == "pkce" -> {
                val token = SessionFixtures.auth("social-access", "social-refresh", userID = "user-9")
                tokenGate?.let { Reply.Gate(it, token) } ?: token
            }
            else -> null
        }
    }

    private class Rig(val h: SessionHarness, val server: Server, val events: Events, val launcher: Launcher, val window: Window, val social: SocialSignInStore)

    private suspend fun TestScope.signedIn(ephemeral: Boolean, lock: DeviceLockResult? = DeviceLockResult.CONFIRMED): Rig {
        val server = Server()
        val h = SessionHarness(this, route = server::route)
        h.seed(access = h.jwtIn(3600.0, "a", subject = "user-9"), refresh = "r0", userID = "user-9")
        h.store.launch()
        advanceUntilIdle()
        val events = Events()
        val launcher = Launcher(events)
        val window = Window(events, ephemeral, lock)
        var n = 0
        val social = SocialSignInStore(h.store, launcher, { size -> n += 1; ByteArray(size) { (it + n).toByte() } }, reauthWindow = window)
        return Rig(h, server, events, launcher, window, social)
    }

    private fun tokenRequests(h: SessionHarness) = h.server.requests.filter { it.path == "/auth/v1/token" && it.queryValue("grant_type") == "pkce" }

    private val reauthenticated = SocialReauthOutcome.Reauthenticated(SupabaseSession("social-access", "social-refresh", "user-9"))

    // 없으면: 다시 확인 창이 저장된 구글 로그인으로 곧장 넘어가 잠금 풀린 폰을 집은 사람이 비밀번호 없이 지운다 · 계정 고르기가 안 뜬다.
    @Test
    fun ephemeralWindowFirstAndGoogleGetsTheAccountPicker() = runTest {
        val r = signedIn(ephemeral = true)
        val pending = async { r.social.reauthenticate(SocialProvider.GOOGLE) }
        runCurrent()
        assertEquals(listOf("ephemeral"), r.events.list, "저장된 로그인을 쓰지 않는 창을 열 수 있으면 잠금 확인 · 일반 브라우저 없이 그것만")
        assertTrue(r.window.urls.single().contains("provider=google"))
        assertTrue(r.window.urls.single().endsWith("&prompt=select_account"), r.window.urls.single())
        assertTrue(r.social.isReauthenticatingFlow.value)
        assertTrue(r.social.handleCallback("aingcheck://auth/callback?code=re-1"))
        assertEquals(reauthenticated, pending.await())
        assertFalse(r.social.isReauthenticatingFlow.value)
        // 애플은 주소를 바꾸지 않는다(같은 창).
        val apple = async { r.social.reauthenticate(SocialProvider.APPLE) }
        runCurrent()
        assertTrue(r.window.urls.last().contains("provider=apple"))
        assertFalse(r.window.urls.last().contains("prompt="))
        r.social.handleCallback("aingcheck://auth/callback?code=re-2")
        assertEquals(reauthenticated, apple.await())
        assertEquals(0, r.window.lockAsks)
        assertTrue(r.launcher.urls.isEmpty())
        r.h.assertClean()
    }

    // 〔#d_HTFKRoLs8AMI '그게 안 되면 브라우저를 열기 전에 기기 잠금을 한 번 더'〕 잠금 확인이 일반 브라우저보다 **먼저** · 한 번.
    // 없으면: 저장된 로그인이 남은 일반 브라우저가 잠금 확인 없이 열린다.
    @Test
    fun withoutEphemeralTheDeviceLockComesBeforeTheBrowser() = runTest {
        for (lock in listOf(DeviceLockResult.CONFIRMED, DeviceLockResult.NO_SECURE_LOCK)) {
            val r = signedIn(ephemeral = false, lock = lock)
            val pending = async { r.social.reauthenticate(SocialProvider.GOOGLE) }
            runCurrent()
            assertEquals(listOf("lock", "browser"), r.events.list, "$lock")
            assertEquals(listOf(SocialProvider.GOOGLE), r.window.lockProviders)
            assertTrue(r.launcher.urls.single().endsWith("&prompt=select_account"), "일반 브라우저도 다시 확인 주소")
            r.social.handleCallback("aingcheck://auth/callback?code=re-1")
            assertEquals(reauthenticated, pending.await(), "$lock")
            r.h.assertClean()
        }
    }

    // 잠금 확인을 취소 · 실패하면 아무 창도 열지 않고 '취소'(지우지 않음). 그 뒤 온 복귀는 버린다.
    @Test
    fun declinedLockOpensNothing() = runTest {
        val r = signedIn(ephemeral = false, lock = DeviceLockResult.DECLINED)
        assertEquals(SocialReauthOutcome.Cancelled, r.social.reauthenticate(SocialProvider.APPLE))
        assertEquals(listOf("lock"), r.events.list)
        assertEquals(SocialSignInStore.Phase.idle, r.social.phase)
        assertTrue(r.social.handleCallback("aingcheck://auth/callback?code=forged"))
        advanceUntilIdle()
        assertEquals(0, tokenRequests(r.h).size, "기다리는 다시 확인이 없는데 교환했다")
        assertFalse(r.social.isReauthenticatingFlow.value)
        r.h.assertClean()
    }

    // 평소 로그인은 그대로: 창 · 잠금 확인 없이 기본 브라우저 · prompt 없음(로그아웃 상태 로그인 화면).
    @Test
    fun normalSignInNeverUsesTheReauthWindow() = runTest {
        val server = Server()
        val h = SessionHarness(this, route = server::route)
        h.store.launch()
        advanceUntilIdle()
        val events = Events()
        val launcher = Launcher(events)
        val window = Window(events, ephemeral = true, lock = DeviceLockResult.CONFIRMED)
        val social = SocialSignInStore(h.store, launcher, { size -> ByteArray(size) }, reauthWindow = window)
        assertTrue(social.start(SocialProvider.GOOGLE))
        assertEquals(listOf("browser"), events.list)
        assertFalse(launcher.urls.single().contains("prompt="), "평소 로그인 주소가 바뀌었다")
        // 평소 로그인 창이 떠 있을 때 다시 확인 그만두기는 아무것도 하지 않는다.
        social.cancelReauth()
        assertEquals(SocialSignInStore.Phase.awaitingBrowser, social.phase)
        h.assertClean()
    }

    // 〔권고안 ③〕 창이 떠 있는 동안 그만두기(삭제 화면 ✕ · 뒤로 · 로그아웃): '취소' · 그 뒤 온 복귀는 버린다.
    @Test
    fun cancelWhileTheWindowIsOpen() = runTest {
        val r = signedIn(ephemeral = true)
        val pending = async { r.social.reauthenticate(SocialProvider.GOOGLE) }
        runCurrent()
        r.social.cancelReauth()
        assertEquals(SocialReauthOutcome.Cancelled, pending.await())
        assertTrue(r.social.handleCallback("aingcheck://auth/callback?code=late"))
        advanceUntilIdle()
        assertEquals(0, tokenRequests(r.h).size)
        assertEquals(SocialSignInStore.Phase.idle, r.social.phase)
        r.h.assertClean()
    }

    // 잠금 확인 화면이 떠 있는 동안 그만두면 곧바로 '취소' · 확인 작업을 거둬 떠 있는 확인 창을 닫게 한다 · 브라우저는 열리지 않는다.
    @Test
    fun cancelWhileTheLockPromptIsUp() = runTest {
        val r = signedIn(ephemeral = false, lock = null)
        val pending = async { r.social.reauthenticate(SocialProvider.GOOGLE) }
        runCurrent()
        assertEquals(1, r.window.lockAsks)
        assertTrue(r.social.isReauthenticatingFlow.value)
        r.social.cancelReauth()
        assertEquals(SocialReauthOutcome.Cancelled, pending.await())
        runCurrent()
        assertEquals(1, r.window.lockCancelled, "떠 있는 잠금 확인을 닫지 않았다")
        assertEquals(listOf("lock"), r.events.list, "그만뒀는데 브라우저가 열렸다")
        assertFalse(r.social.isReauthenticatingFlow.value)
        r.h.assertClean()
    }

    // 교환 중에 그만두면 늦게 온 세션은 들이지도 돌려주지도 않고 닫는다(그 토큰으로 지우기가 나가지 않는다).
    @Test
    fun cancelDuringTheExchangeClosesTheLateSession() = runTest {
        val r = signedIn(ephemeral = true)
        r.server.tokenGate = CompletableDeferred()
        val pending = async { r.social.reauthenticate(SocialProvider.GOOGLE) }
        runCurrent()
        r.social.handleCallback("aingcheck://auth/callback?code=re-1")
        runCurrent()
        assertEquals(SocialSignInStore.Phase.exchanging, r.social.phase)
        r.social.cancelReauth()
        assertEquals(SocialReauthOutcome.Cancelled, pending.await())
        r.server.tokenGate!!.complete(Unit)
        advanceUntilIdle()
        assertEquals("Bearer social-access", r.h.server.requests.single { it.path == "/auth/v1/logout" }.authorization)
        assertEquals("user-9", r.h.store.userID, "지금 세션 그대로")
        r.h.assertClean()
    }

    // 〔권고안 '세 기기 공통 5분' · 아이폰 reauthTimeout 300초〕 창 · 잠금 확인 어느 쪽에 머물러도 시간이 지나면 저절로 '취소'(기본 5분).
    @Test
    fun theReauthTimesOutAfterFiveMinutes() = runTest {
        assertEquals(300_000L, SocialSignInStore.REAUTH_TIMEOUT_MILLIS)
        for (ephemeral in listOf(true, false)) {
            val r = signedIn(ephemeral = ephemeral, lock = null)
            assertEquals(300_000L, r.social.reauthTimeoutMillis, "기본값 = 권고안 5분")
            // 시험은 짧게(아이폰 시험과 같다 — 세션 하네스의 다른 시계가 5분 안에 끼어들지 않게).
            r.social.reauthTimeoutMillis = 8_000
            val pending = async { r.social.reauthenticate(SocialProvider.GOOGLE) }
            runCurrent()
            advanceTimeBy(7_000)
            assertTrue(pending.isActive, "시간 전에 끝났다(ephemeral=$ephemeral)")
            advanceTimeBy(2_000)
            assertFalse(pending.isActive)
            assertEquals(SocialReauthOutcome.Cancelled, pending.await())
            assertEquals(if (ephemeral) 0 else 1, r.window.lockCancelled)
            assertTrue(r.launcher.urls.isEmpty())
            r.social.handleCallback("aingcheck://auth/callback?code=late")
            advanceUntilIdle()
            assertEquals(0, tokenRequests(r.h).size)
            r.h.assertClean()
        }
    }

    // 로그아웃 · 치명 만료(세션 세대가 바뀜)도 떠 있던 다시 확인을 그만두게 한다(아이폰 social.reset() → cancelReauth()).
    @Test
    fun sessionEndCancelsTheReauth() = runTest {
        val r = signedIn(ephemeral = true)
        val pending = async { r.social.reauthenticate(SocialProvider.GOOGLE) }
        runCurrent()
        r.h.store.expireSession()
        runCurrent()
        assertEquals(SocialReauthOutcome.Cancelled, pending.await())
        assertFalse(r.social.isReauthenticatingFlow.value)
        r.h.assertClean()
    }

    // 새 다시 확인이 앞 것(잠금 확인에 매달린 것)을 덮는다 — 앞 것은 '취소', 앞 잠금 확인은 닫힌다.
    @Test
    fun aNewReauthReplacesAPendingOne() = runTest {
        val r = signedIn(ephemeral = false, lock = null)
        val first = async { r.social.reauthenticate(SocialProvider.GOOGLE) }
        runCurrent()
        r.window.lock = DeviceLockResult.CONFIRMED
        val second = async { r.social.reauthenticate(SocialProvider.GOOGLE) }
        runCurrent()
        assertEquals(SocialReauthOutcome.Cancelled, first.await())
        assertEquals(1, r.window.lockCancelled)
        r.social.handleCallback("aingcheck://auth/callback?code=re-2")
        assertEquals(reauthenticated, second.await())
        r.h.assertClean()
    }
}
