// 계약: server-contract.md §7-3 A · §13-2 ◇33 · checkcore-group-layer.md §2-2 (g1, 계약서로 먼저 짬 — Swift 골든이 생기면 대조)
package com.yehsung.aingcheck.core.net

import com.yehsung.aingcheck.core.wire.SupabaseWorkServiceError
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.WireTextRules
import com.yehsung.aingcheck.testkit.golden.Golden
import com.yehsung.aingcheck.testkit.golden.GoldenCanonical
import com.yehsung.aingcheck.testkit.golden.int
import com.yehsung.aingcheck.testkit.golden.string
import io.ktor.client.HttpClient
import io.ktor.client.engine.mock.MockEngine
import io.ktor.client.engine.mock.respond
import io.ktor.http.HttpHeaders
import io.ktor.http.HttpStatusCode
import io.ktor.http.headersOf
import kotlinx.coroutines.runBlocking
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

/**
 * 문지기 거절(HTTP 426 · 본문 `code = AING_UPDATE_REQUIRED`) → [SupabaseWorkServiceError.UpdateRequired]. 다른 갈래로 접히면 막기 화면이 안 뜨고
 * "로그인 실패" · "DB 스키마 필요" 같은 엉뚱한 문구가 선다. 처분은 **일시**(로그아웃 아님). 기존 분류 골든(classify.json)은 한 줄도 바뀌지 않는다.
 */
class ServiceErrorUpdateRequiredTest {
    /** 고정 판 1 의 거절 본문 그대로(server-contract.md §13-2 ◇33 — 안드로이드 문구). */
    private val gateBody = """{"code":"AING_UPDATE_REQUIRED","message":"플레이 스토어에서 새 버전으로 업데이트해 주세요.","details":null,"hint":null}"""

    private fun classify(status: Int, body: String) = ServiceErrorClassifier.classify(status, body.encodeToByteArray())

    @Test
    fun gateRefusalsBecomeUpdateRequired() {
        val message = "플레이 스토어에서 새 버전으로 업데이트해 주세요."
        assertEquals(SupabaseWorkServiceError.UpdateRequired(message), classify(426, gateBody), "426 + 본문")
        assertEquals(SupabaseWorkServiceError.UpdateRequired(null), classify(426, ""), "426 빈 본문")
        assertEquals(SupabaseWorkServiceError.UpdateRequired(null), classify(426, "<html>upgrade</html>"), "426 JSON 아님")
        assertEquals(SupabaseWorkServiceError.UpdateRequired(message), classify(400, gateBody), "400 + code(Supabase 가 426 을 못 낼 때 — Q1)")
        assertEquals(SupabaseWorkServiceError.UpdateRequired(message), classify(403, gateBody), "403 + code")
        assertEquals(SupabaseWorkServiceError.UpdateRequired(null), classify(400, """{"code":"aing_update_required"}"""), "대소문자 무시")
        assertEquals(SupabaseWorkServiceError.UpdateRequired(null), classify(400, """{"code":"AING_UPDATE_REQUIRED","message":"   "}"""), "빈 문구 = null")
        assertEquals("updateRequired", classify(426, "").caseName)
    }

    /** 기준선(같은 본문 모양, 코드만 다름): 거절이 아닌 code · 정수 code(GoTrue) · 2xx 는 지금 갈래 그대로. */
    @Test
    fun otherCodesKeepTheirBranches() {
        assertEquals(SupabaseWorkServiceError.DatabaseSchemaMissing, classify(404, """{"code":"PGRST202","message":"Could not find the function in the schema cache"}"""))
        assertEquals(SupabaseWorkServiceError.AuthMessage("다른 거절"), classify(400, """{"code":"AING_OTHER","message":"다른 거절"}"""))
        assertEquals(SupabaseWorkServiceError.EmailNotConfirmed, classify(400, """{"code":400,"error_code":"email_not_confirmed","msg":"Email not confirmed"}"""))
        assertFalse(ServiceErrorClassifier.isUpdateRequired(200, gateBody.encodeToByteArray()), "2xx 는 거절이 아니다")
        assertTrue(ServiceErrorClassifier.isUpdateRequired(426, ByteArray(0)))
    }

    @Test
    fun updateRequiredIsTransientAndUsesServerMessage() {
        assertEquals(AuthErrorDisposition.transient, AuthErrorRules.classify(SupabaseWorkServiceError.UpdateRequired(null)))
        assertEquals("서버 문구", AuthErrorRules.message(SupabaseWorkServiceError.UpdateRequired("서버 문구"), "실패"))
        assertEquals(AuthErrorRules.updateRequiredFallback, AuthErrorRules.message(SupabaseWorkServiceError.UpdateRequired(null), "실패"))
    }

    /** contract/golden/errors/classify.json 의 분류 줄은 그대로다(거절 판정이 맨 앞에 섰어도 기존 상태·본문 어느 줄도 가로채지 않는다). */
    @Test
    fun classifyGoldenStillGreen() {
        val golden = Golden.load("errors/classify")
        var checked = 0
        for (c in golden.cases) {
            val id = c.string("id")
            if (!id.startsWith("classify-")) continue
            val got = ServiceErrorClassifier.classify(c.int("status"), c.string("body").encodeToByteArray())
            assertFalse(got is SupabaseWorkServiceError.UpdateRequired, "$id 가 거절로 접혔다")
            assertEquals(GoldenCanonical.text(c["error"]!!), GoldenCanonical.text(dumpError(got)), id)
            checked++
        }
        assertTrue(checked >= 20, "골든 줄이 너무 적다($checked) — 경로가 바뀌었으면 시험이 헛돈다")
    }

    /** 서비스: 어느 요청이든 거절을 받으면 걸쇠가 서고 고리가 울린다 — 던지는 오류는 UpdateRequired. 2xx 는 걸쇠를 건드리지 않는다. */
    @Test
    fun serviceTripsTheLatchOnAnyRefusal(): Unit = runBlocking {
        var status = 426
        val engine = MockEngine { respond(gateBody, HttpStatusCode.fromValue(status), headersOf(HttpHeaders.ContentType, "application/json")) }
        val s = SupabaseWorkService(
            "https://golden.invalid", "anon", HttpClient(engine) { SupabaseWorkService.clientConfig(this) },
            { SwiftDate(1_790_000_000.0) }, NoText, clientHeader = "android/10", newUUIDString = { "ABCDEF12-0000-4000-8000-000000000000" },
        )
        var rings = 0
        s.onUpdateRequired = { rings++ }
        assertNull(s.updateRequiredLatch.snapshot)
        val error = assertFailsWith<SupabaseWorkServiceError.UpdateRequired> { s.fetchOwnMembership("tok", "u") }
        assertEquals("플레이 스토어에서 새 버전으로 업데이트해 주세요.", error.serverMessage)
        assertEquals(1, rings)
        assertEquals(error.serverMessage, s.updateRequiredLatch.snapshot?.message)
        assertEquals(SwiftDate(1_790_000_000.0), s.updateRequiredLatch.snapshot?.at)
        // 대결 RPC 몸통(rawRequest 를 직접 보는 길)도 같은 걸쇠를 지난다.
        assertFailsWith<SupabaseWorkServiceError.UpdateRequired> { s.duelRPC("gomoku_state", "{}".encodeToByteArray(), "tok", kotlinx.serialization.json.JsonObject.serializer()) }
        assertEquals(2, rings)
        status = 200
        s.updateRequiredLatch.clear()
        s.send("/rest/v1/rpc/client_release", "POST", emptyList(), "{}".encodeToByteArray(), null, null)
        assertNull(s.updateRequiredLatch.snapshot, "2xx 는 걸쇠를 세우지 않는다")
        assertEquals(2, rings)
    }

    private object NoText : WireTextRules {
        override fun sanitized(raw: String): String = raw
        override fun hasVisibleContent(text: String): Boolean = text.isNotEmpty()
        override fun statusMessageSanitized(raw: String): String = raw
    }
}
