// 계약: server-contract.md §5-1·§7-2·§7-3 A · checkcore-group-layer.md §2-2·§2-3·§3-6 (g1, 계약서로 먼저 짬 — Swift 골든이 생기면 대조)
// 앱 모델 전체(스텁 서버 + PhoneAppModel)로 잰다: 다시 묻는 때(앞으로 올 때 · 5분마다 · app_config) · 백그라운드 멈춤 · 막기 고리(실시간 내려놓기).
package com.yehsung.aingcheck.feature.phone.app

import com.yehsung.aingcheck.core.net.realtime.IdleReason
import com.yehsung.aingcheck.core.net.realtime.RealtimeLinkConstants
import com.yehsung.aingcheck.core.net.realtime.RealtimeState
import com.yehsung.aingcheck.core.net.realtime.RealtimeTransportEvent
import com.yehsung.aingcheck.core.session.SessionPhase
import com.yehsung.aingcheck.feature.phone.FakeTransport
import com.yehsung.aingcheck.feature.phone.PhoneHarness
import com.yehsung.aingcheck.feature.phone.Reply
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class PhoneServerGateTest {
    /**
     * 앞으로 올 때 스토어가 묻는 것들(이 시험이 재는 것은 서버 문 요청이다 — 나머지는 조용히 접는다).
     * 〔판 10 · WP-06〕 소속(`team_mine`)은 하네스 기본(모드별 — group 이면 그룹 한 줄)으로 둔다: group 서버에 team_mine 이 없는 꼴로 접으면 세션이
     * 서버 문을 받기 전 legacy 로 옛 길(memberships)을 타고, 끝 단언의 group 그물이 그 요청을 잡는다(있을 수 없는 서버 꼴의 거짓 빨강).
     */
    private fun quiet(r: RecordedRequest): Reply? = when {
        r.rpcName == ServerModeFixtures.APP_BOOTSTRAP || r.rpcName == ServerModeFixtures.CLIENT_RELEASE -> null
        r.rpcName == ServerModeFixtures.TEAM_MINE -> null
        r.rpcName != null -> Reply.missingFunction
        r.method == "GET" -> Reply.Json("[]")
        else -> null
    }

    private fun PhoneHarness.gate(rpc: String) = appRequests.count { it.rpcName == rpc }

    /** active 동안은 할 일 주기 동기화가 돌아 가상 시간이 끝나지 않는다(advanceUntilIdle 금지 — PhoneAppModelTest 와 같다) — 조금만 민다. */
    private fun TestScope.settleActive() {
        advanceTimeBy(1_000)
        runCurrent()
    }

    /** 앞으로 올 때 client_release · app_bootstrap 을 한 번씩(실행 중에는 실행이 하므로 건너뛴다). */
    @Test
    fun foregroundAsksClientReleaseAndBootstrapOnce() = runTest {
        val h = PhoneHarness(this) { quiet(it) }
        h.signIn()
        assertEquals(1, h.server.requests.count { it.rpcName == "client_release" }, "실행 한 번")
        assertEquals(1, h.server.requests.count { it.rpcName == "app_bootstrap" }, "로그인 직후 한 번")
        h.app.sceneDidBecomeActive()
        settleActive()
        assertEquals(1, h.gate("client_release"))
        assertEquals(1, h.gate("app_bootstrap"))
        // 앞에 있는 채로 또 부르면(가드) 늘지 않는다 — 다시 앞으로 오면 또 한 번.
        h.app.sceneDidBecomeActive()
        settleActive()
        assertEquals(1, h.gate("app_bootstrap"))
        h.app.sceneDidEnterBackground()
        h.app.sceneDidBecomeActive()
        settleActive()
        assertEquals(2, h.gate("client_release"))
        assertEquals(2, h.gate("app_bootstrap"))
        assertFalse(h.app.isServerGateTimerRunning, "시험 조립(runsTimers=false)은 타이머를 띄우지 않는다")
        h.assertClean()
    }

    /** 앞에 있는 동안 5분마다(가상 시간) — 백그라운드에서 멈춘다. */
    @Test
    fun fiveMinuteTickStopsInBackground() = runTest {
        val h = PhoneHarness(this, runsTimers = true) { quiet(it) }
        h.signIn()
        h.app.sceneDidBecomeActive()
        runCurrent()
        advanceTimeBy(1_000)
        runCurrent()
        h.markRequests()
        assertTrue(h.app.isServerGateTimerRunning)
        advanceTimeBy(PhoneAppModel.SERVER_GATE_RECHECK_MILLIS - 2_000)
        runCurrent()
        assertEquals(0, h.gate("app_bootstrap"), "5분 전에는 묻지 않는다")
        advanceTimeBy(1_500)
        runCurrent()
        assertEquals(1, h.gate("client_release"), "5분 틱")
        assertEquals(1, h.gate("app_bootstrap"), "5분 틱")
        advanceTimeBy(PhoneAppModel.SERVER_GATE_RECHECK_MILLIS)
        runCurrent()
        assertEquals(2, h.gate("app_bootstrap"), "다음 5분")
        h.app.sceneDidEnterBackground()
        runCurrent()
        assertFalse(h.app.isServerGateTimerRunning)
        advanceTimeBy(PhoneAppModel.SERVER_GATE_RECHECK_MILLIS * 3)
        runCurrent()
        assertEquals(2, h.gate("app_bootstrap"), "백그라운드에서는 묻지 않는다")
    }

    /**
     * 실시간 'app_config'(운영자 방송) → 세션 재확인(본문은 버린다). 'team_chat' 은 〔WP-12〕 대화방 스토어로 가지만 legacy(대화방 문 닫힘)에서는
     * 아무것도 부르지 않는다(drain 으로 새지 않는다 — group 쪽은 PhoneTeamChatWiringTest).
     * 〔WP-03〕 'team' 은 소속 다시 읽기(team_mine) 하나뿐 — 메시지 조회로 새지 않는다.
     */
    @Test
    fun appConfigSignalRechecksAndGroupSignalsDoNotDrain() = runTest {
        val transport = FakeTransport()
        val h = PhoneHarness(this, transport = transport) { quiet(it) }
        h.signIn()
        h.app.sceneDidBecomeActive()
        transport.emit(RealtimeTransportEvent.Opened)
        transport.emit(RealtimeTransportEvent.Joined)
        settleActive()
        h.markRequests()
        val flushes = h.app.realtime.activityFlushCount
        transport.emit(RealtimeTransportEvent.Broadcast(RealtimeLinkConstants.teamChatBroadcastEvent))
        settleActive()
        assertEquals(emptyList(), h.rpcNames(), "legacy 의 대화방 신호는 아무것도 부르지 않는다")
        transport.emit(RealtimeTransportEvent.Broadcast(RealtimeLinkConstants.teamBroadcastEvent))
        settleActive()
        assertEquals(listOf("team_mine"), h.rpcNames(), "〔WP-03〕 'team' → 소속 다시 읽기 하나")
        assertEquals(flushes, h.app.realtime.activityFlushCount, "drain(메시지 조회)으로 새지 않는다")
        h.markRequests()

        h.serverMode = TestServerMode.group
        transport.emit(RealtimeTransportEvent.Broadcast(RealtimeLinkConstants.appConfigBroadcastEvent))
        settleActive()
        assertEquals(1, h.gate("client_release"))
        assertEquals(1, h.gate("app_bootstrap"))
        assertEquals("group", h.app.session.serverGate.mode, "방송 뒤 다시 읽은 모드")
        assertTrue(h.app.context.serverGate.groupsOpen, "스토어 문맥이 같은 서버 문을 본다")
        assertEquals(flushes, h.app.realtime.activityFlushCount)
        h.assertClean()
    }

    /** 러너의 받는 자리 셋: 이름마다 제 자리를 부른다(WP-03 · WP-12 가 채운다). */
    @Test
    fun runnerSlotsReceiveTheirNames() = runTest {
        val transport = FakeTransport()
        val h = PhoneHarness(this, transport = transport) { quiet(it) }
        h.signIn()
        val hits = mutableListOf<String>()
        h.app.realtime.teamChat = { hits += "team_chat" }
        h.app.realtime.team = { hits += "team" }
        h.app.realtime.appConfig = { hits += "app_config" }
        h.app.sceneDidBecomeActive()
        transport.emit(RealtimeTransportEvent.Opened)
        transport.emit(RealtimeTransportEvent.Joined)
        settleActive()
        // 〔판 13 · REACTIONS-HIDE-contract §2-4〕 조인 직후 따라잡기가 대화방 자리를 한 번 부른다(끊긴 사이 새 글 · 반응 · 가림 — 안 읽은 수 + 열린 방).
        assertEquals(listOf("team_chat"), hits, "조인 따라잡기")
        hits.clear()
        for (name in listOf("team_chat", "team", "app_config", "team")) transport.emit(RealtimeTransportEvent.Broadcast(name))
        assertEquals(listOf("team_chat", "team", "app_config", "team"), hits)
    }

    /**
     * 막기 고리: 로그인 중 426 → NeedsUpdate(로그아웃 아님) — 실시간을 내려놓고(소켓 끊음 · signedOut 아님 = 스토어 reset 없음), 금고 · 세대 그대로.
     * 앞으로 올 때 재확인이 통과하면 로그인 상태로 돌아와 소켓을 다시 붙인다.
     */
    @Test
    fun refusalPutsRealtimeDownWithoutSignOutAndRecheckRestores() = runTest {
        val transport = FakeTransport()
        var refuse = false
        val refusal = Reply.Json(ServerModeFixtures.updateRequiredBody, 426)
        val h = PhoneHarness(this, transport = transport) { r ->
            when {
                refuse && r.path.startsWith("/rest/v1/") && r.rpcName != "client_release" -> refusal
                else -> quiet(r)
            }
        }
        h.signIn()
        h.app.sceneDidBecomeActive()
        transport.emit(RealtimeTransportEvent.Opened)
        transport.emit(RealtimeTransportEvent.Joined)
        settleActive()
        assertTrue(h.app.realtime.state is RealtimeState.Subscribed)
        val generation = h.app.session.generation
        val connects = transport.calls.count { it == "connect" }

        refuse = true
        h.app.session.refreshProfile() // 아무 /rest/v1 요청 하나(소속 읽기)가 426 을 받는다
        settleActive()
        assertEquals(SessionPhase.NeedsUpdate(null), h.app.session.phase)
        assertEquals("플레이 스토어에서 새 버전으로 업데이트해 주세요.", h.app.session.updateMessage)
        assertEquals(RealtimeState.Idle(IdleReason.signedOut), h.app.realtime.state, "실시간을 내려놓았다")
        assertTrue(transport.calls.contains("disconnect"))
        assertEquals(generation, h.app.session.generation, "로그아웃이 아니다(세대 그대로 · 스토어 reset 없음)")
        assertNotNull(h.app.session.session)
        assertNotNull(h.vault.read(com.yehsung.aingcheck.core.session.SessionVaultKeys.accessToken), "금고 유지")

        // 막혀 있는 동안 앞으로 와도 소켓을 붙이지 않는다.
        h.app.sceneDidEnterBackground()
        h.app.sceneDidBecomeActive()
        settleActive()
        assertTrue(h.app.session.phase is SessionPhase.NeedsUpdate)
        assertEquals(connects, transport.calls.count { it == "connect" })

        // 서버가 풀었다 → 다음 앞으로 올 때 재확인이 통과 → 로그인 상태 · 소켓 다시.
        refuse = false
        h.app.sceneDidEnterBackground()
        h.app.sceneDidBecomeActive()
        settleActive()
        assertEquals(SessionPhase.SignedIn, h.app.session.phase)
        assertEquals(connects + 1, transport.calls.count { it == "connect" }, "풀리면 소켓을 다시 붙인다")
        assertEquals(generation, h.app.session.generation)
    }

    /**
     * 〔다음 판 · 대표 #d_mUEj7m41SJlX〕 켜는 날 경합: 켜기 전(legacy) 저장본을 쥔 기기가 켠 뒤 앞으로 오면, 지금 탭 새로고침이 서버 문 재확인보다 먼저 떠
     * 옛 소속 읽기(memberships ⋈ teams)를 타서 서버가 거절했다(12-01 07:41). 재확인 답을 붙잡아 둔 채 앞으로 와도 group 그물(옛 표 · 옛 함수)에
     * 걸리는 요청이 0 이고, 답이 오면 group 길로 읽는다. 기준선: 재확인을 기다리지 않으면 `/rest/v1/memberships` 가 group 서버로 나간다.
     */
    @Test
    fun foregroundRefreshWaitsForTheGateRecheckAfterTheSwitch() = runTest {
        val h = PhoneHarness(this) { quiet(it) }
        h.signIn()
        h.app.sceneDidBecomeActive()
        settleActive()
        assertEquals("legacy", h.app.session.serverGate.mode, "켜기 전 저장본")
        h.app.sceneDidEnterBackground()
        settleActive()
        // 켰다 — 서버는 group. 재확인 답(app_bootstrap)은 붙잡아 둔다(늦게 오는 답).
        h.serverMode = TestServerMode.group
        val held = CompletableDeferred<Unit>()
        h.route = { r ->
            if (r.rpcName == ServerModeFixtures.APP_BOOTSTRAP) Reply.Gate(held, Reply.Json(ServerModeFixtures.appBootstrap(TestServerMode.group))) else quiet(r)
        }
        h.markRequests()
        h.app.sceneDidBecomeActive()
        settleActive()
        assertEquals(emptyList(), h.forbiddenCalls(), "재확인 전 옛 길 0")
        assertEquals(0, h.appRequests.count { it.path == "/rest/v1/memberships" }, "옛 소속 읽기 0")
        held.complete(Unit)
        settleActive()
        assertEquals("group", h.app.session.serverGate.mode)
        assertTrue(h.app.now.isGroupMode)
        assertEquals(0, h.appRequests.count { it.path == "/rest/v1/memberships" }, "답이 온 뒤에도 group 길")
        h.assertClean()
    }

    /**
     * 〔다음 판 · 대표 #d_mUEj7m41SJlX〕 저장본이 없는 로그인(새 설치 · 다시 로그인): 로그인 고리가 스토어를 먼저 깨우고 재확인을 뒤에 띄운다 — 그 틈에
     * 지금 탭이 모르는 모드(= legacy)로 옛 길을 타지 않는다.
     */
    @Test
    fun signInWithoutSavedGateWaitsForTheRecheck() = runTest {
        val h = PhoneHarness(this) { quiet(it) }
        h.app.start()
        advanceUntilIdle()
        assertEquals(SessionPhase.SignedOut, h.app.session.phase)
        h.app.sceneDidBecomeActive()
        settleActive()
        h.serverMode = TestServerMode.group
        val held = CompletableDeferred<Unit>()
        h.route = { r ->
            if (r.rpcName == ServerModeFixtures.APP_BOOTSTRAP) Reply.Gate(held, Reply.Json(ServerModeFixtures.appBootstrap(TestServerMode.group))) else quiet(r)
        }
        h.tokenReply = Reply.Json("""{"access_token":"${h.jwt(PhoneHarness.ME, "form")}","refresh_token":"r1","user":{"id":"${PhoneHarness.ME}"}}""")
        h.app.session.signIn("me@example.invalid", "pw")
        settleActive()
        assertEquals(SessionPhase.SignedIn, h.app.session.phase)
        assertEquals(emptyList(), h.forbiddenCalls(), "재확인 전 옛 길 0")
        assertEquals(0, h.server.requests.count { it.path == "/rest/v1/memberships" })
        held.complete(Unit)
        settleActive()
        assertEquals("group", h.app.session.serverGate.mode)
        assertEquals(0, h.server.requests.count { it.path == "/rest/v1/memberships" })
        h.assertClean()
    }

    /** 숨김 쪽(Phase B)처럼 계정이 group 이면 서버 문이 열리고, 하네스 기본(legacy)이면 닫힌다 — 같은 조립. */
    @Test
    fun serverModeSwitchDrivesTheGate() = runTest {
        val legacy = PhoneHarness(this) { quiet(it) }
        legacy.signIn()
        assertEquals("legacy", legacy.app.session.serverGate.mode)
        assertFalse(legacy.app.context.serverGate.groupsOpen)
        val group = PhoneHarness(this) { quiet(it) }
        group.serverMode = TestServerMode.group
        group.signIn()
        assertEquals("group", group.app.session.serverGate.mode)
        assertTrue(group.app.context.serverGate.chatOpen)
        legacy.assertClean()
        group.assertClean()
    }
}
