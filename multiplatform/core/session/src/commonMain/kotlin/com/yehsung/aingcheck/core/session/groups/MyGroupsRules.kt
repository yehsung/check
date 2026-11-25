// 계약: server-contract.md §3-2 team_mine · §4 · §6-3 S7 · §13-6 A·B · §13-7 · checkcore-group-layer.md §1-3 · §4-2 (g1)
package com.yehsung.aingcheck.core.session.groups

import com.yehsung.aingcheck.core.net.OwnMembership
import com.yehsung.aingcheck.core.session.VanishedSelection
import com.yehsung.aingcheck.core.wire.models.GroupList
import com.yehsung.aingcheck.core.wire.models.GroupSummary
import com.yehsung.aingcheck.core.wire.models.RPCStatus
import com.yehsung.aingcheck.core.wire.models.ServerMode

/**
 * 내 소속 읽기 합본의 규칙(checkcore §4-2 `loadMyGroups` · WBS §1-1 · §1-3 '내 소속' 줄). 순수 함수만 — 왕복은 `SessionStore.refreshProfile`.
 *
 * | team_mine 결과 | legacy | group |
 * |---|---|---|
 * | ok | 그대로 | 그대로 |
 * | 함수 없음(404 · PGRST202) · `not_enabled` | 옛 길(memberships 끼워 읽기 첫 팀)로 **한 번** 접는다 | 접지 않는다(모름 — 앞 값 유지) |
 * | 그 밖(모르는 status · null) | 모름 | 모름 |
 *
 * group 에서 접지 않는 까닭: 켜는 날(S7) 뒤 `memberships` 는 본인 행만 · `teams` 직접 select 는 회수 — 옛 길은 틀린 답(이름 없는 팀)을 낸다.
 */
object MyGroupsRules {
    /** team_mine 답을 그대로 쓴다(status ok). */
    fun accepts(teamMine: GroupList?): Boolean = teamMine != null && RPCStatus.isOK(teamMine.status)

    /** 옛 길로 접는다 — legacy 동안만, 함수 없음(null) 이거나 `not_enabled`. */
    fun foldsToMembership(teamMine: GroupList?, isGroupMode: Boolean): Boolean =
        !isGroupMode && (teamMine == null || teamMine.status == RPCStatus.notEnabled)

    /** 옛 길의 첫 팀 하나 → team_mine 과 같은 모양(팀 없으면 빈 목록 = 개인). 이름·목표·역할은 옛 길이 이미 기본값을 채웠다. */
    fun fromMembership(membership: OwnMembership?): GroupList = GroupList(
        status = RPCStatus.ok,
        mode = ServerMode.legacy,
        teams = listOfNotNull(
            membership?.let { GroupSummary(teamId = it.teamID, name = it.teamName, role = it.role, weeklyGoalHours = it.goalHours) },
        ),
        requestsOut = emptyList(),
    )
}

/** 고른 그룹을 새 목록에 맞춘 결과. */
data class GroupSelectionResolution(val selectedID: String?, val vanished: VanishedSelection?)

/**
 * 고른 그룹 규칙(A-10 · B안 '그룹이 있으면 개인 칩 뺌'). 순수 함수.
 * - 그룹이 있으면 늘 하나를 고른다(개인은 그룹이 없을 때만).
 * - 고른 것이 목록에 있으면 그대로, 없으면 **처음 든 그룹**(서버 순서 첫 줄), 그룹이 없으면 개인(null).
 * - 고른 것이 있었는데 사라졌으면 [VanishedSelection](한 줄 알림 재료). 고른 적이 없으면(처음 · 개인) 알림 없음.
 */
object GroupSelection {
    /**
     * @param candidate 지금 고른 그룹(이번 세션에 읽은 적이 없으면 기기에 저장한 것).
     * @param previous 앞 목록(사라진 그룹의 이름을 찾는 자리 — 실행 직후면 비어 있다).
     */
    fun resolve(groups: List<GroupSummary>, candidate: String?, previous: List<GroupSummary>): GroupSelectionResolution {
        if (candidate != null && groups.any { it.teamId == candidate }) return GroupSelectionResolution(candidate, null)
        val first = groups.firstOrNull()
        val vanished = candidate?.let { id ->
            VanishedSelection(
                teamID = id,
                name = previous.firstOrNull { it.teamId == id }?.name,
                replacementID = first?.teamId,
                replacementName = first?.name,
            )
        }
        return GroupSelectionResolution(first?.teamId, vanished)
    }

    /**
     * 사라진 고른 그룹을 한 줄로 알릴까. **앞 목록과 새 목록이 모두 group 모드일 때만** — 켜는 날(legacy 옛 팀 → 소마 · 개인, §6-3 S1 보관)과
     * 되돌리는 날(§6-5)에는 모든 사람의 고른 팀이 '사라지지만' 나가게 된 것이 아니다. 이 세션에 앞 목록이 없으면(실행 직후) 후보는 기기 저장본인데,
     * 저장본은 사람이 칩으로 고를 때(그룹 화면 문이 열린 때)만 적히므로 group 고르기로 본다.
     */
    fun reportsVanished(previousLoaded: Boolean, previousMode: String?, newMode: String): Boolean =
        ServerMode.isGroup(newMode) && (!previousLoaded || ServerMode.isGroup(previousMode))
}
