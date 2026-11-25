// 계약: server-contract.md §5-1 team_chat · §13-1 #9 · §13-6 A (g1) · 화면 자리 layout-B.md(B안 — 알림 끈 방은 탭 배지에서 뺌)
// 〔판 10 · WP-12〕 앱 모델 배선: 실시간 'team_chat' 자리 → 대화방 스토어(1초 합치기) · 메시지 탭 배지 합 · 로그아웃 사슬 · legacy 호출 0.
package com.yehsung.aingcheck.feature.phone.app

import com.yehsung.aingcheck.core.net.realtime.RealtimeLinkConstants
import com.yehsung.aingcheck.core.net.realtime.RealtimeTransportEvent
import com.yehsung.aingcheck.core.session.app.ServerGate
import com.yehsung.aingcheck.feature.phone.FakeTransport
import com.yehsung.aingcheck.feature.phone.PhoneHarness
import com.yehsung.aingcheck.feature.phone.Reply
import com.yehsung.aingcheck.feature.phone.routing.PhoneTab
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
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
class PhoneTeamChatWiringTest {
    private val unread = """{"status":"ok","items":[{"team_id":"team-1","unread":3,"last":{"message_id":9,"from_display_name":"가","preview":"안녕"}}]}"""

    private fun quiet(r: RecordedRequest): Reply? = when {
        r.rpcName == "team_chat_unread" -> Reply.Json(unread)
        r.rpcName == ServerModeFixtures.APP_BOOTSTRAP || r.rpcName == ServerModeFixtures.CLIENT_RELEASE || r.rpcName == ServerModeFixtures.TEAM_MINE -> null
        r.rpcName != null -> Reply.missingFunction
        r.method == "GET" -> Reply.Json("[]")
        else -> null
    }

    private fun TestScope.settleActive() {
        advanceTimeBy(1_000)
        runCurrent()
    }

    private fun TestScope.groupHarness(transport: FakeTransport): PhoneHarness {
        val h = PhoneHarness(
            this, transport = transport,
            initialPrefs = mapOf(ServerGate.STORE_KEY to """{"user_id":"${PhoneHarness.ME}","bootstrap":${ServerModeFixtures.appBootstrapGroup}}"""),
        ) { quiet(it) }
        h.serverMode = TestServerMode.group
        return h
    }

    // 없으면: 실시간 'team_chat' 이 빈 자리로 떨어져 안 읽은 수가 다음 목록 열기까지 멈추거나, 신호마다 조회가 나가 실시간 예산을 태운다.
    @Test
    fun teamChatSignalCoalescesIntoOneUnreadReadAndFeedsTheMessagesBadge() = runTest {
        val transport = FakeTransport()
        val h = groupHarness(transport)
        h.signIn()
        h.app.sceneDidBecomeActive()
        transport.emit(RealtimeTransportEvent.Opened)
        transport.emit(RealtimeTransportEvent.Joined)
        settleActive()
        assertTrue(h.app.teamChat.gateOpen, "group · groups_ui · team_chat")
        h.markRequests()
        repeat(4) { transport.emit(RealtimeTransportEvent.Broadcast(RealtimeLinkConstants.teamChatBroadcastEvent)) }
        runCurrent()
        assertEquals(0, h.count("team_chat_unread"), "1초 합치기 창 안")
        settleActive()
        assertEquals(1, h.count("team_chat_unread"), "네 번 울려도 한 번")
        assertEquals(3, h.app.teamChat.badgeCount)
        assertEquals(3, h.app.badges.badge(PhoneTab.messages), "메시지 탭 배지 = 1:1(0) + 대화방(3)")
        h.assertClean()
    }

    // 없으면: 다음 사람의 메시지 탭에 앞 계정의 대화방 안 읽은 수 · 미리보기가 남는다.
    @Test
    fun signOutResetsTeamChat() = runTest {
        val transport = FakeTransport()
        val h = groupHarness(transport)
        h.signIn()
        h.app.teamChat.listDidAppear()
        advanceUntilIdle()
        assertEquals(3L, h.app.teamChat.unreadItems["team-1"]?.unread)
        h.app.session.signOut()
        advanceUntilIdle()
        assertEquals(emptyMap(), h.app.teamChat.unreadItems)
        assertNull(h.app.teamChat.openTeamID)
        assertEquals(0, h.app.teamChat.badgeCount)
    }

    // 없으면: 켜는 날 전(legacy)에 'team_chat' 신호가 대화방 호출을 낸다(서버는 not_enabled).
    @Test
    fun legacySignalMakesNoCalls() = runTest {
        val transport = FakeTransport()
        val h = PhoneHarness(this, transport = transport) { quiet(it) }
        h.signIn()
        h.app.sceneDidBecomeActive()
        transport.emit(RealtimeTransportEvent.Opened)
        transport.emit(RealtimeTransportEvent.Joined)
        settleActive()
        h.markRequests()
        transport.emit(RealtimeTransportEvent.Broadcast(RealtimeLinkConstants.teamChatBroadcastEvent))
        settleActive()
        h.app.teamChat.listDidAppear()
        settleActive()
        assertEquals(0, h.appRequests.count { (it.rpcName ?: "").startsWith("team_chat_") })
        assertEquals(null, h.app.badges.badge(PhoneTab.messages))
        h.assertClean()
    }

    // 〔검토〕 없으면: 뒤에 있는 동안(실시간 끊김) 온 대화방 글이 앞으로 와도 배지에 안 붙는다(다음 목록 열기 · 신호까지).
    @Test
    fun foregroundRereadsTeamChatUnreadOncePerReturn() = runTest {
        val h = groupHarness(FakeTransport())
        h.signIn()
        h.markRequests()
        h.app.sceneDidBecomeActive()
        settleActive()
        assertEquals(1, h.count("team_chat_unread"), "앞으로 올 때 한 번")
        h.app.sceneDidBecomeActive()
        settleActive()
        assertEquals(1, h.count("team_chat_unread"), "앞에 있는 채로는 늘지 않는다")
        h.app.sceneDidEnterBackground()
        h.app.sceneDidBecomeActive()
        settleActive()
        assertEquals(2, h.count("team_chat_unread"), "다시 앞으로 오면 또 한 번")
        h.assertClean()
    }

    // 〔검토〕 없으면: 로그아웃 뒤 다시 로그인하면(저장본이 지워져 문이 app_bootstrap 뒤에야 열린다) 대화방 줄 미리보기(`last`)와 안 읽은 수가
    // 목록을 열 때까지 비어 있다 — 로그인 순간의 부름은 문이 닫혀 있어 나가지 않는다.
    @Test
    fun gateOpeningAfterSignInReadsUnreadOnce() = runTest {
        val h = PhoneHarness(this, transport = FakeTransport()) { quiet(it) }
        h.serverMode = TestServerMode.group
        h.signIn()
        val names = h.server.requests.mapNotNull { it.rpcName }
        assertTrue(h.app.teamChat.gateOpen, "app_bootstrap(group) 뒤 문이 열렸다")
        assertEquals(1, names.count { it == "team_chat_unread" }, "문이 열리는 순간 한 번: $names")
        assertTrue(names.indexOf("team_chat_unread") > names.indexOf(ServerModeFixtures.APP_BOOTSTRAP), "app_bootstrap 뒤: $names")
        assertEquals("가: 안녕", h.app.teamChat.unreadItems["team-1"]?.last?.let { "${it.fromDisplayName}: ${it.preview}" })
        h.assertClean()
    }

    // 〔검토〕 없으면: 대화방에서 막은 사람의 1:1 대화 · 사람 찾기 · 게임 상대 줄이 그대로 남고, 차단 목록이 다음 앱 실행까지 옛 목록이다.
    @Test
    fun blockingInTheRoomAlsoHidesThePeerOnTheOneToOneSide() = runTest {
        val other = "22222222-2222-4222-8222-222222222222"
        val sender = """{"user_id":"$other","display_name":"가나","avatar_url":null,"character":"fox","status_message":null,"focus_mode":null,"center":null,"badge":null}"""
        val h = PhoneHarness(
            this, transport = FakeTransport(),
            initialPrefs = mapOf(ServerGate.STORE_KEY to """{"user_id":"${PhoneHarness.ME}","bootstrap":${ServerModeFixtures.appBootstrapGroup}}"""),
        ) { r ->
            when (r.rpcName) {
                "team_chat_page" -> Reply.Json("""{"status":"ok","items":[{"message_id":1,"from":$sender,"from_deleted":false,"body":"안녕","photo":null,"hidden":false}],"next":null}""")
                "team_chat_mark_read" -> Reply.Json("""{"status":"ok"}""")
                "block_user" -> Reply.Json("", 204)
                else -> quiet(r)
            }
        }
        h.serverMode = TestServerMode.group
        h.signIn()
        h.app.teamChat.open("team-1")
        h.settle()
        assertTrue(h.app.teamChat.block("team-1", other, "가나"))
        h.settle()
        assertEquals(1, h.count("block_user"))
        assertTrue(h.app.messages.isHiddenByBlock(other), "1:1 쪽 차단 숨김 집합에도 — 대화 · 사람 찾기 · 게임 상대 줄이 한 곳에서 걷힌다")
        assertFalse(h.app.messages.blocksLoaded, "차단 목록은 다음에 설 때 서버에서 다시")
        h.assertClean()
    }
}
