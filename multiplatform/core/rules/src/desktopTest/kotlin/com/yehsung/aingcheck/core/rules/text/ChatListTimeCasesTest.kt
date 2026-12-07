// 원본: 없음 — 〔판 14 · F16〕 세 기기 공용 대화 목록 시각 정답표(대표 #d_xmRAvukTIJBd "오늘 시각은 13:58, 탈퇴한 사람은 '탈' 글자").
//
// 정답표 Tests/checkTests/Fixtures/chat-list-time/cases.tsv 를 제자리에서 읽어 18줄을 모두 잰다(맥 · 아이폰 CheckCore 도 같은 표를 읽는다).
// 기기 시간대를 한국이 아닌 곳(로스앤젤레스)으로 바꾼 채 잰다 — 이 맥은 한국 시각이라, 바꾸지 않으면 '기기 시간대로 견줌' 결함이 초록으로 지나간다.
package com.yehsung.aingcheck.core.rules.text

import com.yehsung.aingcheck.testkit.fixtures.RepoFiles
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue
import kotlin.time.Instant

class ChatListTimeCasesTest {
    private data class Case(val id: String, val now: Instant, val atKst: Instant, val atUtc: Instant, val expected24h: String, val note: String)

    private fun cases(): List<Case> {
        val lines = RepoFiles.readText(TABLE).lines().filter { it.isNotBlank() && !it.startsWith("#") }
        val header = lines.first().split('\t')
        assertEquals(listOf("id", "now_kst", "at_kst", "at_utc", "expected_24h", "expected_12h", "note"), header, "정답표 열이 바뀌었다")
        return lines.drop(1).map { line ->
            val f = line.split('\t')
            assertEquals(header.size, f.size, "열 수가 다른 줄: $line")
            Case(f[0], Instant.parse(f[1]), Instant.parse(f[2]), Instant.parse(f[3]), f[4], f[6])
        }
    }

    private fun seconds(i: Instant): Double = i.epochSeconds.toDouble() + i.nanosecondsOfSecond / 1e9

    private fun <T> inDeviceZone(id: String, body: () -> T): T {
        val saved = java.util.TimeZone.getDefault()
        java.util.TimeZone.setDefault(java.util.TimeZone.getTimeZone(id))
        try {
            return body()
        } finally {
            java.util.TimeZone.setDefault(saved)
        }
    }

    // 없으면: 표가 잘려도(줄 몇 개만 읽혀도) 초록 · 한국 시각 열과 세계 표준시 열이 다른 순간을 적어도 모른다.
    @Test
    fun tableIsWholeAndSelfConsistent() {
        val all = cases()
        assertEquals((1..18).map { "T%02d".format(it) }, all.map { it.id }, "정답표 18줄(T01~T18)")
        for (c in all) assertEquals(c.atKst, c.atUtc, "${c.id}: 한국 시각 열과 세계 표준시 열이 다른 순간 — ${c.note}")
    }

    // 없으면: 지난해에 해가 안 붙거나 · '어제'가 해보다 늦거나 · 기기 시계가 느릴 때 '내일 날짜'가 서거나 · 기기 시간대로 날을 가르거나 · 시각 꼴이 말풍선과 달라진다.
    @Test
    fun everyRowMatchesUnderAForeignDeviceZone() {
        val all = cases()
        assertTrue(all.size == 18)
        inDeviceZone("America/Los_Angeles") {
            for (c in all) {
                assertEquals(c.expected24h, ChatListTime.text(seconds(c.atUtc), seconds(c.now)), "${c.id}: ${c.note}")
            }
        }
    }

    // 없으면: 오늘 시각 꼴이 말풍선 곁 시각과 어긋나도 모른다(대표 답 — 말풍선과 같은 '13:58').
    @Test
    fun todayUsesTheBubbleClock() {
        for (c in cases().filter { it.expected24h.contains(':') }) {
            assertEquals(MessageThreadBuilder.clockText(seconds(c.atUtc), ChatListTime.kst), ChatListTime.text(seconds(c.atUtc), seconds(c.now)), c.id)
        }
    }

    private companion object {
        const val TABLE = "Tests/checkTests/Fixtures/chat-list-time/cases.tsv"
    }
}
