// 계약: server-contract.md §5-1 `team` 본문 `{v:1, team_id, change, user_id?}` · 아이폰 1.0.24 core 5fdf8973(TeamChangeSignal.decode)
package com.yehsung.aingcheck.core.net

import com.yehsung.aingcheck.core.net.realtime.RealtimeFrame
import com.yehsung.aingcheck.core.net.realtime.TeamChangeSignal
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

/** 〔판 14 · B43〕 개인 채널 `team` 프레임의 본문을 따로 읽는다 — 내보냄 · 해산 · 나감을 가르는 재료. 다른 이름 · 다른 채널은 null. */
class TeamChangeSignalTest {
    private val channel = "poke:00000000-0000-4000-8000-0000000000ee"

    private fun frame(event: String, payload: String, topic: String = "realtime:$channel"): String =
        """{"topic":"$topic","event":"broadcast","payload":{"type":"broadcast","event":"$event","payload":$payload},"ref":null}"""

    @Test
    fun teamFrameCarriesChangeTeamAndUser() {
        val kicked = RealtimeFrame.decodeTeamChange(
            frame("team", """{"v":1,"team_id":"g-1","change":"kicked","user_id":"00000000-0000-4000-8000-0000000000ee","id":"x-1"}"""),
            channel,
        )
        assertEquals(TeamChangeSignal("g-1", TeamChangeSignal.kicked, "00000000-0000-4000-8000-0000000000ee"), kicked)
        val disbanded = RealtimeFrame.decodeTeamChange(frame("team", """{"v":1,"team_id":"g-2","change":"disbanded"}"""), channel)
        assertEquals(TeamChangeSignal("g-2", "disbanded", null), disbanded, "해산은 user_id 없음")
        assertEquals("left", TeamChangeSignal.left)
    }

    @Test
    fun otherNamesOtherChannelsAndOddFieldsDoNotBecomeSignals() {
        assertNull(RealtimeFrame.decodeTeamChange(frame("team_chat", """{"v":1,"team_id":"g-1","message_id":"m"}"""), channel), "대화방 이름")
        assertNull(RealtimeFrame.decodeTeamChange(frame("teams", """{"team_id":"g-1","change":"kicked"}"""), channel), "비슷한 이름")
        assertNull(
            RealtimeFrame.decodeTeamChange(frame("team", """{"team_id":"g-1","change":"kicked"}""", topic = "realtime:poke:other"), channel),
            "다른 채널",
        )
        // 글자가 아닌 칸은 null 칸(받는 쪽이 고르지 않으면 아무 일도 없다).
        assertEquals(
            TeamChangeSignal(null, "kicked", null),
            RealtimeFrame.decodeTeamChange(frame("team", """{"team_id":7,"change":"kicked","user_id":null}"""), channel),
        )
    }
}
