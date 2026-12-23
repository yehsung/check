// 〔판 16 다음 · 미룬 A09 · A12〕 신고 검토 마침(report_done)은 '제보 답장' 채널로 서버 글 그대로 · 누르면 앱만(지금 탭) ·
// 제보 마무리(feedback_reply close_notice)는 옛 답장 알림과 같은 길(앱이 '답장' 글을 만들지 않는다 — 서버 글 그대로 · 그 제보로).
package com.yehsung.aingcheck.android.push

import com.yehsung.aingcheck.android.routing.AingRoute
import com.yehsung.aingcheck.android.routing.RouteRequest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class NotificationSpecA09A12Test {
    private fun post(d: PushDecision): NotificationSpec {
        assertTrue("게시돼야 한다: $d", d is PushDecision.Post)
        return (d as PushDecision.Post).spec
    }

    @Test
    fun reportDoneUsesTheFeedbackChannelAndTheServersWords() {
        val data = mapOf(
            "type" to "report_done", "title" to "신고 검토를 마쳤어요", "body" to "보내 주신 신고를 확인했어요. 알려 주셔서 고마워요.",
            "category" to "REPORT_DONE", "thread_id" to "report_done",
        )
        for (foreground in listOf(false, true)) {
            val spec = post(NotificationSpecs.decide(data, viewing = if (foreground) AingRoute.Messages else null, isForeground = foreground))
            assertEquals(AingChannel.FEEDBACK_REPLY, spec.channel)
            assertEquals("신고 검토를 마쳤어요", spec.title)
            assertEquals("보내 주신 신고를 확인했어요. 알려 주셔서 고마워요.", spec.body)
            assertEquals("report_done", spec.tag)
            assertEquals("누르면 앱만 연다(옮길 신고 화면이 없다)", RouteRequest(AingRoute.Now), spec.tap)
        }
        // 글이 비어 와도 빈 알림을 띄우지 않는다.
        assertEquals("신고 검토를 마쳤어요", post(NotificationSpecs.decide(mapOf("type" to "report_done"), viewing = null)).title)
        assertEquals("보낸 제보에 답장이 오거나 신고 검토가 끝나면", AingChannel.FEEDBACK_REPLY.description)
    }

    @Test
    fun aCloseNoticeIsAnOrdinaryFeedbackReplyWithTheServersWords() {
        val report = "0e0e0000-0000-4000-8000-00000000e501"
        val spec = post(
            NotificationSpecs.decide(
                mapOf("type" to "feedback_reply", "report_id" to report, "close_notice" to "true", "title" to "제보 마무리", "body" to "보내 주신 제보를 확인하고 마무리했어요"),
                viewing = null,
            ),
        )
        assertEquals(AingChannel.FEEDBACK_REPLY, spec.channel)
        assertEquals("제보 마무리", spec.title)
        assertEquals("보내 주신 제보를 확인하고 마무리했어요", spec.body)
        assertEquals(RouteRequest(AingRoute.Feedback(report)), spec.tap)
    }
}
