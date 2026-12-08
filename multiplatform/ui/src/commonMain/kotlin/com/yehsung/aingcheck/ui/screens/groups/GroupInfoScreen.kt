// 계약: server-contract.md §3-2 team_mine 한 줄(role · visibility · join_policy · admin_managed · member_count/member_cap · weekly_goal_hours · prefs ·
// invite · pending_requests · chat_unread · invite_by_members §13-7) · 역할표 · §13-6 B · WBS WP-08 '그룹 상세(=정보)' · 화면 자리 layout-B.md
// (그룹 화면 — 맨 위 '이 그룹에 내 근무가 보여요 [끄기]' · 그룹 정보 · 대화방 · 초대 요청 · 톱니는 모든 그룹원에게)
package com.yehsung.aingcheck.ui.screens.groups

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.groups.GroupManageText
import com.yehsung.aingcheck.core.stores.groups.GroupMembersStore
import com.yehsung.aingcheck.core.stores.groups.GroupPhotoText
import com.yehsung.aingcheck.core.stores.groups.GroupPrefField
import com.yehsung.aingcheck.core.stores.groups.GroupSettingsStore
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.screens.settingscommon.AingCard
import com.yehsung.aingcheck.ui.screens.settingscommon.AingChipLabel
import com.yehsung.aingcheck.ui.screens.settingscommon.InlineNotice
import com.yehsung.aingcheck.ui.screens.settingscommon.InsetGroup
import com.yehsung.aingcheck.ui.screens.settingscommon.NoticeKind
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import com.yehsung.aingcheck.ui.screens.profile.PersonProfileDeps

/**
 * 상세 화면이 여는 곳. [chatEntry] 는 [대화방 n] 단추 자리(WP-12) — 조립이 `TeamChatEntryButton(app.phone.teamChat, teamId) { open(Dest.TeamChat(teamId)) }`
 * 한 줄을 넣는다(안 읽은 수 · 알림 끈 방 회색은 대화방 스토어가 센다 · 대화방 문이 닫혔거나 내 방이 아니면 단추가 스스로 서지 않는다). null 이면 없음.
 */
class GroupInfoActions(
    val onBack: () -> Unit,
    val openSettings: () -> Unit,
    val openInvite: () -> Unit,
    val openRequests: () -> Unit,
    val openMembers: () -> Unit,
    val chatEntry: (@Composable () -> Unit)? = null,
    /** 〔판 13 · 그룹 사진〕 사진 고르기 길(안드로이드 조립만 넘긴다 — 시험 · 미리보기는 null = 큰 표지를 누를 수 없다). */
    val pickGroupPhoto: (() -> Unit)? = null,
)

/**
 * 〔판 10 · WP-08〕 그룹 상세(정보): 내 근무 보임 한 줄 · 이름 · 역할 배지 · 인원 · 주간 목표 · 공개 · 승인제 · 그룹원 초대 허용 ·
 * [대화방 n](WP-12 입구 단추) · [초대하기](초대를 꺼낼 수 있는 사람 · 정지 아님) · [가입 요청 N](그룹장 · 부그룹장) · [그룹원] · [그룹 설정](누구나).
 * 운영자 관리 그룹(소마)은 읽기만 — 초대 · 요청 줄 없이 안내 한 줄.
 */
@Composable
fun GroupInfoScreen(
    store: GroupSettingsStore,
    actions: GroupInfoActions,
    modifier: Modifier = Modifier,
    scrollable: Boolean = true,
    /**
     * 〔새 디자인 2단계 · 그룹 화면〕 이번 주 순위 · 그룹 평균 · 무대의 재료 — 그룹원 화면과 같은 `team_status_board` 스토어([GroupHomeRules]).
     * null 이면(시험 · 미리보기) 순위 · 평균 · 무대 없이 그린다(서버를 부르지 않는다).
     */
    board: GroupMembersStore? = null,
    /** 순위 줄을 누르면 그 사람 프로필(그룹원 화면과 같은 길). null 이면 누를 수 없는 줄. */
    profile: PersonProfileDeps? = null,
) {
    val colors = AingTheme.colors
    val gate = rememberServerGate(store.groups)
    val summary = store.summary
    val permissions = store.permissions(gate)
    // 그룹원 화면과 같은 때 받는다(인원 · 역할이 바뀌면 다시) — 화면에 돌아올 때마다 새로.
    if (board != null) LaunchedEffect(board, summary?.memberCount, summary?.role) { board.load() }
    Column(modifier.fillMaxSize().background(colors.background).testTag(GroupManageTags.INFO)) {
        GroupTopBar(GroupManageText.displayName(store.name), actions.onBack) {
            IconButton(
                onClick = actions.openSettings,
                modifier = Modifier.testTag(GroupManageTags.GEAR).semantics { contentDescription = GroupManageText.settingsTitle },
            ) { AingIcon(AppIcon.Settings, null, size = 24.dp, tint = colors.label) }
        }
        if (summary == null) return@Column
        val scroll = if (scrollable) Modifier.verticalScroll(rememberScrollState()) else Modifier
        Column(Modifier.fillMaxWidth().then(scroll).then(GroupBodyPadding), verticalArrangement = Arrangement.spacedBy(AingDimens.rowSpacing)) {
            ShowWorkLine(store)
            AingCard {
                // 〔판 13 · 그룹 사진 #3〕 72dp 큰 표지 + 이름 · 역할 줄. 표지 말은 늘 숨긴다(옆 이름 글자 — CONTRACT §8-5-4). 바꿀 수 있을 때만 눌러
                // 사진을 고른다 — 그때 단추 말은 이름이 아니라 할 일 '그룹 사진 바꾸기'(이름이 두 번 읽히지 않게).
                val pick = actions.pickGroupPhoto
                val canPick = pick != null && store.photoCardShown(gate) && store.photoButtonsEnabled(gate)
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(AingDimens.space3)) {
                    val tap = if (canPick && pick != null) {
                        Modifier
                            .clickable(role = Role.Button, onClickLabel = GroupPhotoText.changeAction) { store.clearPhotoNotice(); pick() }
                            .semantics { contentDescription = GroupPhotoText.changeAction }
                    } else Modifier
                    GroupPhotoIcon(store.displayPhotoPath, GroupManageText.displayName(store.name), 72.dp, Modifier.testTag(GroupPhotoTags.INFO_ICON).then(tap))
                    Row(
                        Modifier.weight(1f),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(AingDimens.space2),
                    ) {
                        Text(
                            GroupManageText.displayName(store.name),
                            style = MaterialTheme.typography.titleLarge.copy(fontWeight = FontWeight.Bold),
                            color = colors.label,
                            modifier = Modifier.weight(1f, fill = false),
                            maxLines = 2,
                        )
                        GroupRoleBadge(summary.role, Modifier.testTag(GroupManageTags.ROLE_BADGE), showMember = true)
                        if (summary.adminManaged == true) {
                            AingChipLabel(GroupManageText.adminManagedBadge, colors.label2, modifier = Modifier.testTag(GroupManageTags.ADMIN_BADGE))
                        }
                    }
                }
                GroupInfoLine(GroupManageText.infoMembers, GroupManageText.membersLine(summary.memberCount, summary.memberCap))
                GroupInfoLine(GroupManageText.infoGoal, GroupManageText.goalLine(store.weeklyGoalHours))
                GroupInfoLine(GroupManageText.infoVisibility, if (store.isPublic) GroupManageText.publicGroup else GroupManageText.privateGroup)
                GroupInfoLine(GroupManageText.infoJoinPolicy, if (store.requiresApproval) GroupManageText.approvalOn else GroupManageText.approvalOff)
                GroupInfoLine(
                    GroupManageText.infoInviteByMembers,
                    if (store.inviteByMembers) GroupManageText.inviteByMembersOn else GroupManageText.inviteByMembersOff,
                )
            }
            // 〔판 13 · 그룹 사진〕 큰 표지로 올리는 중 · 결과 한 줄은 정보 카드 바로 아래(화면 맨 아래 한 줄은 안 보일 수 있다).
            store.photoWork?.let {
                Text(GroupPhotoText.progress(it), style = MaterialTheme.typography.bodySmall, color = colors.label2, modifier = Modifier.testTag(GroupPhotoTags.PROGRESS))
            }
            store.photoNotice?.let {
                InlineNotice(it, if (store.photoNoticeIsError) NoticeKind.Error else NoticeKind.Info, Modifier.testTag(GroupPhotoTags.NOTICE))
            }
            if (summary.nameHidden == true) {
                InlineNotice(GroupManageText.nameHiddenNote, NoticeKind.Info, Modifier.testTag(GroupManageTags.NAME_HIDDEN_NOTE))
            }
            if (summary.adminManaged == true) {
                InlineNotice(GroupManageText.adminManagedNote, NoticeKind.Info, Modifier.testTag(GroupManageTags.ADMIN_NOTE))
            }
            // [대화방 n](WP-12 TeamChatEntryButton — 조립의 한 줄). 문이 닫혔으면 아무것도 그리지 않아 줄 간격도 남지 않는다. 정지돼도 읽기는 연다(보내기는 방이 끈다).
            actions.chatEntry?.invoke()
            val rows = buildList<@Composable (Boolean) -> Unit> {
                if (permissions.canShareInvite && gate.groupEntriesOpen) {
                    add { last -> GroupNavRow(GroupManageText.rowInvite, null, GroupManageTags.ROW_INVITE, last, AppIcon.PersonAdd, actions.openInvite) }
                }
                if (permissions.canManageRequests) {
                    add { last ->
                        GroupNavRow(GroupManageText.rowRequests, GroupManageText.countDetail(summary.pendingRequests), GroupManageTags.ROW_REQUESTS, last, AppIcon.Inbox, actions.openRequests)
                    }
                }
                add { last ->
                    GroupNavRow(GroupManageText.rowMembers, GroupManageText.membersLine(summary.memberCount, null), GroupManageTags.ROW_MEMBERS, last, AppIcon.Groups, actions.openMembers)
                }
                add { last -> GroupNavRow(GroupManageText.rowSettings, null, GroupManageTags.ROW_SETTINGS, last, AppIcon.Settings, actions.openSettings) }
            }
            InsetGroup { rows.forEachIndexed { i, row -> row(i == rows.lastIndex) } }
            store.notice?.let { InlineNotice(it, if (store.noticeIsError) NoticeKind.Error else NoticeKind.Info, Modifier.testTag(GroupManageTags.NOTICE)) }
        }
    }
}

/** 맨 위 한 줄: '이 그룹에 내 근무가 보여요 [끄기]' / '…안 보여요 [켜기]'(B안 · A-27). 누르면 내 설정 show_work 를 바꾼다(낙관). */
@Composable
private fun ShowWorkLine(store: GroupSettingsStore) {
    val colors = AingTheme.colors
    val on = store.showWork
    val saving = store.isSaving(GroupPrefField.ShowWork)
    Row(
        Modifier
            .fillMaxWidth()
            .background(if (on) colors.workingTint else colors.fill, RoundedCornerShape(AingDimens.innerRadius))
            .padding(start = 14.dp, end = 4.dp)
            .heightIn(min = AingDimens.minimumTarget)
            .testTag(GroupManageTags.SHOW_WORK_LINE),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        AingIcon(if (on) AppIcon.Visibility else AppIcon.VisibilityOff, null, size = 18.dp, tint = if (on) colors.working else colors.label2)
        Text(
            if (on) GroupManageText.showWorkOnLine else GroupManageText.showWorkOffLine,
            style = MaterialTheme.typography.bodyMedium,
            color = colors.label,
            modifier = Modifier.weight(1f).padding(start = 8.dp),
        )
        Box(
            Modifier
                .heightIn(min = AingDimens.minimumTarget)
                .clickable(enabled = !saving, role = Role.Button) { store.setShowWork(!on) }
                .padding(horizontal = 12.dp)
                .testTag(GroupManageTags.SHOW_WORK_LINE_BUTTON),
            contentAlignment = Alignment.Center,
        ) {
            Text(
                if (on) GroupManageText.turnOff else GroupManageText.turnOn,
                style = MaterialTheme.typography.bodyMedium.copy(fontWeight = FontWeight.Bold),
                color = if (saving) colors.label3Text else colors.accent,
            )
        }
    }
}
