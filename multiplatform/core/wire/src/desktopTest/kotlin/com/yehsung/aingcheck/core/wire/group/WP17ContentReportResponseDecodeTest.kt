// 〔판 10 · WP-17〕 `report_content` 응답 모델(운영 본문 `{status, report_id, blocked, message_attached}`) — 칸은 모두 lossy:
// 한 칸 모양이 틀려도 나머지를 읽고, 없는 칸은 null(부르는 쪽은 status null 을 2xx 성공으로 본다).
package com.yehsung.aingcheck.core.wire.group

import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.core.wire.models.ContentReportResponse
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

class WP17ContentReportResponseDecodeTest {
    private fun decode(json: String): ContentReportResponse = SwiftJson.decode(ContentReportResponse.serializer(), json)

    @Test
    fun serverBodiesDecode() {
        assertEquals(ContentReportResponse("ok", "8f0c", true, false), decode("""{"status":"ok","report_id":"8f0c","blocked":true,"message_attached":false}"""))
        assertEquals(ContentReportResponse("rate_limit"), decode("""{"status":"rate_limit","code":"REPORT_RATE_LIMIT","retry_after_seconds":86400}"""))
        // 〔WP-20 · D4〕 too_long 의 상한도 읽는다(Swift `ContentReportResponse.maxLength` 와 같은 칸).
        assertEquals(ContentReportResponse("too_long", maxLength = 200), decode("""{"status":"too_long","max_length":200}"""))
    }

    @Test
    fun wrongShapedFieldsFallToNull() {
        val odd = decode("""{"status":7,"report_id":null,"blocked":"yes","message_attached":1}""")
        assertNull(odd.status)
        assertNull(odd.reportId)
        assertNull(odd.blocked)
        assertEquals(ContentReportResponse(), decode("{}"))
    }
}
