// 〔판 13 · A02〕 본인 루비 내역 전선(계약 A02-ruby-ledger-page-contract.md). 합성 JSON.
package com.yehsung.aingcheck.core.wire.group

import com.yehsung.aingcheck.core.wire.models.RubyLedgerPage
import com.yehsung.aingcheck.core.wire.models.RubyLedgerPageRequest
import kotlinx.serialization.json.JsonPrimitive
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

class RubyLedgerModelsDecodeTest {
    // 없으면: 본문 키가 계약(p_before_id · p_limit)과 달라 PostgREST 가 함수를 못 찾고(404) 내역이 영영 '볼 수 없어요'에 머문다.
    @Test
    fun bodyIsExactlyTheContractKeysAndTheFirstPageLeavesTheCursorOut() {
        assertEquals("""{"p_limit":30}""", sortedBody(RubyLedgerPageRequest.serializer(), RubyLedgerPageRequest(null, 30)))
        assertEquals("""{"p_before_id":14371,"p_limit":30}""", sortedBody(RubyLedgerPageRequest.serializer(), RubyLedgerPageRequest(14371, 30)))
    }

    @Test
    fun readsTheContractExampleField() {
        val page = decodeWire(
            RubyLedgerPage.serializer(),
            """{"status":"ok","balance":125,"items":[{"id":14400,"at":"2026-12-06T01:54:42.123+00:00","kst_day":"2026-12-06","delta":-4,""" +
                """"balance_after":125,"kind":"ultra","game":null,"label":"울트라 사기","extra":{"count":1}}],"next_before_id":14371}""",
        )
        assertEquals("ok", page.status)
        assertEquals(125L, page.balance)
        assertEquals(14371L, page.nextBeforeId)
        val row = page.items!!.single()
        assertEquals(14400L, row.id)
        assertEquals("2026-12-06T01:54:42.123+00:00", row.at)
        assertEquals("2026-12-06", row.kstDay)
        assertEquals(-4L, row.delta)
        assertEquals(125L, row.balanceAfter)
        assertEquals("ultra", row.kind)
        assertNull(row.game)
        assertEquals("울트라 사기", row.label)
        assertEquals(JsonPrimitive(1), row.extra!!["count"])
        // 끝 쪽: next_before_id null.
        assertNull(decodeWire(RubyLedgerPage.serializer(), """{"status":"ok","balance":0,"items":[],"next_before_id":null}""").nextBeforeId)
    }

    @Test
    fun aRowWithoutAnIdIsDroppedAndOddFieldsBecomeNull() {
        val page = decodeWire(
            RubyLedgerPage.serializer(),
            """{"status":"ok","items":[{"label":"id 없음","delta":3},{"id":"9007","delta":"x","extra":[1],"kind":7,"label":"글자 id"},{"id":9006,"delta":5}],"next_before_id":"9006"}""",
        )
        // id 없는 줄은 버린다(다음 쪽 커서라서). 글자 id(jsonb 가 글자로 낸 판)는 읽는다.
        assertEquals(listOf(9007L, 9006L), page.items!!.map { it.id })
        val odd = page.items!!.first()
        assertNull(odd.delta)
        assertNull(odd.extra, "배열 extra 는 버린다")
        assertNull(odd.kind)
        assertEquals("글자 id", odd.label)
        assertEquals(9006L, page.nextBeforeId)
    }

    @Test
    fun unauthorizedCarriesOnlyTheStatus() {
        val page = decodeWire(RubyLedgerPage.serializer(), """{"status":"unauthorized"}""")
        assertEquals("unauthorized", page.status)
        assertNull(page.items)
        assertNull(page.balance)
        assertNull(page.nextBeforeId)
    }
}
