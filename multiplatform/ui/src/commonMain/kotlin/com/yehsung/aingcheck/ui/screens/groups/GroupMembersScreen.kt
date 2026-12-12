// 계약: server-contract.md §3-3 team_status_board.members[](평평 · role — §13-6 I·K: 보이기 끈 사람 · 정지된 사람도 이름은 명단에) ·
// §3-2 team_set_role · team_transfer_owner · team_kick(부그룹장은 일반 그룹원만 ◇) · 역할표 · WBS WP-08 '그룹원' · 화면 자리 layout-B.md(멤버 목록 배지)
// 계약: server-contract.md §13-7 (team_status_board.members[].suspended — 11-26 서버 안정화 더함) · 〔WP-22〕 정지된 다른 그룹원 = 이름 · 캐릭터 · 배지 +
//       '이용 정지' 꼬리표(이 화면은 근무 칸이 원래 없다) · 그 줄 메뉴에 부그룹장 지정 · 넘기기 없음
package com.yehsung.aingcheck.ui.screens.groups

import androidx.compose.foundation.layout.height
import androidx.compose.ui.text.style.TextOverflow
import com.yehsung.aingcheck.ui.theme.AingType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.foundation.layout.Spacer
import com.yehsung.aingcheck.ui.components.kit.AingSheetCancel
import com.yehsung.aingcheck.ui.components.kit.AingSheetTitle
import com.yehsung.aingcheck.ui.components.kit.AingSheet
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.groups.GroupLoadState
import com.yehsung.aingcheck.core.stores.groups.GroupManageText
import com.yehsung.aingcheck.core.stores.groups.GroupMemberAction
import com.yehsung.aingcheck.core.stores.groups.GroupMembersStore
import com.yehsung.aingcheck.core.stores.messages.MobileLoadText
import com.yehsung.aingcheck.core.wire.models.GroupBoardMember
import com.yehsung.aingcheck.ui.components.ModalPresenceMark
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.core.stores.profile.PersonProfileOrigin
import com.yehsung.aingcheck.core.stores.profile.PersonProfileText
import com.yehsung.aingcheck.ui.screens.profile.PersonProfileDeps
import com.yehsung.aingcheck.ui.screens.profile.PersonProfileHost
import com.yehsung.aingcheck.ui.screens.profile.PersonProfileRequest
import com.yehsung.aingcheck.ui.screens.profile.PersonProfileTags
import com.yehsung.aingcheck.ui.screens.profile.canOpen
import com.yehsung.aingcheck.ui.screens.session.kit.PersonAvatar
import com.yehsung.aingcheck.ui.screens.settingscommon.AingCard
import com.yehsung.aingcheck.ui.screens.settingscommon.GroupRow
import com.yehsung.aingcheck.ui.screens.settingscommon.InlineNotice
import com.yehsung.aingcheck.ui.screens.settingscommon.InsetGroup
import com.yehsung.aingcheck.ui.screens.settingscommon.LoadFailureRow
import com.yehsung.aingcheck.ui.screens.settingscommon.LoadingRow
import com.yehsung.aingcheck.ui.screens.settingscommon.NoticeKind
import com.yehsung.aingcheck.ui.screens.settingscommon.RowDivider
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme

/**
 * 〔판 10 · WP-08〕 그룹원 명단(그룹장 → 부그룹장 → 그룹원, 역할 배지 · 나 표시). 줄 메뉴(⋯)는 역할표가 허락한 일만 —
 * 부그룹장 지정/해제 · 그룹장 넘기기(그룹장) · 내보내기(그룹장, 부그룹장은 그룹원만). 모두 확인 대화상자를 지난다.
 * 인원 · 내 역할이 바뀌면(실시간 `team` → team_mine) 다시 읽는다.
 * 〔다음 판 · 프로필 12-05〕 [profile] 이 있고 그룹 문이 열렸으면 줄(내 줄 포함)을 누르면 프로필 시트가 열리고, 관리 메뉴는 끝의 진짜 ⋯ 단추
 * ([GroupManageTags.memberMenu])로 옮긴다. [profile] 이 null 이면(Windows · 시험) 지금처럼 줄을 누르면 관리 메뉴다.
 */
@Composable
fun GroupMembersScreen(
    store: GroupMembersStore,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
    scrollable: Boolean = true,
    profile: PersonProfileDeps? = null,
) {
    val colors = AingTheme.colors
    val summary = store.summary
    // 서버 문(정지)을 모아 줄 메뉴를 다시 그린다 — 정지되면 메뉴가 사라진다.
    val gate = rememberServerGate(store.groups)
    val permissions = store.permissions(gate)
    LaunchedEffect(store, summary?.memberCount, summary?.role) { store.load() }
    var menuFor by rememberSaveable { mutableStateOf<String?>(null) }
    var confirm by remember { mutableStateOf<Pair<String, GroupMemberAction>?>(null) }
    var picked by remember { mutableStateOf<PersonProfileRequest?>(null) }
    var profileNotice by remember { mutableStateOf<String?>(null) }
    val opensProfile = profile != null && gate.groupsOpen
    Column(modifier.fillMaxSize().background(colors.background).testTag(GroupManageTags.MEMBERS)) {
        GroupTopBar(GroupManageText.membersTitle, onBack)
        val scroll = if (scrollable) Modifier.verticalScroll(rememberScrollState()) else Modifier
        Column(Modifier.fillMaxWidth().then(scroll).then(GroupBodyPadding), verticalArrangement = Arrangement.spacedBy(AingDimens.rowSpacing)) {
            store.notice?.let { InlineNotice(it, if (store.noticeIsError) NoticeKind.Error else NoticeKind.Info, Modifier.testTag(GroupManageTags.NOTICE)) }
            profileNotice?.let { InlineNotice(it, NoticeKind.Info, Modifier.testTag(PersonProfileTags.NOTICE)) }
            val members = store.members
            when {
                members.isNotEmpty() -> InsetGroup {
                    members.forEachIndexed { i, m ->
                        val open = if (opensProfile && profile.canOpen(m.userId, gate.groupsOpen)) {
                            {
                                profileNotice = null
                                picked = PersonProfileRequest(
                                    m.userId, memberName(m), PersonProfileOrigin.Members, store.teamID,
                                    avatarURL = if (store.isSuspendedOther(m)) null else m.avatarUrl, character = m.character,
                                )
                            }
                        } else null
                        MemberRow(store, m, store.actionsFor(m, permissions), isLast = i == members.lastIndex, openProfile = open) { menuFor = m.userId }
                    }
                }
                store.loadState == GroupLoadState.Failed -> AingCard { LoadFailureRow(GroupManageText.membersFailed, MobileLoadText.retry) { store.load() } }
                else -> AingCard { LoadingRow(MobileLoadText.retrying) }
            }
        }
    }

    val request = picked
    if (profile != null && request != null) {
        PersonProfileHost(profile, request, members = store, onDone = { line ->
            picked = null
            if (line != null) profileNotice = line
        })
    }

    val menuMember = menuFor?.let { id -> store.members.firstOrNull { it.userId == id } }
    if (menuMember != null) {
        val actions = store.actionsFor(menuMember, permissions)
        val name = memberName(menuMember)
        AingSheet(onDismiss = { menuFor = null }) {
            AingSheetTitle(GroupManageText.memberActionsTitle(name))
            Spacer(Modifier.height(AingDimens.space2))
            actions.forEach { action ->
                Text(
                    actionLabel(action),
                    style = AingType.type16Strong,
                    color = if (action == GroupMemberAction.Kick) colors.danger else colors.accent,
                    textAlign = TextAlign.Center,
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(min = AingDimens.minimumTarget)
                        .clickable(role = Role.Button) {
                            menuFor = null
                            confirm = menuMember.userId to action
                        }
                        .wrapContentHeight(Alignment.CenterVertically)
                        .testTag(GroupManageTags.memberAction(action)),
                )
            }
            Spacer(Modifier.height(AingDimens.space2))
            AingSheetCancel(GroupManageText.cancel, { menuFor = null })
        }
    }

    val pending = confirm?.let { (id, action) -> store.members.firstOrNull { it.userId == id }?.let { it to action } }
    if (pending != null) {
        val (member, action) = pending
        val name = memberName(member)
        val (title, body) = when (action) {
            GroupMemberAction.MakeDeputy -> GroupManageText.makeDeputyConfirmTitle(name) to GroupManageText.makeDeputyConfirmBody
            GroupMemberAction.RemoveDeputy -> GroupManageText.removeDeputyConfirmTitle(name) to GroupManageText.removeDeputyConfirmBody
            GroupMemberAction.TransferOwner -> GroupManageText.transferConfirmTitle(name) to GroupManageText.transferConfirmBody
            GroupMemberAction.Kick -> GroupManageText.kickConfirmTitle(name) to GroupManageText.kickConfirmBody(name)
        }
        ConfirmDialog(
            title = title,
            body = body,
            // 〔B5 · 12-11〕 넘기기 확인 단추는 아이폰처럼 '넘기기'(메뉴 줄은 '그룹장 넘기기' 그대로).
            confirm = if (action == GroupMemberAction.TransferOwner) GroupManageText.transferConfirm else actionLabel(action),
            destructive = action == GroupMemberAction.Kick || action == GroupMemberAction.TransferOwner,
            onConfirm = {
                confirm = null
                store.perform(action, member)
            },
            onDismiss = { confirm = null },
        )
    }
}

private fun memberName(m: GroupBoardMember): String = m.displayName?.takeIf { it.isNotEmpty() } ?: GroupManageText.unknownPerson

private fun actionLabel(action: GroupMemberAction): String = when (action) {
    GroupMemberAction.MakeDeputy -> GroupManageText.makeDeputy
    GroupMemberAction.RemoveDeputy -> GroupManageText.removeDeputy
    GroupMemberAction.TransferOwner -> GroupManageText.transferOwner
    GroupMemberAction.Kick -> GroupManageText.kick
}

/**
 * 그룹원 한 줄. [openProfile] 이 있으면 줄 누르기 = 프로필, 관리 메뉴는 끝의 44dp ⋯ 단추(바쁠 때는 도는 표시 그대로).
 * 없으면 지금처럼 줄 누르기 = 관리 메뉴(⋯ 는 누를 수 없는 표시).
 */
@Composable
private fun MemberRow(
    store: GroupMembersStore,
    m: GroupBoardMember,
    actions: List<GroupMemberAction>,
    isLast: Boolean,
    openProfile: (() -> Unit)? = null,
    openMenu: () -> Unit,
) {
    val colors = AingTheme.colors
    val name = memberName(m)
    val busy = m.userId in store.busyUserIDs
    GroupRow(
        Modifier.testTag(GroupManageTags.memberRow(m.userId)),
        divider = if (isLast) RowDivider.None else RowDivider.Inset(68.dp),
        minHeight = AingDimens.rowHeightTwoLine,
        onClick = openProfile ?: if (actions.isNotEmpty() && !busy) openMenu else null,
        // 프로필을 여는 줄은 나머지 입구처럼 '프로필 보기'(검토 D).
        onClickLabel = if (openProfile != null) PersonProfileText.openHint else null,
    ) {
        // 〔WP-22〕 정지된 다른 그룹원은 사진 없이 캐릭터만(서버도 null 로 보낸다 — 남은 값이 와도 그리지 않는다).
        PersonAvatar(name, m.userId, if (store.isSuspendedOther(m)) null else m.avatarUrl, 40.dp, characterHint = m.character)
        Row(Modifier.weight(1f), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(name, style = MaterialTheme.typography.bodyLarge, color = colors.label, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f, fill = false))
            if (store.isMe(m)) Text("(${GroupManageText.me})", style = MaterialTheme.typography.bodySmall, color = colors.label2)
            GroupRoleBadge(m.role, Modifier.testTag(GroupManageTags.memberBadge(m.userId)))
            if (store.isSuspendedOther(m)) GroupSuspendedTag(Modifier.testTag(GroupManageTags.memberSuspended(m.userId)))
        }
        when {
            busy -> CircularProgressIndicator(Modifier.size(18.dp), strokeWidth = 2.dp)
            actions.isNotEmpty() && openProfile != null -> Box(
                Modifier.size(AingDimens.minimumTarget)
                    .clickable(role = Role.Button, onClick = openMenu)
                    .semantics { contentDescription = GroupManageText.memberActionsTitle(name) }
                    .testTag(GroupManageTags.memberMenu(m.userId)),
                contentAlignment = Alignment.Center,
            ) { AingIcon(AppIcon.MoreHoriz, contentDescription = null, size = 20.dp, tint = colors.label2) }
            actions.isNotEmpty() -> AingIcon(
                AppIcon.MoreHoriz, contentDescription = null, size = 20.dp, tint = colors.label2,
                modifier = Modifier.testTag(GroupManageTags.memberMenu(m.userId)).semantics { contentDescription = GroupManageText.memberActionsTitle(name) },
            )
        }
    }
}
