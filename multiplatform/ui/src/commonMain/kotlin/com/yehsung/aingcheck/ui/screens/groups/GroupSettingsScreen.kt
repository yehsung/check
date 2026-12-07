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
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.size
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.text.font.FontWeight
import kotlinx.coroutines.launch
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
import com.yehsung.aingcheck.core.stores.groups.GroupPhotoOverlay
import com.yehsung.aingcheck.core.stores.groups.GroupPhotoText
import com.yehsung.aingcheck.core.stores.groups.GroupPhotoWork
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
    /** 〔판 13 · 그룹 사진〕 사진 고르기 길(안드로이드 조립만 — 시험 · 미리보기 · Windows 는 null = '그룹 사진' 칸이 서지 않는다). */
    val pickGroupPhoto: (() -> Unit)? = null,
)

/**
 * 〔판 10 · WP-08〕 그룹 설정(톱니 — 모든 그룹원): 나에게만 적용(내 설정 · 나가기) → 그룹 관리(그룹장 · 부그룹장 — 운영자 관리 그룹은 없음):
 * 이름 · 공개 · 승인제 · 그룹원 초대 허용(그룹장) · 주간 목표(그룹장 · 부그룹장) · 초대 코드 · 가입 요청 · 그룹원 관리 · 인원 · 해산(그룹장).
 * 나가기: 확인 → `team_leave` → 그룹장이면 '먼저 그룹장을 넘겨 주세요' + 넘길 사람 고르기 → 넘기고 나가기. 해산: 확인('바로 화면·리그에서 빠지고 7일 뒤 지워져요').
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun GroupSettingsScreen(store: GroupSettingsStore, actions: GroupSettingsActions, modifier: Modifier = Modifier, scrollable: Boolean = true) {
    val colors = AingTheme.colors
    val gate = rememberServerGate(store.groups)
    val summary = store.summary
    val permissions = store.permissions(gate)
    var confirmingLeave by rememberSaveable { mutableStateOf(false) }
    var confirmingDisband by rememberSaveable { mutableStateOf(false) }
    var confirmingPhotoRemove by rememberSaveable { mutableStateOf(false) }
    // 〔판 13 · CONTRACT §8-5-2〕 [이 그룹 신고] 시트 걸음("pick" · team_name · team_photo — null 이면 닫힘).
    var reporting by rememberSaveable { mutableStateOf<String?>(null) }
    var reportSending by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    val pickPhoto = actions.pickGroupPhoto
    val photoCardShown = pickPhoto != null && store.photoCardShown(gate)
    Column(modifier.fillMaxSize().background(colors.background).testTag(GroupManageTags.SETTINGS)) {
        GroupTopBar(GroupManageText.settingsTitle, actions.onBack)
        if (summary == null) return@Column
        val scroll = if (scrollable) Modifier.verticalScroll(rememberScrollState()) else Modifier
        Column(Modifier.fillMaxWidth().then(scroll).then(GroupBodyPadding), verticalArrangement = Arrangement.spacedBy(AingDimens.rowSpacing)) {
            // 〔판 13 · 그룹 사진 #4〕 맨 위 '그룹 사진' 칸 — 사진 문이 열렸고 그룹장 · 부그룹장일 때만(소마도 같다 · '그룹 관리' 칸 밖). 문이 꺼져
            // 있으면 칸이 없어 서버를 부르지 않는다(대표 #d_7oTkpPLM8cQ6 "그룹장이 눌러도 오류를 보지 않아야 합니다").
            if (photoCardShown && pickPhoto != null) {
                GroupPhotoCard(store, gate.isSuspended, store.photoButtonsEnabled(gate), onPick = { store.clearPhotoNotice(); pickPhoto() }) {
                    confirmingPhotoRemove = true
                }
            }
            SectionTitle(GroupManageText.myPrefsTitle)
            GroupMyPrefsSection(store, chatOpen = gate.chatOpen, onLeave = { confirmingLeave = true })
            if (summary.nameHidden == true) {
                InlineNotice(GroupManageText.nameHiddenNote, NoticeKind.Info, Modifier.testTag(GroupManageTags.NAME_HIDDEN_NOTE))
            }
            if (summary.adminManaged == true) {
                InlineNotice(GroupManageText.adminManagedNote, NoticeKind.Info, Modifier.testTag(GroupManageTags.ADMIN_NOTE))
            } else if (gate.isSuspended && GroupRole.resolve(summary.role) != GroupRole.member && !photoCardShown) {
                // 정지된 그룹장 · 부그룹장 — 관리 몫을 숨긴 까닭(나가기 · 내 설정은 위에 그대로).
                InlineNotice(GroupManageText.suspended, NoticeKind.Warning, Modifier.testTag(GroupManageTags.SUSPENDED_NOTE))
            }
            // 〔판 14 · CONTRACT-GGL §3-1〕 '막은 게임' — 바꿀 수 없는 사람(그룹원 · 운영자 관리 그룹 · 정지)은 여기서 읽기만.
            if (store.gameBlocksShown(gate) && !store.canEditGameBlocks(gate)) GroupGameBlocksCard(store, editable = false)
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
                    if (store.canEditGameBlocks(gate)) GroupGameBlocksCard(store, editable = true)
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
            // 〔판 13 · CONTRACT §8-5-2 · §8-7〕 맨 아래 [이 그룹 신고] — 그룹원 누구나(사진 문과 상관없이 · 정지여도 — 시트가 제보 탭 안내를 그린다).
            // 그룹장은 [그룹 이름]이 빠지므로 사진도 고를 수 없으면 줄이 없다.
            val reportTargets = store.reportTargets(gate)
            val firstStep = groupReportFirstStep(reportTargets)
            if (store.reportAvailable && firstStep != null) {
                InsetGroup {
                    GroupNavRow(GroupManageText.reportGroupRow, null, GroupManageTags.ROW_REPORT, isLast = true, icon = AppIcon.Flag) {
                        store.clearNotice()
                        reporting = firstStep
                    }
                }
            }
            // 칸이 사라져(역할이 바뀜) 칸 안 한 줄이 함께 사라질 때 — "그룹장·부그룹장만 바꿀 수 있어요"가 보이게 여기 한 번 그린다.
            if (!photoCardShown) {
                store.photoNotice?.let {
                    InlineNotice(it, if (store.photoNoticeIsError) NoticeKind.Error else NoticeKind.Info, Modifier.testTag(GroupPhotoTags.NOTICE))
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
    if (confirmingPhotoRemove) {
        ConfirmDialog(
            title = GroupPhotoText.removeConfirmTitle,
            body = GroupPhotoText.removeConfirmBody,
            confirm = GroupPhotoText.removeConfirm,
            onConfirm = {
                confirmingPhotoRemove = false
                store.removePhoto()
            },
            onDismiss = { confirmingPhotoRemove = false },
        )
    }
    reporting?.let { step ->
        ModalPresenceMark()
        ModalBottomSheet(
            onDismissRequest = { if (!reportSending) reporting = null },
            sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
            containerColor = AingTheme.colors.surface,
        ) {
            GroupReportFlowSheet(
                step = step,
                teamID = store.teamID,
                quoteName = GroupManageText.displayName(store.name),
                photoPath = summary?.photoPath,
                isSending = reportSending,
                notice = store.notice?.takeIf { store.noticeIsError },
                suspended = gate.isSuspended,
                onStep = { reporting = it },
                onSubmit = { kind, reason, detail ->
                    reportSending = true
                    scope.launch {
                        val sent = store.report(kind, reason, detail)
                        reportSending = false
                        if (sent) reporting = null
                    }
                },
                onClose = { reporting = null },
            )
        }
    }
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

/**
 * 〔판 13 · 그룹 사진 CONTRACT §4 · 인계 4-2〕 '그룹 사진' 칸 — 72 표지(홀로 읽히는 유일한 자리 · "<이름> 그룹 사진") · [사진 바꾸기] · [지우기](사진이
 * 있을 때) · 진행 글 · 안내 줄(정지 → 잠금 → 가림) · 결과 한 줄. 큰 글자 · 360dp 에서 단추가 줄을 넘길 수 있게 FlowRow.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun GroupPhotoCard(store: GroupSettingsStore, suspended: Boolean, enabled: Boolean, onPick: () -> Unit, onRemove: () -> Unit) {
    val colors = AingTheme.colors
    val summary = store.summary
    val shown = store.displayPhotoPath
    AingCard(Modifier.testTag(GroupPhotoTags.CARD)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(16.dp)) {
            Box(contentAlignment = Alignment.Center) {
                GroupPhotoIcon(shown, GroupManageText.displayName(store.name), 72.dp, spoken = true)
                if (store.photoBusy) CircularProgressIndicator(Modifier.size(24.dp), strokeWidth = 2.5.dp)
            }
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(
                    GroupPhotoText.sectionTitle,
                    style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.Bold), color = colors.label,
                    modifier = Modifier.semantics { heading() },
                )
                FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    AingButton(
                        GroupPhotoText.change, AingButtonKind.Tinted, onClick = onPick, small = true, enabled = enabled,
                        busy = store.photoWork == GroupPhotoWork.Uploading, modifier = Modifier.testTag(GroupPhotoTags.CHANGE),
                    )
                    if (shown != null) {
                        AingButton(
                            GroupPhotoText.remove, AingButtonKind.Gray, onClick = onRemove, small = true, enabled = enabled,
                            busy = store.photoWork == GroupPhotoWork.Removing, modifier = Modifier.testTag(GroupPhotoTags.REMOVE),
                        )
                    }
                }
            }
        }
        store.photoWork?.let {
            Text(GroupPhotoText.progress(it), style = MaterialTheme.typography.bodySmall, color = colors.label2, modifier = Modifier.testTag(GroupPhotoTags.PROGRESS))
        }
        // 안내 줄(관리자에게만 — 이 칸이 관리자에게만 선다): 정지 → 잠금 → 가림. 가림은 경로를 보지 않는다(가린 그룹은 늘 경로 없음 — §8-3-12).
        // 막 올려 덮개가 '바꿈'인 동안은 가림 줄을 세우지 않는다(서버가 set 때 가림을 비웠는데 다시 읽기 전 summary 에 옛 참이 남는다).
        val guide = when {
            suspended -> GroupManageText.suspended to NoticeKind.Warning
            summary?.photoLocked == true -> GroupPhotoText.locked to NoticeKind.Info
            summary?.photoHidden == true && store.photoOverlay !is GroupPhotoOverlay.Set -> GroupPhotoText.hidden to NoticeKind.Info
            else -> null
        }
        guide?.let { (text, kind) -> InlineNotice(text, kind, Modifier.testTag(GroupPhotoTags.GUIDE)) }
        store.photoNotice?.let {
            InlineNotice(it, if (store.photoNoticeIsError) NoticeKind.Error else NoticeKind.Info, Modifier.testTag(GroupPhotoTags.NOTICE))
        }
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
