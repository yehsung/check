// 계약: server-contract.md §3-2 · §13-6 B · WBS WP-08 · 화면 자리 layout-B.md(B안 — 그룹 화면 · 톱니 · 초대 시트)
// 〔판 10 · WP-08〕 그룹 상세 · 설정 · 초대 · 가입 요청 · 그룹원 화면이 같이 쓰는 작은 부품(머리 · 배지 · 줄 · 스위치 줄 · 닫기 효과 · 스토어 수명).
// 판정은 품지 않는다 — 보일지 말지는 스토어의 역할표(GroupPermissions)와 서버 문이 정한다.
package com.yehsung.aingcheck.ui.screens.groups

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.session.app.ServerGateState
import com.yehsung.aingcheck.core.stores.groups.GroupManageText
import com.yehsung.aingcheck.core.stores.groups.GroupMemberAction
import com.yehsung.aingcheck.core.stores.groups.GroupScopedStore
import com.yehsung.aingcheck.core.stores.groups.GroupsStore
import com.yehsung.aingcheck.core.wire.models.GroupRole
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.screens.session.kit.sf
import com.yehsung.aingcheck.ui.screens.settingscommon.AingChipLabel
import com.yehsung.aingcheck.ui.screens.settingscommon.GroupRow
import com.yehsung.aingcheck.ui.screens.settingscommon.RowDivider
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme

/** 그룹 관리 화면들의 시험 꼬리표. */
object GroupManageTags {
    const val INFO = "group-info"
    const val SETTINGS = "group-settings"
    const val REQUESTS = "group-requests"
    const val MEMBERS = "group-members"
    const val INVITE = "group-invite"

    const val BACK = "group-back"
    const val GEAR = "group-gear"
    const val ROLE_BADGE = "group-role-badge"
    const val ADMIN_BADGE = "group-admin-badge"
    const val ADMIN_NOTE = "group-admin-note"
    const val NAME_HIDDEN_NOTE = "group-name-hidden-note"
    const val SUSPENDED_NOTE = "group-suspended-note"
    const val SHOW_WORK_LINE = "group-show-work-line"
    const val SHOW_WORK_LINE_BUTTON = "group-show-work-line-button"
    const val NOTICE = "group-notice"

    // 상세 줄(대화방은 WP-12 입구 단추 — TeamChatTags.entry(teamId))
    const val ROW_INVITE = "group-row-invite"
    const val ROW_REQUESTS = "group-row-requests"
    const val ROW_MEMBERS = "group-row-members"
    const val ROW_SETTINGS = "group-row-settings"
    /** 〔새 디자인 2단계 · 그룹 화면〕 [알림 켬/꺼짐] 단추 · 무대 · 그룹 평균 · 순위 줄. */
    const val NOTIFY_BUTTON = "group-notify-button"
    const val STAGE = "group-stage"
    const val AVERAGE = "group-average"
    const val RANKING = "group-ranking"
    fun rankRow(userID: String): String = "group-rank-row:$userID"

    // 나에게만 적용
    const val MY_PREFS = "group-my-prefs"
    const val PREF_SHOW_WORK = "group-pref-show-work"
    const val PREF_NOTIFY = "group-pref-notify"
    const val PREF_CHAT = "group-pref-chat"
    const val LEAVE = "group-leave"

    // 그룹 관리
    const val MANAGE = "group-manage"
    const val NAME_FIELD = "group-name-field"
    const val NAME_SAVE = "group-name-save"
    const val TOGGLE_PUBLIC = "group-toggle-public"
    const val TOGGLE_APPROVAL = "group-toggle-approval"
    const val TOGGLE_INVITE_BY_MEMBERS = "group-toggle-invite-by-members"
    const val GOAL = "group-goal"
    const val GOAL_SAVE = "group-goal-save"
    const val ROW_CODE = "group-row-code"
    const val ROW_MANAGE_MEMBERS = "group-row-manage-members"
    /** 〔WP-14〕 설정 '확성기 내리기'. */
    const val ROW_MEGAPHONES = "group-row-megaphones"

    /** 〔판 13 · 그룹 사진 CONTRACT §8-5-2〕 그룹 설정 맨 아래 [이 그룹 신고](그룹원 누구나). */
    const val ROW_REPORT = "group-row-report"
    const val DISBAND = "group-disband"

    // 대화상자
    const val CONFIRM = "group-confirm"
    const val CONFIRM_CANCEL = "group-confirm-cancel"
    const val TRANSFER_PICKER = "group-transfer-picker"
    fun successor(userID: String) = "group-successor:$userID"

    // 초대
    const val INVITE_CODE = "group-invite-code"
    const val INVITE_MEMBERS = "group-invite-members"
    const val INVITE_APPROVAL = "group-invite-approval"
    const val INVITE_REQUESTS = "group-invite-requests"
    const val INVITE_REQUESTS_EMPTY = "group-invite-requests-empty"
    const val COPY = "group-invite-copy"
    const val SHARE = "group-invite-share"
    const val ROTATE = "group-invite-rotate"
    /** 〔B11b〕 설정 줄 → 작은 시트(이름 · 목표 · 공개). 목표 시트 태그는 옛 목표 카드 [GOAL] 그대로. */
    const val ROW_NAME = "group-settings-row-name"
    const val ROW_GOAL = "group-settings-row-goal"
    const val ROW_VISIBILITY = "group-settings-row-visibility"
    const val NAME_SHEET = "group-settings-name-sheet"
    const val ROTATE_DIALOG = "group-rotate-dialog"
    fun expiryChoice(days: Int?) = "group-rotate-expiry:${days ?: "none"}"
    fun usesChoice(uses: Long?) = "group-rotate-uses:${uses ?: "none"}"

    // 요청
    fun requestRow(id: String) = "group-request:$id"
    fun accept(id: String) = "group-request-accept:$id"
    fun reject(id: String) = "group-request-reject:$id"
    fun requestNotice(id: String) = "group-request-notice:$id"

    // 그룹원
    fun memberRow(id: String) = "group-member:$id"
    fun memberBadge(id: String) = "group-member-badge:$id"
    fun memberMenu(id: String) = "group-member-menu:$id"
    /** 〔WP-22〕 정지된 다른 그룹원 줄의 '이용 정지' 꼬리표. */
    fun memberSuspended(id: String) = "group-member-suspended:$id"
    fun memberAction(action: GroupMemberAction) = "group-member-action:${action.name}"
}

/** 서버 문 상태(StateFlow)를 화면 값으로 모은다 — 켜는 날 · 되돌리는 날 신호에 화면이 따라 닫힌다. */
@Composable
fun rememberServerGate(groups: GroupsStore): ServerGateState {
    val state by groups.context.serverGate.stateFlow.collectAsState()
    return state
}

/**
 * 화면 스토어 수명: 화면이 서면 만들고, 떠나면 읽기를 멈춘다([GroupScopedStore.close] — 쓰기는 끝까지 간다).
 */
@Composable
fun <S : GroupScopedStore> rememberGroupStore(groups: GroupsStore, teamID: String, make: (GroupsStore, String) -> S): S {
    val store = remember(groups, teamID) { make(groups, teamID) }
    DisposableEffect(store) { onDispose { store.close() } }
    return store
}

/**
 * 내보내짐 · 해산 · 나감(실시간 `team` → team_mine 에서 사라짐) 또는 문이 닫힘(되돌리는 날) → 한 줄을 남기고 [onClose].
 * 열린 그룹 화면마다 하나씩 건다 — 위 화면부터 차례로 닫힌다(조립이 [onClose] 에서 '맨 위가 될 때까지 기다렸다가 뒤로'를 지킨다).
 */
@Composable
fun GroupGoneEffect(store: GroupScopedStore, onClose: suspend () -> Unit) {
    val gate = rememberServerGate(store.groups)
    val gone = store.goneWhen(gate.groupsOpen)
    LaunchedEffect(gone) {
        if (gone) {
            store.noteGone()
            onClose()
        }
    }
}

/** 머리: 왼쪽 ‹ 뒤로 · 가운데 제목 · 오른쪽 선택 단추. */
@Composable
fun GroupTopBar(title: String, onBack: () -> Unit, trailing: (@Composable () -> Unit)? = null) {
    val colors = AingTheme.colors
    // 〔새 디자인 2단계 · C12〕 하위 머리줄: 왼쪽 유리 원 뒤로 44 · 가운데 17/600.
    Box(Modifier.fillMaxWidth().heightIn(min = 52.dp).padding(top = 4.dp).padding(horizontal = 8.dp)) {
        com.yehsung.aingcheck.ui.components.kit.GlassIconButton(
            AppIcon.ChevronLeft, GroupManageText.back, onBack,
            modifier = Modifier.align(Alignment.CenterStart).testTag(GroupManageTags.BACK),
        )
        Text(
            title,
            style = com.yehsung.aingcheck.ui.theme.AingType.type17,
            color = colors.label,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.align(Alignment.Center).padding(horizontal = 52.dp).semantics { heading() },
        )
        if (trailing != null) Box(Modifier.align(Alignment.CenterEnd)) { trailing() }
    }
}

/** 역할 배지(그룹장 · 부그룹장 — 그룹원은 [showMember] 일 때만). */
@Composable
fun GroupRoleBadge(role: String?, modifier: Modifier = Modifier, showMember: Boolean = false) {
    val colors = AingTheme.colors
    val resolved = GroupRole.resolve(role)
    if (resolved == GroupRole.member && !showMember) return
    val tint = when (resolved) {
        GroupRole.owner -> colors.accent
        GroupRole.deputy -> colors.working
        else -> colors.label2
    }
    AingChipLabel(GroupManageText.roleLabel(role), tint, modifier = modifier)
}

/**
 * 〔판 10 · WP-22〕 정지된 다른 그룹원 줄의 작은 꼬리표 '이용 정지'(board `suspended` — 계약 §13-7 11-26 · 아이폰 `GroupsText.suspendedMember`).
 * 그룹원 화면 · 지금 탭 전체 명단이 같은 한 벌을 쓴다. 근무 칸은 부르는 화면이 그리지 않는다.
 */
@Composable
fun GroupSuspendedTag(modifier: Modifier = Modifier) {
    AingChipLabel(GroupManageText.suspendedMember, AingTheme.colors.label2, modifier = modifier)
}

/** 목록 행(제목 · 오른쪽 보조 글자 · ›). */
@Composable
fun GroupNavRow(title: String, detail: String?, tag: String, isLast: Boolean = false, icon: AppIcon? = null, onClick: () -> Unit) {
    val colors = AingTheme.colors
    GroupRow(Modifier.testTag(tag), divider = if (isLast) RowDivider.None else RowDivider.Card, onClick = onClick) {
        if (icon != null) AingIcon(icon, contentDescription = null, size = 20.dp, tint = colors.accent)
        // 제목은 줄지 않는다 — 긴 보조 글자가 말줄임으로 물러난다(좁은 폭에서 제목이 세 줄로 깨지지 않게).
        Text(title, style = MaterialTheme.typography.bodyLarge, color = colors.label, maxLines = 1, softWrap = false)
        Box(Modifier.weight(1f), contentAlignment = Alignment.CenterEnd) {
            if (detail != null) {
                Text(detail, style = MaterialTheme.typography.bodyMedium, color = colors.label2, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
        AingIcon(AppIcon.ChevronRight, contentDescription = null, size = 16.dp, tint = colors.label3)
    }
}

/**
 * 〔판 14 출시 전 R24 · SCREENS §6 그룹 설정 '맨 아래 위험 줄 둘(나가기 · 해산 = danger 글 type16 500 가운데)'〕 위험 줄 — 누르면 확인 시트(흐름 그대로).
 * [busy] 면 글 앞에 도는 원 · 못 누름(글은 그대로 남아 화면 읽기가 읽는다).
 */
@Composable
fun GroupDangerRow(title: String, tag: String, isLast: Boolean, busy: Boolean = false, onClick: () -> Unit) {
    val colors = AingTheme.colors
    GroupRow(Modifier.testTag(tag), divider = if (isLast) RowDivider.None else RowDivider.Card, onClick = if (busy) null else onClick) {
        Row(Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally), verticalAlignment = Alignment.CenterVertically) {
            if (busy) androidx.compose.material3.CircularProgressIndicator(Modifier.size(16.dp), color = colors.danger, strokeWidth = 2.dp)
            Text(title, style = com.yehsung.aingcheck.ui.theme.AingType.type16, color = colors.danger, maxLines = 1)
        }
    }
}

/** 정보 한 줄(왼쪽 이름 · 오른쪽 값). */
@Composable
fun GroupInfoLine(label: String, value: String) {
    val colors = AingTheme.colors
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Text(label, style = MaterialTheme.typography.bodyMedium, color = colors.label2, modifier = Modifier.weight(1f))
        Text(value, style = MaterialTheme.typography.bodyMedium, color = colors.label, maxLines = 1)
    }
}

/** 제목 · 아래 한 줄 · 스위치(스위치에 시험 꼬리표). [busy] 면 저장 중 — 못 누른다. */
@Composable
fun GroupToggleRow(
    title: String,
    detail: String?,
    checked: Boolean,
    tag: String,
    enabled: Boolean = true,
    isLast: Boolean = false,
    onCheckedChange: (Boolean) -> Unit,
) {
    val colors = AingTheme.colors
    GroupRow(divider = if (isLast) RowDivider.None else RowDivider.Card, minHeight = AingDimens.rowHeightTwoLine) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(title, style = MaterialTheme.typography.bodyLarge, color = colors.label)
            if (detail != null) Text(detail, style = MaterialTheme.typography.bodySmall, color = colors.label2)
        }
        Spacer(Modifier.width(AingDimens.space2))
        // 저장 중에도 onCheckedChange 를 남긴다(enabled=false 가 막는다) — null 이면 켬/끔 의미(TalkBack 상태)가 사라진다.
        Switch(
            checked = checked,
            onCheckedChange = onCheckedChange,
            enabled = enabled,
            modifier = Modifier.testTag(tag).semantics { contentDescription = title },
        )
    }
}

/** 화면 몸통 여백(좌우 16 · 줄 간격 12). */
internal val GroupBodyPadding: Modifier = Modifier.padding(horizontal = AingDimens.sideMargin, vertical = AingDimens.rowSpacing)
