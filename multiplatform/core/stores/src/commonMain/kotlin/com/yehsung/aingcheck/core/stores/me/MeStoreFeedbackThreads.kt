// 원본: 없음 — 〔판 14 · B15 · 대표 #d_M2r92tNfmYOb '지금 하기' · 운영 #d_Kt39EhArfGP3(12-08 07:39)〕 제보 답장을 주고받는 이력(안드로이드가 먼저).
//
// 다섯 가지(아이폰 · 맥이 같은 갈래로 옮긴다 — android-v14-b15-done.md):
//  ① 새 자동 호출은 하나: feedback_list 가 비어 있지 않을 때 feedback_threads 한 번(캡처 feedback_shots 와 같은 자리).
//  ② 이어 쓰기 스위치가 꺼져 있으면 화면은 지금과 같다 — 이어 쓴 글이 없는 제보는 답장 한 줄(admin_note) · 입력 칸 없음(FeedbackThreadRules).
//  ③ 되돌린 서버(PGRST202 · 404)면 이력을 버린다 → 지금처럼. 다른 실패는 서 있던 이력을 둔다(내 글이 잠깐 사라지지 않게).
//  ④ 보내기 실패면 글을 그대로 둔다(제보 쓰기와 같은 약속). 성공이면 서버가 준 줄을 붙이고(같은 line_id 면 붙이지 않음) **보낸 글만** 비운다.
//  ⑤ 다시 열림(reopened)이면 목록의 상태 칩도 '미해결'로. 이어 쓰기는 푸시 · 답장 배지 · '새 답장' 점을 움직이지 않는다.
// 이어 쓴 글은 사용자가 쓴 글이다 — 로그 · print 금지.
package com.yehsung.aingcheck.core.stores.me

import com.yehsung.aingcheck.core.net.AuthErrorDisposition
import com.yehsung.aingcheck.core.net.AuthErrorRules
import com.yehsung.aingcheck.core.net.fetchFeedbackThreads
import com.yehsung.aingcheck.core.net.sendFeedbackFollowUp
import com.yehsung.aingcheck.core.session.outlivingTheScreen
import com.yehsung.aingcheck.core.wire.SupabaseWorkServiceError
import com.yehsung.aingcheck.core.wire.models.FeedbackFollowUpOutcome
import com.yehsung.aingcheck.core.wire.models.FeedbackReport
import com.yehsung.aingcheck.core.wire.models.FeedbackStatus
import com.yehsung.aingcheck.core.wire.models.FeedbackThread
import com.yehsung.aingcheck.core.wire.models.FeedbackThreadRules
import com.yehsung.aingcheck.core.wire.models.FeedbackThreadText
import com.yehsung.aingcheck.core.wire.models.FeedbackThreadWire
import com.yehsung.aingcheck.core.wire.models.FeedbackThreadsOutcome

// ---------------------------------------------------------------- 파생값

/** 이 제보를 줄 목록으로 그릴 이력(null 이면 지금처럼 답장 한 줄). */
fun MeStore.shownFeedbackThread(reportID: String): FeedbackThread? = FeedbackThreadRules.shownThread(feedbackThreads, reportID)

/** 이 제보에 이어 쓰기 칸을 보이는가. */
fun MeStore.isFollowUpComposerShown(reportID: String): Boolean =
    FeedbackThreadRules.composerShown(feedbackThreads, feedbackThreads?.thread(reportID))

/** 칸 대신 보일 한 줄(스위치가 켜졌는데 못 쓸 때). */
fun MeStore.followUpBlockLine(reportID: String): String? = FeedbackThreadRules.blockLine(feedbackThreads, feedbackThreads?.thread(reportID))

/** 이 제보의 이어 쓰기 초안. */
fun MeStore.followUpDraft(reportID: String): String = feedbackFollowUpDrafts[key(reportID)].orEmpty()

/** 이 제보의 이어 쓰기 안내(실패 등). */
fun MeStore.followUpNotice(reportID: String): String? = feedbackFollowUpNotices[key(reportID)]

/** 이어 쓰기 글자 상한(서버 `body_max`). */
val MeStore.followUpBodyMax: Int get() = feedbackThreads?.bodyMax ?: FeedbackThreadWire.defaultBodyMax

/** 지금 [이어 쓰기]를 누를 수 있는가. */
fun MeStore.canSendFollowUp(reportID: String): Boolean =
    feedbackFollowUpSending == null && context.sessionStore.isSignedIn && isFollowUpComposerShown(reportID) &&
        FeedbackThreadRules.isSendable(followUpDraft(reportID), followUpBodyMax)

fun MeStore.setFollowUpDraft(reportID: String, text: String) {
    val k = key(reportID)
    feedbackFollowUpDrafts = if (text.isEmpty()) feedbackFollowUpDrafts - k else feedbackFollowUpDrafts + (k to text)
    if (k in feedbackFollowUpNotices) feedbackFollowUpNotices = feedbackFollowUpNotices - k
}

private fun key(reportID: String): String = reportID.trim().lowercase()

private fun MeStore.setFollowUpNotice(reportID: String, text: String?) {
    val k = key(reportID)
    feedbackFollowUpNotices = if (text == null) feedbackFollowUpNotices - k else feedbackFollowUpNotices + (k to text)
}

// ---------------------------------------------------------------- 읽기

/** 목록이 비어 있지 않으면 **한 번에** 이력을 받는다(①). 되돌린 서버면 버리고(③) 다른 실패는 조용히 둔다. */
internal suspend fun MeStore.loadFeedbackThreads(reports: List<FeedbackReport>, generation: Int) {
    if (!context.sessionStore.isSignedIn || reports.isEmpty()) return
    val ids = reports.map { key(it.id) }
    val service = context.service
    // 목록을 잇달아 다시 받을 때 늦게 온 옛 응답이 새 이력을 덮지 않게.
    val serial = nextSerial("feedbackThreads")
    try {
        val outcome = context.withSessionRetry { s -> service.fetchFeedbackThreads(s.accessToken, ids) }
        if (generation != context.generation || !isCurrent("feedbackThreads", serial)) return
        if (outcome is FeedbackThreadsOutcome.Ok && feedbackThreads != outcome.threads) feedbackThreads = outcome.threads
    } catch (e: Throwable) {
        if (generation != context.generation || !isCurrent("feedbackThreads", serial)) return
        if (AuthErrorRules.classify(e) == AuthErrorDisposition.cancelled) return
        if (isMissingThreads(e)) feedbackThreads = null
    }
}

/** "이 서버에는 그 함수가 없다"(되돌림) — 404 · PGRST202. */
private fun isMissingThreads(e: Throwable): Boolean = when (e) {
    SupabaseWorkServiceError.DatabaseSchemaMissing -> true
    is SupabaseWorkServiceError.InvalidResponse -> e.statusCode == 404
    else -> false
}

// ---------------------------------------------------------------- 이어 쓰기

suspend fun MeStore.sendFeedbackFollowUp(reportID: String) = outlivingTheScreen { sendFeedbackFollowUpToEnd(reportID) }

private suspend fun MeStore.sendFeedbackFollowUpToEnd(reportID: String) {
    if (!canSendFollowUp(reportID)) return
    val k = key(reportID)
    val draft = followUpDraft(k)
    val body = FeedbackThreadRules.normalized(draft)
    val generation = context.generation
    val service = context.service
    feedbackFollowUpSending = k
    setFollowUpNotice(k, null)
    try {
        val outcome = try {
            context.withSessionRetry { s -> service.sendFeedbackFollowUp(s.accessToken, k, body) }
        } catch (e: Throwable) {
            if (generation != context.generation) return
            if (AuthErrorRules.classify(e) == AuthErrorDisposition.cancelled) return
            if (isMissingThreads(e)) {
                // 되돌린 서버 — 칸을 숨기고 지금처럼(글은 남긴다).
                feedbackThreads = null
            } else {
                setFollowUpNotice(k, FeedbackThreadText.sendFailed)
            }
            return
        }
        if (generation != context.generation) return
        applyFollowUp(k, draft, outcome)
    } finally {
        if (generation == context.generation) feedbackFollowUpSending = null
    }
}

private fun MeStore.applyFollowUp(k: String, sentDraft: String, outcome: FeedbackFollowUpOutcome) {
    val threads = feedbackThreads ?: return
    val current = threads.thread(k) ?: return
    when (outcome) {
        is FeedbackFollowUpOutcome.Ok -> {
            var next = outcome.line?.let(current::appending) ?: current
            if (outcome.reopened) next = next.copy(status = outcome.status ?: FeedbackStatus.Open, reopens = false)
            // 보내기 전에 떠난 이력 받기가 늦게 와 방금 붙인 줄을 지우지 않게 — 그 응답을 낡은 것으로 만든다.
            nextSerial("feedbackThreads")
            feedbackThreads = threads.replacing(next)
            // 보낸 글만 비운다 — 보내는 동안 더 쓴 글은 남긴다.
            if (followUpDraft(k) == sentDraft) setFollowUpDraft(k, "")
            if (outcome.reopened) {
                val reopened = outcome.status ?: FeedbackStatus.Open
                feedbackList = feedbackList.map { if (key(it.id) == k) it.copy(status = reopened) else it }
            }
            // 줄을 못 읽었다(앞으로를 위한 방어) — 목록 · 이력을 다시 받는다.
            if (outcome.line == null) launch { loadFeedback() }
        }
        is FeedbackFollowUpOutcome.Invalid -> setFollowUpNotice(
            k,
            when (outcome.reason) {
                "too_long" -> FeedbackThreadText.tooLong(outcome.max ?: threads.bodyMax)
                "empty" -> FeedbackThreadText.empty
                else -> FeedbackThreadText.sendFailed
            },
        )
        is FeedbackFollowUpOutcome.Blocked -> {
            feedbackThreads = if (outcome.code == "off") {
                threads.copy(followUpOn = false)
            } else {
                threads.replacing(current.copy(canFollowUp = false, block = outcome.code ?: FeedbackThreadWire.BLOCK_UNKNOWN))
            }
        }
        FeedbackFollowUpOutcome.Unauthorized -> setFollowUpNotice(k, FeedbackThreadText.sendFailed)
    }
}
