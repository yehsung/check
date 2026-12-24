// 화면 자리: layout-B.md(B안 — 대표 #d_JTKIs4okxaxt "탭 그대로, 지금 탭에서 그룹 고르기(보완 포함)") ① 지금 탭 · 계약 server-contract.md §3-2 team_mine · §3-3 team_status_board (g1)
//
// 〔판 10 · WP-06〕 지금 탭 머리의 그룹 몫 — 고른 그룹 카드 · 개인 안내 카드. 〔다음 판 · 대표 #d_IfKcSmb5GTMo〕 맨 위 칩 줄은 없앴다 — 그룹은 카드 첫 줄
// 이름(▾)을 눌러 뜨는 팝업으로 고른다(아이폰 HANDOFF-group-picker-1201.md · 맥과 같은 모양). 그룹 화면 문(`mode == group ∧ features.groups_ui`)이 닫혀
// 있으면 이 파일의 무엇도 그리지 않는다(켜는 날 전 = 판 9 모습 그대로). 칩 고르기는 순위 탭과 함께 움직인다(값의 주인은 세션 — NowStore.selectGroup).
// 그룹 화면 몸통(목록 · 상세 · 설정 · 초대 · 대화방)은 다른 WP 의 목적지다 — 여기서는 등록된 목적지로 여는 입구만 둔다([NowGroupNav]).
package com.yehsung.aingcheck.android.screens.now

import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.rules.text.TeamChatText
import com.yehsung.aingcheck.core.stores.now.NowSavedGroupLook
import com.yehsung.aingcheck.core.stores.now.NowLastSeen
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.offset
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.testTag
import com.yehsung.aingcheck.ui.screens.session.kit.PersonAvatar
import com.yehsung.aingcheck.ui.components.kit.AingCard
import com.yehsung.aingcheck.ui.components.kit.AingChip
import com.yehsung.aingcheck.ui.components.kit.ButtonKind
import com.yehsung.aingcheck.ui.components.kit.ButtonSize
import com.yehsung.aingcheck.ui.components.kit.ChipStyle
import com.yehsung.aingcheck.ui.components.kit.ChipTone
import com.yehsung.aingcheck.ui.components.kit.AingButton as KitButton
import com.yehsung.aingcheck.ui.theme.AingType
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.ui.draw.clip
import androidx.compose.runtime.setValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.getValue
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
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
import com.yehsung.aingcheck.ui.screens.groups.GroupPhotoIcon
import com.yehsung.aingcheck.ui.screens.groups.TeamChatEntryButton
import com.yehsung.aingcheck.ui.screens.session.kit.AingButton
import com.yehsung.aingcheck.ui.screens.session.kit.AingButtonKind
import com.yehsung.aingcheck.ui.screens.session.kit.AingButtonSize
import com.yehsung.aingcheck.ui.screens.session.kit.InlineNotice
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
    /** 〔다음 판 · 대표 #d_IfKcSmb5GTMo〕 카드 첫 줄 그룹 이름(▾) 단추 · 그 팝업 · 팝업 줄 · 맨 아래 '+ 그룹'. */
    const val PICKER = "now-group-picker"
    const val PICKER_MENU = "now-group-picker-menu"
    const val PICKER_ADD = "now-group-picker-add"
    fun pickerItem(teamId: String): String = "now-group-picker-item-$teamId"
    /** 〔판 22〕 서버가 소속을 답하기 전의 카드(마지막 값 · 자리만). */
    const val SAVED_CARD = "now-group-saved"
    const val GROUP_CARD = "now-group-card"
    const val GROUP_INVITE = "now-group-invite"
    const val GROUP_RANKING = "now-group-ranking"
    const val GROUP_SETTINGS = "now-group-settings"
    /** 〔B3〕 카드 머리 오른쪽 근무 중 얼굴 겹침(최대 3) + ›. */
    const val GROUP_FACES = "now-group-faces"
    fun groupFace(userID: String) = "now-group-face:$userID"
    const val PERSONAL_CARD = "now-personal-card"
    const val PERSONAL_CREATE = "now-personal-create"
    const val PERSONAL_FIND = "now-personal-find"
    const val PERSONAL_CODE = "now-personal-code"
    /** 〔판 10〕 정지 — 개인 카드의 만들기 · 찾기 · 코드 대신 서는 한 줄. */
    const val PERSONAL_SUSPENDED = "now-personal-suspended"
    /** 〔판 16 · 20번〕 개인 카드 맨 위 '○○ 그룹 승인 기다리는 중'. */
    const val PERSONAL_PENDING = "now-personal-pending"
    /** 〔판 10〕 그룹 한 줄 알림(GroupsStore.notice — 나가게 됐어요 · 나왔어요 · 해산했어요) · 닫기. */
    const val NOTICE = "now-group-notice"
    const val NOTICE_DISMISS = "now-group-notice-dismiss"
}

/** 그룹 이름 팝업 한 줄(아이폰 `GroupsRules.GroupPickerEntry` 의 짝 — 구분선은 '+ 그룹' 앞에 화면이 긋는다). */
sealed interface NowGroupPickerEntry {
    /** 내 그룹 하나 — 이름만(인원 · 안 읽은 수 없음) · 지금 고른 그룹이면 체크. */
    data class Group(
        val teamId: String,
        val name: String,
        val isSelected: Boolean,
        /** 〔판 13 · 그룹 사진 #12〕 줄 앞 24dp 표지(없거나 가렸으면 null — 첫 글자 네모). */
        val photoPath: String? = null,
    ) : NowGroupPickerEntry
    /** 맨 아래 '+ 그룹'(내 그룹 화면 — 코드 넣기 · 공개 그룹 찾기 · 새 그룹 만들기 · 보낸 가입 요청). */
    data object AddGroup : NowGroupPickerEntry
}

/** 팝업 · 카드 판정(순수 — 시험이 잰다). */
object NowGroupRules {
    /**
     * 〔다음 판 · 대표 #d_IfKcSmb5GTMo "아이폰·안드로이드도 맥처럼 바꾸기"〕 지금 탭 맨 위 칩 줄은 없다 — 그룹은 카드 첫 줄 이름(▾)을 눌러 뜨는 팝업으로 고른다.
     * 줄 차례(아이폰 `pickerEntries` 그대로): 내 그룹 전부(서버 `team_mine` 순서 · 이름만 · 고른 그룹 체크) → '+ 그룹'. 그룹이 하나여도 같은 팝업,
     * 0개면 팝업이 없다(그 자리에 개인 안내 카드). 〔안드로이드만〕 정지면([entriesOpen] 거짓 — `groupEntriesOpen`, WP-04) '+ 그룹'을 뺀다
     * (판 10 칩 줄의 [+ 그룹] 규칙 그대로 — 그룹 고르기 · 현황 읽기는 된다).
     */
    fun pickerEntries(groups: List<GroupSummary>, selectedID: String?, entriesOpen: Boolean): List<NowGroupPickerEntry> {
        if (groups.isEmpty()) return emptyList()
        val rows = groups.map { g -> NowGroupPickerEntry.Group(g.teamId, displayName(g), g.teamId == selectedID, g.photoPath) }
        return if (showsAddGroup(entriesOpen)) rows + NowGroupPickerEntry.AddGroup else rows
    }

    fun displayName(group: GroupSummary): String = group.name?.takeIf { it.isNotEmpty() } ?: NowText.unnamedGroup

    /** 역할 배지 글자(운영자 관리 그룹이 먼저 — 그 그룹에는 그룹장 표시가 없다). 그룹원은 배지 없음. */
    /**
     * 〔B3 · 대표 #d_4ipI2nzxoLHP〕 카드 머리 칩: 역할(그룹장 · 부그룹장)은 카드에서 뺐다(그룹 화면 정보 판에만). '운영자 관리'는 역할이 아니라
     * [초대]가 없는 까닭이라 남긴다.
     */
    fun headBadge(group: GroupSummary): String? = if (group.adminManaged == true) NowText.adminManaged else null

    /** 〔B3〕 머리 얼굴: 근무 중 중 다른 사람 먼저 · 나는 끝(근무 줄 이름 차례와 같다), 최대 3. */
    fun <T> headFaces(working: List<T>, isMe: (T) -> Boolean): List<T> = working.sortedBy { if (isMe(it)) 1 else 0 }.take(3)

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

    /** 팝업 맨 아래 '+ 그룹' — 그룹 입구(내 그룹 · 더하기)는 정지면 숨긴다(WP-04 `groupEntriesOpen`). */
    fun showsAddGroup(entriesOpen: Boolean): Boolean = entriesOpen

    fun visibilityText(group: GroupSummary): String? = when (group.visibility) {
        GroupVisibility.public -> NowText.visibilityPublic
        GroupVisibility.private -> NowText.visibilityPrivate
        else -> null
    }
}

/**
 * 카드 첫 줄의 그룹 이름(▾) — 누르면 내 그룹 팝업이 메뉴처럼 아래로 뜬다(대표 "밑에 소마 라고 나와있는 부분이 그냥 그룹 선택창이 되게끔. 저거 클릭하면
 * 그룹들 종류 뜨는 게 약간 팝업처럼 쫘르륵 뜨게끔"). 팝업이 비면(그룹 0 — 이 카드가 서지 않는다) 이름만. TalkBack: 이름 · 누르기 설명 '그룹 바꾸기'.
 * 고른 그룹 체크는 줄 오른쪽(이름 줄이 가지런하게 — 아이폰은 iOS 메뉴가 앞에 둔다).
 */
@Composable
private fun NowGroupNamePicker(
    name: String,
    entries: List<NowGroupPickerEntry>,
    onSelect: (String) -> Unit,
    onAddGroup: () -> Unit,
    modifier: Modifier = Modifier,
    isPlaceholder: Boolean = false,
) {
    val colors = AingTheme.colors
    var open by remember { mutableStateOf(false) }
    val title: @Composable (Modifier) -> Unit = { m ->
        Text(name, style = AingType.type16Strong, color = colors.label, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = m)
    }
    if (entries.isEmpty()) {
        title(modifier.semantics { heading() })
        return
    }
    Box(modifier) {
        Row(
            Modifier
                .clip(RoundedCornerShape(8.dp))
                .clickable(role = Role.DropdownList, onClickLabel = NowText.pickerHint) { open = true }
                .semantics { contentDescription = name }
                .testTag(NowGroupTags.PICKER)
                .heightIn(min = 32.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            title(Modifier.weight(1f, fill = false).nowPlaceholder(isPlaceholder))
            AingIcon(sf("chevron.down", AppIcon.ExpandMore), null, size = 15.dp, tint = colors.label2)
        }
        DropdownMenu(expanded = open, onDismissRequest = { open = false }, modifier = Modifier.testTag(NowGroupTags.PICKER_MENU)) {
            for (entry in entries) {
                when (entry) {
                    is NowGroupPickerEntry.Group -> DropdownMenuItem(
                        text = { Text(entry.name, maxLines = 1, overflow = TextOverflow.Ellipsis) },
                        onClick = {
                            open = false
                            onSelect(entry.teamId)
                        },
                        // 〔판 13 · 그룹 사진 #12〕 줄 앞 24dp 표지(줄 글자가 이름 — 표지 말은 숨김).
                        leadingIcon = { GroupPhotoIcon(entry.photoPath, entry.name, 24.dp) },
                        trailingIcon = if (entry.isSelected) ({ AingIcon(sf("checkmark", AppIcon.Check), null, size = 18.dp, tint = colors.accent) }) else null,
                        modifier = Modifier.testTag(NowGroupTags.pickerItem(entry.teamId)).semantics { selected = entry.isSelected },
                    )
                    NowGroupPickerEntry.AddGroup -> {
                        HorizontalDivider(color = colors.separator, thickness = AingDimens.hairline)
                        DropdownMenuItem(
                            text = { Text(NowText.addGroupChip) },
                            onClick = {
                                open = false
                                onAddGroup()
                            },
                            leadingIcon = { AingIcon(sf("plus", AppIcon.Add), null, size = 18.dp, tint = colors.label) },
                            modifier = Modifier.testTag(NowGroupTags.PICKER_ADD).semantics { contentDescription = NowText.addGroupChipLabel },
                        )
                    }
                }
            }
        }
    }
}

/**
 * 고른 그룹 카드(B안 ①): 이름 · 역할 배지 · 인원 · 공개 · 그룹 평균 / 'N명 근무 중' 이름들 / [대화방 n][초대][순위] · 톱니(나에게만 적용 — 그룹원 모두에게).
 * 카드를 누르면 그룹 화면. 〔판 22〕 현황을 아직 못 받았으면 근무 줄은 같은 그룹의 마지막 값('5명 근무 중 · 12분 전' — 회색 점)이나 자리만.
 * 〔판 10 · 합친 뒤〕 [대화방 n] = WP-12 `TeamChatEntryButton`(안 읽은 수 · 알림 끈 방 회색 — 대화방 문이 닫혔거나 [teamChat] 이 없으면 없음. 정지돼도 읽기는
 * 열린다 — 보내기는 방이 끈다) · [초대] = 초대 시트([NowGroupRules.showsInvite] — [entriesOpen] · [suspended] 는 화면이 구독한 서버 문).
 */
@Composable
internal fun NowGroupCard(
    store: NowStore,
    group: GroupSummary,
    nav: NowGroupNav,
    modifier: Modifier = Modifier,
    /** '12분 전'을 재는 지금(현황을 받기 전에만 쓴다). */
    now: SwiftDate = store.context.clock.now(),
    teamChat: TeamChatStore? = null,
    entriesOpen: Boolean = true,
    suspended: Boolean = false,
    groups: List<GroupSummary> = listOf(group),
) {
    val name = NowGroupRules.displayName(group)
    val picker = NowGroupRules.pickerEntries(groups, group.teamId, entriesOpen)
    val me = store.context.sessionStore.userID
    // 받아 둔 현황이 이 그룹 것일 때만 현황 숫자를 쓴다 — 칩을 막 바꾼 뒤 앞 그룹 판이 남아 있는 동안 새 이름 아래 앞 그룹 사람 · 인원을 그리지 않게.
    val boardIsThisGroup = store.boardGroupID == group.teamId
    // 〔WP-22〕 정지된 다른 그룹원은 근무 중으로 세지 않는다(어댑터가 이미 안 보임 · 쉬는 중으로 둔다 — 여기서도 한 번 더 거른다).
    val working = if (boardIsThisGroup) store.teamMembers.filter { it.workVisible && !it.suspended && it.status == WorkStatus.working } else emptyList()
    val loaded = store.hasLoadedTeam && boardIsThisGroup
    val memberCount = store.boardTeam?.takeIf { boardIsThisGroup && it.teamId == group.teamId }?.memberCount ?: group.memberCount
    val saved = if (loaded) null else store.savedBoard(group.teamId, now)
    val average = (if (boardIsThisGroup) store.groupAverageWeekSeconds else null) ?: saved?.averageSeconds
    NowGroupCardBody(
        modifier, name, group.photoPath, NowText.groupCardSummary(memberCount, NowGroupRules.visibilityText(group), average),
        badge = NowGroupRules.headBadge(group),
        picker = { m -> NowGroupNamePicker(name, picker, onSelect = { store.selectGroup(it) }, onAddGroup = nav.openGroups, m) },
        faces = if (loaded) NowGroupRules.headFaces(working) { it.id == me }.map { NowLastSeen.Face(it.id, it.name, it.avatarURL?.absoluteString, it.character) } else saved?.faces.orEmpty(),
        onOpen = { nav.openGroup(group.teamId) },
        workingRow = {
            if (loaded) {
                val names = working.sortedBy { if (it.id == me) 1 else 0 }.take(3).joinToString(" · ") { if (it.id == me) "나" else it.name }
                NowGroupWorkingRow(if (working.isEmpty()) NowText.groupNobodyWorking else "${NowText.groupWorkingCount(working.size)} · $names", isLive = working.isNotEmpty())
            } else {
                NowGroupWorkingRow(saved?.workingLine, isLive = false)
            }
        },
        // 시험 표식은 단추 몫(TeamChatTags.entry(teamId)) — 감싸는 칸을 두면 문이 닫혀도 빈 칸이 간격을 먹는다.
        chat = teamChat?.let { store ->
            { m, icons ->
                TeamChatEntryButton(store, group.teamId, m, showsIcon = icons, horizontalPadding = NowGroupCardLayout.BUTTON_PADDING, fillsWidth = true) { nav.openChat(group.teamId) }
            }
        },
        onInvite = if (NowGroupRules.showsInvite(group, entriesOpen, suspended)) ({ nav.openInvite(group.teamId) }) else null,
        onRankings = nav.openRankings,
    )
}

/**
 * 〔판 22 · 대표 #d_k4xs0wi71Lmo〕 서버가 소속을 답하기 전의 그룹 카드 — 마지막에 본 값(또는 자리만). 살아 있는 카드와 **같은 몸**이라 답이 와도 자리가 안 움직인다.
 * 아무것도 안 눌린다(나온 그룹 · 이름이 가려진 그룹일 수 있다).
 */
@Composable
internal fun NowSavedGroupCard(look: NowSavedGroupLook, modifier: Modifier = Modifier) {
    val blank = look.isPlaceholder
    val visibility = when (look.visibility) {
        GroupVisibility.public -> NowText.visibilityPublic
        GroupVisibility.private -> NowText.visibilityPrivate
        else -> null
    }
    val spoken = if (blank) "" else listOfNotNull(look.name, look.workingLine).joinToString(", ")
    NowGroupCardBody(
        modifier.testTag(NowGroupTags.SAVED_CARD).nowNotYet(true, spoken), look.name, look.photoPath,
        NowText.groupCardSummary(look.memberCount, visibility, look.averageSeconds),
        badge = if (look.adminManaged) NowText.adminManaged else null,
        picker = { m -> NowGroupNamePicker(look.name, listOf(NowGroupPickerEntry.AddGroup), onSelect = {}, onAddGroup = {}, m, isPlaceholder = blank) },
        faces = look.faces, onOpen = {},
        workingRow = { NowGroupWorkingRow(look.workingLine, isLive = false) },
        chat = if (look.showsChat) {
            { m, icons ->
                KitButton(TeamChatText.entryButton, {}, m, kind = ButtonKind.Secondary, size = ButtonSize.Md, fillsWidth = true, icon = if (icons) AppIcon.ChatBubble else null,
                    maxLines = 1, horizontalPadding = NowGroupCardLayout.BUTTON_PADDING)
            }
        } else null,
        onInvite = if (look.showsInvite) ({}) else null, onRankings = {}, isPlaceholder = blank,
    )
}

/** 근무 줄: 점 8 + 글(`type13` 500). 근무 중만 민트. [line] null = 자리만(같은 글꼴의 글을 가려 높이가 같다). */
@Composable
private fun NowGroupWorkingRow(line: String?, isLive: Boolean) {
    val colors = AingTheme.colors
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        Box(Modifier.size(8.dp).background(if (isLive) colors.working else colors.label3, CircleShape))
        Text(line ?: NowText.groupWorkingCount(0), Modifier.nowPlaceholder(line == null), style = AingType.type13.copy(fontWeight = FontWeight.Medium),
            color = if (isLive) colors.working else colors.label2, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

/** 그룹 카드의 몸 한 벌(살아 있는 카드 · 마지막 값 카드가 함께 쓴다). */
@Composable
private fun NowGroupCardBody(
    modifier: Modifier,
    name: String,
    photoPath: String?,
    summary: String,
    badge: String?,
    picker: @Composable (Modifier) -> Unit,
    faces: List<NowLastSeen.Face>,
    onOpen: () -> Unit,
    workingRow: @Composable () -> Unit,
    chat: (@Composable RowScope.(Modifier, Boolean) -> Unit)?,
    onInvite: (() -> Unit)?,
    onRankings: () -> Unit,
    isPlaceholder: Boolean = false,
) {
    val colors = AingTheme.colors
    // 〔새 디자인 2단계 · SCREENS §2 그룹 카드〕 면 카드(안쪽 14 — a.css:136 `.grp`): 머리 44(표지 44 · 이름▾ `type16` 600 · 요약 `type13` `label2`)
    // → 근무 줄(`type13` 500 — 근무 중만 민트) → 3열 보조 단추 md 44(사이 8).
    AingCard(modifier.testTag(NowGroupTags.GROUP_CARD), padding = 14.dp, spacing = 0.dp) {
        Row(
            Modifier.fillMaxWidth().heightIn(min = 44.dp).clickable(role = Role.Button, onClick = onOpen)
                .semantics { contentDescription = NowText.groupOpenDetail(name) },
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            // 〔판 13 · 그룹 사진 #5〕 표지(C17 GroupCover 44 — 사진이 있으면 사진, 없으면 라벤더 틴트 글자 네모). 누름 줄이 '…그룹 보기'로 말을 합친다.
            if (isPlaceholder) Box(Modifier.size(44.dp).background(colors.fill, RoundedCornerShape(12.dp))) else GroupPhotoIcon(photoPath, name, 44.dp)
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    // 〔다음 판〕 이름(▾)만 팝업 — 카드의 나머지(둘째 줄 · 빈 곳)를 누르면 지금처럼 그룹 화면이다.
                    picker(Modifier.weight(1f, fill = false))
                    badge?.let { AingChip(it, style = ChipStyle.Flat, tone = ChipTone.Accent) }
                }
                Text(
                    summary, Modifier.nowPlaceholder(isPlaceholder),
                    style = AingType.type13.copy(fontWeight = FontWeight.Medium), color = colors.label2, maxLines = 2,
                )
            }
            // 〔B3〕 톱니 없음(설정 = 그룹 화면 머리 톱니). 오른쪽 = 근무 중 얼굴 32 겹침(최대 3 · 사진 우선) + › — 머리 누름(그룹 화면)의 일부다.
            NowGroupHeadFaces(faces)
        }
        Box(Modifier.padding(top = 10.dp)) { workingRow() }
        androidx.compose.foundation.layout.BoxWithConstraints(Modifier.fillMaxWidth().padding(top = 14.dp)) {
            // 3열 보조 단추 md 44(사이 8 · 안쪽 10). 칸이 좁으면(360 폭 — 칸 95) 기호를 빼고 글만 — 글('대화방' + 배지)이 잘리지 않게. 기호는 꾸밈이다.
            val icons = (maxWidth - NowGroupCardLayout.BUTTON_GAP * 2) / 3 >= NowGroupCardLayout.ICON_COLUMN_MIN
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(NowGroupCardLayout.BUTTON_GAP)) {
                chat?.invoke(this, Modifier.weight(1f), icons)
                if (onInvite != null) {
                    KitButton(NowText.groupInviteButton, onInvite, Modifier.weight(1f).testTag(NowGroupTags.GROUP_INVITE),
                        kind = ButtonKind.Secondary, size = ButtonSize.Md, fillsWidth = true, icon = if (icons) AppIcon.PersonAdd else null, maxLines = 1,
                        horizontalPadding = NowGroupCardLayout.BUTTON_PADDING)
                }
                KitButton(NowText.groupRankingButton, onRankings, Modifier.weight(1f).testTag(NowGroupTags.GROUP_RANKING),
                    kind = ButtonKind.Secondary, size = ButtonSize.Md, fillsWidth = true, icon = if (icons) AppIcon.Trophy else null, maxLines = 1,
                    horizontalPadding = NowGroupCardLayout.BUTTON_PADDING)
            }
        }
    }
}

/**
 * 개인(그룹 0) 안내 카드 — 그룹 카드 자리. [만들기][찾기][코드] 는 그룹 목록 WP 의 목적지로 연다. 〔판 10〕 정지면([entriesOpen] 거짓 —
 * `groupEntriesOpen`) 세 단추 대신 '이용이 정지돼…' 한 줄(그룹 목록 화면과 같은 글).
 */
@Composable
internal fun NowPersonalGuideCard(nav: NowGroupNav, modifier: Modifier = Modifier, entriesOpen: Boolean = true, pendingJoin: String? = null) {
    val colors = AingTheme.colors
    Column(
        modifier.fillMaxWidth().background(colors.surface, RoundedCornerShape(AingDimens.groupRadius)).padding(16.dp).testTag(NowGroupTags.PERSONAL_CARD),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        // 〔판 16 · 12-18 20번 · #d_vnQh4V5j2mGO〕 가입 요청이 살아 있으면 맨 위 한 줄(누름 없음 · 새 카드 없음).
        if (pendingJoin != null) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp), modifier = Modifier.testTag(NowGroupTags.PERSONAL_PENDING)) {
                AingIcon(AppIcon.HourglassEmpty, null, size = 14.dp, tint = colors.pending)
                Text(pendingJoin, style = MaterialTheme.typography.bodySmall, color = colors.pending)
            }
        }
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

/** 지금 탭 그룹 카드 단추 줄(SCREENS §2 — 3열 Btn.sec.s = md 44 · 사이 8). */
internal object NowGroupCardLayout {
    val BUTTON_GAP = 8.dp
    val BUTTON_PADDING = 10.dp
    /** 기호 17 + 6 + '대화방' 15/500 + 6 + 배지 18 + 안쪽 10×2 ≈ 110 — 이보다 좁은 칸은 기호를 뺀다. */
    val ICON_COLUMN_MIN = 110.dp
    /** 〔B3〕 머리 얼굴 32 · 겹침 걸음 22(10 겹침 — 시안 a-now `.grp .faces`). */
    val FACE = 32.dp
    val FACE_STEP = 22.dp
}

/** 〔B3〕 그룹 카드 머리 오른쪽: 근무 중 얼굴 32(사진 우선 — 없으면 착용 캐릭터) 22 간격 겹침 + ›. 읽기는 머리 줄 한 문장에 맡긴다. */
@Composable
private fun NowGroupHeadFaces(faces: List<NowLastSeen.Face>) {
    val colors = AingTheme.colors
    Row(Modifier.testTag(NowGroupTags.GROUP_FACES), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        if (faces.isNotEmpty()) {
            Box(Modifier.size(NowGroupCardLayout.FACE + NowGroupCardLayout.FACE_STEP * (faces.size - 1), NowGroupCardLayout.FACE)) {
                faces.forEachIndexed { i, m ->
                    Box(
                        Modifier.offset(x = NowGroupCardLayout.FACE_STEP * i).size(NowGroupCardLayout.FACE)
                            .background(colors.surface, CircleShape).padding(2.dp)
                            // 얼굴은 머리 줄 한 문장('…그룹 보기')에 맡겨 따로 읽지 않는다.
                            .clearAndSetSemantics { testTag = NowGroupTags.groupFace(m.id) },
                    ) {
                        PersonAvatar(m.name, m.id, m.avatarURL, NowGroupCardLayout.FACE - 4.dp, characterHint = m.character)
                    }
                }
            }
        }
        AingIcon(sf("chevron.right", AppIcon.ChevronRight), null, size = 14.dp, tint = colors.label3)
    }
}
