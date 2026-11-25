// 계약: server-contract.md §3-1·§7-2·§7-3 A·§13-2 ◇33·◇42 · checkcore-group-layer.md §1-2·§2-2·§2-3 (g1, 계약서로 먼저 짬 — Swift 골든이 생기면 대조)
// Kotlin 전용 시나리오(Swift 세션 골든에 없는 판 10 몫): 문지기 거절 → 막기(로그아웃 아님) · 재확인으로 풀기 · 서버 문 상태(계정별 마지막 성공값).
package com.yehsung.aingcheck.core.session

import com.yehsung.aingcheck.core.session.SessionFixtures.membershipOK
import com.yehsung.aingcheck.core.session.SessionFixtures.registerOK
import com.yehsung.aingcheck.core.session.app.ServerGate
import com.yehsung.aingcheck.core.session.app.UpdateGate
import com.yehsung.aingcheck.core.foundation.identity.ClientPlatform
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class SessionServerGateTest {
    /** 고정 판 1 의 거절(◇33 — HTTP 426 + 안드로이드 문구). */
    private val refusal = Reply.Json(ServerModeFixtures.updateRequiredBody, 426)
    private val serverText = "플레이 스토어에서 새 버전으로 업데이트해 주세요."
    private val legacy = Reply.Json(ServerModeFixtures.appBootstrapLegacy)
    private val group = Reply.Json(ServerModeFixtures.appBootstrapGroup)
    private fun release(min: Long, latest: Long = 3) = Reply.Json("""{"status":"ok","platform":"android","min_build":$min,"latest_build":$latest,"contract":1,"mode":"legacy","gate":"off"}""")

    /** 응답을 시험 중에 바꿀 수 있는 길(서버가 켜는 날 · 되돌리는 날로 바뀌는 것을 흉내 낸다). */
    private class Server {
        var release: Reply = Reply.Json("""{"status":"ok","platform":"android","min_build":1,"latest_build":3}""")
        var bootstrap: Reply = Reply.Json(ServerModeFixtures.appBootstrapLegacy)
        var memberships: Reply = membershipOK
        fun route(r: RecordedRequest): Reply? = when {
            r.rpcName == "client_release" -> release
            r.rpcName == "app_bootstrap" -> bootstrap
            r.rpcName == "register_device_fcm" -> registerOK
            r.path == "/rest/v1/memberships" -> memberships
            else -> null
        }
    }

    private fun TestScope.signedIn(server: Server, prefs: MemoryPrefs = MemoryPrefs(), userID: String = "user-1"): SessionHarness {
        val h = SessionHarness(this, prefs = prefs, route = server::route)
        h.seed(access = h.jwtIn(3600.0, "a", subject = userID), refresh = "r0", userID = userID)
        return h
    }

    private fun SessionHarness.count(rpc: String) = server.requests.count { it.rpcName == rpc }

    /** 로그인 중 426 → NeedsUpdate(로그아웃 아님): 금고 · 세션 유지, onSignedOut 안 울림, 막기 고리 울림, 서버 문구. 재확인이 통과하면 스스로 풀린다. */
    @Test
    fun refusalWhileSignedInBlocksWithoutSigningOutAndRecheckUnblocks() = runTest {
        val server = Server()
        val h = signedIn(server)
        var signedOut = 0
        var blocked = 0
        var signedInCalls = 0
        h.store.onSignedOut = { signedOut++ }
        h.store.onUpdateBlocked = { blocked++ }
        h.store.onSignedIn = { signedInCalls++ }
        h.store.launch()
        advanceUntilIdle()
        assertEquals(SessionPhase.SignedIn, h.store.phase)
        assertEquals(1, h.count("app_bootstrap"), "로그인 직후 app_bootstrap 한 번")
        assertEquals(1, h.count("client_release"), "client_release 는 실행이 한 번(로그인 직후에는 다시 묻지 않는다)")
        val access = h.vaultAccess

        // 문지기가 켜졌다 — 다음 요청(어떤 것이든)이 426.
        server.bootstrap = refusal
        server.memberships = refusal
        h.store.refreshProfile()
        advanceUntilIdle()
        assertEquals(SessionPhase.NeedsUpdate(null), h.store.phase, "최소 빌드를 모르면 null(화면이 줄을 숨긴다)")
        assertEquals(serverText, h.store.updateMessage, "서버 문구가 먼저")
        assertEquals(0, signedOut, "로그아웃이 아니다")
        assertEquals(1, blocked, "막기 고리 한 번")
        assertNotNull(h.store.session, "세션 유지")
        assertEquals(access, h.vaultAccess, "금고 유지")
        assertEquals(0, h.store.generation, "세대 그대로(스토어 reset 없음)")
        assertTrue(h.count("client_release") >= 2, "426 직후 허용 경로 client_release 로 판 정보를 다시 읽는다")
        assertTrue(h.store.service.updateRequiredLatch.isTripped)

        // 되돌리기(switch_off) — 재확인(앞으로 올 때)이 2xx app_bootstrap 을 받으면 걸쇠를 비우고 로그인 상태로 돌아간다.
        server.bootstrap = legacy
        server.memberships = membershipOK
        h.store.appDidBecomeActive()
        advanceUntilIdle()
        assertEquals(SessionPhase.SignedIn, h.store.phase)
        assertNull(h.store.updateMessage)
        assertFalse(h.store.service.updateRequiredLatch.isTripped, "2xx app_bootstrap 이 걸쇠를 비웠다")
        assertEquals(2, signedInCalls, "풀리면 앱 조립을 다시 깨운다(onSignedIn)")
        assertEquals(0, signedOut)
        h.assertClean()
    }

    /** 실행이 최소 빌드로 막혔다(금고를 열지 않음) → 서버가 min_build 를 내리면 앞으로 올 때 풀리고 금고에서 복원한다. */
    @Test
    fun launchBlockUnblocksAndRestoresWhenMinBuildDrops() = runTest {
        val server = Server()
        server.release = release(min = 5)
        val h = signedIn(server)
        h.store.launch()
        advanceUntilIdle()
        assertEquals(SessionPhase.NeedsUpdate(5), h.store.phase)
        assertNull(h.store.updateMessage, "최소 빌드 막기는 지금 본문(null)")
        assertEquals(0, h.count("app_bootstrap"), "막힌 실행은 세션이 없어 app_bootstrap 을 부르지 않는다")
        assertTrue(SessionVaultKeys.accessToken !in h.vault.readKeys, "막힌 실행은 금고를 열지 않는다")

        // 같은 막는 응답이면 그대로(기준선).
        h.store.appDidBecomeActive()
        advanceUntilIdle()
        assertEquals(SessionPhase.NeedsUpdate(5), h.store.phase)

        server.release = release(min = 1)
        h.store.appDidBecomeActive()
        advanceUntilIdle()
        assertEquals(SessionPhase.SignedIn, h.store.phase, "풀리면 금고 복원부터 잇는다")
        assertEquals("user-1", h.store.userID)
        assertEquals(1, h.count("app_bootstrap"))
        h.assertClean()
    }

    /** ④ app_bootstrap.release.min_build > 이 빌드 → 막음. 함수 없는 서버(PGRST202)는 '아직' — 막지도 모드를 바꾸지도 않는다. */
    @Test
    fun bootstrapMinBuildBlocksAndMissingFunctionIsNotYet() = runTest {
        val server = Server()
        server.bootstrap = SessionFixtures.pgrst202
        val h = signedIn(server)
        h.store.launch()
        advanceUntilIdle()
        assertEquals(SessionPhase.SignedIn, h.store.phase, "함수 없음 = 막지 않음")
        assertEquals("legacy", h.store.serverGate.mode)
        assertNull(h.store.serverGate.state.bootstrap, "함수 없음은 성공값이 아니다")

        server.bootstrap = Reply.Json("""{"status":"ok","mode":"legacy","release":{"min_build":9}}""")
        h.store.appDidBecomeActive()
        advanceUntilIdle()
        assertEquals(SessionPhase.NeedsUpdate(9), h.store.phase)
        assertNotNull(h.store.session)
        h.assertClean()
    }

    /** 겹친 재확인은 하나로(도는 바퀴 + 뒤따르는 한 바퀴): 응답을 붙잡아 둔 채 앞으로 올 때를 셋 부른다. */
    @Test
    fun overlappingRechecksCoalesce() = runTest {
        val server = Server()
        val h = signedIn(server)
        h.store.launch()
        advanceUntilIdle()
        val before = h.count("app_bootstrap")
        val gate = CompletableDeferred<Unit>()
        server.bootstrap = Reply.Gate(gate, legacy)
        h.store.appDidBecomeActive()
        runCurrent()
        h.store.recheckServerGate(ServerGateRecheckReason.periodic)
        h.store.recheckServerGate(ServerGateRecheckReason.appConfig)
        runCurrent()
        assertEquals(before + 1, h.count("app_bootstrap"), "도는 동안 새 요청을 띄우지 않는다")
        gate.complete(Unit)
        advanceUntilIdle()
        assertEquals(before + 2, h.count("app_bootstrap"), "도는 바퀴 + 뒤따르는 한 바퀴")
        assertNull(h.store.pendingServerGateCheck)
        h.assertClean()
    }

    /** 늦은 답은 세대로 버린다: 재확인이 떠 있는 사이 로그아웃하면 그 group 응답이 서버 문에 적히지 않는다. */
    @Test
    fun lateAnswerAfterSignOutIsDropped() = runTest {
        val server = Server()
        val h = SessionHarness(this, route = { r ->
            when {
                r.rpcName == "unregister_device" -> SessionFixtures.unregistered
                r.path == "/auth/v1/logout" -> SessionFixtures.emptyObject
                else -> server.route(r)
            }
        })
        h.seed(access = h.jwtIn(3600.0, "a"), refresh = "r0")
        h.store.launch()
        advanceUntilIdle()
        val gate = CompletableDeferred<Unit>()
        server.bootstrap = Reply.Gate(gate, group)
        h.store.appDidBecomeActive()
        runCurrent()
        h.store.signOut()
        gate.complete(Unit)
        advanceUntilIdle()
        assertEquals(SessionPhase.SignedOut, h.store.phase)
        assertEquals("legacy", h.store.serverGate.mode, "로그아웃 뒤 도착한 group 응답을 적지 않았다")
        assertNull(h.store.serverGate.state.accountID)
        assertNull(h.prefs.getString(ServerGate.STORE_KEY), "저장본은 사용자 칸과 함께 지운다")
    }

    /** 서버 문: 모름 = legacy(숨김) · 성공값 유지 · 일시 실패에 안 바뀜 · group→legacy 는 다음 성공에서 · 계정별(다른 계정에 새지 않음) · 저장본으로 다음 실행이 깜박이지 않음. */
    @Test
    fun serverGateKeepsLastSuccessPerAccount() = runTest {
        val server = Server()
        val prefs = MemoryPrefs()
        val h = signedIn(server, prefs)
        assertEquals("legacy", h.store.serverGate.mode, "받은 적 없음 = legacy")
        assertFalse(h.store.serverGate.groupsOpen)

        server.bootstrap = group
        h.store.launch()
        advanceUntilIdle()
        assertEquals("group", h.store.serverGate.mode)
        assertTrue(h.store.serverGate.groupsOpen)
        assertTrue(h.store.serverGate.chatOpen)
        assertTrue(h.store.serverGate.globalRankOpen)

        for (failure in listOf(Reply.Offline, SessionFixtures.serverDown, SessionFixtures.rateLimited, Reply.Json("not json"))) {
            server.bootstrap = failure
            h.store.appDidBecomeActive()
            advanceUntilIdle()
            assertEquals("group", h.store.serverGate.mode, "일시 실패 $failure 에 group→legacy 로 깜박였다")
            assertEquals(SessionPhase.SignedIn, h.store.phase)
        }

        // 다음 실행(같은 계정 · 같은 저장소): 응답이 오기 전부터 group — 오프라인이면 그대로.
        val again = signedIn(server, prefs)
        server.bootstrap = Reply.Offline
        again.store.launch()
        advanceUntilIdle()
        assertEquals("group", again.store.serverGate.mode, "저장본(같은 계정)")
        assertTrue(again.store.serverGate.state.bootstrap != null && !again.store.serverGate.state.bootstrapIsFresh)

        // 다른 계정의 실행은 앞 계정 저장본을 쓰지 않는다(숨김 계정의 group 이 새지 않게).
        val other = signedIn(server, prefs, userID = "user-2")
        other.store.launch()
        advanceUntilIdle()
        assertEquals("legacy", other.store.serverGate.mode)

        // 되돌리기는 다음 **성공**에서.
        server.bootstrap = legacy
        again.store.appDidBecomeActive()
        advanceUntilIdle()
        assertEquals("legacy", again.store.serverGate.mode)
        assertFalse(again.store.serverGate.groupsOpen)
    }

    /** 막기 문구 기본값(서버 문구가 없을 때 — 계약 §7-3 A 폰 문구). 제목은 세션 문구 그대로. */
    @Test
    fun refusalWithoutMessageUsesPlatformDefault() = runTest {
        val server = Server()
        val h = signedIn(server)
        h.store.launch()
        advanceUntilIdle()
        server.bootstrap = Reply.Json("", 426)
        h.store.appDidBecomeActive()
        advanceUntilIdle()
        assertEquals(SessionPhase.NeedsUpdate(null), h.store.phase)
        assertEquals("새 버전으로 업데이트해야 쓸 수 있어요. Play 스토어에서 업데이트해 주세요.", h.store.updateMessage)
        assertEquals(UpdateGate.defaultMessage(ClientPlatform.ANDROID), h.store.updateMessage)
        assertEquals("새 버전이 필요해요", SessionText.updateTitle)
    }

    /** 막혀 있는 동안 갱신이 치명으로 끝나도 막기 화면에 머문다(로그인 화면으로 새지 않는다). */
    @Test
    fun fatalExpiryWhileBlockedStaysOnUpdate() = runTest {
        val server = Server()
        val h = signedIn(server)
        h.store.launch()
        advanceUntilIdle()
        server.bootstrap = refusal
        h.store.appDidBecomeActive()
        advanceUntilIdle()
        assertTrue(h.store.phase is SessionPhase.NeedsUpdate)
        h.store.expireSession()
        assertTrue(h.store.phase is SessionPhase.NeedsUpdate, "막기에 머문다")
        assertNull(h.store.session)
    }
}
