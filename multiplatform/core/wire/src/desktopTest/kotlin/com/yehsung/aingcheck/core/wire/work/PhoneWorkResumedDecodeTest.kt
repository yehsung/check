// 계약: server-contract.md §3-3 work_phone_start 〔유지+〕(`resumed`) · §8 #3 (g1)
// 〔판 10 · WP-06〕 '5분 안에 다시 켜면 이어지기' — 서버는 새 status 를 만들지 않고 `status:'ok'` + 같은 세션 + `resumed:true` 를 준다. 이 칸만 읽어
// 시작 결과를 가른다(없거나 이상하면 새로 시작 — 옛 서버 · Phase A 전). no_team 디코드는 남는다(Phase A 전 서버).
package com.yehsung.aingcheck.core.wire.work

import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.core.wire.models.PhoneWorkOutcome
import com.yehsung.aingcheck.core.wire.models.PhoneWorkResponse
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

class PhoneWorkResumedDecodeTest {
    private fun outcome(json: String): PhoneWorkOutcome = PhoneWorkOutcome.from(SwiftJson.decode(PhoneWorkResponse.serializer(), json))

    private val open = """"session":{"id":"S1","started_at":"2026-12-01T01:00:00Z","origin":"phone"}"""

    @Test
    fun resumedTrueMarksTheWorkingOutcome() {
        val o = outcome("""{"status":"ok",$open,"resumed":true}""")
        assertEquals(PhoneWorkOutcome.Working(SwiftJson.decode(PhoneWorkResponse.serializer(), """{$open}""").session!!, alreadyWorking = false, resumed = true), o)
    }

    @Test
    fun missingFalseOrGarbageIsAFreshStart() {
        for (tail in listOf("", ""","resumed":false""", ""","resumed":"yes"""", ""","resumed":null""")) {
            val o = outcome("""{"status":"ok",$open$tail}""")
            assertTrue(o is PhoneWorkOutcome.Working && !o.resumed && !o.alreadyWorking, "꼬리 '$tail'")
        }
        assertNull(SwiftJson.decode(PhoneWorkResponse.serializer(), """{"status":"ok","resumed":[1]}""").resumed, "이상한 꼴은 null(칸마다 lossy)")
    }

    @Test
    fun alreadyWorkingAndNoTeamKeepTheirMeaning() {
        val already = outcome("""{"status":"already_working",$open,"resumed":true}""")
        assertTrue(already is PhoneWorkOutcome.Working && already.alreadyWorking && !already.resumed, "이미 근무 중은 이어 감이 아니다")
        assertEquals(PhoneWorkOutcome.NoTeam, outcome("""{"status":"no_team"}"""))
    }
}
