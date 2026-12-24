// 계약: server-contract.md §3-2 team_update(p_patch{name, visibility, join_policy, invite_by_members, weekly_goal_hours}) · team_rotate_code ·
// team_leave(owner_must_transfer · §13-7 혼자 남은 그룹장 disbanded:true) · team_transfer_owner · team_disband{purge_at} · team_set_my_prefs ·
// §3-3 team_status_board(넘길 사람 명단 — §13-6 K) · §1-1 team_disband_grace_days 7 · checkcore-group-layer.md §3-3 · §4-2 (g1)
// 계약: server-contract.md §13-7 (team_rotate_code 답 invite · team_status_board.members[].suspended — 11-26 서버 안정화 더함)
package com.yehsung.aingcheck.core.stores.groups

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.yehsung.aingcheck.core.net.PrivateStorageError
import com.yehsung.aingcheck.core.net.beginGroupPhoto
import com.yehsung.aingcheck.core.net.disbandGroup
import com.yehsung.aingcheck.core.net.reportTarget
import com.yehsung.aingcheck.core.net.setGroupPhoto
import com.yehsung.aingcheck.core.net.uploadGroupPhoto
import com.yehsung.aingcheck.core.rules.groupgames.GameBlockKeys
import com.yehsung.aingcheck.core.rules.groupgames.GameBlockText
import com.yehsung.aingcheck.core.rules.text.BlockReportText
import com.yehsung.aingcheck.core.rules.text.GroupReportRules
import com.yehsung.aingcheck.core.rules.text.GroupReportTarget
import com.yehsung.aingcheck.core.rules.text.GroupReportText
import com.yehsung.aingcheck.core.session.app.ServerGateState
import com.yehsung.aingcheck.core.wire.messages.GroupPhotoPath
import com.yehsung.aingcheck.core.wire.models.ContentReportReason
import com.yehsung.aingcheck.core.wire.models.GroupPhotoReason
import com.yehsung.aingcheck.core.wire.models.RPCStatusWords
import com.yehsung.aingcheck.core.wire.models.ReportTargetKind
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
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Job
import kotlinx.coroutines.async
import kotlinx.coroutines.launch

/** 그룹 설정 한 칸의 이름(저장 중 표시 · 덮개). */
enum class GroupSettingField { Name, Visibility, JoinPolicy, InviteByMembers, WeeklyGoal, GameBlocks }

/** 〔판 13 · 그룹 사진〕 막 바꾼 사진을 team_mine 이 따라올 때까지 덮는 값(〔판 14〕 [지우기]를 빼 바꿈 하나). */
sealed interface GroupPhotoOverlay {
    data class Set(val path: String) : GroupPhotoOverlay
}

/** 그룹별 내 설정 한 칸(나에게만 적용). celebrate 는 두지 않는다(A-26). */
enum class GroupPrefField { ShowWork, NotifyMuted, ChatMuted }

/** 나가기 흐름. */
/** 나가기 확인 갈래(아이폰 GroupLeaveConfirm). */
enum class GroupLeaveConfirm { member, adminManaged, ownerMustTransfer, ownerAlone }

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

    /**
     * 〔판 14 · CONTRACT-GGL §2 · §3-1〕 이 그룹이 막아 둔 게임 키(§2 차례 · `["all"]` = 모두 막기 · 빈 목록 = 막힘 없음). 저장 중 · 저장 뒤
     * team_mine 이 따라오기 전까지는 덮개 값.
     */
    val gameBlocks: List<String> get() = GameBlockKeys.normalized(pendingPatch.gameBlocks ?: summary?.gameBlocks)

    /** '막은 게임' 칸을 그리나 — 서버 스위치가 켜졌을 때만(꺼짐이면 서버가 `game_blocks` 를 `invalid` 로 거절한다, §1). */
    fun gameBlocksShown(gate: ServerGateState): Boolean = gate.teamGameBlocksOn && summary != null

    /** 바꿀 수 있나(그룹장 · 부그룹장 — 주간 목표와 같은 자리, §3-1). 아니면 읽기만. */
    fun canEditGameBlocks(gate: ServerGateState): Boolean = gameBlocksShown(gate) && permissions(gate).canEditGoal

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

    /**
     * 〔B5 · 12-11〕 나가기 확인의 갈래(아이폰 `GroupsRules.leaveConfirm` 과 같은 차례): 운영자 관리 → 그룹원 → 그룹원이 있는 그룹장(넘겨야 함) → 혼자 남은 그룹장.
     * 그룹장 판정은 받은 인원으로 하고, 인원이 낡았으면 서버가 `owner_must_transfer` 로 다시 막는다([leave] 의 옛 길 그대로).
     */
    val leaveConfirm: GroupLeaveConfirm
        get() = when {
            summary?.adminManaged == true -> GroupLeaveConfirm.adminManaged
            GroupRole.resolve(summary?.role) != GroupRole.owner -> GroupLeaveConfirm.member
            (summary?.memberCount ?: 0) > 1 -> GroupLeaveConfirm.ownerMustTransfer
            else -> GroupLeaveConfirm.ownerAlone
        }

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

    /**
     * 〔판 14 · CONTRACT-GGL §3-1〕 막은 게임 저장 — 고른 키 전부(빈 목록 = 다 풀기 · `all` 이 있으면 `["all"]` 하나). 같은 값이면 부르지 않는다.
     * 저장되면 서버가 그 그룹 모두에게 `team` 신호를 보내 각자 `team_mine` 을 다시 읽는다(§5).
     */
    fun saveGameBlocks(keys: List<String>): Job? {
        val next = GameBlockKeys.normalized(keys)
        if (next == gameBlocks) return null
        return update(GroupSettingField.GameBlocks, GroupPatch(gameBlocks = next), saved = GameBlockText.saved, invalid = GameBlockText.saveFailed)
    }

    private fun update(
        field: GroupSettingField,
        patch: GroupPatch,
        saved: String = GroupManageText.saved,
        invalid: String = GroupManageText.invalidValue,
    ): Job? {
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
                    // 〔판 22〕 저장됐으니 고르던 값은 없다(실패하면 남아 '막은 게임' 화면이 그대로 보인다).
                    if (field == GroupSettingField.GameBlocks) groups.editGameBlocks(teamID, null)
                    say(saved, error = false)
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
                status == RPCStatus.invalid -> rollback(field, invalid)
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
        // 〔B43〕 보내기 전에 적는다 — 서버가 지우는 순간 'team' 신호 → 다시 읽기가 이 답보다 먼저 올 수 있다(그때 '나가게 됐어요'를 띄우지 않게).
        groups.noteSelfDeparture(teamID)
        val result = call { leaveGroup(it, teamID) }
        val response = (result as? GroupCall.Done)?.value
        // 나가지 못했으면 거둔다(이미 나가 있던 notMember 는 그대로 — 그 그룹은 내가 나가려던 것이다).
        if (response?.status != RPCStatus.ok && response?.status != RPCStatus.notMember) groups.forgetSelfDeparture(teamID)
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

    /**
     * 넘길 사람 명단(team_status_board members — §13-6 K: 보이기를 끈 사람 · 정지된 사람도 이름은 있다).
     * 〔B5 · 12-11〕 나가기 확인의 [그룹장 넘기기]가 바로 부른다 — [leave] 와 같은 문(그룹 화면이 닫힌 legacy · 나가는 중)에서는 아무것도 안 한다.
     */
    fun loadSuccessors(): Job? {
        if (leaveState is GroupLeaveState.Leaving || leaveState is GroupLeaveState.Transferring || !isAvailable) return null
        return scope.launch { fetchSuccessors() }
    }

    private suspend fun fetchSuccessors() {
        leaveState = (leaveState as? GroupLeaveState.NeedsTransfer)?.copy(loading = true, failed = false)
            ?: GroupLeaveState.NeedsTransfer(loading = true)
        val result = call { fetchGroupBoard(it, teamID) }
        val board = (result as? GroupCall.Done)?.value
        val current = leaveState as? GroupLeaveState.NeedsTransfer ?: return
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
            groups.noteSelfDeparture(teamID) // 〔B43〕 runLeave 와 같은 까닭으로 보내기 전에
            val result = call { disbandGroup(it, teamID) }
            if ((result as? GroupCall.Done)?.value?.status != RPCStatus.ok) groups.forgetSelfDeparture(teamID)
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

    // ================================================================ 〔판 13〕 그룹 사진(CONTRACT §4 · 인계 HANDOFF-android 4-7)

    /** 막 바꾼 사진(team_mine 이 따라올 때까지). */
    var photoOverlay: GroupPhotoOverlay? by mutableStateOf(null)
        private set

    /** 지금 하는 일(진행 글 '사진을 올리는 중…'). */
    var photoWork: GroupPhotoWork? by mutableStateOf(null)
        private set

    val photoBusy: Boolean get() = photoWork != null

    /** 사진 칸 한 줄(결과 · 거절). */
    var photoNotice: String? by mutableStateOf(null)
        private set

    var photoNoticeIsError: Boolean by mutableStateOf(false)
        private set

    /** 그릴 값: 덮개가 있으면 덮개, 없으면 team_mine. */
    val displayPhotoPath: String?
        get() = when (val o = photoOverlay) {
            is GroupPhotoOverlay.Set -> o.path
            null -> summary?.photoPath
        }

    /**
     * 사진 칸이 서나: 사진 문(`features.team_photo`)이 열렸고 그룹장 · 부그룹장이다(소마 · 정지 포함 — 정지는 단추만 끈다). 고르기 길을 조립이
     * 넘겼는지는 화면이 함께 본다. 문이 꺼져 있으면 칸이 아예 없다 — 서버를 부르지 않으니 `not_enabled` 글자도 볼 일이 없다(#d_7oTkpPLM8cQ6).
     */
    fun photoCardShown(gate: ServerGateState): Boolean = gate.teamPhotoOpen && permissions(gate).canEditGroupPhoto

    /** 단추를 누를 수 있나(정지 · 운영자 잠금 · 하는 중이면 끈다). */
    fun photoButtonsEnabled(gate: ServerGateState): Boolean = !gate.isSuspended && summary?.photoLocked != true && !photoBusy

    /** 고른 파일을 못 읽거나 못 풀었다(자르기 화면을 띄우지 않는다). */
    fun sayPhotoUnusable() = sayPhoto(GroupPhotoText.unusable, error = true)

    fun clearPhotoNotice() {
        photoNotice = null
        photoNoticeIsError = false
    }

    /**
     * 〔판 14 · 공통 §3〕 그룹 화면 맨 위 띠 — 사진 칸이 서는 사람(문 열림 ∧ 그룹장 · 부그룹장)에게, **보이는 사진이 없을 때만**(경로 없음 · 꼴 틀림).
     * 차례는 맥 0.4.5 와 같다: 잠금 → 가림 → 만든 직후 실패(들고 있는 사진) → 사진 없음. 막 올려 덮개가 선 동안은 사진이 있다고 본다.
     */
    fun photoBand(gate: ServerGateState): GroupPhotoBand? {
        if (!photoCardShown(gate)) return null
        val group = summary ?: return null
        if (displayPhotoPath?.let(GroupPhotoPath::isServerShaped) == true) return null
        return when {
            group.photoLocked == true -> GroupPhotoBand.Locked
            group.photoHidden == true -> GroupPhotoBand.Hidden
            groups.heldPhoto(teamID) != null -> GroupPhotoBand.Failed
            else -> GroupPhotoBand.Prompt
        }
    }

    /** 〔판 14 · 공통 §2〕 띠 [다시 올리기] — 만든 직후 못 올려 들고 있던 JPEG 을 고르기 없이 올린다(결과 한 줄은 [photoNotice]). */
    fun retryHeldPhoto(): Job? {
        val jpeg = groups.heldPhoto(teamID) ?: return null
        return uploadPhoto { jpeg }
    }

    /**
     * 〔판 14 · 공통 §2 ②~④〕 만들기가 새 그룹에 바로 올린다 — 설정 [사진 바꾸기]와 같은 begin → 올리기 → set 한 길을 **부른 쪽 코루틴에서** 돈다
     * (만들기 단추의 진행 표시가 끝까지 서도록). 들고 있기 · 버리기는 부른 쪽이 정한다.
     */
    internal suspend fun uploadPhotoNow(jpeg: ByteArray): GroupPhotoUploadEnd {
        if (photoBusy) return GroupPhotoUploadEnd.Closed
        photoWork = GroupPhotoWork.Uploading
        try {
            return runUpload { jpeg }
        } finally {
            photoWork = null
        }
    }

    /**
     * 올리기: [encode](껍데기가 자른 그림을 JPEG 로 굽는 일)가 바이트를 주면 begin → Storage POST → set → team_mine. 굽기가 null · 빈 바이트 · 480KB
     * 넘음이면 begin 을 부르지 않고 실패 한 줄. set 이 `invalid_photo`(expired · used)면 **begin 부터 한 번만** 다시.
     */
    fun uploadPhoto(onEnd: (GroupPhotoUploadEnd) -> Unit = {}, encode: suspend () -> ByteArray?): Job? {
        if (photoBusy || !isAvailable) return null
        if (isSuspended) {
            sayPhoto(GroupManageText.suspended, error = true)
            return null
        }
        rememberName()
        photoWork = GroupPhotoWork.Uploading
        clearPhotoNotice()
        return writeScope.launch {
            var end = GroupPhotoUploadEnd.Closed
            try {
                end = runUpload(encode)
            } finally {
                photoWork = null
                onEnd(end)
            }
        }
    }

    private suspend fun runUpload(encode: suspend () -> ByteArray?): GroupPhotoUploadEnd {
        val generation = context.generation
        val jpeg = try {
            encode()
        } catch (e: CancellationException) {
            throw e
        } catch (e: Throwable) {
            null
        }
        // 굽는 사이 로그인이 바뀌었다 — 앞 사람이 고른 사진을 다음 사람의 이름으로 올리지 않는다.
        if (generation != context.generation) return GroupPhotoUploadEnd.Closed
        if (jpeg == null || jpeg.isEmpty() || jpeg.size > GroupPhotoPath.maxUploadBytes) return failedToUpload()
        var retried = false
        while (true) {
            val begin = call { beginGroupPhoto(it, teamID) }
            val began = (begin as? GroupCall.Done)?.value
            val beginStatus = RPCStatus.recognized(began?.status, RPCStatusWords.teamPhotoBegin)
            if (beginStatus != RPCStatus.ok) return photoRefused(begin, beginStatus, began?.reason)
            val path = began?.path
            if (path == null || !GroupPhotoPath.isServerShaped(path)) return failedToUpload()
            when (val upload = call { uploadGroupPhoto(it, path, jpeg) }) {
                is GroupCall.Done -> Unit
                // 세션 재시도로 두 번 POST 된 경우 — 이미 올라간 것으로 보고 set 으로 간다.
                is GroupCall.Failed -> if (upload.error != PrivateStorageError.alreadyExists) return failedToUpload()
                GroupCall.Stale, GroupCall.Closed -> return GroupPhotoUploadEnd.Closed
                GroupCall.Missing -> return photoRefused(upload, null, null)
            }
            val set = call { setGroupPhoto(it, teamID, path) }
            val response = (set as? GroupCall.Done)?.value
            val setStatus = RPCStatus.recognized(response?.status, RPCStatusWords.teamSetPhoto)
            if (setStatus == RPCStatus.ok) {
                val shown = response?.team?.photoPath?.takeIf(GroupPhotoPath::isServerShaped) ?: path
                val overlay = GroupPhotoOverlay.Set(shown)
                photoOverlay = overlay
                groups.releasePhoto(teamID)
                sayPhoto(GroupPhotoText.changed, error = false)
                refreshGroups()?.join()
                if (photoOverlay == overlay && caughtUp(summary?.photoPath == shown)) photoOverlay = null
                return GroupPhotoUploadEnd.Changed
            }
            val again = setStatus == RPCStatus.invalidPhoto && (response?.reason == GroupPhotoReason.expired || response?.reason == GroupPhotoReason.used)
            if (again && !retried) {
                retried = true
                continue
            }
            return photoRefused(set, setStatus, response?.reason)
        }
    }

    /** 올리기 실패 한 줄 — 다시 할 수 있다(자르기 화면이 남는다). */
    private fun failedToUpload(): GroupPhotoUploadEnd {
        sayPhoto(GroupPhotoText.uploadFailed, error = true)
        return GroupPhotoUploadEnd.Retry
    }

    /**
     * 거절 · 실패 한 줄(인계 5-1 표). '그 밖'은 "올리지 못했어요…"(CONTRACT §8-3-1).
     * 〔아이폰 1.0.24 · 맥 0.4.4 맞춤〕 서버가 닫았으면(`not_enabled` · 함수 없음 · `unauthorized`) 같은 한 줄 뒤 이번 로그인 동안 입구를 닫는다.
     */
    private fun photoRefused(result: GroupCall<*>, status: String?, reason: String?): GroupPhotoUploadEnd {
        val serverClosed = result is GroupCall.Missing || status == RPCStatus.notEnabled || status == RPCStatus.unauthorized
        return when {
            result is GroupCall.Stale || result is GroupCall.Closed -> {
                photoOverlay = null
                GroupPhotoUploadEnd.Closed
            }
            status == RPCStatus.forbidden && reason == GroupPhotoReason.photoLocked -> {
                sayPhoto(GroupPhotoText.locked, error = true)
                refreshGroups()
                GroupPhotoUploadEnd.Closed
            }
            status == RPCStatus.forbidden -> {
                sayPhoto(GroupPhotoText.forbiddenRole, error = true)
                refreshGroups()
                GroupPhotoUploadEnd.Closed
            }
            status == RPCStatus.suspended -> {
                sayPhoto(GroupManageText.suspended, error = true)
                GroupPhotoUploadEnd.Closed
            }
            status == RPCStatus.rateLimited -> {
                sayPhoto(GroupPhotoText.rateLimited, error = true)
                GroupPhotoUploadEnd.Retry
            }
            else -> {
                sayPhoto(GroupPhotoText.uploadFailed, error = true)
                if (serverClosed) {
                    context.serverGate.closeTeamPhoto()
                    GroupPhotoUploadEnd.Closed
                } else {
                    GroupPhotoUploadEnd.Retry
                }
            }
        }
    }

    private fun sayPhoto(text: String, error: Boolean) {
        photoNotice = text
        photoNoticeIsError = error
    }

    // ================================================================ 〔판 13〕 이 그룹 신고(CONTRACT §8-5-2 · §8-7)

    /** 서버에 `report_target` 이 없으면 거짓(줄이 사라진다). */
    var reportAvailable: Boolean by mutableStateOf(true)
        private set

    /**
     * 그룹 설정 맨 아래 [이 그룹 신고]에서 고를 것. 그룹장은 [그룹 이름]을 빼고(대상 = 자기라 서버가 늘 invalid — §8-7-3), [그룹 사진]은 문이
     * 열렸고 사진이 보이고 내가 올린 것이 아닐 때만. 빈 목록이면 줄을 세우지 않는다.
     */
    fun reportTargets(gate: ServerGateState): List<GroupReportTarget> = GroupReportRules.targets(
        nameReportable = GroupRole.resolve(summary?.role) != GroupRole.owner,
        photoPath = summary?.photoPath,
        photoGateOpen = gate.teamPhotoOpen,
        photoMine = summary?.photoMine == true,
    )

    /** 신고 보내기(공개 찾기 · 리그와 같은 몸통 · 같은 글자). [kind] 는 team_name · team_photo 둘만. 보냈으면 참. */
    suspend fun report(kind: String, reason: ContentReportReason, detail: String = ""): Boolean {
        if (!reportAvailable) return false
        if (kind != ReportTargetKind.teamName && kind != ReportTargetKind.teamPhoto) return false
        if (isSuspended) {
            say(BlockReportText.reportSuspended, error = true)
            return false
        }
        GroupReportRules.overflowNotice(reason, detail)?.let {
            say(it, error = true)
            return false
        }
        val payload = GroupReportRules.detailPayload(reason, detail)
        val message = writeScope.async {
            when (val result = call { reportTarget(it, kind = kind, teamID = teamID, reason = reason.rawValue, detail = payload) }) {
                is GroupCall.Done -> GroupReportText.result(result.value.status)
                GroupCall.Missing -> {
                    reportAvailable = false
                    GroupReportText.retryLater
                }
                is GroupCall.Failed -> groupFailureMessage(result.error, GroupReportText.retryLater)
                GroupCall.Stale, GroupCall.Closed -> null
            }
        }.await() ?: return false
        val sent = message == GroupReportText.done
        say(message, error = !sent)
        return sent
    }

    /** team_mine 한 줄의 그 칸(덮개를 걷어도 되는지 견줄 때). */
    private fun summaryValueOf(field: GroupSettingField): Any? = when (field) {
        GroupSettingField.Name -> summary?.name
        GroupSettingField.Visibility -> summary?.visibility
        GroupSettingField.JoinPolicy -> summary?.joinPolicy
        GroupSettingField.InviteByMembers -> summary?.inviteByMembers
        GroupSettingField.WeeklyGoal -> summary?.weeklyGoalHours
        GroupSettingField.GameBlocks -> GameBlockKeys.normalized(summary?.gameBlocks)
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
    gameBlocks = other.gameBlocks ?: gameBlocks,
)

private fun GroupPatch.valueOf(field: GroupSettingField): Any? = when (field) {
    GroupSettingField.Name -> name
    GroupSettingField.Visibility -> visibility
    GroupSettingField.JoinPolicy -> joinPolicy
    GroupSettingField.InviteByMembers -> inviteByMembers
    GroupSettingField.WeeklyGoal -> weeklyGoalHours
    GroupSettingField.GameBlocks -> gameBlocks
}

private fun GroupPatch.without(field: GroupSettingField): GroupPatch = when (field) {
    GroupSettingField.Name -> copy(name = null)
    GroupSettingField.Visibility -> copy(visibility = null)
    GroupSettingField.JoinPolicy -> copy(joinPolicy = null)
    GroupSettingField.InviteByMembers -> copy(inviteByMembers = null)
    GroupSettingField.WeeklyGoal -> copy(weeklyGoalHours = null)
    GroupSettingField.GameBlocks -> copy(gameBlocks = null)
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
