// 원본: Sources/CheckMobileKit/Push/MobileAppModel+Push.swift · PushNotificationCenterAdapter.swift(willPresent · didRegister 전달) @ 3bd04bd
// FCM 수신 처리를 연결째 잰다: 가짜 RemoteMessage(서버 트리거 정본 contract/push/payloads → K7 data 맵) → 진짜 AingMessagingService →
// PushInbox → PushBridge → 폰 로직 입구(PhonePushCoordinator.didReceive 자리). 새 토큰(onNewToken)도 같은 다리로 간다.
package com.yehsung.aingcheck.android.push

import androidx.test.core.app.ApplicationProvider
import com.google.firebase.messaging.RemoteMessage
import com.yehsung.aingcheck.android.app.AingApplication
import com.yehsung.aingcheck.android.routing.RouteTargets
import com.yehsung.aingcheck.feature.phone.push.PhonePushContent
import com.yehsung.aingcheck.feature.phone.push.PhonePushPresentation
import com.yehsung.aingcheck.feature.phone.push.PhonePushPreview
import com.yehsung.aingcheck.android.routing.AingRoute
import com.yehsung.aingcheck.android.routing.RouteRequest
import com.yehsung.aingcheck.testkit.fixtures.RepoFiles
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.cancel
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36])
class PushBridgeTest {
    private val app get() = ApplicationProvider.getApplicationContext<AingApplication>()

    private fun remote(kind: String): RemoteMessage =
        RemoteMessage.Builder("aingcheck-test@fcm.googleapis.com")
            .setData(K7DataMessage.fromSqlPayload(RepoFiles.readText("contract/push/payloads/$kind.json"), kind))
            .build()

    @Test
    fun everyContractPayloadReachesThePhoneCoordinatorEntryWithItsIds() {
        val delivered = mutableListOf<PhonePushContent>()
        val tokens = mutableListOf<String>()
        val scope = CoroutineScope(Dispatchers.Unconfined)
        PushBridge.start(scope, app.container.pushInbox, deliver = { delivered += it; PhonePushPresentation.banner }, token = { tokens += it })
        try {
            val service = Robolectric.buildService(AingMessagingService::class.java).create().get()
            for (kind in listOf("message", "gomoku_invite", "chess_invite", "feedback_reply", "work_check")) service.onMessageReceived(remote(kind))
            // 모르는 type · report_admin(A-18)은 게시하지 않고 조정자에도 가지 않는다.
            service.onMessageReceived(RemoteMessage.Builder("x@fcm.googleapis.com").setData(mapOf("type" to "nope_invite", "match_id" to "t-1")).build())
            service.onMessageReceived(RemoteMessage.Builder("x@fcm.googleapis.com").setData(NotificationSpecWp18Test.REPORT_ADMIN).build())
            assertEquals(
                listOf(
                    PhonePushContent.Message("0a11ce00-0000-4000-8000-00000000a501"),
                    PhonePushContent.GomokuInvite("0f0f0000-0000-4000-8000-00000000f506"),
                    PhonePushContent.ChessInvite("1a1a0000-0000-4000-8000-00000001a507"),
                    PhonePushContent.FeedbackReply("1b1b0000-0000-4000-8000-00000001b508"),
                    PhonePushContent.WorkCheck(null),
                ),
                delivered,
            )
            // 〔WP-18〕 판 10 새 아홉(초안 골든 data) — 같은 다리로 조정자 입구까지, id 는 판정이 고른 라우트에서.
            delivered.clear()
            val team = NotificationSpecWp18Test.TEAM
            service.onMessageReceived(RemoteMessage.Builder("x@fcm.googleapis.com").setData(NotificationSpecWp18Test.TEAM_CHAT).build())
            service.onMessageReceived(RemoteMessage.Builder("x@fcm.googleapis.com").setData(NotificationSpecWp18Test.TEAM_JOIN_REQUEST).build())
            service.onMessageReceived(RemoteMessage.Builder("x@fcm.googleapis.com").setData(NotificationSpecWp18Test.TEAM_JOIN_RESULT).build())
            for (d in NotificationSpecWp18Test.DUELS) {
                service.onMessageReceived(RemoteMessage.Builder("x@fcm.googleapis.com").setData(NotificationSpecWp18Test.duelData(d)).build())
            }
            assertEquals(
                listOf(
                    PhonePushContent.TeamChat(team),
                    PhonePushContent.TeamJoinRequest(team),
                    PhonePushContent.TeamJoinResult(team, approved = true),
                ) + NotificationSpecWp18Test.DUELS.map { PhonePushContent.DuelInvite(RouteTargets.duelGame(it.game), it.match) },
                delivered,
            )
            service.onNewToken("tok-" + "A".repeat(40))
            assertEquals("새 토큰은 조정자로(원문은 기록하지 않는다)", listOf("tok-" + "A".repeat(40)), tokens)
        } finally {
            scope.cancel()
        }
    }

    /**
     * 〔판 14 · B10〕 진짜 서비스 + 진짜 앱 자리(PushInbox): 다리가 붙어 있으면 앞쪽 새 글을 서비스가 게시하지 않는다(앱 안 배너가 맡는다 —
     * 둘 다 뜨면 겹친다). 다리가 없으면(조정자 없음) 서비스가 바로 게시한다 — 알림을 잃지 않는다.
     */
    @Test
    fun theServiceLeavesForegroundChatToAListeningBridgeAndPostsItOtherwise() {
        val manager = app.getSystemService(android.content.Context.NOTIFICATION_SERVICE) as android.app.NotificationManager
        org.robolectric.Shadows.shadowOf(manager).setNotificationsEnabled(true)
        fun posted(tag: String) = org.robolectric.Shadows.shadowOf(manager).activeNotifications.count { it.tag == tag }
        val visible = app.container.visibleRoute
        val service = Robolectric.buildService(AingMessagingService::class.java).create().get()
        val dm = { peer: String -> RemoteMessage.Builder("x@fcm.googleapis.com").setData(mapOf("type" to "message", "peer_id" to peer, "title" to "하늘", "body" to "안녕")).build() }
        visible.setRoute(AingRoute.Now)
        visible.setForeground(true)
        try {
            service.onMessageReceived(dm("no-bridge"))
            assertEquals("받아 갈 다리가 없으면 바로 게시한다", 1, posted("message-no-bridge"))

            val delivered = mutableListOf<PhonePushContent>()
            val scope = CoroutineScope(Dispatchers.Unconfined)
            PushBridge.start(scope, app.container.pushInbox, deliver = { delivered += it; PhonePushPresentation.hidden }, token = {}, post = {})
            try {
                service.onMessageReceived(dm("with-bridge"))
                assertEquals("다리가 있는데 서비스가 게시했다(앱 안 배너와 겹친다)", 0, posted("message-with-bridge"))
                assertEquals(listOf<PhonePushContent>(PhonePushContent.Message("with-bridge", preview = PhonePushPreview("하늘", "안녕"))), delivered)
            } finally {
                scope.cancel()
            }
        } finally {
            visible.setForeground(false)
        }
    }

    /**
     * 〔판 14 · B10〕 앞에서 받은 다른 대화 · 방의 새 글: 서비스가 게시를 미루고(fallback) 조정자에 미리보기를 넘긴다. 조정자가 앱 안 배너로 띄웠으면
     * (`hidden`) 게시하지 않고, 못 띄웠으면(`banner` — 시트 · 대결 판 · 로그아웃) 다리가 그 알림을 그대로 게시한다. 보고 있는 대화(미리보기 · fallback
     * 없음)는 어느 쪽이든 게시하지 않는다.
     */
    @Test
    fun foregroundChatPostsOnlyWhenTheCoordinatorCannotShowTheInAppBanner() {
        val inbox = PushInbox()
        val posted = mutableListOf<NotificationSpec>()
        val delivered = mutableListOf<PhonePushContent>()
        var answer = PhonePushPresentation.hidden
        val scope = CoroutineScope(Dispatchers.Unconfined)
        PushBridge.start(scope, inbox, deliver = { delivered += it; answer }, token = {}, post = { posted += it })
        try {
            val dm = mapOf("type" to "message", "peer_id" to "p-1", "title" to "하늘", "body" to "오늘 저녁")
            val room = NotificationSpecWp18Test.TEAM_CHAT
            inbox.publish(NotificationSpecs.decide(dm, viewing = AingRoute.Now, isForeground = true))
            inbox.publish(NotificationSpecs.decide(room, viewing = AingRoute.Now, isForeground = true))
            assertEquals(
                listOf(
                    PhonePushContent.Message("p-1", preview = PhonePushPreview("하늘", "오늘 저녁")),
                    PhonePushContent.TeamChat(NotificationSpecWp18Test.TEAM, preview = PhonePushPreview(room.getValue("title"), room.getValue("body"))),
                ),
                delivered,
            )
            assertEquals("앱 안 배너로 띄웠는데 시스템 알림도 게시했다", emptyList<NotificationSpec>(), posted)

            answer = PhonePushPresentation.banner
            inbox.publish(NotificationSpecs.decide(dm, viewing = AingRoute.Now, isForeground = true))
            assertEquals("못 띄웠으면 그 알림을 그대로 게시한다", listOf("message-p-1"), posted.map { it.tag })
            assertEquals(RouteRequest(AingRoute.Message("p-1")), posted.single().tap)

            // 보고 있는 대화는 미리보기도 fallback 도 없다 — 조정자가 무엇을 돌려주든 게시하지 않는다.
            posted.clear()
            inbox.publish(NotificationSpecs.decide(dm, viewing = AingRoute.Message("p-1"), isForeground = true))
            assertEquals(emptyList<NotificationSpec>(), posted)
            assertEquals(PhonePushContent.Message("p-1"), delivered.last())
        } finally {
            scope.cancel()
        }
    }
}
