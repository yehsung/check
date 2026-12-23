// 계약: .claude/feature-survey-1218/deferred/server/A11-focus-schedule-contract.md
// 〔판 16 다음 · A11〕 얇은 함수 — null = 함수 없는 서버(404 · PGRST202) → 스토어가 '시간 정해 두기' 줄을 숨긴다.
package com.yehsung.aingcheck.core.net

import com.yehsung.aingcheck.core.wire.models.FocusSchedule
import com.yehsung.aingcheck.core.wire.models.FocusScheduleResponse
import com.yehsung.aingcheck.core.wire.models.SetFocusScheduleRequest

object FocusScheduleRPCPaths {
    const val mySchedule = "/rest/v1/rpc/my_focus_schedule"
    const val setSchedule = "/rest/v1/rpc/set_focus_schedule"
}

/** `my_focus_schedule()` — 예약 · 지금 집중 · 예약으로 켜졌나 · 언제까지. */
suspend fun SupabaseWorkService.fetchMyFocusSchedule(accessToken: String): FocusScheduleResponse? =
    groupLayerRPC(FocusScheduleRPCPaths.mySchedule, "{}".encodeToByteArray(), accessToken, FocusScheduleResponse.serializer())

/** `set_focus_schedule(...)` — 저장하면 서버가 곧바로 판정한다(지금이 예약 안이면 바로 켜짐 — 응답에 실린다). */
suspend fun SupabaseWorkService.setFocusSchedule(accessToken: String, schedule: FocusSchedule): FocusScheduleResponse? =
    groupLayerRPC(
        FocusScheduleRPCPaths.setSchedule,
        encode(SetFocusScheduleRequest.serializer(), SetFocusScheduleRequest(schedule.startMin, schedule.endMin, schedule.days, schedule.enabled)),
        accessToken, FocusScheduleResponse.serializer(),
    )
