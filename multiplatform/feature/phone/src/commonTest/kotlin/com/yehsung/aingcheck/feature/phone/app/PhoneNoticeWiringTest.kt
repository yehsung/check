// 계약: server-contract.md §3-12 · §5-1 app_config · §13-6 A · §13-7 app_notice_feed (g1) · WBS WP-17 '공지 카드' · 가정 A-09
// 〔판 10 · WP-17〕 폰 조립의 공지 카드 배선: 로그인 뒤 첫 활성화에 한 번(`{"p_platform":"android"}`) · 곧바로 다시 앞으로 오면 스로틀 ·
// 실시간 'app_config' → 서버 문 재확인 뒤 스로틀 없이 다시 · 로그아웃 사슬이 카드를 비운다(다음 계정에 앞 계정 공지가 남지 않게).
package com.yehsung.aingcheck.feature.phone.app

import com.yehsung.aingcheck.core.net.realtime.RealtimeLinkConstants
import com.yehsung.aingcheck.core.net.realtime.RealtimeTransportEvent
import com.yehsung.aingcheck.feature.phone.FakeTransport
import com.yehsung.aingcheck.feature.phone.PhoneHarness
import com.yehsung.aingcheck.feature.phone.Reply
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class PhoneNoticeWiringTest {
    private fun feed(id: String) =
        """{"status":"ok","items":[{"v":1,"id":"$id","title":"점검 안내","body":"오늘 밤 잠깐 멈춰요","link_url":null,"link_label":null,"team_ids":null}]}"""

    /** 공지 말고 앞으로 올 때 스토어가 묻는 것들은 조용히 접는다(이 시험은 app_notice_feed 를 잰다). */
    private fun quiet(r: RecordedRequest, notice: () -> Reply): Reply? = when {
        r.rpcName == "app_notice_feed" -> notice()
        r.rpcName == ServerModeFixtures.APP_BOOTSTRAP || r.rpcName == ServerModeFixtures.CLIENT_RELEASE -> null
        r.rpcName == ServerModeFixtures.TEAM_MINE || r.rpcName == "register_device_fcm" || r.rpcName == "unregister_device" -> null
        r.rpcName != null -> Reply.missingFunction
        r.method == "GET" && r.path == "/rest/v1/memberships" -> null
        r.method == "GET" -> Reply.Json("[]")
        else -> null
    }

    private fun PhoneHarness.notices(): List<RecordedRequest> = server.requests.filter { it.rpcName == "app_notice_feed" }

    private fun TestScope.settleActive() {
        advanceTimeBy(1_000)
        runCurrent()
    }

    @Test
    fun signInFetchesForegroundThrottlesAppConfigRefetchesSignOutClears() = runTest {
        val transport = FakeTransport()
        var current = feed("n1")
        val h = PhoneHarness(this, transport = transport) { r -> quiet(r) { Reply.Json(current) } }
        h.signIn()
        h.app.sceneDidBecomeActive()
        transport.emit(RealtimeTransportEvent.Opened)
        transport.emit(RealtimeTransportEvent.Joined)
        settleActive()
        assertEquals(1, h.notices().size, "로그인 뒤 첫 활성화에 한 번")
        assertEquals("""{"p_platform":"android"}""", h.notices().single().bodyText)
        assertEquals("n1", h.app.now.appNotice?.visibleNotice(null)?.id)

        // 곧바로 뒤로 갔다 앞으로 — 5분 안이라 다시 묻지 않는다.
        h.app.sceneDidEnterBackground()
        h.app.sceneDidBecomeActive()
        // 뒤로 가면 실시간 소켓을 내려놓는다 — 앞으로 오면 다시 붙는다.
        transport.emit(RealtimeTransportEvent.Opened)
        transport.emit(RealtimeTransportEvent.Joined)
        settleActive()
        assertEquals(1, h.notices().size, "앞으로 올 때 스로틀이 없다")

        // 켜는 날 방송 — 재확인(app_bootstrap) 뒤 스로틀 없이 다시.
        current = feed("n2")
        h.markRequests()
        transport.emit(RealtimeTransportEvent.Broadcast(RealtimeLinkConstants.appConfigBroadcastEvent))
        settleActive()
        val names = h.rpcNames()
        assertTrue(names.indexOf("app_notice_feed") > names.indexOf("app_bootstrap"), "재확인 뒤에 공지를 다시 읽는다: $names")
        assertEquals(2, h.notices().size)
        assertEquals("n2", h.app.now.appNotice?.visibleNotice(null)?.id)

        // 로그아웃 사슬이 카드를 비운다.
        h.app.session.signOut()
        runCurrent()
        assertNull(h.app.now.appNotice?.visibleNotice(null), "로그아웃 뒤에 앞 계정 공지가 남았다")
        h.assertClean()
    }
}
