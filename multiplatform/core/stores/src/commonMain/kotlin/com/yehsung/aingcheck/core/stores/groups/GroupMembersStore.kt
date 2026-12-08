// 계약: server-contract.md §3-3 team_status_board(p_team_id).members[] — 평평한 person__card + role + work(§13-6 I · K: 그룹 관리 명단도 이 함수,
// 보이기를 끈 사람 · 차단 사이 · 정지된 사람도 이름은 남는다) · §3-2 team_set_role(deputy ↔ member) · team_transfer_owner · team_kick(부그룹장은
// 일반 그룹원만 ◇) · checkcore-group-layer.md §3-3 · §3-4 · §4-2 (g1)
// 계약: server-contract.md §13-7 (team_status_board.members[].suspended — 11-26 서버 안정화 더함)
package com.yehsung.aingcheck.core.stores.groups

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.yehsung.aingcheck.core.net.fetchGroupBoard
import com.yehsung.aingcheck.core.net.kickMember
import com.yehsung.aingcheck.core.net.setMemberRole
import com.yehsung.aingcheck.core.net.transferOwnership
import com.yehsung.aingcheck.core.wire.models.GroupBoardMember
import com.yehsung.aingcheck.core.wire.models.GroupRole
import com.yehsung.aingcheck.core.wire.models.RPCStatusResponse
import com.yehsung.aingcheck.core.wire.models.RPCStatus
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch

/**
 * 〔판 10 · WP-08〕 그룹원 명단(역할 배지) + 부그룹장 지정/해제 · 그룹장 넘기기 · 내보내기. 줄 메뉴는 역할표([GroupPermissions.memberActions])로만 보이고,
 * 판정은 서버다: `forbidden` → team_mine 다시 + 명단 다시 · `not_member` → '이미 그룹에 없는 사람이에요' + 명단 다시.
 * 명단은 `team_status_board.members` 를 그룹장 → 부그룹장 → 그룹원 순으로(같은 역할 안은 서버 순서).
 */
class GroupMembersStore(groups: GroupsStore, teamID: String) : GroupScopedStore(groups, teamID) {
    var members: List<GroupBoardMember> by mutableStateOf(emptyList())
        private set

    var loadState: GroupLoadState by mutableStateOf(GroupLoadState.Idle)
        private set

    /** 〔새 디자인 2단계 · 그룹 화면〕 board `team.week_seconds_total`(그룹 평균의 나뉨 수 — [GroupHomeRules]). 칸이 없으면 null(보인 사람 합으로 센다). */
    var weekSecondsTotal: Long? by mutableStateOf(null)
        private set

    /**
     * 〔다음 판 · 프로필 12-05〕 명단을 이 기기가 받은 시각(`load()` 가 `ok` 로 끝난 순간의 시계 값). 프로필 시트가 board 줄을 지금 탭 어댑터
     * (`NowBoardAdapter.member(row, fetchedAt, me)`)에 넣을 때 `fetchedAt` 으로 쓴다 — 지금 탭의 `teamFetchedAt` 과 같은 뜻이다.
     */
    var loadedAt: com.yehsung.aingcheck.core.wire.SwiftDate? by mutableStateOf(null)
        private set

    /**
     * 〔프로필 검토 12-05 A-1〕 명단을 받은 뒤 다시 받기에 실패했다(받는 동안 앞 명단은 그대로 둔다). 켜져 있으면 [presenceJudgedAt] 이 받은 시각이 아니라
     * 지금 시각으로 끊김을 잰다 — 지금 탭 `NowStore.teamStatusFailedSinceFetch` 와 같은 뜻(90초 뒤 '연결 끊김'이 되고 값이 더 자라지 않는다).
     */
    var failedSinceLoad: Boolean by mutableStateOf(false)
        private set

    /** 끊김 판정 시각(지금 탭 `NowStore.presenceJudgedAt` 과 같은 규칙): 받지 못했거나 받은 뒤 실패했으면 지금, 아니면 받은 시각. */
    fun presenceJudgedAt(now: com.yehsung.aingcheck.core.wire.SwiftDate): com.yehsung.aingcheck.core.wire.SwiftDate {
        val at = loadedAt
        if (at == null || failedSinceLoad) return now
        return minOf(now, at)
    }

    /** 명단이 [maxAge] 초보다 오래됐나(받은 적이 없어도 참). 프로필 시트가 열릴 때 · 열려 있는 동안 다시 받을지 가른다. */
    fun isOlderThan(now: com.yehsung.aingcheck.core.wire.SwiftDate, maxAge: Double): Boolean {
        val at = loadedAt ?: return true
        return now.timeIntervalSince(at) >= maxAge
    }

    /** 일 하는 중인 사람 id. */
    var busyUserIDs: Set<String> by mutableStateOf(emptySet())
        private set

    var notice: String? by mutableStateOf(null)
        private set

    var noticeIsError: Boolean by mutableStateOf(false)
        private set

    val myUserID: String? get() = context.sessionStore.userID

    fun isMe(member: GroupBoardMember): Boolean = member.userId == myUserID

    /**
     * 〔WP-22〕 정지된 **다른** 그룹원(board `suspended` — 계약 §13-7 11-26) — 줄에 '이용 정지' 꼬리표. 정지된 내 줄은 아니다(내 카드 그대로).
     * 판정은 지금 탭 어댑터와 같은 한 함수([com.yehsung.aingcheck.core.stores.now.NowBoardAdapter.isSuspendedOther]).
     */
    fun isSuspendedOther(member: GroupBoardMember): Boolean =
        com.yehsung.aingcheck.core.stores.now.NowBoardAdapter.isSuspendedOther(member, myUserID)

    /** 그 줄에 보일 메뉴(나 · 그룹장 줄은 대개 비어 있다 · 정지면 비어 있다). */
    fun actionsFor(member: GroupBoardMember): List<GroupMemberAction> = permissions.memberActions(member.role, isMe(member), isSuspendedOther(member))

    /** 화면용 — [permissions] 는 화면이 모은 서버 문으로 만든 역할표([GroupScopedStore.permissions]). */
    fun actionsFor(member: GroupBoardMember, permissions: GroupPermissions): List<GroupMemberAction> =
        permissions.memberActions(member.role, isMe(member), isSuspendedOther(member))

    private var loadJob: Job? = null

    fun load(): Job? {
        loadJob?.takeIf { it.isActive }?.let { return it }
        if (!isAvailable) return null
        if (loadState != GroupLoadState.Loaded) loadState = GroupLoadState.Loading
        val job = scope.launch {
            val result = call { fetchGroupBoard(it, teamID) }
            val board = (result as? GroupCall.Done)?.value
            when (board?.status) {
                RPCStatus.ok -> {
                    members = GroupRosterOrder.sorted(board.members.orEmpty())
                    weekSecondsTotal = board.team?.weekSecondsTotal
                    loadedAt = context.clock.now()
                    failedSinceLoad = false
                    loadState = GroupLoadState.Loaded
                }
                RPCStatus.notMember -> {
                    // 내가 이 그룹에 없다 — 내 목록을 다시 읽으면 화면이 닫힌다.
                    loadState = GroupLoadState.Failed
                    refreshGroups()
                }
                else -> if (result !is GroupCall.Stale && result !is GroupCall.Closed) {
                    if (loadState == GroupLoadState.Loaded) failedSinceLoad = true else loadState = GroupLoadState.Failed
                }
            }
        }
        loadJob = job
        return job
    }

    /** 확인 대화상자를 지난 뒤 부른다. 보이지 않는 일(역할표 밖)은 부르지 않는다. */
    fun perform(action: GroupMemberAction, member: GroupBoardMember): Job? {
        if (action !in actionsFor(member) || member.userId in busyUserIDs || !isAvailable) return null
        val name = member.displayName?.takeIf { it.isNotEmpty() } ?: GroupManageText.unknownPerson
        busyUserIDs = busyUserIDs + member.userId
        notice = null
        return writeScope.launch {
            val result: GroupCall<RPCStatusResponse> = when (action) {
                GroupMemberAction.MakeDeputy -> call { setMemberRole(it, teamID, member.userId, GroupRole.deputy) }
                GroupMemberAction.RemoveDeputy -> call { setMemberRole(it, teamID, member.userId, GroupRole.member) }
                GroupMemberAction.TransferOwner -> call { transferOwnership(it, teamID, member.userId) }
                GroupMemberAction.Kick -> call { kickMember(it, teamID, member.userId) }
            }
            busyUserIDs = busyUserIDs - member.userId
            when ((result as? GroupCall.Done)?.value?.status) {
                RPCStatus.ok -> {
                    say(
                        when (action) {
                            GroupMemberAction.MakeDeputy -> GroupManageText.madeDeputy(name)
                            GroupMemberAction.RemoveDeputy -> GroupManageText.removedDeputy(name)
                            GroupMemberAction.TransferOwner -> GroupManageText.transferred(name)
                            GroupMemberAction.Kick -> GroupManageText.kicked(name)
                        },
                        error = false,
                    )
                    if (action == GroupMemberAction.Kick) members = members.filterNot { it.userId == member.userId }
                    // 내 역할(넘기기) · 인원(내보내기)이 바뀌었다 — 둘 다 다시.
                    refreshGroups()
                    reload()
                }
                RPCStatus.forbidden -> {
                    say(GroupManageText.forbidden, error = true)
                    refreshGroups()
                    reload()
                }
                RPCStatus.notMember -> {
                    say(GroupManageText.memberGone, error = true)
                    reload()
                }
                RPCStatus.invalid -> say(GroupManageText.invalidValue, error = true)
                RPCStatus.suspended -> say(GroupManageText.suspended, error = true)
                else -> if (result !is GroupCall.Stale) say(failureText(result), error = true)
            }
        }
    }

    /** 바꾼 뒤 명단을 새로 읽는다 — 바꾸기 **전에** 떠난 읽기가 늦게 와 내보낸 사람을 되살리지 않게 그 읽기는 멈춘다. */
    private fun reload() {
        loadJob?.cancel()
        loadJob = null
        load()
    }

    private fun say(text: String, error: Boolean) {
        notice = text
        noticeIsError = error
    }
}
