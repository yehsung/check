// 계약: server-contract.md §3-2 team_mine · §5-1 team · app_config · §13-6 A·B (g1) · checkcore-group-layer.md §3-6
// 〔판 10 · WP-03〕 폰 조립의 그룹 소속 배선: 로그인 직후 소속 읽기 한 번(스토어가 또 부르지 않는다) · 앞으로 올 때 다시 · 실시간 'team' → 다시 ·
// 'app_config' → 서버 문 재확인 **뒤** 다시(새 모드의 길로) · 로그아웃 사슬이 그룹 스토어를 비운다 · group 모드 조립은 group 그물을 지난다.
package com.yehsung.aingcheck.feature.phone.app

import com.yehsung.aingcheck.core.net.realtime.RealtimeLinkConstants
import com.yehsung.aingcheck.core.net.realtime.RealtimeTransportEvent
import com.yehsung.aingcheck.feature.phone.FakeTransport
import com.yehsung.aingcheck.feature.phone.PhoneHarness
import com.yehsung.aingcheck.feature.phone.Reply
import com.yehsung.aingcheck.testkit.mock.PhoneForbiddenCalls
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class PhoneGroupsWiringTest {
    private fun row(id: String, name: String): String =
        """{"team_id":"$id","name":"$name","role":"member","weekly_goal_hours":40,"invite":null,"pending_requests":0,"chat_unread":0}"""

    /** 소속 말고 앞으로 올 때 스토어가 묻는 것들은 조용히 접는다(이 시험은 team_mine 을 잰다). */
    private fun quiet(r: RecordedRequest, teamMine: () -> Reply?): Reply? = when {
        r.rpcName == ServerModeFixtures.TEAM_MINE -> teamMine()
        r.rpcName == ServerModeFixtures.APP_BOOTSTRAP || r.rpcName == ServerModeFixtures.CLIENT_RELEASE -> null
        r.rpcName == "register_device_fcm" || r.rpcName == "unregister_device" -> null
        r.rpcName != null -> Reply.missingFunction
        r.method == "GET" && r.path == "/rest/v1/memberships" -> null
        r.method == "GET" -> Reply.Json("[]")
        else -> null
    }

    private fun PhoneHarness.teamMines(): Int = server.requests.count { it.rpcName == ServerModeFixtures.TEAM_MINE }

    private fun TestScope.settleActive() {
        advanceTimeBy(1_000)
        runCurrent()
    }

    @Test
    fun signInReadsOnceForegroundAndTeamSignalReadAgain() = runTest {
        val transport = FakeTransport()
        var rows = listOf(row("g-1", "그룹1"), row("g-2", "그룹2"))
        val h = PhoneHarness(this, transport = transport) { r ->
            quiet(r) { Reply.Json("""{"status":"ok","mode":"group","teams":[${rows.joinToString(",")}],"requests_out":[]}""") }
        }
        h.serverMode = TestServerMode.group
        h.signIn()
        assertEquals(1, h.teamMines(), "로그인 직후 한 번(세션) — 그룹 스토어가 같은 읽기를 또 보내지 않는다")
        assertEquals(listOf("g-1", "g-2"), h.app.groups.groups.map { it.teamId })
        assertEquals("g-1", h.app.groups.selectedGroupID)
        // 로그인(복원)까지의 요청 전부가 group 그물을 지난다 — 옛 길(memberships 끼워 읽기) 0회. 앞으로 올 때 지금 탭의 판 9 현황 길은 WP-06 이 걷는다.
        assertEquals(0, h.server.requests.count { it.path == "/rest/v1/memberships" }, "group 에서 소속 옛 길 0회")
        assertEquals(emptyList(), PhoneForbiddenCalls.violations(h.server.requests, TestServerMode.group))

        h.app.sceneDidBecomeActive()
        settleActive()
        assertEquals(2, h.teamMines(), "앞으로 올 때 다시 읽는다")

        transport.emit(RealtimeTransportEvent.Opened)
        transport.emit(RealtimeTransportEvent.Joined)
        settleActive()
        val before = h.teamMines()
        assertTrue(h.app.groups.select("g-2"))
        rows = listOf(row("g-1", "그룹1"))
        transport.emit(RealtimeTransportEvent.Broadcast(RealtimeLinkConstants.teamBroadcastEvent))
        settleActive()
        assertEquals(before + 1, h.teamMines(), "실시간 'team' → team_mine 다시")
        assertEquals("g-1", h.app.groups.selectedGroupID, "고른 그룹이 사라지면 처음 든 그룹")
        assertEquals("‘그룹2’ 그룹에서 나가게 됐어요 · ‘그룹1’ 그룹을 보여 드려요", h.app.groups.notice)
        assertEquals("그룹1", h.app.session.profile?.teamName, "옛 칸(다른 스토어)도 같은 고른 그룹")
        h.assertClean()
    }

    /** 〔판 14 · B43〕 전송자의 `team` 본문이 그룹 스토어에 닿는다 — 해산 신호 뒤 빠지면 '해산됐어요'(본문이 안 닿으면 '나가게 됐어요'). */
    @Test
    fun teamSignalBodyReachesTheDepartureLine() = runTest {
        val transport = FakeTransport()
        var rows = listOf(row("g-1", "그룹1"), row("g-2", "그룹2"))
        val h = PhoneHarness(this, transport = transport) { r ->
            quiet(r) { Reply.Json("""{"status":"ok","mode":"group","teams":[${rows.joinToString(",")}],"requests_out":[]}""") }
        }
        h.serverMode = TestServerMode.group
        h.signIn()
        h.app.sceneDidBecomeActive()
        transport.emit(RealtimeTransportEvent.Opened)
        transport.emit(RealtimeTransportEvent.Joined)
        settleActive()
        assertNull(h.app.groups.departureNotice)
        rows = listOf(row("g-1", "그룹1"))
        transport.emitTeam("g-2", "disbanded", null)
        settleActive()
        assertEquals("‘그룹2’ 그룹이 해산됐어요", h.app.groups.departureNotice)
        h.assertClean()
    }

    @Test
    fun appConfigRereadsAfterTheGateRecheck() = runTest {
        val transport = FakeTransport()
        var mode = "legacy"
        val h = PhoneHarness(this, transport = transport) { r ->
            quiet(r) { Reply.Json("""{"status":"ok","mode":"$mode","teams":[${row("g-1", "그룹1")}],"requests_out":[]}""") }
        }
        h.signIn()
        h.app.sceneDidBecomeActive()
        transport.emit(RealtimeTransportEvent.Opened)
        transport.emit(RealtimeTransportEvent.Joined)
        settleActive()
        assertFalse(h.app.groups.isOpen, "legacy — 그룹 화면 문 닫힘")
        h.markRequests()

        // 켜는 날 방송: 서버가 group 이 됐다.
        h.serverMode = TestServerMode.group
        mode = "group"
        transport.emit(RealtimeTransportEvent.Broadcast(RealtimeLinkConstants.appConfigBroadcastEvent))
        settleActive()
        val names = h.rpcNames()
        assertTrue(names.indexOf("team_mine") > names.indexOf("app_bootstrap"), "재확인(app_bootstrap)이 끝난 뒤 소속을 다시 읽는다: $names")
        assertEquals(1, names.count { it == "team_mine" })
        assertTrue(h.app.groups.isOpen, "방송 뒤 문이 열렸다")
        h.assertClean()
    }

    @Test
    fun signOutChainResetsTheGroupsStore() = runTest {
        val h = PhoneHarness(this) { r ->
            quiet(r) { Reply.Json("""{"status":"ok","mode":"group","teams":[${row("g-1", "그룹1")}],"requests_out":[]}""") }
        }
        h.serverMode = TestServerMode.group
        h.signIn()
        assertTrue(h.app.groups.hasLoaded)
        h.app.session.signOut()
        runCurrent()
        assertEquals(emptyList(), h.app.groups.groups)
        assertNull(h.app.groups.selectedGroupID)
        assertFalse(h.app.groups.hasLoaded, "다음 사람 화면에 앞 계정의 그룹이 남지 않는다")
        h.assertClean()
    }
}
