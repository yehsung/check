// 〔판 10 · WP-17〕 `report_content` 응답 읽기(운영 20260918180000 · 20261114101000 — `{status, report_id, blocked, message_attached}` ·
// 상태값 ok · invalid · invalid_reason · too_long · rate_limit · unauthorized). 판 9 는 sendNoBody 로 본문을 버려 rate_limit 도 성공으로 보였다.
//  ① 요청 바이트는 판 9 그대로(다섯 키 언제나 · 로그인 토큰) ② status 를 읽어 돌려준다 ③ 본문 모양이 달라도(빈 본문 · null · 배열) 던지지 않고 status null
//  ④ 4xx/5xx 는 지금처럼 던진다.
package com.yehsung.aingcheck.core.net

import com.yehsung.aingcheck.core.wire.SupabaseWorkServiceError
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.WireTextRules
import com.yehsung.aingcheck.core.wire.models.ContentReportReason
import com.yehsung.aingcheck.testkit.mock.MockRouter
import com.yehsung.aingcheck.testkit.mock.StubResponse
import io.ktor.client.HttpClient
import kotlinx.coroutines.runBlocking
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertNull

class WP17ReportContentStatusTest {
    private object UnusedTextRules : WireTextRules {
        override fun sanitized(raw: String): String = error("글자 규칙을 쓰지 않는다")
        override fun hasVisibleContent(text: String): Boolean = error("글자 규칙을 쓰지 않는다")
        override fun statusMessageSanitized(raw: String): String = error("글자 규칙을 쓰지 않는다")
    }

    private fun service(router: MockRouter): SupabaseWorkService {
        val client = HttpClient(router.engine) { SupabaseWorkService.clientConfig(this) }
        return SupabaseWorkService("https://golden.invalid", "k", client, { SwiftDate(1_796_083_200.0) }, UnusedTextRules) { "ABCDEF12-0000-4000-8000-000000000000" }
    }

    private suspend fun call(body: String, status: Int = 200) =
        MockRouter().rpc("report_content", StubResponse.Json(body, status = status)).let { router ->
            service(router).reportContent("user-token", "peer-1", ContentReportReason.spam, "", null, alsoBlock = true) to router
        }

    @Test
    fun readsTheStatusWordsInsteadOfSwallowingThem(): Unit = runBlocking {
        val (ok, router) = call("""{"status":"ok","report_id":"r-1","blocked":true,"message_attached":false}""")
        assertEquals("ok", ok.status)
        assertEquals("r-1", ok.reportId)
        assertEquals(true, ok.blocked)
        assertEquals(false, ok.messageAttached)
        // 요청은 판 9 그대로 — 다섯 키(빈 상세 · 메시지 id 는 null) · 로그인 토큰.
        val request = router.requests.single()
        assertEquals("""{"p_target":"peer-1","p_reason":"spam","p_detail":null,"p_message_id":null,"p_block":true}""", request.bodyText)
        assertEquals("Bearer user-token", request.headers.entries.first { it.key.equals("Authorization", ignoreCase = true) }.value.single())
        assertEquals("rate_limit", call("""{"status":"rate_limit","code":"REPORT_RATE_LIMIT","retry_after_seconds":86400}""").first.status)
        assertEquals("invalid", call("""{"status":"invalid"}""").first.status)
        assertEquals("too_long", call("""{"status":"too_long","max_length":200}""").first.status)
    }

    @Test
    fun unreadableSuccessBodiesAreNotErrors(): Unit = runBlocking {
        for (body in listOf("", "null", "{}", "[]", """{"status":5}""", "not json")) {
            val (response, _) = call(body)
            assertNull(response.status, "본문 '$body' 에서 status 를 지어냈다")
        }
    }

    @Test
    fun httpFailuresStillThrow(): Unit = runBlocking {
        assertFailsWith<SupabaseWorkServiceError> { call("""{"message":"boom"}""", status = 500) }
        assertFailsWith<SupabaseWorkServiceError> { call("""{"code":"PGRST202","message":"Could not find the function"}""", status = 404) }
    }
}
