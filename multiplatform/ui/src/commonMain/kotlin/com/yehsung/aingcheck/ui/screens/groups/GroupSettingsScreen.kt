// 계약: server-contract.md §3-2 team_update(그룹장: name · visibility · join_policy · invite_by_members / 그룹장·부그룹장: weekly_goal_hours) ·
// team_leave(owner_must_transfer · §13-7 혼자 남은 그룹장 = 해산) · team_transfer_owner · team_disband · 역할표 · §1-1 team_disband_grace_days 7 ·
// WBS WP-08 · 화면 자리 layout-B.md(톱니 — 맨 위 '나에게만 적용' → 그 아래 그룹장·부그룹장 몫, 운영자 관리 그룹은 관리 부분 없음)
package com.yehsung.aingcheck.ui.screens.groups

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.groups.GroupGoalRule
import com.yehsung.aingcheck.core.stores.groups.GroupLeaveState
import com.yehsung.aingcheck.core.stores.groups.GroupManageText
import com.yehsung.aingcheck.core.stores.groups.GroupNameRule
import com.yehsung.aingcheck.core.stores.groups.GroupSettingField
import com.yehsung.aingcheck.core.stores.groups.GroupSettingsStore
import com.yehsung.aingcheck.core.wire.models.GroupRole
import com.yehsung.aingcheck.ui.components.ModalPresenceMark
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.screens.session.StepperButtons
import com.yehsung.aingcheck.ui.screens.session.kit.PersonAvatar
import com.yehsung.aingcheck.ui.screens.settingscommon.AingButton
import com.yehsung.aingcheck.ui.screens.settingscommon.AingButtonKind
import com.yehsung.aingcheck.ui.screens.settingscommon.AingCard
import com.yehsung.aingcheck.ui.screens.settingscommon.CountedTextField
import com.yehsung.aingcheck.ui.screens.settingscommon.InlineNotice
import com.yehsung.aingcheck.ui.screens.settingscommon.InsetGroup
import com.yehsung.aingcheck.ui.screens.settingscommon.LoadFailureRow
import com.yehsung.aingcheck.ui.screens.settingscommon.NoticeKind
import com.yehsung.aingcheck.ui.screens.settingscommon.SectionTitle
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme

/** 설정 화면이 여는 곳. */
class GroupSettingsActions(
    val onBack: () -> Unit,
    val openInvite: () -> Unit,
    val openRequests: () -> Unit,
    val openMembers: () -> Unit,
    /** 〔WP-14〕 이 그룹의 지난 확성기(그룹장 · 부그룹장의 [내리기]). null 이면 줄을 세우지 않는다(조립이 없는 시험 · 미리보기). */
    val openMegaphones: (() -> Unit)? = null,
)

/**
 * 〔판 10 · WP-08〕 그룹 설정(톱니 — 모든 그룹원): 나에게만 적용(내 설정 · 나가기) → 그룹 관리(그룹장 · 부그룹장 — 운영자 관리 그룹은 없음):
 * 이름 · 공개 · 승인제 · 그룹원 초대 허용(그룹장) · 주간 목표(그룹장 · 부그룹장) · 초대 코드 · 가입 요청 · 그룹원 관리 · 인원 · 해산(그룹장).
 * 나가기: 확인 → `team_leave` → 그룹장이면 '먼저 그룹장을 넘겨 주세요' + 넘길 사람 고르기 → 넘기고 나가기. 해산: 확인('바로 화면·리그에서 빠지고 7일 뒤 지워져요').
 */
@Composable
fun GroupSettingsScreen(store: GroupSettingsStore, actions: GroupSettingsActions, modifier: Modifier = Modifier, scrollable: Boolean = true) {
    val colors = AingTheme.colors
    val gate = rememberServerGate(store.groups)
    val summary = store.summary
    val permissions = store.permissions(gate)
    var confirmingLeave by rememberSaveable { mutableStateOf(false) }
    var confirmingDisband by rememberSaveable { mutableStateOf(false) }
    Column(modifier.fillMaxSize().background(colors.background).testTag(GroupManageTags.SETTINGS)) {
        GroupTopBar(GroupManageText.settingsTitle, actions.onBack)
        if (summary == null) return@Column
        val scroll = if (scrollable) Modifier.verticalScroll(rememberScrollState()) else Modifier
        Column(Modifier.fillMaxWidth().then(scroll).then(GroupBodyPadding), verticalArrangement = Arrangement.spacedBy(AingDimens.rowSpacing)) {
            SectionTitle(GroupManageText.myPrefsTitle)
            GroupMyPrefsSection(store, chatOpen = gate.chatOpen, onLeave = { confirmingLeave = true })
            if (summary.nameHidden == true) {
                InlineNotice(GroupManageText.nameHiddenNote, NoticeKind.Info, Modifier.testTag(GroupManageTags.NAME_HIDDEN_NOTE))
            }
            if (summary.adminManaged == true) {
                InlineNotice(GroupManageText.adminManagedNote, NoticeKind.Info, Modifier.testTag(GroupManageTags.ADMIN_NOTE))
            } else if (gate.isSuspended && GroupRole.resolve(summary.role) != GroupRole.member) {
                // 정지된 그룹장 · 부그룹장 — 관리 몫을 숨긴 까닭(나가기 · 내 설정은 위에 그대로).
                InlineNotice(GroupManageText.suspended, NoticeKind.Warning, Modifier.testTag(GroupManageTags.SUSPENDED_NOTE))
            }
            if (permissions.showsManageSection) {
                Column(Modifier.fillMaxWidth().testTag(GroupManageTags.MANAGE), verticalArrangement = Arrangement.spacedBy(AingDimens.rowSpacing)) {
                    SectionTitle(GroupManageText.manageTitle)
                    if (permissions.canEditProfile) {
                        NameCard(store)
                        InsetGroup {
                            GroupToggleRow(
                                GroupManageText.visibilityTitle, GroupManageText.visibilityDetail, store.isPublic, GroupManageTags.TOGGLE_PUBLIC,
                                enabled = !store.isSaving(GroupSettingField.Visibility),
                            ) { store.setPublic(it) }
                            GroupToggleRow(
                                GroupManageText.joinPolicyTitle, GroupManageText.joinPolicyDetail, store.requiresApproval, GroupManageTags.TOGGLE_APPROVAL,
                                enabled = !store.isSaving(GroupSettingField.JoinPolicy),
                            ) { store.setRequiresApproval(it) }
                            GroupToggleRow(
                                GroupManageText.inviteByMembersTitle, GroupManageText.inviteByMembersDetail, store.inviteByMembers,
                                GroupManageTags.TOGGLE_INVITE_BY_MEMBERS, enabled = !store.isSaving(GroupSettingField.InviteByMembers), isLast = true,
                            ) { store.setInviteByMembers(it) }
                        }
                    }
                    if (permissions.canEditGoal) GoalCard(store)
                    val rows = buildList<@Composable (Boolean) -> Unit> {
                        if (permissions.canRotateCode || permissions.canShareInvite) {
                            add { last -> GroupNavRow(GroupManageText.rowCode, null, GroupManageTags.ROW_CODE, last, AppIcon.Key, actions.openInvite) }
                        }
                        if (permissions.canManageRequests) {
                            add { last ->
                                GroupNavRow(GroupManageText.rowRequests, GroupManageText.countDetail(summary.pendingRequests), GroupManageTags.ROW_REQUESTS, last, AppIcon.Inbox, actions.openRequests)
                            }
                        }
                        add { last ->
                            GroupNavRow(GroupManageText.rowManageMembers, GroupManageText.manageMembersDetail(permissions.canTransferOwner), GroupManageTags.ROW_MANAGE_MEMBERS, last, AppIcon.Groups, actions.openMembers)
                        }
                        val openMegaphones = actions.openMegaphones
                        if (permissions.canHideMegaphones && openMegaphones != null) {
                            add { last -> GroupNavRow(GroupManageText.rowMegaphones, null, GroupManageTags.ROW_MEGAPHONES, last, AppIcon.Campaign, openMegaphones) }
                        }
                    }
                    InsetGroup { rows.forEachIndexed { i, row -> row(i == rows.lastIndex) } }
                    InlineNotice(GroupManageText.capNote(summary.memberCount, summary.memberCap), NoticeKind.Info)
                    if (permissions.canDisband) {
                        AingButton(
                            GroupManageText.disbandAction, AingButtonKind.Danger, onClick = { confirmingDisband = true }, fillsWidth = true,
                            busy = store.isDisbanding, modifier = Modifier.testTag(GroupManageTags.DISBAND),
                        )
                    }
                }
            }
            store.notice?.let { InlineNotice(it, if (store.noticeIsError) NoticeKind.Error else NoticeKind.Info, Modifier.testTag(GroupManageTags.NOTICE)) }
        }
    }

    if (confirmingLeave) {
        ConfirmDialog(
            title = GroupManageText.leaveConfirmTitle(store.name),
            body = if (store.isSoleOwner) GroupManageText.leaveSoleOwnerBody else GroupManageText.leaveConfirmBody,
            confirm = GroupManageText.leaveConfirm,
            onConfirm = {
                confirmingLeave = false
                store.leave()
            },
            onDismiss = { confirmingLeave = false },
        )
    }
    (store.leaveState as? GroupLeaveState.NeedsTransfer)?.let { needs -> SuccessorPicker(store, needs) }
    if (confirmingDisband) {
        ConfirmDialog(
            title = GroupManageText.disbandConfirmTitle(store.name),
            body = GroupManageText.disbandConfirmBody,
            confirm = GroupManageText.disbandConfirm,
            onConfirm = {
                confirmingDisband = false
                store.disband()
            },
            onDismiss = { confirmingDisband = false },
        )
    }
}

/** 이름(그룹장) — 앞뒤 공백을 걷어 1~20자. 저장 단추는 바뀌었고 규칙 안일 때만. */
@Composable
private fun NameCard(store: GroupSettingsStore) {
    var draft by rememberSaveable(store.teamID) { mutableStateOf(store.name.orEmpty()) }
    val normalized = GroupNameRule.normalized(draft)
    val count = GroupNameRule.length(normalized)
    val saving = store.isSaving(GroupSettingField.Name)
    AingCard {
        Text(GroupManageText.nameTitle, style = MaterialTheme.typography.bodyMedium, color = AingTheme.colors.label2)
        CountedTextField(
            value = draft,
            onValueChange = { draft = it },
            placeholder = GroupManageText.nameTitle,
            count = count,
            max = GroupNameRule.MAX,
            accessibilityLabel = GroupManageText.nameTitle,
            fieldModifier = Modifier.testTag(GroupManageTags.NAME_FIELD),
            enabled = !saving,
        )
        AingButton(
            GroupManageText.nameSave, AingButtonKind.Tinted, onClick = { store.saveName(draft) }, fillsWidth = true,
            enabled = normalized != store.name && GroupNameRule.isValid(normalized), busy = saving,
            modifier = Modifier.testTag(GroupManageTags.NAME_SAVE),
        )
    }
}

/** 주간 목표(그룹장 · 부그룹장) 1~168. */
@Composable
private fun GoalCard(store: GroupSettingsStore) {
    val colors = AingTheme.colors
    val current = store.weeklyGoalHours ?: GroupGoalRule.DEFAULT
    var hours by rememberSaveable(store.teamID) { mutableLongStateOf(current.coerceIn(GroupGoalRule.range)) }
    val saving = store.isSaving(GroupSettingField.WeeklyGoal)
    AingCard(Modifier.testTag(GroupManageTags.GOAL)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f).semantics(mergeDescendants = true) { stateDescription = GroupManageText.goalHours(hours) }) {
                Text(GroupManageText.goalTitle, style = MaterialTheme.typography.bodyMedium, color = colors.label2)
                Text(GroupManageText.goalHours(hours), style = MaterialTheme.typography.headlineSmall, color = colors.label)
            }
            StepperButtons(
                onMinus = { hours = (hours - 1).coerceIn(GroupGoalRule.range) },
                onPlus = { hours = (hours + 1).coerceIn(GroupGoalRule.range) },
                canMinus = hours > GroupGoalRule.range.first && !saving,
                canPlus = hours < GroupGoalRule.range.last && !saving,
            )
        }
        Text(GroupManageText.goalDetail, style = MaterialTheme.typography.bodySmall, color = colors.label2)
        AingButton(
            GroupManageText.goalSave, AingButtonKind.Tinted, onClick = { store.saveWeeklyGoal(hours) }, fillsWidth = true,
            enabled = hours != current, busy = saving, modifier = Modifier.testTag(GroupManageTags.GOAL_SAVE),
        )
    }
}

/** 그룹장이 나가려 할 때: '먼저 그룹장을 넘겨 주세요' + 넘길 사람 고르기 → '넘기고 나갈까요?' 확인. */
@Composable
private fun SuccessorPicker(store: GroupSettingsStore, needs: GroupLeaveState.NeedsTransfer) {
    val colors = AingTheme.colors
    var picked by rememberSaveable { mutableStateOf<String?>(null) }
    val pickedMember = picked?.let { id -> needs.candidates.firstOrNull { it.userId == id } }
    if (pickedMember != null) {
        val name = pickedMember.displayName ?: GroupManageText.unknownPerson
        ConfirmDialog(
            title = GroupManageText.transferAndLeaveTitle(name),
            body = GroupManageText.transferConfirmBody,
            confirm = GroupManageText.transferAndLeaveConfirm,
            onConfirm = {
                picked = null
                store.transferAndLeave(pickedMember.userId)
            },
            onDismiss = { picked = null },
        )
        return
    }
    ModalPresenceMark()
    AlertDialog(
        onDismissRequest = { store.cancelLeave() },
        modifier = Modifier.testTag(GroupManageTags.TRANSFER_PICKER),
        title = { Text(GroupManageText.ownerMustTransfer) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(GroupManageText.pickSuccessor, style = MaterialTheme.typography.bodyMedium, color = colors.label2)
                when {
                    needs.loading -> CircularProgressIndicator(Modifier.padding(8.dp))
                    needs.failed -> LoadFailureRow(GroupManageText.membersFailed, com.yehsung.aingcheck.core.stores.messages.MobileLoadText.retry) { store.loadSuccessors() }
                    needs.candidates.isEmpty() -> Text(GroupManageText.noSuccessor, style = MaterialTheme.typography.bodyMedium, color = colors.label)
                    else -> Column(Modifier.verticalScroll(rememberScrollState())) {
                        needs.candidates.forEach { m ->
                            val name = m.displayName ?: GroupManageText.unknownPerson
                            Row(
                                Modifier
                                    .fillMaxWidth()
                                    .heightIn(min = AingDimens.minimumTarget)
                                    .clickable(role = Role.Button) { picked = m.userId }
                                    .testTag(GroupManageTags.successor(m.userId)),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(AingDimens.space2),
                            ) {
                                PersonAvatar(name, m.userId, m.avatarUrl, 32.dp, characterHint = m.character)
                                Text(name, style = MaterialTheme.typography.bodyLarge, color = colors.label, modifier = Modifier.weight(1f))
                                GroupRoleBadge(m.role)
                            }
                        }
                    }
                }
            }
        },
        confirmButton = {},
        dismissButton = {
            TextButton(onClick = { store.cancelLeave() }, modifier = Modifier.testTag(GroupManageTags.CONFIRM_CANCEL)) { Text(GroupManageText.cancel) }
        },
    )
}

/** 확인 대화상자 한 벌(위험한 일 — 확인 단추는 빨강 글자). */
@Composable
internal fun ConfirmDialog(title: String, body: String, confirm: String, onConfirm: () -> Unit, onDismiss: () -> Unit, destructive: Boolean = true) {
    val colors = AingTheme.colors
    ModalPresenceMark()
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(title) },
        text = { Text(body) },
        confirmButton = {
            TextButton(onClick = onConfirm, modifier = Modifier.testTag(GroupManageTags.CONFIRM)) {
                Text(confirm, color = if (destructive) colors.danger else colors.accent)
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss, modifier = Modifier.testTag(GroupManageTags.CONFIRM_CANCEL)) { Text(GroupManageText.cancel) }
        },
    )
}
