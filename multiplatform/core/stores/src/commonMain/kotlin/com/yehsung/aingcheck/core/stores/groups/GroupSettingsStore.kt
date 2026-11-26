// 계약: server-contract.md §3-2 team_update(p_patch{name, visibility, join_policy, invite_by_members, weekly_goal_hours}) · team_rotate_code ·
// team_leave(owner_must_transfer · §13-7 혼자 남은 그룹장 disbanded:true) · team_transfer_owner · team_disband{purge_at} · team_set_my_prefs ·
// §3-3 team_status_board(넘길 사람 명단 — §13-6 K) · §1-1 team_disband_grace_days 7 · checkcore-group-layer.md §3-3 · §4-2 (g1)
// 계약: server-contract.md §13-7 (team_rotate_code 답 invite · team_status_board.members[].suspended — 11-26 서버 안정화 더함)
package com.yehsung.aingcheck.core.stores.groups

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.yehsung.aingcheck.core.net.disbandGroup
import com.yehsung.aingcheck.core.net.fetchGroupBoard
import com.yehsung.aingcheck.core.net.leaveGroup
import com.yehsung.aingcheck.core.net.rotateInviteCode
import com.yehsung.aingcheck.core.net.setMyGroupPrefs
import com.yehsung.aingcheck.core.net.transferOwnership
import com.yehsung.aingcheck.core.net.updateGroup
import com.yehsung.aingcheck.core.wire.models.GroupBoardMember
import com.yehsung.aingcheck.core.wire.models.GroupJoinPolicy
import com.yehsung.aingcheck.core.wire.models.GroupPatch
import com.yehsung.aingcheck.core.wire.models.GroupPrefs
import com.yehsung.aingcheck.core.wire.models.GroupRole
import com.yehsung.aingcheck.core.wire.models.GroupVisibility
import com.yehsung.aingcheck.core.wire.models.RPCStatus
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch

/** 그룹 설정 한 칸의 이름(저장 중 표시 · 덮개). */
enum class GroupSettingField { Name, Visibility, JoinPolicy, InviteByMembers, WeeklyGoal }

/** 그룹별 내 설정 한 칸(나에게만 적용). celebrate 는 두지 않는다(A-26). */
enum class GroupPrefField { ShowWork, NotifyMuted, ChatMuted }

/** 나가기 흐름. */
sealed interface GroupLeaveState {
    data object Idle : GroupLeaveState
    data object Leaving : GroupLeaveState

    /** 그룹장이 나가려 했다 → `owner_must_transfer` → '먼저 그룹장을 넘겨 주세요' + 넘길 사람 고르기. */
    data class NeedsTransfer(
        val candidates: List<GroupBoardMember> = emptyList(),
        val loading: Boolean = false,
        val failed: Boolean = false,
    ) : GroupLeaveState

    /** 넘기는 중(넘긴 뒤 바로 다시 나가기). */
    data class Transferring(val userID: String) : GroupLeaveState

    /** 나갔다(화면이 닫힌다). [disbanded] = 혼자 남은 그룹장이라 해산으로 끝났다. */
    data class Done(val disbanded: Boolean) : GroupLeaveState
}

/**
 * 〔판 10 · WP-08〕 그룹 상세 · 설정 · 초대 · 나가기 · 해산 · 그룹별 내 설정 스토어(화면 하나에 하나 — 상세 · 톱니 · 초대 시트가 각자 만든다).
 *
 * - **그룹 설정**(그룹장 · 부그룹장): `team_update` 한 키씩. 저장하는 동안과 그 뒤 `team_mine` 이 따라올 때까지 보이는 값은 덮개([pendingPatch]) —
 *   실패하면 덮개를 걷어 되돌린다. `forbidden` → team_mine 다시 + 한 줄(역할이 바뀌었을 수 있다).
 * - **내 설정**(누구나 — 나에게만 적용): `team_set_my_prefs` **낙관 반영, 실패 시 되돌림**. 저장 중인 칸은 다시 못 누른다.
 * - **초대**: 코드 · 링크는 `team_mine.invite` 그대로(링크는 서버 값 — ◇38). 코드 바꾸기(그룹장 · 부그룹장) 뒤에는 〔WP-22〕 답의 `invite`(team_mine.invite 와
 *   같은 모양)를 그 그룹 줄에 바로 적는다 — team_mine 을 다시 읽지 않는다. 답에 `invite` 가 없는 옛 서버만 team_mine 을 다시 읽어 새 링크를 받는다.
 * - **나가기**: `team_leave` → ok(혼자 남은 그룹장이면 `disbanded:true` — 해산으로 끝남) / `owner_must_transfer` → 넘길 사람 고르기 →
 *   `team_transfer_owner` → 다시 `team_leave`.
 * - **해산**(그룹장): `team_disband` → 바로 화면 · 리그에서 빠지고 7일 뒤 지워짐.
 */
class GroupSettingsStore(groups: GroupsStore, teamID: String) : GroupScopedStore(groups, teamID) {
    // ---------------------------------------------------------------- 그룹 설정(덮개)

    /** 저장 중 · 저장 뒤 team_mine 이 따라오기 전까지 보이는 값. null 칸 = team_mine 값. */
    var pendingPatch: GroupPatch by mutableStateOf(GroupPatch())
        private set

    var savingFields: Set<GroupSettingField> by mutableStateOf(emptySet())
        private set

    /** 한 줄(그룹 설정 · 초대 · 나가기 · 해산). */
    var notice: String? by mutableStateOf(null)
        private set

    var noticeIsError: Boolean by mutableStateOf(false)
        private set

    val name: String? get() = pendingPatch.name ?: summary?.name
    val isPublic: Boolean get() = (pendingPatch.visibility ?: summary?.visibility) != GroupVisibility.private
    val requiresApproval: Boolean get() = (pendingPatch.joinPolicy ?: summary?.joinPolicy) == GroupJoinPolicy.approval

    /** 열 기본값 true(계약 §1-2) — 칸이 없으면 켜짐. */
    val inviteByMembers: Boolean get() = pendingPatch.inviteByMembers ?: summary?.inviteByMembers ?: true
    val weeklyGoalHours: Long? get() = pendingPatch.weeklyGoalHours ?: summary?.weeklyGoalHours

    fun isSaving(field: GroupSettingField): Boolean = field in savingFields

    // ---------------------------------------------------------------- 내 설정(낙관)

    var prefsOverride: GroupPrefs by mutableStateOf(GroupPrefs())
        private set

    var savingPrefs: Set<GroupPrefField> by mutableStateOf(emptySet())
        private set

    var prefsNotice: String? by mutableStateOf(null)
        private set

    /** 열 기본값: show_work true · notify_muted false · chat_muted false. */
    val showWork: Boolean get() = prefsOverride.showWork ?: summary?.prefs?.showWork ?: true
    val notifyMuted: Boolean get() = prefsOverride.notifyMuted ?: summary?.prefs?.notifyMuted ?: false
    val chatMuted: Boolean get() = prefsOverride.chatMuted ?: summary?.prefs?.chatMuted ?: false

    fun isSaving(field: GroupPrefField): Boolean = field in savingPrefs

    // ---------------------------------------------------------------- 초대 · 나가기 · 해산

    var isRotating: Boolean by mutableStateOf(false)
        private set

    var leaveState: GroupLeaveState by mutableStateOf(GroupLeaveState.Idle)
        private set

    var isDisbanding: Boolean by mutableStateOf(false)
        private set

    /** 그룹장인데 나 말고 아무도 없다(나가면 해산 — 확인 글을 바꾼다). 판정은 서버가 한다(§13-7). */
    val isSoleOwner: Boolean get() = GroupRole.resolve(summary?.role) == GroupRole.owner && (summary?.memberCount ?: 0) <= 1

    fun clearNotice() {
        notice = null
        prefsNotice = null
    }

    // ================================================================ 그룹 설정

    /** 이름(그룹장). 앞뒤 공백을 걷고 1~20자 — 밖이면 부르지 않고 한 줄. */
    fun saveName(raw: String): Job? {
        val name = GroupNameRule.normalized(raw)
        if (!GroupNameRule.isValid(name)) {
            say(GroupManageText.nameInvalid, error = true)
            return null
        }
        return update(GroupSettingField.Name, GroupPatch(name = name))
    }

    fun setPublic(on: Boolean): Job? =
        update(GroupSettingField.Visibility, GroupPatch(visibility = if (on) GroupVisibility.public else GroupVisibility.private))

    fun setRequiresApproval(on: Boolean): Job? =
        update(GroupSettingField.JoinPolicy, GroupPatch(joinPolicy = if (on) GroupJoinPolicy.approval else GroupJoinPolicy.open))

    fun setInviteByMembers(on: Boolean): Job? = update(GroupSettingField.InviteByMembers, GroupPatch(inviteByMembers = on))

    /** 주간 목표(그룹장 · 부그룹장) 1~168. */
    fun saveWeeklyGoal(hours: Long): Job? {
        if (hours !in GroupGoalRule.range) {
            say(GroupManageText.invalidValue, error = true)
            return null
        }
        return update(GroupSettingField.WeeklyGoal, GroupPatch(weeklyGoalHours = hours))
    }

    private fun update(field: GroupSettingField, patch: GroupPatch): Job? {
        if (field in savingFields || !isAvailable) return null
        if (isSuspended) {
            say(GroupManageText.suspended, error = true)
            return null
        }
        rememberName()
        pendingPatch = pendingPatch.merged(patch)
        savingFields = savingFields + field
        notice = null
        return writeScope.launch {
            val result = call { updateGroup(it, teamID, patch) }
            savingFields = savingFields - field
            val status = (result as? GroupCall.Done)?.value?.status
            when {
                status == RPCStatus.ok -> {
                    patch.name?.let { knownName = it }
                    say(GroupManageText.saved, error = false)
                    // team_mine 이 새 값을 들고 오면 덮개를 걷는다(다른 사람이 뒤에 바꾼 값이 덮개에 가리지 않게). 다시 읽기 동안 같은 칸을
                    // 또 바꿨으면 그 덮개는 그대로 둔다 · 다시 읽기가 실패해 옛 값만 있으면 저장한 값을 계속 보인다.
                    refreshGroups()?.join()
                    if (pendingPatch.valueOf(field) == patch.valueOf(field) && caughtUp(summaryValueOf(field) == patch.valueOf(field))) {
                        pendingPatch = pendingPatch.without(field)
                    }
                }
                status == RPCStatus.forbidden -> {
                    pendingPatch = pendingPatch.without(field)
                    say(GroupManageText.forbidden, error = true)
                    refreshGroups()
                }
                status == RPCStatus.nameInvalid -> rollback(field, GroupManageText.nameInvalid)
                status == RPCStatus.invalid -> rollback(field, GroupManageText.invalidValue)
                status == RPCStatus.suspended -> rollback(field, GroupManageText.suspended)
                result is GroupCall.Stale || result is GroupCall.Closed -> pendingPatch = pendingPatch.without(field)
                else -> rollback(field, failureText(result))
            }
        }
    }

    private fun rollback(field: GroupSettingField, text: String) {
        pendingPatch = pendingPatch.without(field)
        say(text, error = true)
    }

    // ================================================================ 내 설정(나에게만 적용)

    fun setShowWork(on: Boolean): Job? = setPref(GroupPrefField.ShowWork, GroupPrefs(showWork = on))
    fun setNotifyMuted(on: Boolean): Job? = setPref(GroupPrefField.NotifyMuted, GroupPrefs(notifyMuted = on))
    fun setChatMuted(on: Boolean): Job? = setPref(GroupPrefField.ChatMuted, GroupPrefs(chatMuted = on))

    /** 낙관 반영: 먼저 보이는 값을 바꾸고, 실패하면 그 칸만 앞 값으로 되돌린다. */
    private fun setPref(field: GroupPrefField, patch: GroupPrefs): Job? {
        if (field in savingPrefs || !isAvailable) return null
        val before = prefsOverride.valueOf(field)
        prefsOverride = prefsOverride.with(field, patch.valueOf(field))
        savingPrefs = savingPrefs + field
        prefsNotice = null
        return writeScope.launch {
            val result = call { setMyGroupPrefs(it, teamID, patch) }
            savingPrefs = savingPrefs - field
            val response = (result as? GroupCall.Done)?.value
            when {
                response?.status == RPCStatus.ok -> {
                    // 서버가 돌려준 값이 정본(그 칸만 — 다른 칸은 아직 저장 중일 수 있다).
                    val saved = response.prefs?.valueOf(field) ?: patch.valueOf(field)
                    prefsOverride = prefsOverride.with(field, saved)
                    // team_mine 이 따라오면 덮개를 걷는다 — 다른 기기에서 뒤에 바꾼 값(실시간 team prefs)이 덮개에 가리지 않게.
                    refreshGroups()?.join()
                    if (prefsOverride.valueOf(field) == saved && caughtUp(summary?.prefs?.valueOf(field) == saved)) {
                        prefsOverride = prefsOverride.with(field, null)
                    }
                }
                response?.status == RPCStatus.notMember -> {
                    prefsOverride = prefsOverride.with(field, before)
                    refreshGroups()
                }
                result is GroupCall.Stale -> prefsOverride = prefsOverride.with(field, before)
                else -> {
                    prefsOverride = prefsOverride.with(field, before)
                    prefsNotice = GroupManageText.prefsFailed
                }
            }
        }
    }

    // ================================================================ 초대

    /**
     * 코드 바꾸기(그룹장 · 부그룹장). [expiresInDays] · [maxUses] null = 없음. 〔WP-22〕 새 코드 · 링크 · 만료 · 횟수는 답의 `invite` 로 바로 적는다(team_mine
     * 다시 읽기 0회). 답에 `invite`(코드 있는)가 없거나 내 목록에 그 그룹이 없으면(옛 서버 · 방어) 지금처럼 team_mine 을 다시 읽는다.
     */
    fun rotateCode(expiresInDays: Int?, maxUses: Long?): Job? {
        if (isRotating || !isAvailable) return null
        if (isSuspended) {
            say(GroupManageText.suspended, error = true)
            return null
        }
        isRotating = true
        notice = null
        val expiresAt = expiresInDays?.let { context.clock.now().addingTimeInterval(it * 86_400.0) }
        return writeScope.launch {
            val result = call { rotateInviteCode(it, teamID, expiresAt, maxUses) }
            val response = (result as? GroupCall.Done)?.value
            when (response?.status) {
                RPCStatus.ok -> {
                    val invite = response.invite?.takeIf { !it.code.isNullOrEmpty() }
                    if (invite == null || !groups.applyRotatedInvite(teamID, invite)) refreshGroups()?.join()
                    say(GroupManageText.rotated, error = false)
                }
                RPCStatus.forbidden -> {
                    say(GroupManageText.forbidden, error = true)
                    refreshGroups()
                }
                RPCStatus.suspended -> say(GroupManageText.suspended, error = true)
                else -> if (result !is GroupCall.Stale) say(failureText(result), error = true)
            }
            isRotating = false
        }
    }

    // ================================================================ 나가기

    fun leave(): Job? {
        if (leaveState is GroupLeaveState.Leaving || leaveState is GroupLeaveState.Transferring || !isAvailable) return null
        rememberName()
        leaveState = GroupLeaveState.Leaving
        notice = null
        return writeScope.launch { runLeave() }
    }

    private suspend fun runLeave() {
        val result = call { leaveGroup(it, teamID) }
        val response = (result as? GroupCall.Done)?.value
        when (response?.status) {
            RPCStatus.ok -> {
                val disbanded = response.disbanded == true
                leaveState = GroupLeaveState.Done(disbanded)
                finishSelfExit(if (disbanded) GroupManageText.soleOwnerDisbandedNotice(knownName) else GroupManageText.leftNotice(knownName))
            }
            RPCStatus.ownerMustTransfer -> {
                say(GroupManageText.ownerMustTransfer, error = false)
                leaveState = GroupLeaveState.NeedsTransfer(loading = true)
                loadSuccessors()
            }
            RPCStatus.notMember -> {
                // 이미 나가 있다(다른 기기 · 내보내짐) — 내 목록을 다시 읽으면 화면이 닫힌다.
                leaveState = GroupLeaveState.Idle
                refreshGroups()
            }
            else -> {
                leaveState = GroupLeaveState.Idle
                if (result !is GroupCall.Stale) say(failureText(result), error = true)
            }
        }
    }

    /** 넘길 사람 명단(team_status_board members — §13-6 K: 보이기를 끈 사람 · 정지된 사람도 이름은 있다). */
    fun loadSuccessors(): Job = scope.launch {
        leaveState = (leaveState as? GroupLeaveState.NeedsTransfer)?.copy(loading = true, failed = false)
            ?: GroupLeaveState.NeedsTransfer(loading = true)
        val result = call { fetchGroupBoard(it, teamID) }
        val board = (result as? GroupCall.Done)?.value
        val current = leaveState as? GroupLeaveState.NeedsTransfer ?: return@launch
        leaveState = if (board?.status == RPCStatus.ok) {
            current.copy(candidates = GroupRosterOrder.successors(board.members.orEmpty(), context.sessionStore.userID), loading = false, failed = false)
        } else {
            if (board?.status == RPCStatus.notMember) refreshGroups()
            current.copy(loading = false, failed = true)
        }
    }

    /** 고른 사람에게 그룹장을 넘기고 바로 나간다. */
    fun transferAndLeave(userID: String): Job? {
        if (leaveState !is GroupLeaveState.NeedsTransfer || !isAvailable) return null
        rememberName()
        leaveState = GroupLeaveState.Transferring(userID)
        return writeScope.launch {
            val result = call { transferOwnership(it, teamID, userID) }
            when ((result as? GroupCall.Done)?.value?.status) {
                RPCStatus.ok -> {
                    leaveState = GroupLeaveState.Leaving
                    runLeave()
                }
                RPCStatus.forbidden -> {
                    leaveState = GroupLeaveState.Idle
                    say(GroupManageText.forbidden, error = true)
                    refreshGroups()
                }
                RPCStatus.notMember -> {
                    say(GroupManageText.memberGone, error = true)
                    leaveState = GroupLeaveState.NeedsTransfer(loading = true)
                    loadSuccessors()
                }
                else -> {
                    if (result !is GroupCall.Stale) say(failureText(result), error = true)
                    leaveState = GroupLeaveState.NeedsTransfer(loading = true)
                    loadSuccessors()
                }
            }
        }
    }

    fun cancelLeave() {
        if (leaveState is GroupLeaveState.Leaving || leaveState is GroupLeaveState.Transferring) return
        leaveState = GroupLeaveState.Idle
    }

    // ================================================================ 해산

    fun disband(): Job? {
        if (isDisbanding || !isAvailable) return null
        if (isSuspended) {
            say(GroupManageText.suspended, error = true)
            return null
        }
        rememberName()
        isDisbanding = true
        notice = null
        return writeScope.launch {
            val result = call { disbandGroup(it, teamID) }
            when ((result as? GroupCall.Done)?.value?.status) {
                RPCStatus.ok -> finishSelfExit(GroupManageText.disbandedNotice(knownName))
                RPCStatus.forbidden -> {
                    say(GroupManageText.forbidden, error = true)
                    refreshGroups()
                }
                else -> if (result !is GroupCall.Stale) say(failureText(result), error = true)
            }
            isDisbanding = false
        }
    }

    /** team_mine 한 줄의 그 칸(덮개를 걷어도 되는지 견줄 때). */
    private fun summaryValueOf(field: GroupSettingField): Any? = when (field) {
        GroupSettingField.Name -> summary?.name
        GroupSettingField.Visibility -> summary?.visibility
        GroupSettingField.JoinPolicy -> summary?.joinPolicy
        GroupSettingField.InviteByMembers -> summary?.inviteByMembers
        GroupSettingField.WeeklyGoal -> summary?.weeklyGoalHours
    }

    private fun say(text: String, error: Boolean) {
        notice = text
        noticeIsError = error
    }
}

// ---------------------------------------------------------------- 패치 도우미

private fun GroupPatch.merged(other: GroupPatch): GroupPatch = GroupPatch(
    name = other.name ?: name,
    visibility = other.visibility ?: visibility,
    joinPolicy = other.joinPolicy ?: joinPolicy,
    inviteByMembers = other.inviteByMembers ?: inviteByMembers,
    weeklyGoalHours = other.weeklyGoalHours ?: weeklyGoalHours,
)

private fun GroupPatch.valueOf(field: GroupSettingField): Any? = when (field) {
    GroupSettingField.Name -> name
    GroupSettingField.Visibility -> visibility
    GroupSettingField.JoinPolicy -> joinPolicy
    GroupSettingField.InviteByMembers -> inviteByMembers
    GroupSettingField.WeeklyGoal -> weeklyGoalHours
}

private fun GroupPatch.without(field: GroupSettingField): GroupPatch = when (field) {
    GroupSettingField.Name -> copy(name = null)
    GroupSettingField.Visibility -> copy(visibility = null)
    GroupSettingField.JoinPolicy -> copy(joinPolicy = null)
    GroupSettingField.InviteByMembers -> copy(inviteByMembers = null)
    GroupSettingField.WeeklyGoal -> copy(weeklyGoalHours = null)
}

private fun GroupPrefs.valueOf(field: GroupPrefField): Boolean? = when (field) {
    GroupPrefField.ShowWork -> showWork
    GroupPrefField.NotifyMuted -> notifyMuted
    GroupPrefField.ChatMuted -> chatMuted
}

private fun GroupPrefs.with(field: GroupPrefField, value: Boolean?): GroupPrefs = when (field) {
    GroupPrefField.ShowWork -> copy(showWork = value)
    GroupPrefField.NotifyMuted -> copy(notifyMuted = value)
    GroupPrefField.ChatMuted -> copy(chatMuted = value)
}
