// W1-g 완료 기준 ③: 앱이 시작하면 채널이 계약 id·중요도로 있다. 그리고 사양 → 게시까지(PendingIntent 의 라우트·수락 증표).
// 〔다듬기 3 · DV-09〕 그룹 채널 셋은 시작이 아니라 그룹 화면 문이 열릴 때(또는 그 푸시를 게시하기 직전에) 만든다 · 지우지 않는다.
package com.yehsung.aingcheck.android.push

import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import androidx.test.core.app.ApplicationProvider
import com.yehsung.aingcheck.android.app.AingApplication
import com.yehsung.aingcheck.android.routing.AingRoute
import com.yehsung.aingcheck.android.routing.RouteIntents
import com.yehsung.aingcheck.android.routing.RouteRequest
import com.yehsung.aingcheck.android.shell.MainActivity
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36])
class NotificationChannelsTest {
    private val app get() = ApplicationProvider.getApplicationContext<AingApplication>()
    private val manager get() = app.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

    private val groupKinds = setOf("team_chat", "team_join_request", "team_join_result")
    private val pan9Kinds = setOf("message", "gomoku_invite", "chess_invite", "feedback_reply", "work_check")
    private fun ids(): Set<String> = manager.notificationChannels.map { it.id }.toSet()

    @Test
    fun channelsWithContractIds() {
        val atStart = manager.notificationChannels.associateBy { it.id }
        // 〔다듬기 3 · DV-09〕 시작할 때(legacy 일 수 있다): 판 9 다섯 + 대결 신청 여섯. 그룹 셋은 없다 — 시스템 알림 설정에 '그룹' 글자가 보이지 않게.
        assertEquals(pan9Kinds + NotificationSpecWp18Test.NEW_KINDS - groupKinds, atStart.keys)
        assertTrue("시작 채널에 '그룹' 글자가 있다", atStart.values.none { "그룹" in it.name.toString() || "그룹" in it.description.orEmpty() })
        // 대결 신청 채널은 이름 · 설명에 '그룹'이 없어 시작할 때 그대로 둔다(기준선 — 위 판정이 늘 참인 판정이 아니다: 그룹 채널 이름에는 있다).
        assertTrue(AingChannel.entries.filter { it.groupGated }.all { "그룹" in it.title })
        assertEquals(NotificationChannels.groupChannels.map { it.id }.toSet(), groupKinds)
        // 그룹 화면 문이 열리면 셋을 만든다 → 판 9 다섯 + 판 10 아홉. report_admin 은 만들지 않는다(A-18).
        NotificationChannels.ensureGroup(app)
        val channels = manager.notificationChannels.associateBy { it.id }
        assertEquals(pan9Kinds + NotificationSpecWp18Test.NEW_KINDS, channels.keys)
        assertEquals(NotificationManager.IMPORTANCE_HIGH, channels.getValue("message").importance)
        assertEquals(NotificationManager.IMPORTANCE_HIGH, channels.getValue("work_check").importance)
        assertEquals(NotificationManager.IMPORTANCE_DEFAULT, channels.getValue("feedback_reply").importance)
        assertEquals("근무 확인", channels.getValue("work_check").name)
        // 〔WP-18〕 대화방 · 가입 요청 · 대결 신청은 HIGH, 가입 결과는 DEFAULT. 이름은 한국어 채널 제목.
        for (id in NotificationSpecWp18Test.NEW_KINDS - "team_join_result") {
            assertEquals(id, NotificationManager.IMPORTANCE_HIGH, channels.getValue(id).importance)
        }
        assertEquals(NotificationManager.IMPORTANCE_DEFAULT, channels.getValue("team_join_result").importance)
        assertEquals("그룹 대화방", channels.getValue("team_chat").name)
        assertEquals("아잉 마작 초대", channels.getValue("mahjong_invite").name)
        assertFalse("report_admin 채널이 생겼다", "report_admin" in channels.keys)
        // 서버 set_push_prefs 가 받는 키(판 9 넷 + G07 셋 + 07a 여섯) · work_check 는 없다.
        assertEquals(
            listOf("message", "gomoku_invite", "chess_invite", "feedback_reply") + AingChannel.entries.drop(5).map { it.id },
            AingChannel.entries.mapNotNull { it.prefsKey },
        )
        assertFalse(NotificationChannels.isBlockedBySystem(app, AingChannel.MESSAGE)!!)
        // 멱등 · 지우지 않음: 시작 · 그룹 문을 다시 돌려도 채널 수 · id 가 같다(다음 시작이 그룹 셋을 지우지 않는다).
        NotificationChannels.ensure(app)
        NotificationChannels.ensureGroup(app)
        assertEquals(channels.keys, ids())
    }

    // 없으면: 켜는 날 그룹 채널이 영영 안 생기거나(시작에서 뺐으므로), 문이 닫히면 채널을 지워 사용자가 바꾼 설정을 잃는다.
    @Test
    fun groupChannelsAreCreatedWhenTheGroupGateOpensAndNeverDeleted() = runTest {
        val gate = MutableStateFlow(false)
        var ensured = 0
        val follower = launch { NotificationChannels.followGroupGate(gate) { ensured += 1; NotificationChannels.ensureGroup(app) } }
        runCurrent()
        assertEquals("문이 닫힌 동안 그룹 채널을 만들었다", 0, ensured)
        assertTrue(ids().intersect(groupKinds).isEmpty())
        gate.value = true
        runCurrent()
        assertEquals(1, ensured)
        assertTrue(ids().containsAll(groupKinds))
        // 되돌리는 날(문이 다시 닫힘): 지우지 않는다 · 더 따라가지 않는다(다시 열려도 또 만들 일이 없다).
        gate.value = false
        runCurrent()
        gate.value = true
        runCurrent()
        assertEquals(1, ensured)
        assertTrue(ids().containsAll(groupKinds))
        assertTrue(follower.isCompleted)
    }

    // 없으면: 그룹 문을 알기 전(콜드 스타트 FCM)에 온 대화방 푸시가 없는 채널로 가 시스템이 조용히 버린다.
    @Test
    fun groupPushBeforeTheGateStillPostsByCreatingItsChannel() {
        shadowOf(manager).setNotificationsEnabled(true)
        assertFalse("team_chat" in ids())
        val spec = (NotificationSpecs.decide(
            mapOf("type" to "team_chat", "team_id" to "t1", "title" to "아잉 데모팀", "body" to "안녕하세요"), null,
        ) as PushDecision.Post).spec
        assertEquals(AingChannel.TEAM_CHAT, spec.channel)
        assertTrue(app.container.notificationPoster.post(spec))
        assertEquals("team_chat", shadowOf(manager).allNotifications.first { it.channelId == "team_chat" }.channelId)
        // 그 채널 하나만 만든다(가입 요청 · 결과 채널은 그 푸시가 오거나 문이 열릴 때).
        assertEquals(setOf("team_chat"), ids().intersect(groupKinds))
        assertEquals("그룹 대화방", manager.getNotificationChannel("team_chat").name)
    }

    @Test
    fun postedInviteOpensRouteAndAcceptCarriesProof() {
        shadowOf(manager).setNotificationsEnabled(true)
        val route = AingRoute.GomokuInvite("m1")
        val spec = (NotificationSpecs.decide(mapOf("type" to "gomoku_invite", "match_id" to "m1", "title" to "오목 신청", "body" to "b"), null, duelsEnabled = true) as PushDecision.Post).spec
        assertTrue(app.container.notificationPoster.post(spec))
        val posted = shadowOf(manager).allNotifications.single()
        assertEquals("gomoku_invite", posted.channelId)
        val tap = shadowOf(posted.contentIntent).savedIntent
        assertEquals(MainActivity::class.java.name, tap.component?.className)
        assertEquals(RouteIntents.ACTION_OPEN_ROUTE, tap.action)
        assertEquals(route.url, tap.getStringExtra(RouteIntents.EXTRA_ROUTE))
        assertNull("본문 탭에 수락 증표가 실렸다", tap.getStringExtra(RouteIntents.EXTRA_PROOF))
        val accept = shadowOf(posted.actions.single().actionIntent).savedIntent
        val proof = app.container.routeProof.value()
        assertEquals(proof, accept.getStringExtra(RouteIntents.EXTRA_PROOF))
        // 그 Intent 를 셸이 읽으면 수락이 참이다(다른 증표면 거짓 — RouteIntentsTest).
        assertEquals(RouteRequest(route, accept = true), RouteIntents.parse(RouteIntents.read(accept)!!, proof))
        assertTrue(shadowOf(posted.contentIntent).isActivityIntent)
        // 증표가 실린 PendingIntent 는 바꿀 수 없어야 한다(FLAG_IMMUTABLE — 받은 쪽이 fillIn 으로 extra 를 바꾸지 못하게).
        assertTrue("본문 PendingIntent 가 바뀔 수 있다", shadowOf(posted.contentIntent).isImmutable)
        assertTrue("[수락] PendingIntent 가 바뀔 수 있다", shadowOf(posted.actions.single().actionIntent).isImmutable)
        // 기준선(다른 입력): 같은 판별이 FLAG_MUTABLE 로 만든 PendingIntent 는 거짓으로 읽는다 — 위 참이 늘 참인 판별이 아니다.
        val mutable = PendingIntent.getActivity(app, 99, Intent(app, MainActivity::class.java), PendingIntent.FLAG_MUTABLE)
        assertFalse(shadowOf(mutable).isImmutable)
    }

    @Test
    fun messagesShareAGroupAndReplaceByPeer() {
        shadowOf(manager).setNotificationsEnabled(true)
        fun msg(peer: String, body: String) =
            (NotificationSpecs.decide(mapOf("type" to "message", "peer_id" to peer, "title" to "보낸사람", "body" to body), null) as PushDecision.Post).spec
        app.container.notificationPoster.post(msg("p1", "하나"))
        app.container.notificationPoster.post(msg("p1", "둘"))
        app.container.notificationPoster.post(msg("p2", "셋"))
        val active = shadowOf(manager).activeNotifications.associate { it.tag to it.notification }
        // 상대별 하나(p1 은 둘째가 첫째를 갈아 끼움) + 묶음 요약 하나.
        assertEquals(setOf("message-p1", "message-p2", "message-summary"), active.keys)
        assertEquals("둘", active.getValue("message-p1").extras.getCharSequence("android.text").toString())
        assertTrue(active.values.all { it.group == NotificationSpecs.MESSAGE_GROUP })
        val taps = active.values.mapNotNull { it.contentIntent }
        assertEquals("상대별 알림 둘에 탭 PendingIntent 가 있다(요약은 없다)", 2, taps.size)
        assertTrue("메시지 알림 PendingIntent 가 바뀔 수 있다", taps.all { shadowOf(it).isImmutable })
    }

    @Test
    fun nothingIsPostedWhenNotificationsAreOff() {
        shadowOf(manager).setNotificationsEnabled(false)
        val spec = (NotificationSpecs.decide(mapOf("type" to "work_check"), null) as PushDecision.Post).spec
        assertFalse(app.container.notificationPoster.post(spec))
        assertEquals(0, shadowOf(manager).size())
    }
}
