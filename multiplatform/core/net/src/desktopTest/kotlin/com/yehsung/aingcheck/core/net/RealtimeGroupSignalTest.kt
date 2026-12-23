// 계약: server-contract.md §5-1 · checkcore-group-layer.md §3-6 (g1, 계약서로 먼저 짬 — Swift 골든이 생기면 대조)
package com.yehsung.aingcheck.core.net

import com.yehsung.aingcheck.core.net.realtime.RealtimeEffect
import com.yehsung.aingcheck.core.net.realtime.RealtimeEvent
import com.yehsung.aingcheck.core.net.realtime.RealtimeFrame
import com.yehsung.aingcheck.core.net.realtime.RealtimeLink
import com.yehsung.aingcheck.core.net.realtime.RealtimeLinkConstants
import com.yehsung.aingcheck.core.net.realtime.RealtimeState
import com.yehsung.aingcheck.core.net.realtime.RealtimeTransportEvent
import com.yehsung.aingcheck.core.wire.SwiftDate
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/**
 * 판 10 실시간 이름 셋(`team_chat` · `team` · `app_config`)은 제 효과로 간다 — 없으면 '모르는 이름'(drain)으로 떨어져 울릴 때마다 메시지 조회가
 * 한 번 더 나가고 받을 스토어는 모른다. 본문은 지금처럼 버린다(이름만). 모르는 이름은 여전히 drain 이다.
 */
class RealtimeGroupSignalTest {
    private fun subscribedLink(): Pair<RealtimeLink, SwiftDate> {
        val link = RealtimeLink(transportAvailable = true)
        var now = SwiftDate(1_790_000_000.0)
        link.apply(RealtimeEvent.SignedIn("tok-1"), now) { it }
        for (e in listOf(RealtimeTransportEvent.Opened, RealtimeTransportEvent.Joined)) {
            now = now.addingTimeInterval(1.0)
            link.apply(RealtimeEvent.Transport(e), now) { it }
        }
        assertTrue(link.state is RealtimeState.Subscribed, "구독 상태가 아니다: ${link.state}")
        return link to now
    }

    @Test
    fun threeGroupNamesBecomeThreeEffects() {
        assertEquals("team_chat", RealtimeLinkConstants.teamChatBroadcastEvent)
        assertEquals("team", RealtimeLinkConstants.teamBroadcastEvent)
        assertEquals("app_config", RealtimeLinkConstants.appConfigBroadcastEvent)
        val (link, now) = subscribedLink()
        val table = listOf(
            "team_chat" to listOf<RealtimeEffect>(RealtimeEffect.TeamChatSignal),
            "team" to listOf<RealtimeEffect>(RealtimeEffect.TeamSignal),
            "app_config" to listOf<RealtimeEffect>(RealtimeEffect.AppConfigSignal),
            // 〔판 13 · 반응 · 가리기 계약 §2-4 · §3-3〕 누를 때마다 drain(메시지 조회)으로 떨어지지 않게.
            "team_chat_update" to listOf<RealtimeEffect>(RealtimeEffect.TeamChatUpdateSignal),
            "message_reaction" to listOf<RealtimeEffect>(RealtimeEffect.MessageReactionSignal),
            // 〔판 16 다음 · A06 계약 §4〕 1:1 글 지움.
            "message_update" to listOf<RealtimeEffect>(RealtimeEffect.MessageUpdateSignal),
            // 〔판 16 다음 · A11 계약〕 서버 예약이 내 집중을 바꿈.
            "focus_update" to listOf<RealtimeEffect>(RealtimeEffect.FocusUpdateSignal),
            "message_reactions" to listOf<RealtimeEffect>(RealtimeEffect.Drain),
            // 이웃 가지는 그대로 · 모르는 이름(비슷한 글자 포함)은 drain.
            "megaphone" to listOf<RealtimeEffect>(RealtimeEffect.MegaphoneSignal),
            "alkkagi" to listOf<RealtimeEffect>(RealtimeEffect.AlkkagiSignal),
            "ring" to listOf<RealtimeEffect>(RealtimeEffect.Drain),
            "teams" to listOf<RealtimeEffect>(RealtimeEffect.Drain),
            "team_chat_v2" to listOf<RealtimeEffect>(RealtimeEffect.Drain),
            "" to listOf<RealtimeEffect>(RealtimeEffect.Drain),
        )
        var t = now
        for ((event, expected) in table) {
            t = t.addingTimeInterval(1.0)
            assertEquals(expected, link.apply(RealtimeEvent.Transport(RealtimeTransportEvent.Broadcast(event)), t) { it }, event)
        }
    }

    /** 프레임에서 본문은 버리고 이름만 건진다(계약 페이로드 `{v:1, team_id, …}` 를 실어 보내도 사건은 이름 하나). */
    @Test
    fun framePayloadIsDropped() {
        val channel = "poke:u1"
        val frame = """{"topic":"realtime:$channel","event":"broadcast","payload":{"event":"app_config","payload":{"v":1,"mode":"group","gate":"block"}},"ref":null}"""
        assertEquals(RealtimeTransportEvent.Broadcast("app_config"), RealtimeFrame.decode(frame, channel, null))
        val chat = """{"topic":"realtime:$channel","event":"broadcast","payload":{"event":"team_chat","payload":{"v":1,"team_id":"t","message_id":42,"at":"x"}},"ref":null}"""
        assertEquals(RealtimeTransportEvent.Broadcast("team_chat"), RealtimeFrame.decode(chat, channel, null))
    }
}
