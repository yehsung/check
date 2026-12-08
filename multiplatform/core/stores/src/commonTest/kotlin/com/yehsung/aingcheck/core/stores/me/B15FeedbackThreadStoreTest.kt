// 원본: 없음 — 〔판 14 · B15 · #d_M2r92tNfmYOb〕 제보 답장 이력 · 이어 쓰기 스토어(안드로이드가 먼저 — 아이폰 · 맥이 같은 갈래를 옮긴다).
package com.yehsung.aingcheck.core.stores.me

import com.yehsung.aingcheck.core.wire.models.FeedbackLineAuthor
import com.yehsung.aingcheck.core.wire.models.FeedbackStatus
import com.yehsung.aingcheck.core.wire.models.FeedbackThreadText
import kotlinx.coroutines.CompletableDeferred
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
class B15FeedbackThreadStoreTest {
    private val replied = "0f8fad5b-d9cb-469f-a165-70867728950e"
    private val fresh = "7c9e6679-7425-40de-944b-e07fc1f90ae7"

    private val list = """[
      {"id":"$replied","user_id":"user-1","kind":"bug","body":"앱이 멈춰요","status":"done","admin_note":"고쳤어요","admin_note_at":"2026-09-16T08:00:00+00:00","created_at":"2026-09-15T05:00:00+00:00"},
      {"id":"$fresh","user_id":"user-1","kind":"request","body":"색을 바꿔 주세요","status":"open","created_at":"2026-09-17T02:00:00+00:00"}]"""

    private fun threads(on: Boolean, repliedBlock: String? = null, mine: Boolean = false) = """{"status":"ok","followup_on":$on,"body_max":1000,"threads":[
      {"report_id":"$replied","report_status":"done","can_follow_up":${repliedBlock == null},"block":${repliedBlock?.let { "\"$it\"" } ?: "null"},"reopens":true,"lines":[
        {"line_id":11,"from":"admin","body":"고쳤어요","created_at":"2026-09-16T08:00:00+00:00"}${if (mine) """,{"line_id":12,"from":"reporter","body":"고마워요","created_at":"2026-09-16T09:00:00+00:00"}""" else ""}]},
      {"report_id":"$fresh","report_status":"open","can_follow_up":true,"block":null,"reopens":false,"lines":[]}]}"""

    private fun line(id: Long, body: String) = """{"line_id":$id,"from":"reporter","body":"$body","created_at":"2026-09-17T03:00:00+00:00"}"""

    private fun harness(scope: TestScope, threadsReply: () -> MeReply, followUp: (String) -> MeReply = { MeReply.Json("""{"status":"off"}""") }) =
        MeHarness(scope) { r ->
            when (r.rpcName) {
                "feedback_list" -> MeReply.Json(list)
                "feedback_reply_latest" -> MeReply.Json("\"2026-09-16T08:00:00+00:00\"")
                "feedback_threads" -> threadsReply()
                "feedback_follow_up" -> followUp(r.bodyText)
                else -> null
            }
        }

    /** 스위치가 꺼져 있으면 지금과 같다: 이력을 받아도 답장 한 줄로 그리고 칸이 없다. 부르는 것은 목록 뒤 한 번. */
    @Test
    fun switchOffKeepsTodaysScreen() = runTest {
        val h = harness(this, { MeReply.Json(threads(on = false, repliedBlock = "off")) })
        h.signIn()
        h.store.feedbackDidAppear()
        advanceUntilIdle()
        assertEquals(1, h.server.count("feedback_threads"))
        // 차례는 목록 차례(최신순) · 소문자.
        assertEquals("""{"p_report_ids":["$fresh","$replied"]}""", h.server.bodies("feedback_threads").single())
        assertFalse(h.store.feedbackThreads!!.followUpOn)
        assertNull(h.store.shownFeedbackThread(replied))
        assertNull(h.store.shownFeedbackThread(fresh))
        assertFalse(h.store.isFollowUpComposerShown(fresh))
        assertNull(h.store.followUpBlockLine(replied))
        assertEquals(0, h.server.count("feedback_follow_up"))
        h.assertClean()
    }

    /** 늦게 온 옛 이력 응답이 새 이력을 덮지 않는다(목록을 잇달아 다시 받을 때 — 차례 번호). 뮤테이션 M15 생존 메움. */
    @Test
    fun lateOldThreadsDoNotOverwriteNewer() = runTest {
        val gate = CompletableDeferred<Unit>()
        var calls = 0
        val h = harness(this, {
            calls += 1
            if (calls == 1) MeReply.Gate(gate, MeReply.Json(threads(on = false, repliedBlock = "off"))) else MeReply.Json(threads(on = true))
        })
        h.signIn()
        advanceUntilIdle()
        // 문이 닫힌 동안 가상 시계를 넘기지 않는다(runCurrent) — 넘기면 HTTP 상한이 먼저 터져 '늦은 응답'이 아니라 '실패'를 재게 된다.
        h.store.feedbackDidAppear()
        runCurrent()
        assertEquals(1, h.server.count("feedback_threads"))
        h.store.feedbackDidAppear()
        runCurrent()
        assertEquals(2, h.server.count("feedback_threads"))
        assertTrue(h.store.feedbackThreads!!.followUpOn, "새 응답(켜짐)")
        gate.complete(Unit)
        runCurrent()
        advanceUntilIdle()
        assertTrue(h.store.feedbackThreads!!.followUpOn, "늦게 온 옛 응답(꺼짐)은 버린다")
        h.assertClean()
    }

    /** 꺼진 뒤에도 이미 이어 쓴 글은 사라지지 않는다(켰다가 끈 경우). */
    @Test
    fun writtenLinesStayWhenSwitchedOff() = runTest {
        val h = harness(this, { MeReply.Json(threads(on = false, repliedBlock = "off", mine = true)) })
        h.signIn()
        h.store.feedbackDidAppear()
        advanceUntilIdle()
        val shown = h.store.shownFeedbackThread(replied)!!
        assertEquals(listOf(FeedbackLineAuthor.Admin, FeedbackLineAuthor.Reporter), shown.lines.map { it.author })
        assertFalse(h.store.isFollowUpComposerShown(replied))
        h.assertClean()
    }

    /** 되돌린 서버(404 · PGRST202)면 이력이 없다 → 지금처럼. 다시 열면 다시 묻는다. */
    @Test
    fun missingFunctionFallsBackToToday() = runTest {
        val h = harness(this, { MeReply.missingFunction })
        h.signIn()
        h.store.feedbackDidAppear()
        advanceUntilIdle()
        assertNull(h.store.feedbackThreads)
        assertNull(h.store.shownFeedbackThread(replied))
        assertEquals("고쳤어요", h.store.feedbackList.first { it.id == replied }.reply)
        h.store.feedbackDidDisappear()
        h.store.feedbackDidAppear()
        advanceUntilIdle()
        assertEquals(2, h.server.count("feedback_threads"))
        h.assertClean()
    }

    /** 받아 둔 이력이 있어도 서버가 되돌려지면(PGRST202) 버린다 → 지금처럼. 망 실패는 서 있던 이력을 둔다(내 글이 잠깐 사라지지 않게). */
    @Test
    fun rollbackDropsHeldThreadsButOfflineKeepsThem() = runTest {
        var reply: MeReply = MeReply.Json(threads(on = true, mine = true))
        val h = harness(this, { reply })
        h.signIn()
        h.store.feedbackDidAppear()
        advanceUntilIdle()
        assertEquals(2, h.store.shownFeedbackThread(replied)!!.lines.size)
        reply = MeReply.Offline
        h.store.feedbackDidDisappear()
        h.store.feedbackDidAppear()
        advanceUntilIdle()
        assertEquals(2, h.store.shownFeedbackThread(replied)?.lines?.size, "끊김은 이력을 지우지 않는다")
        reply = MeReply.missingFunction
        h.store.feedbackDidDisappear()
        h.store.feedbackDidAppear()
        advanceUntilIdle()
        assertNull(h.store.feedbackThreads, "되돌린 서버면 이력을 버린다")
        assertNull(h.store.shownFeedbackThread(replied))
        h.assertClean()
    }

    /** 켜지면: 칸이 서고, 보내면 서버 줄을 붙이고 보낸 글만 비운다. 같은 줄(두 번 누름)은 한 번만. 다시 열림이면 상태 칩도. */
    @Test
    fun switchOnSendsAndAppends() = runTest {
        var next = 0
        val h = harness(this, { MeReply.Json(threads(on = true)) }) { body ->
            next += 1
            when (next) {
                1 -> MeReply.Json("""{"status":"ok","duplicate":false,"reopened":true,"report_status":"open","line":${line(21, "다시 봐 주세요")}}""")
                else -> MeReply.Json("""{"status":"ok","duplicate":true,"reopened":false,"report_status":"open","line":${line(21, "다시 봐 주세요")}}""")
            }
        }
        h.signIn()
        h.store.feedbackDidAppear()
        advanceUntilIdle()
        assertTrue(h.store.isFollowUpComposerShown(replied))
        assertEquals(h.store.feedbackThreads!!.thread(replied), h.store.shownFeedbackThread(replied))
        assertFalse(h.store.canSendFollowUp(replied), "빈 글은 못 보낸다")
        h.store.setFollowUpDraft(replied, "  다시 봐 주세요\n")
        assertTrue(h.store.canSendFollowUp(replied))
        h.store.sendFeedbackFollowUp(replied)
        advanceUntilIdle()
        assertEquals("""{"p_report_id":"$replied","p_body":"다시 봐 주세요"}""", h.server.bodies("feedback_follow_up").single())
        val after = h.store.shownFeedbackThread(replied)!!
        assertEquals(listOf(11L, 21L), after.lines.map { it.id })
        assertEquals("", h.store.followUpDraft(replied))
        assertEquals(FeedbackStatus.Open, h.store.feedbackList.first { it.id == replied }.status, "다시 열림 → 목록 칩도 미해결")
        assertFalse(after.reopens)
        // 두 번 누름 — 서버가 같은 줄을 돌려준다 → 하나만.
        h.store.setFollowUpDraft(replied, "다시 봐 주세요")
        h.store.sendFeedbackFollowUp(replied)
        advanceUntilIdle()
        assertEquals(listOf(11L, 21L), h.store.shownFeedbackThread(replied)!!.lines.map { it.id })
        // 이어 쓰기는 답장 배지 · '본 시각'을 움직이지 않는다(목록을 다시 받지 않는다).
        assertEquals(1, h.server.count("feedback_list"))
        h.assertClean()
    }

    /** 못 씀(답 기다림) → 글은 남고 칸 대신 까닭 한 줄. 끊김 → 글은 남고 안내. 스위치가 꺼짐으로 바뀌면 칸을 숨긴다. */
    @Test
    fun refusalsKeepTheDraft() = runTest {
        var reply: MeReply = MeReply.Json("""{"status":"wait_reply","max":5}""")
        val h = harness(this, { MeReply.Json(threads(on = true)) }) { reply }
        h.signIn()
        h.store.feedbackDidAppear()
        advanceUntilIdle()
        h.store.setFollowUpDraft(replied, "하나 더")
        h.store.sendFeedbackFollowUp(replied)
        advanceUntilIdle()
        assertEquals("하나 더", h.store.followUpDraft(replied))
        assertFalse(h.store.isFollowUpComposerShown(replied))
        assertEquals(FeedbackThreadText.block("wait_reply"), h.store.followUpBlockLine(replied))

        reply = MeReply.Offline
        h.store.setFollowUpDraft(fresh, "새 글")
        h.store.sendFeedbackFollowUp(fresh)
        advanceUntilIdle()
        assertEquals("새 글", h.store.followUpDraft(fresh))
        assertEquals(FeedbackThreadText.sendFailed, h.store.followUpNotice(fresh))
        h.store.setFollowUpDraft(fresh, "새 글!")
        assertNull(h.store.followUpNotice(fresh), "고쳐 쓰면 안내가 내려간다")

        reply = MeReply.Json("""{"status":"invalid","reason":"too_long","max":1000}""")
        h.store.sendFeedbackFollowUp(fresh)
        advanceUntilIdle()
        assertEquals(FeedbackThreadText.tooLong(1000), h.store.followUpNotice(fresh))

        reply = MeReply.Json("""{"status":"off"}""")
        h.store.sendFeedbackFollowUp(fresh)
        advanceUntilIdle()
        assertFalse(h.store.feedbackThreads!!.followUpOn)
        assertFalse(h.store.isFollowUpComposerShown(fresh))
        assertEquals("새 글!", h.store.followUpDraft(fresh))
        h.assertClean()
    }

    /** 로그아웃하면 이력 · 초안이 다음 계정으로 넘어가지 않는다. */
    @Test
    fun signOutClearsThreadsAndDrafts() = runTest {
        val h = harness(this, { MeReply.Json(threads(on = true)) })
        h.signIn()
        h.store.feedbackDidAppear()
        advanceUntilIdle()
        h.store.setFollowUpDraft(replied, "남기면 안 되는 글")
        h.store.reset()
        assertNull(h.store.feedbackThreads)
        assertEquals("", h.store.followUpDraft(replied))
    }
}
