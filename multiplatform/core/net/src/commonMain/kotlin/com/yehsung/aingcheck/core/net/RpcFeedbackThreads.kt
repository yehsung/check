// 원본: 없음 — 〔판 14 · B15 · #d_M2r92tNfmYOb · 운영 #d_Kt39EhArfGP3〕 제보 답장 이력 RPC 둘(제보자). 계약: B15-feedback-reply-thread-contract.md(12-08 07:40).
// 머리글 · 로그인 토큰은 다른 RPC 와 같다. 되돌린 서버는 PGRST202(함수 없음) → 부르는 쪽이 지금처럼(답장 한 줄) 그린다.
// 이어 쓴 글은 사용자가 쓴 글이다 — 로그 금지.
package com.yehsung.aingcheck.core.net

import com.yehsung.aingcheck.core.wire.models.FeedbackFollowUpOutcome
import com.yehsung.aingcheck.core.wire.models.FeedbackFollowUpRequest
import com.yehsung.aingcheck.core.wire.models.FeedbackFollowUpResponse
import com.yehsung.aingcheck.core.wire.models.FeedbackThreadWire
import com.yehsung.aingcheck.core.wire.models.FeedbackThreadsOutcome
import com.yehsung.aingcheck.core.wire.models.FeedbackThreadsRequest
import com.yehsung.aingcheck.core.wire.models.FeedbackThreadsResponse

/** 내 제보들의 주고받은 줄(feedback_list 뒤 **한 번에**). 남의 id · 없는 id 는 서버가 조용히 뺀다. */
suspend fun SupabaseWorkService.fetchFeedbackThreads(accessToken: String, reportIDs: List<String>): FeedbackThreadsOutcome {
    val body = encode(FeedbackThreadsRequest.serializer(), FeedbackThreadsRequest(reportIDs.map(FeedbackThreadWire::reportKey).take(FeedbackThreadWire.maxIDs)))
    val data = send(FeedbackThreadWire.threadsPath, "POST", emptyList(), body, accessToken, null)
    return FeedbackThreadWire.threads(decode(FeedbackThreadsResponse.serializer(), data))
}

/** 내 제보에 한 줄 이어 쓴다(서버가 앞뒤 빈칸을 걷는다 · 2분 안 같은 글은 한 줄로 접는다). */
suspend fun SupabaseWorkService.sendFeedbackFollowUp(accessToken: String, reportID: String, body: String): FeedbackFollowUpOutcome {
    val request = encode(FeedbackFollowUpRequest.serializer(), FeedbackFollowUpRequest(FeedbackThreadWire.reportKey(reportID), body))
    val data = send(FeedbackThreadWire.followUpPath, "POST", emptyList(), request, accessToken, null)
    return FeedbackThreadWire.followUp(decode(FeedbackFollowUpResponse.serializer(), data))
}
