// 원본: 없음 — 〔판 14 · B15〕 제보 답장 이력 와이어 · 화면 판정(계약 B15-feedback-reply-thread-contract.md 12-08 07:40 의 응답 꼴 그대로).
package com.yehsung.aingcheck.core.wire.models

import com.yehsung.aingcheck.core.wire.json.SwiftJson
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertIs
import kotlin.test.assertNull
import kotlin.test.assertTrue

class FeedbackThreadWireTest {
    private val a = "0f8fad5b-d9cb-469f-a165-70867728950e"
    private val b = "7c9e6679-7425-40de-944b-e07fc1f90ae7"

    private fun threads(json: String) = FeedbackThreadWire.threads(SwiftJson.decode(FeedbackThreadsResponse.serializer(), json))
    private fun followUp(json: String) = FeedbackThreadWire.followUp(SwiftJson.decode(FeedbackFollowUpResponse.serializer(), json))

    /** 계약의 ok 꼴 — 큰 line_id(Long) · 소수초 6자리 · 모르는 from 은 그 줄만 버림 · id 는 소문자 · 모르는 칸은 무시. */
    @Test
    fun threadsOkFollowsTheContract() {
        val outcome = threads(
            """{"status":"ok","followup_on":false,"body_max":1000,"extra":1,"threads":[
              {"report_id":"${a.uppercase()}","report_status":"done","can_follow_up":true,"block":null,"reopens":true,"lines":[
                {"line_id":9007199254740993,"from":"admin","body":"반영했어요.","created_at":"2026-12-08T07:39:05.123456+00:00"},
                {"line_id":2,"from":"robot","body":"?","created_at":"2026-12-08T07:40:00+00:00"},
                {"line_id":3,"from":"reporter","body":"고마워요","created_at":"2026-12-08T07:41:00Z"}]},
              {"report_id":"$b","report_status":"open","can_follow_up":false,"block":"wait_reply","reopens":false,"lines":[]},
              {"report_id":null,"lines":[]}]}""",
        )
        val ok = assertIs<FeedbackThreadsOutcome.Ok>(outcome).threads
        assertFalse(ok.followUpOn)
        assertEquals(1000, ok.bodyMax)
        assertEquals(listOf(a, b), ok.byReport.keys.toList())
        val first = ok.thread(a.uppercase())!!
        assertEquals(FeedbackStatus.Done, first.status)
        assertTrue(first.canFollowUp)
        assertTrue(first.reopens)
        assertEquals(listOf(9007199254740993L, 3L), first.lines.map { it.id })
        assertEquals(listOf(FeedbackLineAuthor.Admin, FeedbackLineAuthor.Reporter), first.lines.map { it.author })
        assertEquals(1_796_715_545.123456, first.lines[0].createdAt!!.timeIntervalSince1970, 1e-3)
        val second = ok.thread(b)!!
        assertFalse(second.canFollowUp)
        assertEquals("wait_reply", second.block)
        // 못 쓴다면서 까닭이 비면 '모름'으로 잠근다.
        val blank = assertIs<FeedbackThreadsOutcome.Ok>(threads("""{"status":"ok","followup_on":true,"threads":[{"report_id":"$a","can_follow_up":false,"lines":[]}]}""")).threads
        assertEquals(FeedbackThreadWire.BLOCK_UNKNOWN, blank.thread(a)!!.block)
        assertEquals(FeedbackThreadWire.defaultBodyMax, blank.bodyMax)
        assertEquals(FeedbackThreadsOutcome.Unauthorized, threads("""{"status":"unauthorized"}"""))
        assertEquals(FeedbackThreadsOutcome.Invalid, threads("""{"status":"invalid"}"""))
        assertEquals(FeedbackThreadsOutcome.Unknown("later"), threads("""{"status":"later"}"""))
    }

    @Test
    fun followUpOutcomesFollowTheContract() {
        val ok = assertIs<FeedbackFollowUpOutcome.Ok>(
            followUp("""{"status":"ok","duplicate":false,"reopened":true,"report_status":"open","line":{"line_id":41,"from":"reporter","body":"다시 봐 주세요","created_at":"2026-12-08T08:00:00+00:00"}}"""),
        )
        assertEquals(41L, ok.line!!.id)
        assertTrue(ok.reopened)
        assertFalse(ok.duplicate)
        assertEquals(FeedbackStatus.Open, ok.status)
        assertEquals(FeedbackFollowUpOutcome.Invalid("too_long", 1000), followUp("""{"status":"invalid","reason":"too_long","max":1000}"""))
        assertEquals(FeedbackFollowUpOutcome.Blocked("off", null), followUp("""{"status":"off"}"""))
        assertEquals(FeedbackFollowUpOutcome.Blocked("rate_limited", 20), followUp("""{"status":"rate_limited","max":20}"""))
        assertEquals(FeedbackFollowUpOutcome.Blocked("not_found", null), followUp("""{"status":"not_found"}"""))
        assertEquals(FeedbackFollowUpOutcome.Unauthorized, followUp("""{"status":"unauthorized"}"""))
        // 요청 본문 — 키 둘 · 소문자 id 는 부르는 쪽이 만든다.
        assertEquals("""{"p_report_ids":["$a"]}""", SwiftJson.encode(FeedbackThreadsRequest.serializer(), FeedbackThreadsRequest(listOf(a))))
        assertEquals("""{"p_report_id":"$a","p_body":"글"}""", SwiftJson.encode(FeedbackFollowUpRequest.serializer(), FeedbackFollowUpRequest(a, "글")))
    }

    /** 스위치가 꺼져 있으면 지금과 같다 — 이어 쓴 글이 없는 제보는 이력으로 그리지 않고 칸도 없다. */
    @Test
    fun switchOffLooksLikeToday() {
        val admin = FeedbackLine(1, FeedbackLineAuthor.Admin, "답", null)
        val mine = FeedbackLine(2, FeedbackLineAuthor.Reporter, "내 글", null)
        val plain = FeedbackThread(a, FeedbackStatus.Open, canFollowUp = false, block = "off", reopens = false, lines = listOf(admin))
        val written = FeedbackThread(b, FeedbackStatus.Open, canFollowUp = false, block = "off", reopens = false, lines = listOf(admin, mine))
        val off = FeedbackThreads(followUpOn = false, bodyMax = 1000, byReport = mapOf(a to plain, b to written))
        assertNull(FeedbackThreadRules.shownThread(off, a), "꺼져 있으면 답장 한 줄(지금처럼)")
        assertEquals(written, FeedbackThreadRules.shownThread(off, b), "이미 이어 쓴 글은 꺼져도 남는다")
        assertFalse(FeedbackThreadRules.composerShown(off, written))
        assertNull(FeedbackThreadRules.blockLine(off, written), "꺼져 있으면 까닭도 말하지 않는다")
        assertNull(FeedbackThreadRules.shownThread(null, a))

        val on = FeedbackThreads(followUpOn = true, bodyMax = 1000, byReport = mapOf(a to plain.copy(canFollowUp = true, block = null), b to written.copy(block = "thread_full")))
        assertEquals(on.thread(a), FeedbackThreadRules.shownThread(on, a))
        assertTrue(FeedbackThreadRules.composerShown(on, on.thread(a)))
        assertFalse(FeedbackThreadRules.composerShown(on, on.thread(b)))
        assertEquals("이 제보는 더 쓸 수 없어요. 새 제보로 보내 주세요.", FeedbackThreadRules.blockLine(on, on.thread(b)))
        assertNull(FeedbackThreadRules.blockLine(on, on.thread(a)))
    }

    @Test
    fun blockWordsAndCounting() {
        assertEquals("오늘은 더 이어 쓸 수 없어요. 내일 다시 써 주세요.", FeedbackThreadText.block("rate_limited"))
        assertEquals("운영자 답을 기다리는 중이에요. 답이 오면 다시 쓸 수 있어요.", FeedbackThreadText.block("wait_reply"))
        assertEquals("처리가 끝난 제보예요. 새 제보로 보내 주세요.", FeedbackThreadText.block("closed"))
        assertEquals("지금은 이어 쓸 수 없어요.", FeedbackThreadText.block("someday"))
        assertEquals("지금은 이어 쓸 수 없어요.", FeedbackThreadText.block(null))
        // 서버 char_length = 코드포인트: 그림 글자 하나(서로게이트 둘)는 1, 결합 그래핌(👍🏽)은 2.
        assertEquals(1, FeedbackThreadRules.codePoints("😀"))
        assertEquals(2, FeedbackThreadRules.codePoints("👍🏽"))
        assertEquals("3/1000", FeedbackThreadRules.counterText("가나다", 1000))
        assertFalse(FeedbackThreadRules.isSendable("  \n ", 1000))
        assertTrue(FeedbackThreadRules.isSendable(" 가 ", 1000))
        assertTrue(FeedbackThreadRules.isSendable("가".repeat(5), 5))
        assertFalse(FeedbackThreadRules.isSendable("가".repeat(6), 5))
        // 같은 id 는 두 번 붙지 않는다.
        val t = FeedbackThread(a, null, true, null, false, emptyList())
        val line = FeedbackLine(7, FeedbackLineAuthor.Reporter, "x", null)
        assertEquals(1, t.appending(line).appending(line).lines.size)
    }
}
