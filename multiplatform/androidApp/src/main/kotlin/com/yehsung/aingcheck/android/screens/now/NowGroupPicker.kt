// 화면 자리: layout-B.md(B안 — 대표 #d_JTKIs4okxaxt "탭 그대로, 지금 탭에서 그룹 고르기(보완 포함)") ① 지금 탭 · 계약 server-contract.md §3-2 team_mine · §3-3 team_status_board (g1)
//
// 〔판 10 · WP-06〕 지금 탭 머리의 그룹 몫 — 칩 줄(그룹 고르기) · 고른 그룹 카드 · 개인 안내 카드. 그룹 화면 문(`mode == group ∧ features.groups_ui`)이 닫혀
// 있으면 이 파일의 무엇도 그리지 않는다(켜는 날 전 = 판 9 모습 그대로). 칩 고르기는 순위 탭과 함께 움직인다(값의 주인은 세션 — NowStore.selectGroup).
// 그룹 화면 몸통(목록 · 상세 · 설정 · 초대 · 대화방)은 다른 WP 의 목적지다 — 여기서는 등록된 목적지로 여는 입구만 둔다([NowGroupNav]).
package com.yehsung.aingcheck.android.screens.now

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.groups.GroupListText
import com.yehsung.aingcheck.core.stores.groups.GroupPermissions
import com.yehsung.aingcheck.core.stores.groups.GroupsStore
import com.yehsung.aingcheck.core.stores.now.NowStore
import com.yehsung.aingcheck.core.stores.now.NowText
import com.yehsung.aingcheck.core.stores.teamchat.TeamChatStore
import com.yehsung.aingcheck.core.wire.models.GroupRole
import com.yehsung.aingcheck.core.wire.models.GroupSummary
import com.yehsung.aingcheck.core.wire.models.GroupVisibility
import com.yehsung.aingcheck.core.wire.models.WorkStatus
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.screens.groups.TeamChatEntryButton
import com.yehsung.aingcheck.ui.screens.session.kit.AingButton
import com.yehsung.aingcheck.ui.screens.session.kit.AingButtonKind
import com.yehsung.aingcheck.ui.screens.session.kit.AingButtonSize
import com.yehsung.aingcheck.ui.screens.session.kit.InlineNotice
import com.yehsung.aingcheck.ui.screens.session.kit.LoadingRow
import com.yehsung.aingcheck.ui.screens.session.kit.NoticeKind
import com.yehsung.aingcheck.ui.screens.session.kit.sf
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme

/**
 * 지금 탭이 그룹 화면을 여는 문(조립 — NowEntries 가 등록된 목적지로 잇는다). 기본값은 아무것도 안 한다(시험 · 문이 닫힌 조립).
 * [openChat] = 그 그룹 대화방(메시지 탭 그래프의 TeamChat) · [openInvite] = 초대 시트(WP-08 `groupInviteDestination(teamId)` — 코드 [복사] · 만료 ·
 * 횟수 · [코드 바꾸기] · 승인 받고 들이기 · 가입 요청 · [초대 링크 보내기](시스템 공유 시트 — 서버 `invite.link` 그대로, ◇38)를 역할별로) ·
 * [openRankings] = 순위 탭(칩 고르기는 함께 움직인다).
 */
class NowGroupNav(
    val openGroups: () -> Unit = {},
    val openGroup: (teamId: String) -> Unit = {},
    val openCreate: () -> Unit = {},
    val openFind: () -> Unit = {},
    val openJoin: () -> Unit = {},
    val openChat: (teamId: String) -> Unit = {},
    val openInvite: (teamId: String) -> Unit = {},
    val openRankings: () -> Unit = {},
    val openSettings: (teamId: String) -> Unit = {},
) {
    companion object {
        val None = NowGroupNav()
    }
}

/** 그룹 몫 시험 표식. */
object NowGroupTags {
    const val CHIPS = "now-group-chips"
    const val PERSONAL_CHIP = "now-group-chip-personal"
    const val ADD_CHIP = "now-group-chip-add"
    fun chip(teamId: String): String = "now-group-chip-$teamId"
    const val GROUP_CARD = "now-group-card"
    const val GROUP_INVITE = "now-group-invite"
    const val GROUP_RANKING = "now-group-ranking"
    const val GROUP_SETTINGS = "now-group-settings"
    const val PERSONAL_CARD = "now-personal-card"
    const val PERSONAL_CREATE = "now-personal-create"
    const val PERSONAL_FIND = "now-personal-find"
    const val PERSONAL_CODE = "now-personal-code"
    /** 〔판 10〕 정지 — 개인 카드의 만들기 · 찾기 · 코드 대신 서는 한 줄. */
    const val PERSONAL_SUSPENDED = "now-personal-suspended"
    /** 〔판 10〕 그룹 한 줄 알림(GroupsStore.notice — 나가게 됐어요 · 나왔어요 · 해산했어요) · 닫기. */
    const val NOTICE = "now-group-notice"
    const val NOTICE_DISMISS = "now-group-notice-dismiss"
}

/** 칩 · 카드 판정(순수 — 시험이 잰다). */
object NowGroupRules {
    /**
     * 그룹 칩을 세울까 — 그룹이 하나라도 있으면(B안 칩 줄 '[개인]? [그룹A n] [그룹B n] [+ 그룹]' — '그룹이 있으면 개인 칩 뺌'). WBS §6 A-05 의
     * '2개 이상' 가정은 B안(11-26 덧붙임 — §6 가정보다 앞섬)이 대신한다: 그룹 하나도 칩(이름 · 안 읽은 수)으로 선다.
     */
    fun showsGroupChips(groups: List<GroupSummary>): Boolean = groups.isNotEmpty()

    /** '개인' 칩 — 그룹이 없을 때만(그룹이 있으면 뺀다 — B안 보완). */
    fun showsPersonalChip(groups: List<GroupSummary>): Boolean = groups.isEmpty()

    /** 칩 · 카드의 안 읽은 수(대화방 문이 열렸을 때만 — 닫혀 있으면 0). */
    fun unread(group: GroupSummary, chatOpen: Boolean): Long = if (chatOpen) maxOf(0L, group.chatUnread ?: 0L) else 0L

    /** 역할 배지 글자(운영자 관리 그룹이 먼저 — 그 그룹에는 그룹장 표시가 없다). 그룹원은 배지 없음. */
    fun badge(group: GroupSummary): String? = when {
        group.adminManaged == true -> NowText.adminManaged
        GroupRole.resolve(group.role) == GroupRole.owner -> NowText.roleOwner
        GroupRole.resolve(group.role) == GroupRole.deputy -> NowText.roleDeputy
        else -> null
    }

    /**
     * [초대](→ 초대 시트)를 세울까 — 초대 시트 · 그룹 상세 [초대하기]와 같은 판정(WP-08 역할표 `GroupPermissions.canShareInvite` ∧ 그룹 입구 문):
     * 서버가 이 사람에게 `invite` 를 실어 줬고(그룹장 · 부그룹장, `invite_by_members` 면 그룹원 — 판정은 서버 한 곳) · 운영자 관리 그룹이 아니고(B안) ·
     * 정지가 아닐 때([entriesOpen] = `ServerGate.groupEntriesOpen` — WP-04). 링크 · 코드는 시트가 서버 값 그대로 보인다(◇38).
     */
    fun showsInvite(group: GroupSummary, entriesOpen: Boolean, suspended: Boolean): Boolean =
        entriesOpen && GroupPermissions.of(group, suspended).canShareInvite

    /** [+ 그룹] 칩 — 그룹 입구(내 그룹 · 더하기)는 정지면 숨긴다(WP-04 `groupEntriesOpen` — 칩으로 그룹 고르기 · 현황 읽기는 그대로). */
    fun showsAddChip(entriesOpen: Boolean): Boolean = entriesOpen

    /**
     * 칩의 안 읽은 수 — 대화방 스토어가 있으면 그 방 줄의 수(`team_chat_unread` 가 더 새면 그것, 아니면 `team_mine.chat_unread` · 열린 방 0 —
     * 카드 [대화방 n](TeamChatEntryButton)과 같은 수), 방 줄이 없으면(스토어 없음 · 서버가 대화방을 못 줌) [unread]. 대화방 문이 닫혀 있으면 0.
     * 방 줄(`rooms`)로 읽는다 — 그 길이 `team_chat_unread` 값을 늘 읽어 화면이 새 수에 다시 그려진다.
     */
    fun unread(group: GroupSummary, chatOpen: Boolean, teamChat: TeamChatStore?): Long {
        if (!chatOpen) return 0L
        return teamChat?.rooms?.firstOrNull { it.teamID == group.teamId }?.unread ?: unread(group, chatOpen)
    }

    fun visibilityText(group: GroupSummary): String? = when (group.visibility) {
        GroupVisibility.public -> NowText.visibilityPublic
        GroupVisibility.private -> NowText.visibilityPrivate
        else -> null
    }
}

/**
 * 제목 아래 칩 줄: [개인]? [그룹A n] [그룹B n] [+ 그룹]. 가로로 넘치면 밀어서 본다. [groups] · [selectedID] · [chatOpen] · [entriesOpen] 은 화면이 구독한
 * 값을 받는다(세션 프로필 · 서버 문은 Flow 라 이 함수가 스토어에서 직접 읽으면 고르기가 바뀌어도 다시 그려지지 않는다). 〔판 10〕 정지면
 * [+ 그룹] 칩이 없다([entriesOpen] = `groupEntriesOpen`) · 안 읽은 수는 [teamChat] 이 있으면 카드 [대화방 n]과 같은 값.
 */
@Composable
internal fun NowGroupChips(
    store: NowStore,
    groups: List<GroupSummary>,
    selectedID: String?,
    chatOpen: Boolean,
    nav: NowGroupNav,
    modifier: Modifier = Modifier,
    entriesOpen: Boolean = true,
    teamChat: TeamChatStore? = null,
) {
    val selected = selectedID
    Row(
        modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(horizontal = AingDimens.sideMargin).testTag(NowGroupTags.CHIPS),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (NowGroupRules.showsPersonalChip(groups)) {
            NowChip(NowText.personalChip, spoken = NowText.personalChip, selected = true, count = 0, tap = {}, tag = NowGroupTags.PERSONAL_CHIP)
        }
        if (NowGroupRules.showsGroupChips(groups)) {
            for (group in groups) {
                val name = group.name?.takeIf { it.isNotEmpty() } ?: NowText.unnamedGroup
                val unread = NowGroupRules.unread(group, chatOpen, teamChat)
                NowChip(
                    name, spoken = NowText.groupChipSpoken(name, unread), selected = group.teamId == selected, count = unread,
                    tap = { store.selectGroup(group.teamId) }, tag = NowGroupTags.chip(group.teamId),
                )
            }
        }
        if (NowGroupRules.showsAddChip(entriesOpen)) {
            NowChip(NowText.addGroupChip, spoken = NowText.addGroupChipLabel, selected = false, count = 0, tap = nav.openGroups,
                tag = NowGroupTags.ADD_CHIP, leading = AppIcon.Add)
        }
    }
}

@Composable
private fun NowChip(text: String, spoken: String, selected: Boolean, count: Long, tap: () -> Unit, tag: String, leading: AppIcon? = null) {
    val colors = AingTheme.colors
    val shape = CircleShape
    val base = Modifier.heightIn(min = 36.dp).testTag(tag)
        .clickable(role = Role.Tab, onClick = tap)
        .clearAndSetSemantics {
            contentDescription = spoken
            this.selected = selected
            role = Role.Tab
            onClick(label = null) { tap(); true }
        }
    val styled = if (selected) base.background(colors.accentFill, shape) else base.background(colors.surface, shape).border(1.dp, colors.separator, shape)
    Row(styled.padding(horizontal = 14.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
        val ink = if (selected) colors.onAccentFill else colors.label
        if (leading != null) AingIcon(sf("plus", leading), null, size = 14.dp, tint = ink)
        Text(text, style = MaterialTheme.typography.bodyMedium.copy(fontWeight = FontWeight.SemiBold), color = ink, maxLines = 1)
        if (count > 0) Text("$count", style = MaterialTheme.typography.labelMedium, color = if (selected) colors.onAccentFill else colors.label2, maxLines = 1)
    }
}

/**
 * 고른 그룹 카드(B안 ①): 이름 · 역할 배지 · 인원 · 공개 · 그룹 평균 / 'N명 근무 중' 이름들 / [대화방 n][초대][순위] · 톱니(나에게만 적용 — 그룹원 모두에게).
 * 카드를 누르면 그룹 화면. 현황을 아직 못 받았으면 근무 줄만 도는 표시.
 * 〔판 10 · 합친 뒤〕 [대화방 n] = WP-12 `TeamChatEntryButton`(안 읽은 수 · 알림 끈 방 회색 — 대화방 문이 닫혔거나 [teamChat] 이 없으면 없음. 정지돼도 읽기는
 * 열린다 — 보내기는 방이 끈다) · [초대] = 초대 시트([NowGroupRules.showsInvite] — [entriesOpen] · [suspended] 는 화면이 구독한 서버 문).
 */
@Composable
internal fun NowGroupCard(
    store: NowStore,
    group: GroupSummary,
    nav: NowGroupNav,
    modifier: Modifier = Modifier,
    teamChat: TeamChatStore? = null,
    entriesOpen: Boolean = true,
    suspended: Boolean = false,
) {
    val colors = AingTheme.colors
    val name = group.name?.takeIf { it.isNotEmpty() } ?: NowText.unnamedGroup
    val me = store.context.sessionStore.userID
    // 받아 둔 현황이 이 그룹 것일 때만 현황 숫자를 쓴다 — 칩을 막 바꾼 뒤 앞 그룹 판이 남아 있는 동안 새 이름 아래 앞 그룹 사람 · 인원을 그리지 않게.
    val boardIsThisGroup = store.boardGroupID == group.teamId
    // 〔WP-22〕 정지된 다른 그룹원은 근무 중으로 세지 않는다(어댑터가 이미 안 보임 · 쉬는 중으로 둔다 — 여기서도 한 번 더 거른다).
    val working = if (boardIsThisGroup) store.teamMembers.filter { it.workVisible && !it.suspended && it.status == WorkStatus.working } else emptyList()
    val loaded = store.hasLoadedTeam && boardIsThisGroup
    val memberCount = store.boardTeam?.takeIf { boardIsThisGroup && it.teamId == group.teamId }?.memberCount ?: group.memberCount
    val average = if (boardIsThisGroup) store.groupAverageWeekSeconds else null
    Column(
        modifier.fillMaxWidth().background(colors.surface, RoundedCornerShape(AingDimens.groupRadius)).testTag(NowGroupTags.GROUP_CARD),
    ) {
        Row(
            Modifier.fillMaxWidth().clickable(role = Role.Button, onClick = { nav.openGroup(group.teamId) })
                .semantics { contentDescription = NowText.groupOpenDetail(name) }
                .padding(start = 16.dp, top = 12.dp, bottom = 4.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text(name, style = MaterialTheme.typography.titleMedium, color = colors.label, maxLines = 1, overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f, fill = false).semantics { heading() })
                    NowGroupRules.badge(group)?.let { badge ->
                        Text(badge, style = MaterialTheme.typography.labelMedium, color = colors.accent, maxLines = 1,
                            modifier = Modifier.background(colors.fill, CircleShape).padding(horizontal = 7.dp, vertical = 2.dp))
                    }
                }
                Text(
                    NowText.groupCardSummary(memberCount, NowGroupRules.visibilityText(group), average),
                    style = MaterialTheme.typography.bodySmall, color = colors.label2, maxLines = 2,
                )
            }
            // 톱니: 그룹원 모두에게 보인다(맨 위 '나에게만 적용' — B안 보완). 관리 몫은 그 화면이 역할 · 운영자 관리로 가른다.
            Box(
                Modifier.size(44.dp).clickable(role = Role.Button, onClick = { nav.openSettings(group.teamId) })
                    .semantics { contentDescription = NowText.groupSettings }.testTag(NowGroupTags.GROUP_SETTINGS),
                contentAlignment = Alignment.Center,
            ) { AingIcon(sf("gearshape", AppIcon.Settings), null, size = 20.dp, tint = colors.label2) }
        }
        Box(Modifier.padding(horizontal = 16.dp, vertical = 4.dp)) {
            if (!loaded) {
                LoadingRow()
            } else {
                val names = working.sortedBy { if (it.id == me) 1 else 0 }.take(3).joinToString(" · ") { if (it.id == me) "나" else it.name }
                val line = if (working.isEmpty()) NowText.groupNobodyWorking else "${NowText.groupWorkingCount(working.size)} · $names"
                Text(line, style = MaterialTheme.typography.bodySmall, color = if (working.isEmpty()) colors.label2 else colors.working, maxLines = 1,
                    overflow = TextOverflow.Ellipsis)
            }
        }
        Row(Modifier.fillMaxWidth().padding(start = 16.dp, end = 16.dp, top = 6.dp, bottom = 12.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            // 시험 표식은 단추 몫(TeamChatTags.entry(teamId)) — 감싸는 칸을 두면 문이 닫혀도 빈 칸이 간격을 먹는다.
            if (teamChat != null) TeamChatEntryButton(teamChat, group.teamId) { nav.openChat(group.teamId) }
            if (NowGroupRules.showsInvite(group, entriesOpen, suspended)) {
                AingButton(NowText.groupInviteButton, { nav.openInvite(group.teamId) }, Modifier.testTag(NowGroupTags.GROUP_INVITE),
                    kind = AingButtonKind.Gray, size = AingButtonSize.Sm)
            }
            AingButton(NowText.groupRankingButton, nav.openRankings, Modifier.testTag(NowGroupTags.GROUP_RANKING),
                kind = AingButtonKind.Gray, size = AingButtonSize.Sm)
        }
    }
}

/**
 * 개인(그룹 0) 안내 카드 — 그룹 카드 자리. [만들기][찾기][코드] 는 그룹 목록 WP 의 목적지로 연다. 〔판 10〕 정지면([entriesOpen] 거짓 —
 * `groupEntriesOpen`) 세 단추 대신 '이용이 정지돼…' 한 줄(그룹 목록 화면과 같은 글).
 */
@Composable
internal fun NowPersonalGuideCard(nav: NowGroupNav, modifier: Modifier = Modifier, entriesOpen: Boolean = true) {
    val colors = AingTheme.colors
    Column(
        modifier.fillMaxWidth().background(colors.surface, RoundedCornerShape(AingDimens.groupRadius)).padding(16.dp).testTag(NowGroupTags.PERSONAL_CARD),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            AingIcon(sf("person.3", AppIcon.Groups), null, size = 22.dp, tint = colors.accent)
            Text(NowText.personalGuideTitle, style = MaterialTheme.typography.titleSmall, color = colors.label, modifier = Modifier.weight(1f))
        }
        Text(NowText.personalGuideBody, style = MaterialTheme.typography.bodySmall, color = colors.label2)
        if (entriesOpen) {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                AingButton(NowText.personalGuideCreate, nav.openCreate, Modifier.testTag(NowGroupTags.PERSONAL_CREATE), kind = AingButtonKind.Tinted, size = AingButtonSize.Sm)
                AingButton(NowText.personalGuideFind, nav.openFind, Modifier.testTag(NowGroupTags.PERSONAL_FIND), kind = AingButtonKind.Gray, size = AingButtonSize.Sm)
                AingButton(NowText.personalGuideCode, nav.openJoin, Modifier.testTag(NowGroupTags.PERSONAL_CODE), kind = AingButtonKind.Gray, size = AingButtonSize.Sm)
            }
        } else {
            InlineNotice(GroupListText.suspendedEntries, NoticeKind.Warning, Modifier.testTag(NowGroupTags.PERSONAL_SUSPENDED))
        }
    }
}

/**
 * 〔판 10 · 합친 뒤〕 그룹 한 줄 알림(`GroupsStore.notice` — WP-03 고른 그룹이 사라짐 · WP-08 나가게 됐어요 · 나왔어요 · 해산했어요). 칩 아래 카드 한 줄
 * (새 버전 안내 줄과 같은 꼴 — 글 · 닫기 X 44dp). X 를 누르면 걷고, 보인 뒤 지금 탭을 떠나도 걷는다(한 번 알리는 줄 — 돌아와 다시 서지 않게).
 * 그 사이 새 줄이 섰으면 그 줄은 남긴다.
 */
@Composable
internal fun NowGroupNoticeRow(groups: GroupsStore, modifier: Modifier = Modifier) {
    val text = groups.notice ?: return
    DisposableEffect(groups, text) {
        onDispose { if (groups.notice == text) groups.dismissNotice() }
    }
    val colors = AingTheme.colors
    Row(
        modifier.fillMaxWidth().background(colors.surface, RoundedCornerShape(AingDimens.groupRadius)).testTag(NowGroupTags.NOTICE)
            .padding(start = 16.dp, top = 4.dp, bottom = 4.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        AingIcon(sf("info.circle", AppIcon.Info), null, size = 18.dp, tint = colors.accent)
        Text(text, style = MaterialTheme.typography.bodyMedium, color = colors.label, modifier = Modifier.weight(1f).padding(vertical = 8.dp))
        Box(
            Modifier.size(44.dp).clickable(role = Role.Button, onClick = groups::dismissNotice)
                .semantics { contentDescription = NowText.groupNoticeDismiss }.testTag(NowGroupTags.NOTICE_DISMISS),
            contentAlignment = Alignment.Center,
        ) {
            AingIcon(sf("xmark", AppIcon.Close), null, size = 16.dp, tint = colors.label2)
        }
    }
}
