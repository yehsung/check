// 원본: Sources/CheckCore/Group/GroupSignals.swift `TeamChangeSignal`(아이폰 1.0.24 core 5fdf8973 — B43)
package com.yehsung.aingcheck.core.net.realtime

import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

/**
 * 〔판 14 · B43 · #d_oyD6razea9xz〕 개인 채널 `team` 브로드캐스트의 본문(`{v:1, team_id, change, user_id?}` — 계약 server-contract.md §5-1).
 * 초인종 길([RealtimeTransportEvent.Broadcast] — 이름만)은 그대로 두고, 내보냄 · 해산을 가르려는 쪽만 이 본문을 받는다
 * ([RealtimeTransport.onTeamChange] — 초인종보다 **먼저** 부른다). 서버가 덧붙인 `id`([realtime.send] 의 덧칸)는 버린다.
 */
data class TeamChangeSignal(val teamId: String?, val change: String?, val userId: String?) {
    companion object {
        /** 내보냄(그 사람만 · `user_id` = 내보내진 사람). */
        const val kicked = "kicked"

        /** 해산(그룹원 모두 · `user_id` 없음). */
        const val disbanded = "disbanded"

        /** 나감(`user_id` = 나간 사람 — 다른 기기에서 내가 나갔을 수 있다). */
        const val left = "left"

        /** 본문 → 신호. 칸이 글자가 아니면 null 칸(모르는 change 도 그대로 — 받는 쪽이 고르지 않으면 아무 일도 없다). */
        fun decode(payload: JsonObject): TeamChangeSignal = TeamChangeSignal(
            teamId = payload.stringOrNull("team_id"),
            change = payload.stringOrNull("change"),
            userId = payload.stringOrNull("user_id"),
        )

        private fun JsonObject.stringOrNull(key: String): String? = (this[key] as? JsonPrimitive)?.takeIf { it.isString }?.content
    }
}
