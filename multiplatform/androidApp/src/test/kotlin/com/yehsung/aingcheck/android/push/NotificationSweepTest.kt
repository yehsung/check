// 〔판 16 · 12-18 4번 · #d_S8FOvbAXA8bE〕 읽은 대화 · 지난 근무 확인 알림 지우기 — 알림 뒤에 새로 받은 값으로만 지운다.
package com.yehsung.aingcheck.android.push

import android.app.NotificationManager
import android.content.Context
import androidx.test.core.app.ApplicationProvider
import com.yehsung.aingcheck.android.routing.AingRoute
import com.yehsung.aingcheck.android.routing.RouteRequest
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36])
class NotificationSweepTest {
    private val context: Context get() = ApplicationProvider.getApplicationContext()

    private fun note(tag: String, key: String?, at: Double = 100.0, group: String? = null, summary: Boolean = false) =
        NotificationSweep.Note(tag, 1, group, key, at, summary)

    private val nothing = NotificationSweep.Facts(emptySet(), null, emptySet(), null, workOpen = true, workAt = null, touchOkAt = null, foreground = false)

    @Test
    fun onlyValuesFetchedAfterTheNotificationCount() {
        val msg = note("message-a", NotificationSweep.messageKey("A"), group = "messages")
        val sum = note("messages-summary", null, group = "messages", summary = true)
        val other = note("message-b", NotificationSweep.messageKey("b"), group = "messages")
        // 알림 뒤 이력을 받았고 a 에게 안 읽은 말이 없다 → 지운다. 이력이 알림보다 먼저면(아직 다시 안 읽음) 두지 않는다.
        assertEquals(listOf(msg), NotificationSweep.stale(listOf(msg, other, sum), nothing.copy(unreadPeers = setOf("b"), messagesAt = 101.0)))
        assertEquals(emptyList<NotificationSweep.Note>(), NotificationSweep.stale(listOf(msg), nothing.copy(messagesAt = 99.0)))
        assertEquals(emptyList<NotificationSweep.Note>(), NotificationSweep.stale(listOf(msg), nothing.copy(unreadPeers = setOf("a"), messagesAt = 101.0)))
        // 묶음의 마지막 알림이 지워지면 요약도.
        assertEquals(listOf(msg, sum), NotificationSweep.stale(listOf(msg, sum), nothing.copy(messagesAt = 101.0)))
        // 그룹 방(멘션 포함 — 열쇠는 방).
        val room = note("team_chat_mention:9", NotificationSweep.teamKey("T1"))
        assertEquals(listOf(room), NotificationSweep.stale(listOf(room), nothing.copy(teamsAt = 101.0)))
        assertEquals(emptyList<NotificationSweep.Note>(), NotificationSweep.stale(listOf(room), nothing.copy(unreadTeams = setOf("t1"), teamsAt = 101.0)))
        // 열쇠 없는 알림(옛 판 · 대결 신청)은 그대로.
        assertEquals(emptyList<NotificationSweep.Note>(), NotificationSweep.stale(listOf(note("gomoku-1", null)), nothing.copy(messagesAt = 999.0, teamsAt = 999.0)))
    }

    @Test
    fun workCheckNotificationsGoWhenAnsweredOrOver() {
        val ask = note("work-check", NotificationSweep.WORK_ASK)
        assertEquals("알림 뒤 신호가 닿았다", listOf(ask), NotificationSweep.stale(listOf(ask), nothing.copy(touchOkAt = 101.0)))
        assertEquals("알림 뒤 근무 안 함", listOf(ask), NotificationSweep.stale(listOf(ask), nothing.copy(workOpen = false, workAt = 101.0)))
        assertEquals("아직 답 안 함", emptyList<NotificationSweep.Note>(), NotificationSweep.stale(listOf(ask), nothing.copy(touchOkAt = 99.0, workAt = 101.0)))
        val ended = note("work-check", NotificationSweep.WORK_ENDED)
        assertEquals("뒤에 있는 동안엔 남긴다", emptyList<NotificationSweep.Note>(), NotificationSweep.stale(listOf(ended), nothing.copy(workOpen = false, workAt = 101.0)))
        assertEquals("앱을 열어 봤다", listOf(ended), NotificationSweep.stale(listOf(ended), nothing.copy(workOpen = false, workAt = 101.0, foreground = true)))
    }

    @Test
    fun postedNotificationsCarryTheKeyAndAreCancelled() {
        val poster = NotificationPoster(context, acceptProof = { null })
        fun spec(tag: String, key: String?) = NotificationSpec(AingChannel.MESSAGE, "가나", "안녕", tag, null, RouteRequest(AingRoute.Now), emptyList(), android.app.Notification.CATEGORY_MESSAGE, sweepKey = key)
        poster.post(spec("message-a", NotificationSweep.messageKey("a")))
        poster.post(spec("message-b", NotificationSweep.messageKey("b")))
        poster.post(spec("gomoku-1", null))
        val manager = context.getSystemService(NotificationManager::class.java)
        assertEquals(3, shadowOf(manager).allNotifications.size)
        // 알림 뒤에 받은 값 — 시험 시계와 무관하게 먼 뒤(2286년).
        val far = 1.0e10
        NotificationSweeper.sweep(context, nothing.copy(unreadPeers = setOf("b"), messagesAt = far))
        assertEquals(setOf("message-b", "gomoku-1"), manager.activeNotifications.map { it.tag }.toSet())
    }
}
