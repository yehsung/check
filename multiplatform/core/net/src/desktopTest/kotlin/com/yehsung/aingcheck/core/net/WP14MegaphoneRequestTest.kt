// 계약: server-contract.md §3-8 · §13-6 F(새 기본값 인자는 값이 있을 때만 키) · checkcore-group-layer.md §3-7 · §4-5 · §8(megaphone_feed 앞 두 키는 null 도) (g1)
// 〔판 10 · WP-14〕 확성기 세 RPC 의 실제 본문 — legacy(팀 없음)는 판 9 와 한 바이트도 다르지 않고, group 은 `p_team_id` 하나만 더한다.
// 기준선은 다른 입력이다: 같은 호출의 teamID null / "g-1".
package com.yehsung.aingcheck.core.net

import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.WireTextRules
import com.yehsung.aingcheck.testkit.mock.MockRouter
import com.yehsung.aingcheck.testkit.mock.StubResponse
import io.ktor.client.HttpClient
import kotlinx.coroutines.runBlocking
import kotlin.test.Test
import kotlin.test.assertEquals

class WP14MegaphoneRequestTest {
    private object UnusedTextRules : WireTextRules {
        override fun sanitized(raw: String): String = error("글자 규칙을 쓰지 않는다")
        override fun hasVisibleContent(text: String): Boolean = error("글자 규칙을 쓰지 않는다")
        override fun statusMessageSanitized(raw: String): String = error("글자 규칙을 쓰지 않는다")
    }

    private fun service(router: MockRouter): SupabaseWorkService {
        val client = HttpClient(router.engine) { SupabaseWorkService.clientConfig(this) }
        return SupabaseWorkService("https://golden.invalid", "k", client, { SwiftDate(1_796_083_200.0) }, UnusedTextRules) { "ABCDEF12-0000-4000-8000-000000000000" }
    }

    /** 한 번 불러 나간 본문 글자(바이트 그대로 — 키 차례까지). */
    private fun body(rpc: String, reply: String, call: suspend (SupabaseWorkService) -> Unit): String {
        val router = MockRouter().rpc(rpc, StubResponse.Json(reply))
        runBlocking { call(service(router)) }
        router.assertAllRouted()
        val request = router.requests.single()
        assertEquals("/rest/v1/rpc/$rpc", request.path)
        return request.bodyText
    }

    @Test
    fun sendMegaphoneCarriesTeamOnlyWhenGiven() {
        val reply = """{"status":"ok","recipients":3}"""
        // legacy — 판 9 와 같은 바이트(키 둘 · 차례 그대로).
        assertEquals("""{"p_body":"모두 안녕","p_request_id":"r1"}""", body("send_megaphone", reply) { it.sendMegaphoneRaw(TOKEN, "모두 안녕", "r1") })
        assertEquals("""{"p_body":"모두 안녕","p_request_id":"r1"}""", body("send_megaphone", reply) { it.sendMegaphoneRaw(TOKEN, "모두 안녕", "r1", null) })
        // group — 셋째 키 하나만.
        assertEquals("""{"p_body":"모두 안녕","p_request_id":"r1","p_team_id":"g-1"}""", body("send_megaphone", reply) { it.sendMegaphoneRaw(TOKEN, "모두 안녕", "r1", "g-1") })
    }

    @Test
    fun megaphoneInfoIsEmptyObjectWithoutTeam() {
        val reply = """{"status":"ok","price":30,"recipients":3}"""
        assertEquals("{}", body("megaphone_info", reply) { it.megaphoneInfoRaw(TOKEN) })
        assertEquals("""{"p_team_id":"g-1"}""", body("megaphone_info", reply) { it.megaphoneInfoRaw(TOKEN, "g-1") })
    }

    @Test
    fun megaphoneFeedKeepsTwoKeysAndAddsTeamOnlyWhenGiven() {
        // 앞 두 키는 null 도 싣는다(checkcore §8 — 지금 Kotlin · Swift 와 같다), 셋째는 값이 있을 때만.
        assertEquals("""{"p_before_us":null,"p_limit":30}""", body("megaphone_feed", "[]") { it.fetchMegaphoneFeed(TOKEN, null, 30) })
        assertEquals("""{"p_before_us":9007199254740993,"p_limit":30}""", body("megaphone_feed", "[]") { it.fetchMegaphoneFeed(TOKEN, 9_007_199_254_740_993L, 30) })
        assertEquals("""{"p_before_us":null,"p_limit":30,"p_team_id":"g-1"}""", body("megaphone_feed", "[]") { it.fetchMegaphoneFeed(TOKEN, null, 30, "g-1") })
    }

    @Test
    fun feedRowsReadDeletedSenderAndTeam() = runBlocking<Unit> {
        val reply = """[{"megaphone_id":"m1","sender_id":null,"sender_display_name":"탈퇴한 사용자","sender_avatar_url":null,"body":"안녕","recipients":4,""" +
            """"is_mine":false,"created_epoch_ms":5000,"created_epoch_us":5000000,"from_deleted":true,"team_id":"g-1"},""" +
            """{"megaphone_id":"m2","sender_id":"s","sender_display_name":"보낸이","sender_avatar_url":null,"body":"안녕","recipients":4,""" +
            """"is_mine":false,"created_epoch_ms":4000,"created_epoch_us":4000000,"from_deleted":"x","team_id":null}]"""
        val router = MockRouter().rpc("megaphone_feed", StubResponse.Json(reply))
        val page = service(router).fetchMegaphoneFeed(TOKEN, null, 30, "g-1")
        assertEquals(listOf(true, null), page.rows.map { it.fromDeleted }, "모양이 틀린 칸은 그 칸만 null")
        assertEquals(listOf("g-1", null), page.rows.map { it.teamId })
        assertEquals(2, page.wireRowCount)
    }

    private companion object {
        const val TOKEN = "token"
    }
}
