// 〔판 14 · B44 · 대표 #d_xxaXcoQz8DFj〕 망이 끊겼다 돌아오면 **바로** 다시: 실시간은 백오프를 기다리지 않고 붙고 지금 탭은 곧바로 새로 받는다.
// 끊긴 동안(2초 뒤부터) '연결 끊김' 한 줄 · 잠깐 끊겼다 바로 붙으면 한 줄이 깜박이지 않는다 · 돌아오면 곧바로 내린다 · 처음 보고는 '돌아옴'이 아니다 ·
// 뒤에 있거나 로그아웃이면 다시 붙이지 않는다(앞으로 올 때의 다시 붙기가 맡는다).
package com.yehsung.aingcheck.feature.phone.connectivity

import com.yehsung.aingcheck.core.net.realtime.RealtimeState
import com.yehsung.aingcheck.core.net.realtime.RealtimeTransportEvent
import com.yehsung.aingcheck.feature.phone.FakeTransport
import com.yehsung.aingcheck.feature.phone.PhoneHarness
import com.yehsung.aingcheck.feature.phone.Reply
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class PhoneConnectivityTest {
    // ---------------------------------------------------------------- 한 칸(순수)

    // 없으면: 앱을 켤 때마다(처음 보고 = 이어짐) 다시 붙기가 한 번 더 돈다 · 끊긴 줄이 안 뜨거나 바로 뜬다.
    @Test
    fun lineAfterTwoSecondsAndReturnOnlyOnOfflineToOnline() = runTest {
        val c = PhoneConnectivity(backgroundScope)
        var returns = 0
        c.onReturn = { returns += 1 }
        c.networkDidChange(true)
        assertEquals(0, returns, "처음 보고가 이어짐이면 '돌아옴'이 아니다")
        assertFalse(c.showsOfflineLine)
        c.networkDidChange(false)
        advanceTimeBy(1_999)
        runCurrent()
        assertFalse(c.showsOfflineLine, "2초 전에는 아직")
        advanceTimeBy(2)
        runCurrent()
        assertTrue(c.showsOfflineLine, "끊긴 지 2초 — 한 줄")
        c.networkDidChange(false)
        advanceTimeBy(5_000)
        runCurrent()
        assertTrue(c.showsOfflineLine, "같은 값이 또 와도 그대로")
        c.networkDidChange(true)
        assertFalse(c.showsOfflineLine, "돌아오면 기다림 없이 내린다")
        assertEquals(1, returns)
        c.networkDidChange(true)
        assertEquals(1, returns, "이어짐이 거듭 와도 한 번")
    }

    // 없으면: 인터넷이 이어져도 못 받은 대화 사진이 스스로 다시 받지 않는다(앱이 여기에 사진 다시 받기를 잇는다).
    @Test
    fun returnListenersRunOnceWithOnReturn() = runTest {
        val c = PhoneConnectivity(backgroundScope)
        val order = mutableListOf<String>()
        c.onReturn = { order += "model" }
        c.addReturnListener { order += "photos" }
        c.networkDidChange(true)
        assertEquals(emptyList(), order, "처음 보고는 '돌아옴'이 아니다")
        c.networkDidChange(false)
        c.networkDidChange(true)
        c.networkDidChange(true)
        assertEquals(listOf("model", "photos"), order)
    }

    // 없으면: 와이파이 → 모바일 데이터 갈아타기마다 한 줄이 깜박인다.
    @Test
    fun aBriefDropDoesNotFlashTheLine() = runTest {
        val c = PhoneConnectivity(backgroundScope)
        var returns = 0
        c.onReturn = { returns += 1 }
        c.networkDidChange(true)
        c.networkDidChange(false)
        advanceTimeBy(800)
        c.networkDidChange(true)
        advanceTimeBy(5_000)
        runCurrent()
        assertFalse(c.showsOfflineLine)
        assertEquals(1, returns, "잠깐 끊겼어도 돌아오면 다시 붙인다(갈아탄 망으로)")
    }

    // 앱이 망 없이 켜졌다(처음 보고 = 끊김) → 한 줄 → 이어지면 '돌아옴'.
    @Test
    fun startingOfflineShowsTheLineAndReturnsLater() = runTest {
        val c = PhoneConnectivity(backgroundScope)
        var returns = 0
        c.onReturn = { returns += 1 }
        assertFalse(c.showsOfflineLine, "모르면 띄우지 않는다")
        c.networkDidChange(false)
        advanceTimeBy(2_001)
        runCurrent()
        assertTrue(c.showsOfflineLine)
        c.networkDidChange(true)
        assertEquals(1, returns)
        assertFalse(c.showsOfflineLine)
    }

    // ---------------------------------------------------------------- 앱 모델에 이어진 것

    private fun route(r: RecordedRequest): Reply? = when (r.rpcName) {
        "message_unread_summary" -> Reply.Json("""{"status":"ok","total":0,"peers":[]}""")
        "message_history_with_pokes", "message_history_with_reads", "message_history" -> Reply.missingFunction
        "app_user_directory" -> Reply.Json("[]")
        "message_blocks", "my_blocked_users", "blocked_users" -> Reply.Json("[]")
        "gomoku_lobby", "gomoku_inbox", "tetris_lobby", "chess_lobby", "rummy_lobby", "reversi_lobby", "crossy_duel_lobby", "alkkagi_lobby", "mahjong_lobby", "mahjong_ranking" -> Reply.missingFunction
        "work_phone_touch" -> Reply.Json("""{"status":"not_working"}""")
        else -> null
    }

    /** 앞에 있는 동안은 주기 고리가 돌아 advanceUntilIdle 이 끝나지 않는다 — 1초만 흘린다(PhoneGroupsWiringTest 와 같은 법). */
    private fun TestScope.settle() {
        advanceTimeBy(1_000)
        runCurrent()
    }

    /** 앞 · 로그인 · 실시간이 붙었다가 소켓이 닫혀 백오프로 다시 붙기를 기다리는 중. */
    private fun TestScope.droppedSocket(): Pair<PhoneHarness, FakeTransport> {
        val transport = FakeTransport()
        val h = PhoneHarness(this, transport = transport) { route(it) }
        h.signIn()
        h.app.sceneDidBecomeActive()
        transport.emit(RealtimeTransportEvent.Opened)
        transport.emit(RealtimeTransportEvent.Joined)
        settle()
        assertTrue(h.app.realtime.state is RealtimeState.Subscribed)
        h.app.connectivity.networkDidChange(true)
        h.app.connectivity.networkDidChange(false)
        transport.emit(RealtimeTransportEvent.Closed(1006))
        runCurrent()
        assertTrue(h.app.realtime.state is RealtimeState.Reconnecting, "닫힘 → 백오프 기다림")
        return h to transport
    }

    // 없으면: 망이 돌아와도 실시간은 백오프(최대 30초) · 지금 탭은 다음 주기(최대 60초)를 기다린다 — 그동안 새 글 · 근무 상태가 멈춰 보인다.
    @Test
    fun returningReconnectsAndRefreshesRightAway() = runTest {
        val (h, transport) = droppedSocket()
        val connects = transport.calls.count { it == "connect" }
        val refreshes = h.app.now.refreshCount
        h.app.connectivity.networkDidChange(true)
        runCurrent()
        assertEquals(connects + 1, transport.calls.count { it == "connect" }, "시각을 흘리지 않고 곧바로 다시 붙는다")
        settle()
        assertTrue(h.app.now.refreshCount > refreshes, "지금 탭을 곧바로 새로 받는다")
    }

    // 없으면: 뒤에 있는 동안 망이 돌아오면 소켓을 열어 배터리 · 데이터를 쓴다 · 로그아웃 뒤에도 지금 탭을 부른다.
    @Test
    fun noReconnectInTheBackgroundOrSignedOut() = runTest {
        val (h, transport) = droppedSocket()
        h.app.sceneDidEnterBackground()
        runCurrent()
        val connects = transport.calls.count { it == "connect" }
        val refreshes = h.app.now.refreshCount
        h.app.connectivity.networkDidChange(true)
        runCurrent()
        assertEquals(connects, transport.calls.count { it == "connect" }, "뒤에서는 붙지 않는다(앞으로 올 때 붙는다)")
        assertEquals(refreshes, h.app.now.refreshCount)

        val (h2, transport2) = droppedSocket()
        h2.app.session.signOut()
        settle()
        val connects2 = transport2.calls.count { it == "connect" }
        val refreshes2 = h2.app.now.refreshCount
        h2.app.connectivity.networkDidChange(true)
        settle()
        assertEquals(connects2, transport2.calls.count { it == "connect" })
        assertEquals(refreshes2, h2.app.now.refreshCount)
    }
}
