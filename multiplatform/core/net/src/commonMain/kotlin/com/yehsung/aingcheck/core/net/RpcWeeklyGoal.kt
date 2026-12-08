// 원본: 없음 — 〔판 14 · A48 · #d_cE8xEARbAKGx · 운영 #d_cT61l3wPIo3I〕 내 주간 목표 RPC 둘. 계약: A48-personal-weekly-goal-contract.md(12-08) 2절.
// 머리글 · 로그인 토큰은 다른 RPC 와 같다. 되돌린 서버는 PGRST202(함수 없음) → 부르는 쪽이 설정 줄을 숨기고 고리는 지금 규칙.
// 스위치가 꺼져 있어도 두 함수 모두 된다(정하기는 디버그 빌드 · 시험 계정만 부른다 — 출시 빌드는 설정 줄이 숨어 부를 일이 없다).
package com.yehsung.aingcheck.core.net

import com.yehsung.aingcheck.core.wire.models.MyWeeklyGoalOutcome
import com.yehsung.aingcheck.core.wire.models.MyWeeklyGoalRequest
import com.yehsung.aingcheck.core.wire.models.MyWeeklyGoalResponse
import com.yehsung.aingcheck.core.wire.models.WeeklyGoalSetOutcome
import com.yehsung.aingcheck.core.wire.models.WeeklyGoalSetRequest
import com.yehsung.aingcheck.core.wire.models.WeeklyGoalSetResponse
import com.yehsung.aingcheck.core.wire.models.WeeklyGoalWire

/** 내 목표 · 고리 목표(effective) · 스위치를 한 번에. [teamID] = 앱이 지금 고른 그룹(없으면 `{}` — 서버가 처음 든 그룹으로 고른다). */
suspend fun SupabaseWorkService.fetchMyWeeklyGoal(accessToken: String, teamID: String?): MyWeeklyGoalOutcome {
    val body = encode(MyWeeklyGoalRequest.serializer(), MyWeeklyGoalRequest(teamID))
    val data = send(WeeklyGoalWire.goalPath, "POST", emptyList(), body, accessToken, null)
    return WeeklyGoalWire.goal(decode(MyWeeklyGoalResponse.serializer(), data))
}

/** 내 목표 정하기(1~168) · 비우기([hours] null — `{"p_hours":null}`). */
suspend fun SupabaseWorkService.setMyWeeklyGoal(accessToken: String, hours: Int?): WeeklyGoalSetOutcome {
    val body = encode(WeeklyGoalSetRequest.serializer(), WeeklyGoalSetRequest(hours))
    val data = send(WeeklyGoalWire.setPath, "POST", emptyList(), body, accessToken, null)
    return WeeklyGoalWire.set(decode(WeeklyGoalSetResponse.serializer(), data))
}
