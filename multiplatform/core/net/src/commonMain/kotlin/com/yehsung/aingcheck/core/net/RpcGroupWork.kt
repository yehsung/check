// 계약: server-contract.md §3-3 · §13-6 A·K·L (g1, 계약서로 먼저 짬 — Swift 골든이 생기면 대조) · checkcore-group-layer.md §4-3
package com.yehsung.aingcheck.core.net

import com.yehsung.aingcheck.core.wire.models.GroupBoard
import com.yehsung.aingcheck.core.wire.models.LeaguePage
import com.yehsung.aingcheck.core.wire.models.MyWorkState
import com.yehsung.aingcheck.core.wire.models.PersonRankPage
import com.yehsung.aingcheck.core.wire.models.TeamIDRequest
import com.yehsung.aingcheck.core.wire.models.TeamWeekRequest
import com.yehsung.aingcheck.core.wire.models.WeekOffsetRequest

// 현황 · 리그 · 사람별 순위 · 내 근무(얇은 함수 — null = 함수 없는 서버). 옛 길(직접 GET 넷 · team_weekly_leaderboard)로 내려가는
// 합본(`loadGroupBoard` · `loadLeague`)과 도메인 변환(`TeamMemberStatus` · `TeamLeaderboardEntry`)은 스토어 WP 몫이다.
// 주 인자(0~6)는 접지 않고 그대로 보낸다 — 밖이면 서버가 `invalid` 로 답한다(접기는 화면의 주 이동기 몫).
// 〔WP-20 골든〕 다만 0(이번 주)은 키를 뺀다 — 서버 기본값이 0(계약 §3-3 `p_week_offset int default 0`)이고, Swift 공용 층
// (`fetchLeague` · `fetchPersonRanking` — `weekOffset == 0 ? nil : weekOffset`)과 같은 바이트(wire/requests fetchLeague · fetchPersonRanking).

/** 현황·리그·사람별 순위·내 근무 RPC 경로(계약 §3-3). */
object GroupWorkRPCPaths {
    const val teamStatusBoard = "/rest/v1/rpc/team_status_board"
    const val teamLeague = "/rest/v1/rpc/team_league"
    const val teamPersonRanking = "/rest/v1/rpc/team_person_ranking"
    const val myWorkState = "/rest/v1/rpc/my_work_state"
}

/** `team_status_board(p_team_id)` — 그룹 하나의 현황(표 넷 직접 GET 을 대신). legacy = `not_enabled`. */
suspend fun SupabaseWorkService.fetchGroupBoard(accessToken: String, teamID: String): GroupBoard? =
    groupLayerRPC(
        GroupWorkRPCPaths.teamStatusBoard, encode(TeamIDRequest.serializer(), TeamIDRequest(teamID)),
        accessToken, GroupBoard.serializer(),
    )

/** `team_league(p_week_offset)` — legacy 에서도 같은 봉투(§13-6 A). */
suspend fun SupabaseWorkService.fetchLeague(accessToken: String, weekOffset: Long): LeaguePage? =
    groupLayerRPC(
        GroupWorkRPCPaths.teamLeague, encode(WeekOffsetRequest.serializer(), WeekOffsetRequest(weekOffset.takeIf { it != 0L })),
        accessToken, LeaguePage.serializer(),
    )

/** `team_person_ranking(p_team_id, p_week_offset)` — 그룹 안 사람별 근무 시간. legacy = `not_enabled`. */
suspend fun SupabaseWorkService.fetchPersonRanking(accessToken: String, teamID: String, weekOffset: Long): PersonRankPage? =
    groupLayerRPC(
        GroupWorkRPCPaths.teamPersonRanking, encode(TeamWeekRequest.serializer(), TeamWeekRequest(teamID, weekOffset.takeIf { it != 0L })),
        accessToken, PersonRankPage.serializer(),
    )

/** `my_work_state()` — 폰 '지금'·'나' 탭의 내 근무(팀이 없어도). 두 모드 같은 모양. 맥은 부르지 않는다(`work_tick_v2.me`). */
suspend fun SupabaseWorkService.fetchMyWorkState(accessToken: String): MyWorkState? =
    groupLayerRPC(GroupWorkRPCPaths.myWorkState, groupLayerEmptyBody(), accessToken, MyWorkState.serializer())
