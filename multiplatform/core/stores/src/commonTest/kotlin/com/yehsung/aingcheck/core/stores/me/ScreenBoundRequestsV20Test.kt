// 원본: 없음(안드로이드 판 20 · 전체 점검 12-23 — 근무 시작이 탭을 옮기면 사라지던 것과 같은 고장)
// 저장 · 보내기를 누르고 화면이 사라져도(부른 코루틴이 취소돼도) 왕복은 끝까지 가고, 한 번만 가고, 실패면 까닭 한 줄이 남는다.
package com.yehsung.aingcheck.core.stores.me

import com.yehsung.aingcheck.core.wire.models.FeedbackText
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class ScreenBoundRequestsV20Test {
    private class Rig(val h: MeHarness, val gate: CompletableDeferred<Unit>)

    private fun TestScope.rig(rpc: String, then: MeReply): Rig {
        val gate = CompletableDeferred<Unit>()
        val h = MeHarness(this) { r: RecordedRequest ->
            when (r.rpcName) {
                rpc -> MeReply.Gate(gate, then)
                "feedback_list" -> MeReply.Json("[]")
                "feedback_reply_latest" -> MeReply.Json("null")
                else -> null
            }
        }
        h.signIn()
        advanceUntilIdle()
        return Rig(h, gate)
    }

    /** 누르고 → 답이 오기 전에 화면이 사라지고 → 돌아와 한 번 더 누르고 → 그제야 답이 온다. */
    private fun TestScope.leaveWhileSending(r: Rig, press: suspend () -> Unit) {
        val screen = launch { press() }
        runCurrent()
        screen.cancel()
        runCurrent()
        launch { press() }
        runCurrent()
        r.gate.complete(Unit)
        advanceUntilIdle()
    }

    @Test
    fun feedbackIsSentOnceAndClearedWhenTheScreenIsLeft() = runTest {
        val r = rig("submit_feedback", MeReply.Json("\"r-1\""))
        r.h.store.feedbackDraft = "알림이 안 와요"
        leaveWhileSending(r) { r.h.store.sendFeedback() }
        assertEquals(1, r.h.server.count("submit_feedback"))
        assertEquals(FeedbackText.sendSuccess, r.h.store.feedbackNotice)
        assertEquals("", r.h.store.feedbackDraft)
        assertFalse(r.h.store.isSendingFeedback)
    }

    @Test
    fun failedFeedbackKeepsTheTextAndSaysWhy() = runTest {
        val r = rig("submit_feedback", MeReply.serverDown)
        r.h.store.feedbackDraft = "알림이 안 와요"
        leaveWhileSending(r) { r.h.store.sendFeedback() }
        assertEquals("알림이 안 와요", r.h.store.feedbackDraft, "못 보낸 글은 남는다")
        assertTrue(!r.h.store.feedbackNotice.isNullOrEmpty(), "까닭 한 줄이 남는다")
        assertFalse(r.h.store.isSendingFeedback)
    }

    @Test
    fun displayNameIsSavedOnceWhenTheScreenIsLeft() = runTest {
        val r = rig("set_display_name", MeReply.Json("""{"status":"forbidden_word"}"""))
        r.h.store.displayNameDraft = "운영자"
        leaveWhileSending(r) { r.h.store.saveDisplayName() }
        assertEquals(1, r.h.server.count("set_display_name"))
        assertEquals(MeText.displayNameForbiddenWord, r.h.store.displayNameNotice, "떠난 뒤에 온 거절도 까닭이 남는다")
        assertFalse(r.h.store.isUpdatingDisplayName)
    }

    @Test
    fun statusMessageIsSavedOnceWhenTheScreenIsLeft() = runTest {
        val r = rig("set_status_message", MeReply.Json("""{"status":"forbidden_word"}"""))
        r.h.store.statusMessageDraft = "나쁜 말"
        leaveWhileSending(r) { r.h.store.saveStatusMessage() }
        assertEquals(1, r.h.server.count("set_status_message"))
        assertTrue(r.h.store.isStatusMessageNoticeError)
        assertFalse(r.h.store.isUpdatingStatusMessage)
    }
}
