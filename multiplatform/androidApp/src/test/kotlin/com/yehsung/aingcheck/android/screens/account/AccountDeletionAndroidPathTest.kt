// 원본: Tests/CheckMobileKitTests/MeAccountDeletionTests.swift @ 3bd04bd (순서 계약 · 실패면 로컬 그대로 · 소스 계약 — 삭제를 부르는 화면은 하나)
//
// ④ 계정 삭제 순서(Android 경로). 사건 기록기 하나에 서버 요청과 이 기기 정리를 차례로 적는다:
//   재인증(/auth/v1/token password) → 사진(DELETE storage) → delete_my_account(재인증 토큰) → 세션 로컬 정리(onLocalUserDataCleared)
//   → [Android] 알림 서랍 비우기 → FCM 토큰 지우기 → 위젯 다시 그리기.
// 실패(틀린 비밀번호 · RPC 404/5xx)면 RPC 뒤 단계가 하나도 없고 로그인 상태 그대로다(Android 정리 0 — 살아 있는 계정의 알림을 끊지 않는다).
package com.yehsung.aingcheck.android.screens.account

import com.yehsung.aingcheck.core.stores.me.MeLinks
import com.yehsung.aingcheck.core.foundation.identity.ClientIdentity
import com.yehsung.aingcheck.core.foundation.identity.ClientPlatform
import com.yehsung.aingcheck.core.foundation.platform.InstallationIdentity
import com.yehsung.aingcheck.core.foundation.platform.KeyValueStore
import com.yehsung.aingcheck.core.foundation.platform.SingleInstanceGuard
import com.yehsung.aingcheck.core.net.SupabaseWorkService
import com.yehsung.aingcheck.core.rules.text.RulesWireTextRules
import com.yehsung.aingcheck.core.session.SessionPhase
import com.yehsung.aingcheck.core.session.SessionPrefsKeys
import com.yehsung.aingcheck.core.session.SessionStore
import com.yehsung.aingcheck.core.session.SessionVaultKeys
import com.yehsung.aingcheck.core.session.app.AppInfo
import com.yehsung.aingcheck.core.session.app.SessionClock
import com.yehsung.aingcheck.core.stores.me.DrawableCharacterSource
import com.yehsung.aingcheck.core.stores.me.MeContext
import com.yehsung.aingcheck.core.stores.me.MeStore
import com.yehsung.aingcheck.core.stores.me.MeText
import com.yehsung.aingcheck.core.stores.me.accountDeletionIsSocial
import com.yehsung.aingcheck.core.stores.me.accountDeletionLocksClose
import com.yehsung.aingcheck.core.stores.me.canDeleteAccount
import com.yehsung.aingcheck.core.stores.me.cancelAccountDeletionReauth
import com.yehsung.aingcheck.core.stores.me.loadAccountDeletionMethod
import com.yehsung.aingcheck.core.stores.me.signOut
import com.yehsung.aingcheck.ui.screens.settingscommon.AccountDeletionRules
import kotlinx.coroutines.test.advanceTimeBy
import com.yehsung.aingcheck.core.session.social.SocialBrowserLauncher
import com.yehsung.aingcheck.core.session.social.SocialSignInStore
import kotlinx.coroutines.async
import kotlinx.coroutines.test.runCurrent
import com.yehsung.aingcheck.core.wire.SupabaseSession
import com.yehsung.aingcheck.testkit.fixtures.RepoFiles
import com.yehsung.aingcheck.testkit.vault.InMemoryTokenVault
import io.ktor.client.HttpClient
import io.ktor.client.engine.mock.MockEngine
import io.ktor.client.engine.mock.MockEngineConfig
import io.ktor.client.engine.mock.respond
import io.ktor.http.HttpHeaders
import io.ktor.http.HttpStatusCode
import io.ktor.http.content.OutgoingContent
import io.ktor.http.headersOf
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.job
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import com.yehsung.aingcheck.core.stores.minigame.GamesMiniGameHub
import org.junit.Test
import java.io.File

@OptIn(ExperimentalCoroutinesApi::class)
class AccountDeletionAndroidPathTest {
    private val me = "d0000000-0000-4000-8000-000000000001"
    private val rightPassword = "correct-horse"

    private class Prefs : KeyValueStore {
        val values = HashMap<String, Any>()
        override fun getString(key: String): String? = values[key] as? String
        override fun putString(key: String, value: String) { values[key] = value }
        override fun getLong(key: String): Long? = values[key] as? Long
        override fun putLong(key: String, value: Long) { values[key] = value }
        override fun getBoolean(key: String): Boolean? = values[key] as? Boolean
        override fun putBoolean(key: String, value: Boolean) { values[key] = value }
        override fun remove(key: String) { values.remove(key) }
    }

    private inner class Harness(
        scope: TestScope,
        private val rpcStatus: Int = 200,
        private val providers: String = "[\"email\"]",
        /** 〔11-27〕 구글·애플 다시 확인(PKCE 교환)이 돌려주는 계정(기본 = 지금 계정). */
        private val reauthUser: String = me,
        /** 〔서버 G11〕 discard_reauth_account 의 HTTP 상태 · 본문. */
        private val discardStatus: Int = 200,
        private val discardBody: String = """{"status":"discarded"}""",
        /** my_account 답을 붙잡는 문(읽는 중 화면을 잰다). */
        private val myAccountGate: CompletableDeferred<Unit>? = null,
        private val myAccountStatus: Int = 200,
        /** delete_my_account 답을 붙잡는 문(서버 단계의 잠금을 잰다). */
        private val deleteGate: CompletableDeferred<Unit>? = null,
        /** 로그아웃 앞 1:1 판 나가기 답을 붙잡는 문. */
        private val leaveGate: CompletableDeferred<Unit>? = null,
    ) {
        val events = mutableListOf<String>()
        val prefs = Prefs()
        val vault = InMemoryTokenVault()
        private val job = SupervisorJob()
        private val storeScope = CoroutineScope(scope.coroutineContext.minusKey(Job) + job)
        private val engine = MockEngine(
            MockEngineConfig().apply {
                dispatcher = StandardTestDispatcher(scope.testScheduler)
                addHandler { request ->
                    val path = request.url.encodedPath
                    val body = (request.body as? OutgoingContent.ByteArrayContent)?.bytes()?.decodeToString() ?: ""
                    val bearer = request.headers[HttpHeaders.Authorization]?.removePrefix("Bearer ")
                    fun json(text: String, status: Int = 200) = respond(text, HttpStatusCode.fromValue(status), headersOf(HttpHeaders.ContentType, "application/json"))
                    when {
                        path == "/auth/v1/token" -> {
                            events += "reauth"
                            // 〔판 10 WP-16〕 구글·애플 재로그인(브라우저 PKCE 교환)도 같은 새 토큰을 준다.
                            if (body.contains("\"auth_code\"")) json("""{"access_token":"fresh-access","refresh_token":"fresh-refresh","user":{"id":"$reauthUser"}}""")
                            else if (body.contains("\"$rightPassword\"")) json("""{"access_token":"fresh-access","refresh_token":"fresh-refresh","user":{"id":"$me"}}""")
                            else json("""{"code":400,"error_code":"invalid_credentials","msg":"Invalid login credentials"}""", 400)
                        }
                        path.startsWith("/storage/v1/object/avatars/") && request.method.value == "DELETE" -> {
                            events += "avatar:$bearer"
                            json("{}")
                        }
                        path == "/rest/v1/rpc/discard_reauth_account" -> {
                            events += "discard:$bearer:$body:${request.headers["x-aing-client"] != null}"
                            json(discardBody, discardStatus)
                        }
                        path == "/rest/v1/rpc/delete_my_account" -> {
                            events += "rpc:delete_my_account:$bearer"
                            deleteGate?.await()
                            if (rpcStatus == 200) json("null") else json("""{"code":"PGRST202","message":"x"}""", rpcStatus)
                        }
                        path == "/auth/v1/logout" -> {
                            events += "logout:$bearer"
                            json("{}", 204)
                        }
                        path == "/rest/v1/memberships" -> json("[]")
                        path == "/rest/v1/rpc/my_account" -> {
                            myAccountGate?.await()
                            if (myAccountStatus == 200) json("""{"status":"ok","user_id":"$me","providers":$providers}""")
                            else json("""{"message":"upstream"}""", myAccountStatus)
                        }
                        path == "/functions/v1/account-delete-apple" -> {
                            events += "apple:$bearer"
                            // 서버 초안(edge/account-delete-apple)은 애플 authorization_code 가 없는 본문에 400 invalid — 안드로이드는 그 코드를 받을 수 없다.
                            json("""{"status":"invalid"}""", 400)
                        }
                        path == "/rest/v1/rpc/register_device_fcm" -> json("""{"status":"ok","device_id":"d","push_prefs":{"message":true,"gomoku_invite":true,"feedback_reply":true}}""")
                        else -> json("""{"message":"unrouted $path"}""", 418).also { events += "unrouted:$path" }
                    }
                }
            },
        )
        val service = SupabaseWorkService(
            projectURL = "https://golden.invalid",
            anonKey = "stub-anon-key",
            client = HttpClient(engine) { SupabaseWorkService.clientConfig(this) },
            clock = { SessionClock.demoInstant },
            text = RulesWireTextRules,
            clientHeader = "android/1",
            newUUIDString = { "ABCDEF12-0000-4000-8000-000000000000" },
        )
        val session = SessionStore(
            service = service,
            vault = vault,
            prefs = prefs,
            appInfo = AppInfo(ClientIdentity(ClientPlatform.ANDROID, 1, "0.1.0"), "Android 16"),
            installationIdentity = object : InstallationIdentity {
                override fun installationId(): String = "11111111-2222-4333-8444-555555555555"
            },
            clock = SessionClock.fixed(SessionClock.demoInstant),
            instanceGuard = object : SingleInstanceGuard {
                override fun tryAcquire(): Boolean = true
                override fun release() {}
            },
            parentScope = storeScope,
        )
        val store = MeStore(
            MeContext(
                session,
                meLinks = object : MeLinks {
                    override suspend fun leaveLiveMatchBeforeSignOut() { leaveGate?.await() }
                },
            ),
            storeScope, DrawableCharacterSource.of(setOf("aing")), StandardTestDispatcher(scope.testScheduler),
        )

        /** Android 정리 기록기(순서 그대로 적는다). */
        val cleanup = object : AndroidAccountCleanup {
            override fun cancelNotifications() { events += "android:notifications" }
            override suspend fun deletePushToken() { events += "android:fcm-token" }
            override suspend fun refreshWidgets() { events += "android:widgets" }
        }

        init {
            scope.backgroundScope.coroutineContext.job.invokeOnCompletion { job.cancel() }
            session.onLocalUserDataCleared = { events += "local:cleared" }
        }

        fun signIn() {
            session.adoptSignedInSession(SupabaseSession("old-access", "old-refresh", me), "rankme@example.invalid")
        }
    }

    /** 미니게임 점수 인편·임시 항목·표식 칸(지운 계정의 것이 기기에 남으면 안 된다 — Swift MobileSessionStore.swift:350 @ ios-next-score). */
    private val miniGameKeys = listOf(GamesMiniGameHub.pendingKey(me), GamesMiniGameHub.pauseDraftKey(me), GamesMiniGameHub.lostNoticeKey(me))

    @Test
    fun successOrderIsReauthAvatarRpcLocalThenAndroid() = runTest {
        val h = Harness(this)
        h.signIn()
        advanceUntilIdle()
        h.events.clear()
        for (key in miniGameKeys) h.prefs.putString(key, "x")
        h.store.accountDeletionPassword = rightPassword
        val deleted = AccountDeletionFlow(h.store, h.cleanup).run()
        advanceUntilIdle()
        assertTrue(deleted)
        assertEquals(
            listOf(
                "reauth",
                "avatar:fresh-access",
                "rpc:delete_my_account:fresh-access",
                "local:cleared",
                "android:notifications",
                "android:fcm-token",
                "android:widgets",
            ),
            h.events,
        )
        assertEquals(SessionPhase.SignedOut, h.session.phase)
        assertNull("금고 토큰이 남았다", h.vault.read(SessionVaultKeys.accessToken))
        assertNull(h.vault.read(SessionVaultKeys.refreshToken))
        assertNull("사용자 칸이 남았다(위젯이 지운 계정 파일을 고른다)", h.prefs.getString(SessionPrefsKeys.userID))
        assertNull("지운 계정 이메일이 로그인 칸에 남는다", h.session.storedEmail)
        assertFalse("지운 계정의 토큰이 정리 장부에 남았다", h.session.hasPendingSignOutCleanup)
        for (key in miniGameKeys) assertNull("지운 계정의 점수가 기기에 남았다: $key", h.prefs.getString(key))
    }

    // 〔판 20〕 없으면: 지우는 도중 다른 탭으로 가면 작업이 거둬지며 '지우는 중'만 남아, 돌아온 삭제 화면의 ✕ · 뒤로 · 비밀번호 칸이 모두 잠긴다.
    @Test
    fun aCancelledPasswordDeletionUnlocksTheScreen() = runTest {
        val gate = CompletableDeferred<Unit>()
        val h = Harness(this, deleteGate = gate)
        h.signIn()
        advanceUntilIdle()
        h.store.accountDeletionPassword = rightPassword
        val run = async { AccountDeletionFlow(h.store, h.cleanup).run() }
        runCurrent() // 끝까지 돌리면 가상 시계가 요청 제한 시간을 넘겨 실패로 끝난다.
        assertTrue("기준선: 서버 답을 기다리는 동안은 잠근다", h.store.accountDeletionLocksClose)
        run.cancel()
        runCurrent()
        assertFalse("작업이 거둬졌는데 삭제 화면이 잠겨 있다", h.store.accountDeletionLocksClose)
        assertTrue(h.store.canDeleteAccount)
        gate.complete(Unit)
    }

    // 〔판 20〕 없으면: 로그아웃이 1:1 판 나가기 답을 기다리는 사이 화면이 닫히면 '로그아웃 중'에서 영영 안 끝난다.
    @Test
    fun aCancelledSignOutIsNotLeftRunning() = runTest {
        val gate = CompletableDeferred<Unit>()
        val h = Harness(this, leaveGate = gate)
        h.signIn()
        advanceUntilIdle()
        val run = async { h.store.signOut() }
        advanceUntilIdle()
        assertTrue("기준선", h.store.isSigningOut)
        run.cancel()
        advanceUntilIdle()
        assertFalse("작업이 거둬졌는데 '로그아웃 중'이 남았다", h.store.isSigningOut)
        // 다시 누르면 끝까지 간다.
        gate.complete(Unit)
        h.store.signOut()
        advanceUntilIdle()
        assertEquals(SessionPhase.SignedOut, h.session.phase)
    }

    @Test
    fun wrongPasswordStopsBeforeRpcAndTouchesNothingOnDevice() = runTest {
        val h = Harness(this)
        h.signIn()
        advanceUntilIdle()
        h.events.clear()
        for (key in miniGameKeys) h.prefs.putString(key, "x")
        h.store.accountDeletionPassword = "wrong"
        assertFalse(AccountDeletionFlow(h.store, h.cleanup).run())
        advanceUntilIdle()
        assertEquals(listOf("reauth"), h.events)
        assertEquals(SessionPhase.SignedIn, h.session.phase)
        assertEquals(me, h.prefs.getString(SessionPrefsKeys.userID))
        assertEquals("비밀번호가 맞지 않아요", h.store.accountDeletionNotice)
        assertEquals("실패했는데 입력을 지웠다", "wrong", h.store.accountDeletionPassword)
        for (key in miniGameKeys) assertEquals("삭제가 실패했는데 점수를 지웠다: $key", "x", h.prefs.getString(key))
    }

    @Test
    fun rpcFailureKeepsLocalAndClosesOnlyTheReauthSession() = runTest {
        for (status in listOf(404, 503)) {
            val h = Harness(this, rpcStatus = status)
            h.signIn()
            advanceUntilIdle()
            h.events.clear()
            h.store.accountDeletionPassword = rightPassword
            assertFalse(AccountDeletionFlow(h.store, h.cleanup).run())
            advanceUntilIdle()
            assertEquals(
                "$status",
                listOf("reauth", "avatar:fresh-access", "rpc:delete_my_account:fresh-access", "logout:fresh-access"),
                h.events,
            )
            assertEquals(SessionPhase.SignedIn, h.session.phase)
            assertEquals("old-access", h.vault.read(SessionVaultKeys.accessToken))
            assertTrue(h.events.none { it.startsWith("android:") || it == "local:cleared" })
        }
    }

    /**
     * 〔판 10 WP-16〕 구글·애플로만 든 계정: 비밀번호 없이 [영구 삭제] → 그 공급자 브라우저 재로그인(소셜 로그인 스토어) → 같은 새 토큰으로 사진 · RPC →
     * 로컬 → Android 정리. 애플이면 사진 뒤 · RPC 앞에서 연결 끊기를 한 번 해 보고, 함수가 거절해도(애플 코드 없음 → 400) 지운다.
     * 없으면: 소셜 계정이 비밀번호 칸에 막혀 계정을 못 지운다 · 함수가 올라간 날부터 애플 계정은 못 지운다(Play 계정 삭제 정책).
     */
    @Test
    fun socialOnlyAccountReauthsInTheBrowserThenDeletes() = runTest {
        for ((providers, expectsApple) in listOf("[\"google\"]" to false, "[\"apple\"]" to true)) {
            val h = Harness(this, providers = providers)
            h.signIn()
            advanceUntilIdle()
            val opened = mutableListOf<String>()
            val social = SocialSignInStore(h.session, SocialBrowserLauncher { url -> opened += url; true }, { size -> ByteArray(size) { 7 } })
            h.store.loadAccountDeletionMethod()
            assertTrue("$providers: 비밀번호 없이 누를 수 있다", h.store.canDeleteAccount)
            h.events.clear()
            val run = async { AccountDeletionFlow(h.store, h.cleanup, social).run() }
            runCurrent()
            assertEquals(1, opened.size)
            assertTrue(opened.single().contains(if (expectsApple) "provider=apple" else "provider=google"))
            assertTrue("다른 aingcheck 주소가 아니라 복귀로 받는다", social.handleCallback("aingcheck://auth/callback?code=re-1"))
            assertTrue(run.await())
            advanceUntilIdle()
            assertEquals(
                providers,
                listOfNotNull(
                    "reauth",
                    "avatar:fresh-access",
                    "apple:fresh-access".takeIf { expectsApple },
                    "rpc:delete_my_account:fresh-access",
                    "local:cleared",
                    "android:notifications",
                    "android:fcm-token",
                    "android:widgets",
                ),
                h.events,
            )
            assertEquals(SessionPhase.SignedOut, h.session.phase)
        }
    }

    /** 재로그인 브라우저를 닫으면(복귀 없음) 아무것도 지우지 않고 한 줄. */
    @Test
    fun closingTheReauthBrowserDeletesNothing() = runTest {
        val h = Harness(this, providers = "[\"google\"]")
        h.signIn()
        advanceUntilIdle()
        val social = SocialSignInStore(h.session, SocialBrowserLauncher { true }, { size -> ByteArray(size) })
        h.store.loadAccountDeletionMethod()
        h.events.clear()
        val run = async { AccountDeletionFlow(h.store, h.cleanup, social).run() }
        runCurrent()
        social.browserDidReturn()
        assertFalse(run.await())
        advanceUntilIdle()
        assertEquals(emptyList<String>(), h.events)
        assertEquals(MeText.deleteAccountSocialCancelled, h.store.accountDeletionNotice)
        assertEquals(SessionPhase.SignedIn, h.session.phase)
    }

    /** 구글로만 든 계정 · 소셜 로그인 스토어(평소 창 — 다시 확인 창 갈래는 코어 SocialReauthWindowTest · ReauthWindowAndroidTest 가 잰다). */
    private suspend fun TestScope.socialRig(h: Harness): SocialSignInStore {
        h.signIn()
        advanceUntilIdle()
        val social = SocialSignInStore(h.session, SocialBrowserLauncher { true }, { size -> ByteArray(size) { 7 } })
        h.store.loadAccountDeletionMethod()
        h.events.clear()
        return social
    }

    /**
     * 〔서버 G11 · 대표 #d_AA6lS3Yjfs7e · 아이폰 31765aef〕 다른 구글 ID 로 다시 확인: 그 세션 토큰으로 discard_reauth_account({} · 판 머리글) → 답과 상관없이
     * (지움 · 남김 · 404 · 503) 그 세션만 닫음 → '다른 계정' 한 줄 · 아무것도 안 지움 · Android 정리 0.
     * 없으면: GoTrue 가 방금 만든 빈 계정이 남거나(7일 뒤 서버 청소까지) · 서버 답에 따라 세션이 안 닫히거나 · 다른 계정이 지워진다.
     */
    @Test
    fun socialMismatchAsksTheServerToDiscardThenClosesOnlyThatSession() = runTest {
        for ((status, body) in listOf(
            200 to """{"status":"discarded"}""",
            200 to """{"status":"kept","reason":"not_fresh"}""",
            404 to """{"code":"PGRST202","message":"x"}""",
            503 to """{"message":"upstream"}""",
        )) {
            val h = Harness(this, providers = "[\"google\"]", reauthUser = "fresh-empty-uid", discardStatus = status, discardBody = body)
            val social = socialRig(h)
            val run = async { AccountDeletionFlow(h.store, h.cleanup, social).run() }
            runCurrent()
            social.handleCallback("aingcheck://auth/callback?code=other")
            assertFalse("$status", run.await())
            advanceUntilIdle()
            assertEquals("$status $body", listOf("reauth", "discard:fresh-access:{}:true", "logout:fresh-access"), h.events)
            assertEquals(MeText.deleteAccountSocialMismatch, h.store.accountDeletionNotice)
            assertEquals(SessionPhase.SignedIn, h.session.phase)
            assertEquals("old-access", h.vault.read(SessionVaultKeys.accessToken))
            assertFalse(h.store.isDeletingAccount)
        }
    }

    /**
     * 〔11-27 실기기 지적〕 삭제 화면이 다시 확인할 길(my_account)을 읽는 동안은 '불러오는 중' — 비밀번호 칸 기본값으로 시작하지 않고 [영구 삭제] 도 꺼진다.
     * 읽기가 실패하면 지금처럼 JWT → 비밀번호로 고른다(이 시험의 토큰은 JWT 가 아니라 비밀번호).
     * 없으면: 구글 계정에 비밀번호 칸이 2초쯤 보였다가 바뀐다 · 그 사이 [영구 삭제] 가 비밀번호 길로 나간다.
     */
    @Test
    fun methodLoadingShowsNeitherPathUntilMyAccountAnswers() = runTest {
        val gate = CompletableDeferred<Unit>()
        val h = Harness(this, providers = "[\"google\"]", myAccountGate = gate)
        h.signIn()
        advanceUntilIdle()
        h.store.accountDeletionPassword = "typed-early"
        val load = async { h.store.loadAccountDeletionMethod() }
        runCurrent()
        assertTrue(h.store.accountDeletionMethodLoading)
        assertFalse("읽는 중에 [영구 삭제] 가 켜졌다", h.store.canDeleteAccount)
        gate.complete(Unit)
        load.await()
        assertFalse(h.store.accountDeletionMethodLoading)
        assertTrue(h.store.accountDeletionIsSocial)
        assertTrue(h.store.canDeleteAccount)

        val failing = Harness(this, providers = "[\"google\"]", myAccountStatus = 500)
        failing.signIn()
        advanceUntilIdle()
        failing.store.loadAccountDeletionMethod()
        assertFalse(failing.store.accountDeletionMethodLoading)
        assertEquals("실패면 지금처럼(JWT → 비밀번호)", com.yehsung.aingcheck.core.session.AccountDeletionMethod.Password, failing.store.accountDeletionMethod)
    }

    /**
     * 〔권고안 ③ · 아이폰 closeWhileGoogleWindowCancels〕 로그인 창이 떠 있는 동안 ✕ · 뒤로는 잠기지 않고, 누르면 다시 확인을 그만두고 닫는다 —
     * 요청 0 · '마치지 않아' · 깃발이 내려 다음 [영구 삭제] 가 다시 켜진다. 그 뒤 온 복귀는 버린다.
     * 없으면: 브라우저가 떠 있는 동안 삭제 화면에 갇힌다(복귀 · 앞으로 오기 전까지 ✕ · 뒤로가 죽어 있다).
     */
    @Test
    fun closeWhileTheLoginWindowIsOpenCancelsAndDeletesNothing() = runTest {
        val h = Harness(this, providers = "[\"google\"]")
        val social = socialRig(h)
        val run = async { AccountDeletionFlow(h.store, h.cleanup, social).run() }
        runCurrent()
        assertTrue(h.store.isDeletingAccount)
        assertTrue(h.store.isReauthenticatingForDeletion)
        assertFalse("창이 떠 있는데 ✕ 가 잠겼다(서버엔 아직 아무것도 안 갔다)", h.store.accountDeletionLocksClose)
        var closed = 0
        assertTrue(AccountDeletionRules.close(h.store) { closed += 1 })
        assertEquals(1, closed)
        assertFalse(run.await())
        advanceUntilIdle()
        assertEquals(emptyList<String>(), h.events)
        assertEquals(MeText.deleteAccountSocialCancelled, h.store.accountDeletionNotice)
        assertFalse(h.store.isDeletingAccount)
        assertFalse(h.store.isReauthenticatingForDeletion)
        assertTrue(h.store.canDeleteAccount)
        social.handleCallback("aingcheck://auth/callback?code=late")
        advanceUntilIdle()
        assertEquals("그만둔 뒤 온 복귀로 교환했다", emptyList<String>(), h.events)
        // 다시 확인이 아닐 때 그만두기는 아무 일도 없다.
        h.store.cancelAccountDeletionReauth()
        assertEquals(SessionPhase.SignedIn, h.session.phase)
    }

    /** 서버 단계(사진 · delete_my_account — 몇 초)만 ✕ · 뒤로를 잠근다. 다시 확인이 끝나면 곧바로 잠금. */
    @Test
    fun onlyTheServerStepLocksClose() = runTest {
        val gate = CompletableDeferred<Unit>()
        val h = Harness(this, providers = "[\"google\"]", deleteGate = gate)
        val social = socialRig(h)
        val run = async { AccountDeletionFlow(h.store, h.cleanup, social).run() }
        runCurrent()
        social.handleCallback("aingcheck://auth/callback?code=same")
        runCurrent()
        assertTrue(h.events.contains("rpc:delete_my_account:fresh-access"))
        assertFalse(h.store.isReauthenticatingForDeletion)
        assertTrue(h.store.accountDeletionLocksClose)
        var closed = 0
        assertFalse(AccountDeletionRules.close(h.store) { closed += 1 })
        assertEquals("서버에 지우는 중에 닫혔다", 0, closed)
        gate.complete(Unit)
        assertTrue(run.await())
        assertEquals(SessionPhase.SignedOut, h.session.phase)
    }

    /** 로그아웃은 늘 동작한다 — 떠 있던 다시 확인을 먼저 그만두게 한다(지우지 않음). */
    @Test
    fun signOutWhileTheLoginWindowIsOpenCancelsFirst() = runTest {
        val h = Harness(this, providers = "[\"google\"]")
        val social = socialRig(h)
        val run = async { AccountDeletionFlow(h.store, h.cleanup, social).run() }
        runCurrent()
        assertTrue(social.isReauthenticatingFlow.value)
        h.store.signOut()
        assertFalse(run.await())
        advanceUntilIdle()
        assertFalse(social.isReauthenticatingFlow.value)
        assertEquals(SessionPhase.SignedOut, h.session.phase)
        assertTrue(h.events.none { it.startsWith("rpc:delete_my_account") || it.startsWith("avatar:") || it.startsWith("android:") })
        social.handleCallback("aingcheck://auth/callback?code=late")
        advanceUntilIdle()
        assertTrue("로그아웃 뒤 온 복귀로 교환했다", h.events.none { it == "reauth" })
    }

    /**
     * 화면이 닫혀 삭제 작업이 거둬져도(✕ 뒤 화면 범위 취소) 깃발이 내린다 — 남으면 다음에 연 삭제 화면의 [영구 삭제] 가 영영 꺼진다.
     * 5분이 지나면 다시 확인이 저절로 끝난다(시험은 짧게 — 기본값은 코어 시험이 잰다).
     */
    @Test
    fun cancelledFlowAndTimeoutLeaveNoStuckFlags() = runTest {
        val h = Harness(this, providers = "[\"google\"]")
        val social = socialRig(h)
        val run = async { AccountDeletionFlow(h.store, h.cleanup, social).run() }
        runCurrent()
        run.cancel()
        advanceUntilIdle()
        assertFalse(h.store.isDeletingAccount)
        assertFalse(h.store.isReauthenticatingForDeletion)
        assertFalse(h.session.isDeletingAccount)
        assertFalse(social.isReauthenticatingFlow.value)
        assertTrue(h.store.canDeleteAccount)

        social.reauthTimeoutMillis = 5_000
        val timed = async { AccountDeletionFlow(h.store, h.cleanup, social).run() }
        runCurrent()
        advanceTimeBy(6_000)
        assertFalse(timed.await())
        assertEquals(MeText.deleteAccountSocialCancelled, h.store.accountDeletionNotice)
        assertEquals(emptyList<String>(), h.events)
    }

    /**
     * 소스 계약: 삭제를 부르는 Android·공용 화면 파일은 AccountDeletionFlow 하나뿐 · 설정 화면은 삭제 화면을 열기만 · 삭제 화면의 키보드 완료 키는
     * 포커스만 내린다(키보드 닫기 습관 한 번에 계정이 지워지면 안 된다).
     */
    @Test
    fun sourceContracts() {
        val mp = File(requireNotNull(System.getProperty("aingcheck.mpRoot")))
        val roots = listOf(File(mp, "androidApp/src/main"), File(mp, "ui/src/commonMain"))
        val callers = roots.flatMap { root -> root.walkTopDown().filter { it.isFile && it.name.endsWith(".kt") }.toList() }
            .filter { stripComments(it.readText()).contains(".deleteAccount()") }
            .map { it.relativeTo(mp).invariantSeparatorsPath }
        assertEquals(listOf("androidApp/src/main/kotlin/com/yehsung/aingcheck/android/screens/account/AccountDeletionFlow.kt"), callers)
        // 〔판 10 WP-16〕 소셜 갈래도 같은 한 곳에서만 부른다.
        val socialCallers = roots.flatMap { root -> root.walkTopDown().filter { it.isFile && it.name.endsWith(".kt") }.toList() }
            .filter { stripComments(it.readText()).contains(".deleteSocialAccount(") }
            .map { it.relativeTo(mp).invariantSeparatorsPath }
        assertEquals(listOf("androidApp/src/main/kotlin/com/yehsung/aingcheck/android/screens/account/AccountDeletionFlow.kt"), socialCallers)
        val settings = stripComments(File(mp, "ui/src/commonMain/kotlin/com/yehsung/aingcheck/ui/screens/settingscommon/SettingsScreen.kt").readText())
        assertFalse("설정 화면이 삭제를 부른다", settings.contains("deleteAccount("))
        assertTrue("설정 화면이 삭제 화면을 열지 않는다", settings.contains("actions::openAccountDeletion"))
        val screen = stripComments(File(mp, "ui/src/commonMain/kotlin/com/yehsung/aingcheck/ui/screens/settingscommon/AccountDeletionScreen.kt").readText())
        assertTrue("키보드 완료 키가 포커스 내리기 말고 다른 일을 한다", screen.contains("keyboardActions = KeyboardActions(onDone = { focus.clearFocus() })"))
        assertEquals("onDelete 는 매개변수와 [영구 삭제] 단추 두 곳뿐", 2, Regex("""\bonDelete\b""").findAll(screen).count())
        assertTrue("제출 가드가 비활성 하나뿐이다", screen.contains("if (!store.canDeleteAccount) return@Button"))
        // 순서 계약의 세션 쪽(W2-a): 재인증이 RPC 보다 먼저, 로컬 정리는 endSession 한 길.
        val session = stripComments(File(mp, "core/session/src/commonMain/kotlin/com/yehsung/aingcheck/core/session/SessionStore.kt").readText())
        val body = session.substringAfter("suspend fun deleteAccount(password: String)")
        val reauth = body.indexOf("service.signIn(email, password)")
        val rpc = body.indexOf("service.deleteMyAccount(reauth.accessToken)")
        val cleanup = body.indexOf("endSession(cleanup = null)")
        assertTrue("순서: 재인증($reauth) → RPC($rpc) → 로컬 정리($cleanup)", reauth in 0 until rpc && rpc < cleanup)
        // 〔11-27 · 권고안 ③〕 ✕ 는 서버 단계에서만 잠김 · 시스템 뒤로도 같은 판정(다시 확인이면 그만두고 닫기) · 그만두기 길을 흐름이 잇는다.
        assertTrue("✕ 가 다시 확인 중에도 잠긴다", screen.contains("enabled = !store.accountDeletionLocksClose"))
        assertTrue(screen.contains("onClick = { AccountDeletionRules.close(store, onClose) }"))
        val account = "androidApp/src/main/kotlin/com/yehsung/aingcheck/android/screens/account"
        val route = stripComments(File(mp, "$account/AccountDeletionRouteScreen.kt").readText())
        assertTrue("뒤로가 다시 확인을 그만두지 않는다", route.contains("BackHandler(enabled = store.isDeletingAccount) { AccountDeletionRules.close(store, onClose) }"))
        assertTrue("첫 그림이 비밀번호 칸이다", route.contains("methodLoading = !methodRequested || store.accountDeletionMethodLoading"))
        val flowSrc = stripComments(File(mp, "$account/AccountDeletionFlow.kt").readText())
        assertTrue(flowSrc.contains("store.deleteSocialAccount(reauth::reauthenticate, reauth::cancelReauth)"))
        // 〔#d_HTFKRoLs8AMI〕 다시 확인만 저장된 로그인을 쓰지 않는 창 — 앱 조립이 꽂고, 평소 로그인(start)은 기본 브라우저 그대로.
        val container = stripComments(File(mp, "androidApp/src/main/kotlin/com/yehsung/aingcheck/android/app/AppContainer.kt").readText())
        assertTrue("조립이 다시 확인 창을 꽂지 않는다", container.contains("reauthWindow = AndroidSocialReauthWindow(app, reauthHost)"))
        val socialStore = stripComments(File(mp, "core/session/src/commonMain/kotlin/com/yehsung/aingcheck/core/session/social/SocialSignInStore.kt").readText())
        val start = socialStore.substringAfter("fun start(provider: SocialProvider)").substringBefore("suspend fun reauthenticate(")
        assertTrue("평소 로그인이 바뀌었다", start.contains("begin(provider, Purpose.SignIn, launcher::open)") && !start.contains("reauthWindow"))
        val main = stripComments(File(mp, "androidApp/src/main/kotlin/com/yehsung/aingcheck/android/shell/MainActivity.kt").readText())
        assertTrue(main.contains("c.reauthHost.attach(this, deviceCredentialConfirmer)") && main.contains("container.reauthHost.detach(this)"))
        // 공개 원문(Swift) 도 같은 순서다 — 두 기계가 같은 계약을 쓴다.
        val swift = RepoFiles.readText("Sources/CheckMobileKit/Session/MobileSessionStore.swift")
        assertTrue(swift.contains("service.deleteMyAccount(accessToken: reauth.accessToken)"))
    }

    private fun stripComments(src: String): String =
        src.replace(Regex("""/\*[\s\S]*?\*/"""), "").lines().joinToString("\n") { line ->
            val i = line.indexOf("//")
            if (i >= 0 && !line.substring(0, i).contains('"')) line.substring(0, i) else line
        }
}
