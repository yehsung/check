// 원본: 없음 — 〔판 14 · B10 · #d_SYtpjKuTFxfA〕 폰 조립: 앞에서 받은 1:1 · 그룹 대화방 새 글 → 앱 안 배너(시스템 알림 대신).
// 조정자(PhonePushCoordinator.didReceive)가 미리보기가 실린 알림을 배너로 옮기고 `hidden` 을 돌려주는지, 못 옮기면 `banner`(다리가 시스템 알림을
// 게시)인지, 확성기 배너와 차례로 뜨는지, 누르면 그 대화가 열리는지, 로그아웃이 비우는지.
package com.yehsung.aingcheck.feature.phone.messages

import com.yehsung.aingcheck.feature.phone.PhoneHarness
import com.yehsung.aingcheck.feature.phone.Reply
import com.yehsung.aingcheck.feature.phone.app.isMegaphoneBannerDeferred
import com.yehsung.aingcheck.feature.phone.app.syncMegaphoneBannerDeferral
import com.yehsung.aingcheck.feature.phone.push.PhonePushAction
import com.yehsung.aingcheck.feature.phone.push.PhonePushAuthorization
import com.yehsung.aingcheck.feature.phone.push.PhonePushContent
import com.yehsung.aingcheck.feature.phone.push.PhonePushPresentation
import com.yehsung.aingcheck.feature.phone.push.PhonePushPreview
import com.yehsung.aingcheck.feature.phone.routing.PhoneRouteTarget
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class PhoneMessageBannerTest {
    private val dm = PhonePushContent.Message("peer-2", preview = PhonePushPreview("하늘", "오늘 저녁 같이 먹어요"))
    private val room = PhonePushContent.TeamChat("team-7", preview = PhonePushPreview("소마 그룹", "민지: 회의 5분 전이에요"))

    private fun TestScope.rig(): PhoneHarness {
        val h = PhoneHarness(this) { r ->
            when (r.rpcName) {
                "message_unread_summary", "message_unread_summary_v2" -> Reply.Json("""{"status":"ok","total":0,"peers":[]}""")
                "message_history_with_pokes", "message_history_with_reads", "message_history" -> Reply.missingFunction
                "megaphone_inbox" -> Reply.Json("[]")
                "gomoku_inbox", "gomoku_lobby", "chess_lobby", "tetris_lobby", "rummy_lobby" -> Reply.missingFunction
                "work_phone_touch" -> Reply.Json("""{"status":"not_working"}""")
                else -> null
            }
        }
        h.pushSystem.status = PhonePushAuthorization.authorized
        h.app.push.attach(h.pushSystem)
        h.signIn()
        h.app.push.appDidBecomeActive()
        advanceUntilIdle()
        // 확성기 배너 타이머는 손으로 — 이 시험이 1분 표시를 지나치지 않게.
        h.app.megaphoneBanner.schedule = { _, _ -> }
        return h
    }

    @Test
    fun foregroundChatGoesToTheInAppBannerInsteadOfTheSystem() = runTest {
        val h = rig()
        assertEquals(PhonePushPresentation.hidden, h.app.push.didReceive(dm))
        val shown = h.app.messageBanner.current
        assertEquals("하늘", shown?.title)
        assertEquals("오늘 저녁 같이 먹어요", shown?.body)
        assertEquals("peer-2", shown?.peerID)

        assertEquals(PhonePushPresentation.hidden, h.app.push.didReceive(room))
        assertEquals("team-7", h.app.messageBanner.current?.teamID, "다른 방의 새 글로 갈아 끼운다")

        // 기준선: 미리보기가 없는 알림(뒤에서 받은 것 · 옛 판정)은 예전처럼 시스템 알림.
        assertEquals(PhonePushPresentation.banner, h.app.push.didReceive(PhonePushContent.Message("peer-3")))
    }

    @Test
    fun theConversationOnScreenStaysSilentAndABusyScreenKeepsTheSystemNotification() = runTest {
        val h = rig()
        h.app.router.visibleConversationPeerID = "PEER-2"
        assertEquals(PhonePushPresentation.hidden, h.app.push.didReceive(dm))
        assertNull(h.app.messageBanner.current, "보고 있는 대화의 글은 배너도 띄우지 않는다")
        h.app.router.visibleConversationPeerID = null

        h.app.megaphoneModalProbe = { true }
        assertEquals(PhonePushPresentation.banner, h.app.push.didReceive(dm), "시트 · 대화상자 위에서는 시스템 알림 그대로")
        assertNull(h.app.messageBanner.current)
        h.app.megaphoneModalProbe = { false }

        h.app.push.appDidEnterBackground()
        assertEquals(PhonePushPresentation.banner, h.app.push.didReceive(dm), "뒤에 있으면 시스템 알림")
        assertNull(h.app.messageBanner.current)
    }

    /** 〔12-22 입력 연결 검토 AND-F1〕 산타 보스전 판 화면 위에는 새 글 배너 · 확성기 배너가 내려오지 않는다(누르면 대화로 넘어가 판이 버려졌다). 닫으면 이어 뜬다. */
    @Test
    fun santaBossScreenHoldsBothBanners() = runTest {
        val h = rig()
        h.app.games.isSantaBossScreenVisible = true
        assertTrue(h.app.isMegaphoneBannerDeferred, "산타 판 화면이 떠 있으면 확성기를 미룬다")
        assertEquals(PhonePushPresentation.banner, h.app.push.didReceive(dm), "판 위에는 앱 안 배너 대신 시스템 알림 그대로")
        assertNull(h.app.messageBanner.current, "산타 판 위로 새 글 배너가 내려왔다")
        h.app.megaphoneBanner.presentFromPush("g-s", senderName = "보낸이", body = "📢 산타 중", senderID = "peer-9")
        assertNull(h.app.megaphoneBanner.current, "산타 판 위로 확성기 배너가 내려왔다")
        h.app.games.isSantaBossScreenVisible = false
        h.app.syncMegaphoneBannerDeferral()
        assertEquals("g-s", h.app.megaphoneBanner.current?.megaphoneID, "판 화면을 닫으면 기다리던 확성기가 뜬다")
    }

    @Test
    fun megaphoneAndChatBannersTakeTurns() = runTest {
        val h = rig()
        h.app.megaphoneBanner.presentFromPush("g-1", senderName = "보낸이", body = "📢 모두 안녕", senderID = "peer-9")
        assertEquals("g-1", h.app.megaphoneBanner.current?.megaphoneID)
        assertEquals(PhonePushPresentation.hidden, h.app.push.didReceive(dm))
        assertNull(h.app.messageBanner.current, "확성기가 떠 있으면 기다린다")
        h.app.megaphoneBanner.dismissCurrent()
        h.app.syncMegaphoneBannerDeferral()
        assertEquals("peer-2", h.app.messageBanner.current?.peerID, "확성기가 닫히면 이어 뜬다")
    }

    @Test
    fun aWaitingBannerForTheConversationNowOpenIsDropped() = runTest {
        val h = rig()
        h.app.megaphoneBanner.presentFromPush("g-1", senderName = "보낸이", body = "📢 모두 안녕", senderID = "peer-9")
        h.app.push.didReceive(dm)
        assertEquals("peer-2", h.app.messageBanner.pending?.peerID, "전제: 확성기 뒤에서 기다린다")
        // 기다리는 동안 그 대화를 열었다(셸이 라우터에 적는다 — 대소문자는 가리지 않는다).
        h.app.router.visibleConversationPeerID = "PEER-2"
        h.app.megaphoneBanner.dismissCurrent()
        h.app.syncMegaphoneBannerDeferral()
        assertNull(h.app.messageBanner.current, "보고 있는 대화의 글을 배너로 띄웠다")
        h.app.router.visibleConversationPeerID = null

        // 그룹 방도 같다(대화방 스토어가 방 수명으로 적는 값).
        val r2 = rig()
        r2.app.megaphoneBanner.presentFromPush("g-2", senderName = "보낸이", body = "📢 둘째", senderID = "peer-9")
        r2.app.push.didReceive(room)
        r2.app.teamChat.open("TEAM-7")
        r2.app.megaphoneBanner.dismissCurrent()
        r2.app.syncMegaphoneBannerDeferral()
        assertNull(r2.app.messageBanner.current)
        // 기준선: 다른 방을 보고 있으면 띄운다.
        r2.app.teamChat.open("team-8")
        r2.app.megaphoneBanner.presentFromPush("g-3", senderName = "보낸이", body = "📢 셋째", senderID = "peer-9")
        r2.app.push.didReceive(room)
        r2.app.megaphoneBanner.dismissCurrent()
        r2.app.syncMegaphoneBannerDeferral()
        assertEquals("team-7", r2.app.messageBanner.current?.teamID)
    }

    @Test
    fun aMegaphoneWaitsWhileTheChatBannerIsUp() = runTest {
        val h = rig()
        assertFalse(h.app.isMegaphoneBannerDeferred, "기준선: 아무것도 없으면 미루지 않는다")
        h.app.push.didReceive(dm)
        assertTrue(h.app.isMegaphoneBannerDeferred, "새 글 배너가 떠 있으면 확성기를 미룬다")
        h.app.megaphoneBanner.presentFromPush("g-2", senderName = "보낸이", body = "📢 둘째", senderID = "peer-9")
        assertNull(h.app.megaphoneBanner.current)
        // 닫는 그 자리에서 확성기 차례를 다시 판단한다 — 셸의 1초 다시 보기나 다른 계기를 기다리지 않는다(onCleared). 그래서 시계를 돌리지 않고 본다.
        h.app.messageBanner.dismissCurrent()
        assertFalse(h.app.isMegaphoneBannerDeferred)
        assertEquals("g-2", h.app.megaphoneBanner.current?.megaphoneID, "새 글 배너가 닫히면 확성기가 바로 이어 뜬다")
    }

    @Test
    fun tappingOpensThatConversationAndSignOutClears() = runTest {
        val h = rig()
        // 그룹 방: 알림을 눌렀을 때와 같은 곳(딥링크 대상 해석 한 문 — 대화방 문이 닫힌 계정이면 지금 탭).
        h.app.push.handleResponse(room, PhonePushAction.open)
        advanceUntilIdle()
        val notificationTap = h.app.router.lastOpenedTarget
        h.app.openRoute(PhoneRouteTarget.Message("someone-else"))
        h.app.push.didReceive(room)
        h.app.messageBanner.open()
        advanceUntilIdle()
        assertNull(h.app.messageBanner.current)
        assertEquals(notificationTap, h.app.router.lastOpenedTarget)

        h.app.push.didReceive(dm)
        h.app.messageBanner.open()
        advanceUntilIdle()
        assertEquals(PhoneRouteTarget.Message("peer-2"), h.app.router.lastOpenedTarget)

        h.app.push.didReceive(dm)
        assertTrue(h.app.messageBanner.current != null)
        h.app.session.signOut()
        advanceUntilIdle()
        assertNull(h.app.messageBanner.current, "로그아웃하면 앞 계정의 배너를 내린다")
    }

    /** 확성기 뒤에서 기다리던 앞 계정의 새 글이 로그아웃 뒤 다음 계정 화면에 뜨지 않는다(60초 안이라도). */
    @Test
    fun signOutDropsTheWaitingBannerToo() = runTest {
        val h = rig()
        h.app.megaphoneBanner.presentFromPush("g-1", senderName = "보낸이", body = "📢 모두 안녕", senderID = "peer-9")
        h.app.push.didReceive(dm)
        assertEquals("peer-2", h.app.messageBanner.pending?.peerID, "전제: 확성기 뒤에서 기다린다")
        h.app.session.signOut()
        advanceUntilIdle()
        assertNull(h.app.messageBanner.pending, "앞 계정의 기다리던 글이 남았다")
        assertNull(h.app.messageBanner.current)
    }

    @Test
    fun closesByItselfAfterFiveSeconds() = runTest {
        val h = rig()
        h.app.push.didReceive(dm)
        testScheduler.advanceTimeBy(4_900)
        runCurrent()
        assertTrue(h.app.messageBanner.current != null)
        testScheduler.advanceTimeBy(200)
        runCurrent()
        assertNull(h.app.messageBanner.current)
    }
}
