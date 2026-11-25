// 계약: server-contract.md §3-2 team_mine.invite{code, expires_at, max_uses, uses, link} · team_rotate_code(p_team_id, p_expires_at, p_max_uses) ·
// §13-2 ◇38(링크 = 서버 값 그대로 — 앱은 주소를 짓지 않는다) · §13-6 B · 역할표('코드 꺼내 초대' · '코드 바꾸기') · WBS WP-08 · 화면 자리
// layout-B.md(초대 시트: 코드 8자 [복사] · N일 뒤 만료 · M번 중 k번 · [코드 바꾸기] · [초대 링크 보내기](공유))
package com.yehsung.aingcheck.ui.screens.groups

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.yehsung.aingcheck.core.stores.groups.GroupLoadState
import com.yehsung.aingcheck.core.stores.groups.GroupManageText
import com.yehsung.aingcheck.core.stores.groups.GroupRequestsStore
import com.yehsung.aingcheck.core.stores.groups.GroupSettingField
import com.yehsung.aingcheck.core.stores.groups.GroupSettingsStore
import com.yehsung.aingcheck.core.stores.messages.MobileLoadText
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.ui.components.ModalPresenceMark
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.screens.session.kit.SheetHeader
import com.yehsung.aingcheck.ui.screens.session.kit.rememberNow
import com.yehsung.aingcheck.ui.screens.settingscommon.AingButton
import com.yehsung.aingcheck.ui.screens.settingscommon.AingButtonKind
import com.yehsung.aingcheck.ui.screens.settingscommon.AingCard
import com.yehsung.aingcheck.ui.screens.settingscommon.InlineNotice
import com.yehsung.aingcheck.ui.screens.settingscommon.InsetGroup
import com.yehsung.aingcheck.ui.screens.settingscommon.LoadFailureRow
import com.yehsung.aingcheck.ui.screens.settingscommon.LoadingRow
import com.yehsung.aingcheck.ui.screens.settingscommon.NoticeKind
import com.yehsung.aingcheck.ui.screens.settingscommon.SectionTitle
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme

/** 초대 시트가 기기에 맡기는 일(안드로이드 공유 시트 · 붙여넣기판). 화면은 글만 만든다. */
interface GroupInvitePort {
    fun share(text: String)
    fun copy(text: String)

    companion object {
        val None: GroupInvitePort = object : GroupInvitePort {
            override fun share(text: String) {}
            override fun copy(text: String) {}
        }
    }
}

/**
 * 〔판 10 · WP-08〕 초대 시트(그룹 상세 [초대하기] · 설정 [초대 코드 · 링크] · 지금 탭 고른 그룹 카드 [초대] — 조립 `groupInviteDestination(teamId)`).
 * 코드 · 만료 · 횟수 · 인원 · [복사] · [초대 링크 보내기](공유 — 링크는 `team_mine.invite.link` 그대로) · [코드 바꾸기](그룹장 · 부그룹장: 만료 · 횟수 고르기) ·
 * 승인 받고 들이기 스위치(그룹장 — 부그룹장 · 그룹원은 안내 한 줄) · 가입 요청 목록 [거절][받기](그룹장 · 부그룹장, [requests] 가 있고 승인제이거나
 * 기다리는 요청이 있을 때 — B안 초대 시트).
 * 초대를 꺼낼 수 없는 사람(그룹원 + 초대 허용 끔) · 운영자 관리 그룹 · 정지는 안내 한 줄만.
 */
@Composable
fun GroupInviteSheet(
    store: GroupSettingsStore,
    port: GroupInvitePort,
    onClose: () -> Unit,
    modifier: Modifier = Modifier,
    requests: GroupRequestsStore? = null,
) {
    val colors = AingTheme.colors
    val gate = rememberServerGate(store.groups)
    val summary = store.summary
    val invite = summary?.invite
    val permissions = store.permissions(gate)
    val now = rememberNow(store.context.clock, everySeconds = 60)
    var copied by remember { mutableStateOf(false) }
    var rotating by remember { mutableStateOf(false) }
    Column(modifier.fillMaxWidth().background(colors.background).testTag(GroupManageTags.INVITE)) {
        SheetHeader(GroupManageText.inviteTitle, onClose, closeLabel = GroupManageText.close)
        Column(
            Modifier.verticalScroll(rememberScrollState()).padding(horizontal = AingDimens.sideMargin, vertical = AingDimens.rowSpacing),
            verticalArrangement = Arrangement.spacedBy(AingDimens.rowSpacing),
        ) {
            when {
                summary == null -> Unit
                summary.adminManaged == true -> InlineNotice(GroupManageText.inviteUnavailable, NoticeKind.Info)
                !gate.groupEntriesOpen -> InlineNotice(GroupManageText.inviteSuspended, NoticeKind.Warning)
                invite == null || !permissions.canShareInvite -> InlineNotice(GroupManageText.inviteStaffOnly, NoticeKind.Info)
                else -> {
                    AingCard {
                        Text(GroupManageText.inviteCodeLabel, style = MaterialTheme.typography.bodyMedium, color = colors.label2)
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text(
                                invite.code.orEmpty(),
                                style = MaterialTheme.typography.headlineMedium.copy(fontWeight = FontWeight.Bold, letterSpacing = 2.sp),
                                color = colors.label,
                                modifier = Modifier.weight(1f).testTag(GroupManageTags.INVITE_CODE),
                            )
                            AingButton(
                                GroupManageText.copy, AingButtonKind.Tinted, small = true, icon = AppIcon.ContentCopy,
                                enabled = !invite.code.isNullOrEmpty(),
                                onClick = {
                                    invite.code?.let(port::copy)
                                    copied = true
                                },
                                modifier = Modifier.testTag(GroupManageTags.COPY),
                            )
                        }
                        Text(GroupManageText.expiryLine(invite.expiresAt, now), style = MaterialTheme.typography.bodySmall, color = colors.label2)
                        Text(GroupManageText.usesLine(invite.maxUses, invite.uses), style = MaterialTheme.typography.bodySmall, color = colors.label2)
                        Text(
                            GroupManageText.inviteMembersLine(summary.memberCount, summary.memberCap),
                            style = MaterialTheme.typography.bodySmall, color = colors.label2,
                            modifier = Modifier.testTag(GroupManageTags.INVITE_MEMBERS),
                        )
                    }
                    if (copied) InlineNotice(GroupManageText.copied, NoticeKind.Info)
                    if (permissions.canEditProfile) {
                        InsetGroup {
                            GroupToggleRow(
                                GroupManageText.joinPolicyTitle, GroupManageText.joinPolicyDetail, store.requiresApproval, GroupManageTags.INVITE_APPROVAL,
                                enabled = !store.isSaving(GroupSettingField.JoinPolicy), isLast = true,
                            ) { store.setRequiresApproval(it) }
                        }
                    } else if (store.requiresApproval) {
                        InlineNotice(GroupManageText.inviteApprovalNote, NoticeKind.Info)
                    }
                    AingButton(
                        GroupManageText.shareLink, AingButtonKind.Filled, fillsWidth = true, icon = AppIcon.IosShare,
                        onClick = { port.share(GroupManageText.shareText(store.name, invite.link, invite.code)) },
                        modifier = Modifier.testTag(GroupManageTags.SHARE),
                    )
                    if (permissions.canRotateCode) {
                        AingButton(
                            GroupManageText.rotate, AingButtonKind.Gray, fillsWidth = true, icon = AppIcon.Refresh, busy = store.isRotating,
                            onClick = { rotating = true }, modifier = Modifier.testTag(GroupManageTags.ROTATE),
                        )
                    }
                    if (requests != null && permissions.canManageRequests && (store.requiresApproval || (summary.pendingRequests ?: 0) > 0)) {
                        InviteRequests(requests, now)
                    }
                }
            }
            store.notice?.let { InlineNotice(it, if (store.noticeIsError) NoticeKind.Error else NoticeKind.Info, Modifier.testTag(GroupManageTags.NOTICE)) }
        }
    }
    if (rotating) {
        RotateDialog(
            onConfirm = { days, uses ->
                rotating = false
                copied = false
                store.rotateCode(days, uses)
            },
            onDismiss = { rotating = false },
        )
    }
}

/** 초대 시트 아래 가입 요청 목록(B안) — 가입 요청 화면과 같은 줄 · 같은 문구(full · limit_teams). 기다리는 요청 수가 바뀌면 다시 읽는다. */
@Composable
private fun InviteRequests(requests: GroupRequestsStore, now: SwiftDate) {
    val colors = AingTheme.colors
    val pending = requests.summary?.pendingRequests
    LaunchedEffect(requests, pending) { requests.load() }
    Column(Modifier.fillMaxWidth().testTag(GroupManageTags.INVITE_REQUESTS), verticalArrangement = Arrangement.spacedBy(AingDimens.rowSpacing)) {
        SectionTitle(GroupManageText.requestsTitle)
        requests.notice?.let { InlineNotice(it, if (requests.noticeIsError) NoticeKind.Error else NoticeKind.Info) }
        val items = requests.items
        when {
            items.isNotEmpty() -> InsetGroup {
                items.forEachIndexed { i, row -> GroupRequestRow(requests, row, now, canDecide = true, isLast = i == items.lastIndex) }
            }
            requests.loadState == GroupLoadState.Failed -> AingCard {
                LoadFailureRow(GroupManageText.requestsFailed, MobileLoadText.retry) { requests.load() }
            }
            requests.loadState == GroupLoadState.Loaded -> Text(
                GroupManageText.requestsEmptyTitle,
                style = MaterialTheme.typography.bodyMedium, color = colors.label2,
                modifier = Modifier.testTag(GroupManageTags.INVITE_REQUESTS_EMPTY),
            )
            else -> AingCard { LoadingRow(MobileLoadText.retrying) }
        }
    }
}

/** 코드 바꾸기: 만료(없음 · 1일 · 7일 · 30일) · 횟수(제한 없음 · 10번 · 50번). */
@Composable
private fun RotateDialog(onConfirm: (Int?, Long?) -> Unit, onDismiss: () -> Unit) {
    val colors = AingTheme.colors
    var days by remember { mutableStateOf<Int?>(null) }
    var uses by remember { mutableStateOf<Long?>(null) }
    ModalPresenceMark()
    AlertDialog(
        onDismissRequest = onDismiss,
        modifier = Modifier.testTag(GroupManageTags.ROTATE_DIALOG),
        title = { Text(GroupManageText.rotateTitle) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text(GroupManageText.rotateDetail, style = MaterialTheme.typography.bodyMedium, color = colors.label2)
                Text(GroupManageText.expiryTitle, style = MaterialTheme.typography.labelLarge, color = colors.label)
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    GroupManageText.expiryChoices.forEach { d ->
                        ChoiceChip(GroupManageText.expiryChoiceLabel(d), d == days, GroupManageTags.expiryChoice(d)) { days = d }
                    }
                }
                Text(GroupManageText.usesTitle, style = MaterialTheme.typography.labelLarge, color = colors.label)
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    GroupManageText.usesChoices.forEach { u ->
                        ChoiceChip(GroupManageText.usesChoiceLabel(u), u == uses, GroupManageTags.usesChoice(u)) { uses = u }
                    }
                }
            }
        },
        confirmButton = {
            TextButton(onClick = { onConfirm(days, uses) }, modifier = Modifier.testTag(GroupManageTags.CONFIRM)) { Text(GroupManageText.rotateConfirm) }
        },
        dismissButton = {
            TextButton(onClick = onDismiss, modifier = Modifier.testTag(GroupManageTags.CONFIRM_CANCEL)) { Text(GroupManageText.cancel) }
        },
    )
}

@Composable
private fun ChoiceChip(label: String, selected: Boolean, tag: String, onClick: () -> Unit) {
    val colors = AingTheme.colors
    Text(
        label,
        style = MaterialTheme.typography.labelLarge,
        color = if (selected) colors.onAccentFill else colors.label,
        modifier = Modifier
            .background(if (selected) colors.accentFill else colors.fill, CircleShape)
            .clickable(role = Role.RadioButton, onClick = onClick)
            .heightIn(min = 36.dp)
            .padding(horizontal = 14.dp, vertical = 8.dp)
            .semantics { this.selected = selected }
            .testTag(tag),
    )
}
