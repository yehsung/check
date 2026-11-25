// 계약: server-contract.md §3-3 team_status_board · my_work_state · §13-6 K·L (g1) · checkcore-group-layer.md §3-4(GroupBoardMember → TeamMemberStatus 변환표)
//
// 〔판 10 · WP-06〕 그룹 모드 지금 탭의 재료를 지금 도메인 값으로 바꾸는 순수 함수(네트워크 없음 — NowStore 가 부른다).
// ① 그룹 현황 한 판(`team_status_board`) → [TeamMemberStatus] 목록(옛 GET 넷 길과 같은 꼴 — 명단 · 근무 중 목록 · 위젯이 같은 계산을 쓴다).
// ② 내 근무(`my_work_state` — 그룹과 무관) → 내 상태 카드 [NowMyCard].
// 판정은 서버 한 곳(DV-02): null 칸 = 안 보여 줌. 보이기를 끈 사람 · 차단 사이 · 정지된 사람은 이름 · 캐릭터만 남고 근무 칸은 없다(A-13).
package com.yehsung.aingcheck.core.stores.now

import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.SwiftISO8601
import com.yehsung.aingcheck.core.wire.SwiftURL
import com.yehsung.aingcheck.core.wire.models.GroupBoard
import com.yehsung.aingcheck.core.wire.models.GroupBoardMember
import com.yehsung.aingcheck.core.wire.models.MyWorkState
import com.yehsung.aingcheck.core.wire.models.TeamMemberStatus
import com.yehsung.aingcheck.core.wire.models.TeamWeeklyGoal
import com.yehsung.aingcheck.core.wire.models.WorkStatus

object NowBoardAdapter {
    /** 운영자 배지 글자(§13-6 I `badge` — null · `'operator'`). */
    const val OPERATOR_BADGE = "operator"

    /**
     * 그룹 현황 → 팀원 상태. [fetchedAt] = 이 기기가 응답을 받은 시각(숫자에 지역 경과를 더하는 기준 — [NowTimeMath.serverSeconds]).
     * - 근무 중 = `work.visible ∧ work.is_working`. 시작 시각 = `working_since`(근무 중일 때만).
     * - 오늘 · 이번 주 = 서버 초(보일 때만, 아니면 0). 마지막 신호 시각은 싣지 않는다(SF-03) — 끊김은 `work.stale` 만.
     * - 이름이 비면 빈 글자(명단이 폴백 이름을 붙인다). 줄 순서는 서버 순서 그대로(정렬은 화면 규칙이 한다).
     */
    fun members(board: GroupBoard, fetchedAt: SwiftDate): List<TeamMemberStatus> =
        board.members.orEmpty().map { member(it, fetchedAt) }

    fun member(row: GroupBoardMember, fetchedAt: SwiftDate): TeamMemberStatus {
        val work = row.work
        val visible = work?.isVisible == true
        val working = visible && work?.isWorking == true
        return TeamMemberStatus(
            id = row.userId,
            name = row.displayName ?: "",
            status = if (working) WorkStatus.working else WorkStatus.offWork,
            updatedAt = null,
            currentSessionStartedAt = if (working) parse(work?.workingSince) else null,
            weeklyDurationSeconds = if (visible) maxOf(0L, work?.weekSeconds ?: 0L) else 0L,
            todayDurationSeconds = if (visible) maxOf(0L, work?.todaySeconds ?: 0L) else 0L,
            avatarURL = SwiftURL.parse(row.avatarUrl),
            lastSeenAt = null,
            boardFetchedAt = fetchedAt,
            serverStale = if (working) work?.stale == true else null,
            workVisible = visible,
            role = row.role,
            character = row.character,
            statusMessage = row.statusMessage,
            center = row.center,
            focusMode = row.focusMode,
            isOperator = row.badge == OPERATOR_BADGE,
        )
    }

    /** 내 근무가 열려 있나(`presence == working`, 칸이 없으면 열린 세션이 있나). */
    fun isWorking(state: MyWorkState): Boolean = when (state.presence) {
        MyWorkState.presenceWorking -> true
        MyWorkState.presenceOffWork -> false
        else -> state.openSession != null
    }

    /**
     * 내 근무 → 내 상태 카드. 숫자는 서버 초 + (근무 중 ∧ 끊기지 않음이면) 받은 뒤 흐른 시간. 끊김 = 서버 `stale`(열린 세션 신호 10분 — 방치 마감 기준)이거나
     * [presenceAt] 이 받은 시각에서 90초를 넘겼을 때(뒤 요청이 실패해 화면 시각으로 판정 — 옛 길 끊김 판정과 같은 임계).
     * [goalHours] 가 null 이면 목표 없는 카드(개인 — PR-04).
     */
    fun myCard(state: MyWorkState, fetchedAt: SwiftDate, now: SwiftDate, presenceAt: SwiftDate, goalHours: Int?): NowMyCard {
        val working = isWorking(state)
        val stale = working && (state.stale == true || presenceAt.timeIntervalSince(fetchedAt) > TeamMemberStatus.STALE_PRESENCE_SECONDS)
        val live = working && !stale
        val dayStart = TeamWeeklyGoal.koreanDayStart(now)
        val weekStart = TeamWeeklyGoal.koreanWeekStart(now)
        val today = if (TeamWeeklyGoal.koreanDayStart(fetchedAt) == dayStart) state.todaySeconds ?: 0L else 0L
        val week = if (TeamWeeklyGoal.koreanWeekStart(fetchedAt) == weekStart) state.weekSeconds ?: 0L else 0L
        return NowMyCard(
            isWorking = working,
            isStale = stale,
            sessionStartedAt = if (working) parse(state.openSession?.startedAt) else null,
            todaySeconds = NowTimeMath.serverSeconds(today, live, fetchedAt, dayStart, now),
            weekSeconds = NowTimeMath.serverSeconds(week, live, fetchedAt, weekStart, now),
            goalHours = goalHours ?: 0,
            origin = if (working) NowWorkOrigin.fromServer(state.openSession?.source) else NowWorkOrigin.unknown,
            hasGoal = goalHours != null,
        )
    }

    /** 보이는 그룹원 평균 이번 주 초(그룹 카드 '그룹 평균'). 서버 합(`week_seconds_total` — Q17 제안 칸)이 있으면 그것을 보이는 사람 수로 나눈다. 보이는 사람이 없으면 null. */
    fun averageWeekSeconds(members: List<TeamMemberStatus>, serverTotal: Long?): Int? {
        val visible = members.filter { it.workVisible }
        if (visible.isEmpty()) return null
        val total = serverTotal ?: visible.sumOf { it.weeklyDurationSeconds }
        return (maxOf(0L, total) / visible.size).toInt()
    }

    private fun parse(value: String?): SwiftDate? = value?.let(SwiftISO8601::parse)
}
