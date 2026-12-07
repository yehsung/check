// 원본: 없음 — 〔판 14 · F16〕 대화 목록 두 갈래(1:1 목록 · 그룹 대화방 목록)가 부르는 `MessagesListRules.timeText` 기본값이 한국 시각인지 잰다.
//
// 그룹 대화방 줄(TeamChatStore.rooms)은 시간대를 넘기지 않고 기본값으로 부른다. 이 맥은 한국 시각이라 기본값이 '기기 시간대'로 바뀌어도
// commonTest 는 초록이다 — 그래서 기기 시간대를 로스앤젤레스로 바꾼 채 세 기기 정답표 18줄을 이 길로 잰다.
package com.yehsung.aingcheck.core.stores.messages

import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.testkit.fixtures.RepoFiles
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.time.Instant

class ChatListTimeWiringDesktopTest {
    // 없으면: 목록 시각의 기본 시간대가 기기 시간대로 바뀌어도(해외에 있는 사람의 목록에서 오늘 · 어제 경계가 어긋남) 모른다.
    @Test
    fun listTimeDefaultsToKoreanCalendarUnderAForeignDeviceZone() {
        val rows = RepoFiles.readText("Tests/checkTests/Fixtures/chat-list-time/cases.tsv").lines()
            .filter { it.isNotBlank() && !it.startsWith("#") }.drop(1).map { it.split('\t') }
        assertEquals(18, rows.size, "정답표 18줄")
        val saved = java.util.TimeZone.getDefault()
        java.util.TimeZone.setDefault(java.util.TimeZone.getTimeZone("America/Los_Angeles"))
        try {
            for (f in rows) {
                val now = SwiftDate.fromEpochMillis(Instant.parse(f[1]).toEpochMilliseconds())
                val at = SwiftDate.fromEpochMillis(Instant.parse(f[3]).toEpochMilliseconds())
                assertEquals(f[4], MessagesListRules.timeText(at, now), "${f[0]}: ${f[6]}")
            }
        } finally {
            java.util.TimeZone.setDefault(saved)
        }
    }
}
