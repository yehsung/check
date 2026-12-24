// 계약: server-contract.md §3-2 team_mine(최대 5 · 처음 든 그룹 먼저 · pending_requests · chat_unread) · team_request_cancel · §13-7 requests_out (g1) ·
//       WBS WP-07 '내 그룹 목록' · layout-B.md('내 그룹 2/5' — 내 그룹 + 그룹 더하기: 초대 코드 [들어가기] · 공개 그룹 찾기 › · 새 그룹 만들기 ›)
// 〔판 10 · WP-07〕 내 그룹 목록 화면. 지금 탭 칩 [+ 그룹] · 개인 안내 카드 · 나 탭 '내 그룹' 줄이 연다. 줄을 누르면 그룹 상세(WP-08), 왼쪽 동그라미는 고르기
//   (지금 탭 · 순위 탭이 함께 보는 그룹). 문이 닫혀 있으면(legacy) 안내만 그리고 아무것도 부르지 않는다. 정지면 그룹 더하기 입구를 끈다.
package com.yehsung.aingcheck.ui.screens.groups

import androidx.compose.foundation.layout.imePadding
import com.yehsung.aingcheck.core.wire.models.GroupOutgoingRequest
import com.yehsung.aingcheck.core.rules.groupgames.GameBlockText
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.groups.GroupCancelResult
import com.yehsung.aingcheck.core.stores.groups.GroupListRow
import com.yehsung.aingcheck.core.stores.groups.GroupListRules
import com.yehsung.aingcheck.core.stores.groups.GroupListStore
import com.yehsung.aingcheck.core.stores.groups.GroupListText
import com.yehsung.aingcheck.core.stores.groups.teamsLimit
import com.yehsung.aingcheck.ui.components.AingPullRefresh
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.screens.session.kit.AingButton
import com.yehsung.aingcheck.ui.screens.session.kit.AingButtonKind
import com.yehsung.aingcheck.ui.screens.session.kit.AingButtonSize
import com.yehsung.aingcheck.ui.screens.session.kit.AingCard
import com.yehsung.aingcheck.ui.screens.session.kit.EmptyStateView
import com.yehsung.aingcheck.ui.screens.session.kit.GroupRow
import com.yehsung.aingcheck.ui.screens.session.kit.InlineNotice
import com.yehsung.aingcheck.ui.screens.session.kit.InsetGroup
import com.yehsung.aingcheck.ui.screens.session.kit.NoticeKind
import com.yehsung.aingcheck.ui.screens.session.kit.READABLE_WIDTH
import com.yehsung.aingcheck.ui.screens.session.kit.sf
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme

/** 목록 화면이 연다(조립이 내비로 옮긴다). */
interface GroupListActions {
    fun back()
    fun openGroup(teamID: String)
    fun openJoin(code: String?)
    fun openFind()
    fun openCreate()

    companion object {
        val None: GroupListActions = object : GroupListActions {
            override fun back() {}
            override fun openGroup(teamID: String) {}
            override fun openJoin(code: String?) {}
            override fun openFind() {}
            override fun openCreate() {}
        }
    }
}

/** 화면 문(순수 — 스냅숏이 고른다). */
data class GroupListGate(val open: Boolean, val entriesOpen: Boolean, val suspended: Boolean)

/** 승인 기다리는 요청 한 줄. */
data class GroupPendingRow(
    val teamID: String, val name: String, val isCancelling: Boolean, val photoPath: String? = null,
    /** 〔판 14 · CONTRACT-GGL §3-2〕 보낸 요청 줄의 '○○ 게임을 막아 둔 그룹이에요'. */
    val gameBlocksLine: String? = null,
) {
    companion object {
        fun of(request: GroupOutgoingRequest, isCancelling: Boolean): GroupPendingRow = GroupPendingRow(
            request.teamId, GroupListRules.requestName(request), isCancelling, request.photoPath, GameBlockText.preJoinLine(request.gameBlocks),
        )
    }
}

/** 스토어 → 화면. 서버 문은 StateFlow 라 모아서 읽는다(켜는 날 app_config 로 문이 열리면 바로 바뀐다). */
@Composable
fun GroupListScreen(store: GroupListStore, actions: GroupListActions, modifier: Modifier = Modifier) {
    val gate by store.groups.context.serverGate.stateFlow.collectAsState()
    DisposableEffect(store, gate.groupsOpen) {
        store.appear()
        onDispose {}
    }
    val groups = store.groups
    val code = rememberStoreField(store.code) { store.code = it }
    GroupListContent(
        gate = GroupListGate(open = gate.groupsOpen, entriesOpen = gate.groupEntriesOpen, suspended = gate.isSuspended),
        rows = GroupListRules.rows(groups.groups, groups.selectedGroupID, gate.chatOpen),
        pending = groups.requestsOut.map { GroupPendingRow.of(it, store.isCancelling(it.teamId)) },
        teamsMax = groups.teamsLimit,
        loadFailed = groups.lastRefreshFailed && groups.hasLoaded,
        cancelNotice = store.notice,
        code = code,
        canEnter = store.normalizedCode.isNotEmpty(),
        onSelect = { store.select(it) },
        onCancelRequest = { store.cancelRequest(it) },
        onRetry = { groups.refresh() },
        actions = actions,
        modifier = modifier,
        // 〔판 13 · B04〕 당겨서 새로고침 — 내 그룹 · 보낸 요청(team_mine)을 다시 읽는다. 문이 닫혔으면 당기기 없음.
        onPullRefresh = if (gate.groupsOpen) ({ groups.refresh()?.join() }) else null,
    )
}

/** 그리기만(스냅숏이 직접 부른다). */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun GroupListContent(
    gate: GroupListGate,
    rows: List<GroupListRow>,
    pending: List<GroupPendingRow>,
    teamsMax: Long,
    loadFailed: Boolean,
    cancelNotice: GroupCancelResult?,
    code: TextFieldState,
    canEnter: Boolean,
    onSelect: (String) -> Unit,
    onCancelRequest: (String) -> Unit,
    onRetry: () -> Unit,
    actions: GroupListActions,
    modifier: Modifier = Modifier,
    /** 〔판 13 · B04〕 당겨서 새로고침. null 이면 당기기 없음(스냅숏 · 문 닫힘). */
    onPullRefresh: (suspend () -> Unit)? = null,
) {
    val colors = AingTheme.colors
    Column(modifier.fillMaxSize().background(colors.background).imePadding()) {
        GroupTopBar(GroupListText.listTitle, actions::back, trailing = if (gate.open) GroupListText.listCount(rows.size, teamsMax) else null)
        AingPullRefresh(onPullRefresh, Modifier.fillMaxSize()) { Column(
            Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(bottom = AingDimens.space8),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Column(
                Modifier.widthIn(max = READABLE_WIDTH).fillMaxWidth().padding(horizontal = AingDimens.sideMargin),
                verticalArrangement = Arrangement.spacedBy(AingDimens.rowSpacing),
            ) {
                if (!gate.open) {
                    GroupsClosedView()
                    return@Column
                }
                if (gate.suspended) InlineNotice(GroupListText.suspendedEntries, NoticeKind.Warning, Modifier.testTag(GroupTags.SUSPENDED))
                if (loadFailed) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        InlineNotice(GroupListText.loadFailed, NoticeKind.Warning, Modifier.weight(1f))
                        AingButton(GroupListText.retry, onRetry, kind = AingButtonKind.Plain, size = AingButtonSize.Sm)
                    }
                }
                if (rows.isEmpty()) {
                    AingCard { EmptyStateView(sf("person.3", AppIcon.Groups), GroupListText.emptyTitle, GroupListText.emptyBody) }
                } else {
                    InsetGroup(Modifier.testTag(GroupTags.LIST)) {
                        rows.forEachIndexed { index, row ->
                            GroupListRowView(row, isLast = index == rows.lastIndex, onSelect = { onSelect(row.teamID) }, onOpen = { actions.openGroup(row.teamID) })
                        }
                    }
                }

                if (pending.isNotEmpty()) {
                    GroupSectionTitle(GroupListText.pendingSection)
                    InsetGroup {
                        pending.forEachIndexed { index, request ->
                            GroupRow(dividerInset = if (index == pending.lastIndex) null else AingDimens.cardPadding) {
                                // 〔판 13 · 그룹 사진 #7〕 모래시계 자리에 흐린 표지(절 제목 '승인 기다리는 중'이 같은 뜻 — 표지 말은 숨김, 옆 이름 글자).
                                GroupPhotoIcon(request.photoPath, request.name, 32.dp, Modifier.alpha(0.5f))
                                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                    Text(request.name, style = MaterialTheme.typography.bodyLarge, color = colors.label, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                    request.gameBlocksLine?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = colors.label2, modifier = Modifier.testTag(GroupTags.gameBlocks(request.teamID))) }
                                }
                                AingButton(
                                    GroupListText.cancelRequest, { onCancelRequest(request.teamID) }, Modifier.testTag(GroupTags.cancelRequest(request.teamID)),
                                    kind = AingButtonKind.Gray, size = AingButtonSize.Sm, isBusy = request.isCancelling,
                                )
                            }
                        }
                    }
                }
                cancelNotice?.let { InlineNotice(it.message, if (it.isError) NoticeKind.Error else NoticeKind.Info) }

                GroupSectionTitle(GroupListText.addSection)
                if (rows.size >= teamsMax) InlineNotice(GroupListText.limitReached(teamsMax), NoticeKind.Info, Modifier.testTag(GroupTags.LIMIT))
                InsetGroup {
                    GroupRow {
                        AingIcon(sf("key", AppIcon.Key), null, size = 20.dp, tint = colors.label2)
                        GroupCodeInput(code, GroupListText.codePlaceholder, GroupTags.CODE, Modifier.weight(1f), enabled = gate.entriesOpen,
                            onSubmit = { if (canEnter && gate.entriesOpen) actions.openJoin(code.text.toString()) })
                        AingButton(
                            GroupListText.enter, { actions.openJoin(code.text.toString()) }, Modifier.testTag(GroupTags.ENTER),
                            kind = AingButtonKind.Tinted, size = AingButtonSize.Sm, enabled = canEnter && gate.entriesOpen,
                        )
                    }
                    GroupLinkRow(sf("magnifyingglass", AppIcon.Search), GroupListText.findPublic, GroupListText.findPublicDetail, gate.entriesOpen,
                        GroupTags.FIND, isLast = false, onClick = actions::openFind)
                    GroupLinkRow(sf("plus", AppIcon.Add), GroupListText.createNew, GroupListText.createNewDetail, gate.entriesOpen,
                        GroupTags.CREATE, isLast = true, onClick = actions::openCreate)
                }
            }
        } }
    }
}

/** 내 그룹 한 줄: 왼쪽 고르기 동그라미 · 이름 + 배지 · 인원 · 목표 · 가입 요청 · 새 글 · ›(상세). */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun GroupListRowView(row: GroupListRow, isLast: Boolean, onSelect: () -> Unit, onOpen: () -> Unit) {
    val colors = AingTheme.colors
    GroupRow(
        Modifier.clickable(role = Role.Button, onClick = onOpen).testTag(GroupTags.row(row.teamID)),
        // 〔판 13 · 그룹 사진 #6〕 구분선은 표지 뒤 이름 글자 시작에서(고르기 44 + 줄 간격 + 표지 40).
        dividerInset = if (isLast) null else AingDimens.cardPadding + 44.dp + AingDimens.space3 + 40.dp,
        minHeight = AingDimens.rowHeightTwoLine,
    ) {
        Row(
            Modifier
                .size(AingDimens.minimumTarget)
                .clickable(role = Role.RadioButton, onClick = onSelect)
                .semantics { selected = row.isSelected; contentDescription = if (row.isSelected) GroupListText.selected else GroupListText.select }
                .testTag(GroupTags.select(row.teamID)),
            horizontalArrangement = Arrangement.Center,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            AingIcon(
                if (row.isSelected) sf("checkmark.circle.fill", AppIcon.CheckCircleFill) else sf("circle", AppIcon.Circle),
                null, size = 24.dp, tint = if (row.isSelected) colors.accent else colors.label3,
            )
        }
        // 〔판 13 · 그룹 사진 #6〕 누름 줄이 말을 합치므로 표지 말은 숨긴다(CONTRACT §8-3-5).
        GroupPhotoIcon(row.photoPath, row.name, 40.dp)
        Column(Modifier.weight(1f).padding(vertical = 6.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(row.name, style = MaterialTheme.typography.bodyLarge.copy(fontWeight = FontWeight.SemiBold), color = colors.label,
                maxLines = 1, overflow = TextOverflow.Ellipsis)
            FlowRow(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                row.roleBadge?.let { GroupBadge(it, colors.accent) }
                row.operatorBadge?.let { GroupBadge(it, colors.label2) }
                row.visibilityBadge?.let { GroupBadge(it, colors.label2) }
                row.approvalBadge?.let { GroupBadge(it, colors.label2) }
                row.pendingRequests?.let { GroupBadge(it, colors.pending) }
                row.chatUnread?.let { GroupBadge(it, colors.danger) }
            }
            if (row.detail.isNotEmpty()) Text(row.detail, style = MaterialTheme.typography.bodySmall, color = colors.label2)
        }
        AingIcon(sf("chevron.right", AppIcon.ChevronRight), null, size = 16.dp, tint = colors.label3)
    }
}

@Composable
private fun GroupLinkRow(icon: AppIcon, title: String, detail: String, enabled: Boolean, tag: String, isLast: Boolean, onClick: () -> Unit) {
    val colors = AingTheme.colors
    GroupRow(
        Modifier.clickable(enabled = enabled, role = Role.Button, onClick = onClick).testTag(tag),
        dividerInset = if (isLast) null else AingDimens.cardPadding,
    ) {
        AingIcon(icon, null, size = 20.dp, tint = if (enabled) colors.accent else colors.label3)
        Column(Modifier.weight(1f)) {
            Text(title, style = MaterialTheme.typography.bodyLarge, color = if (enabled) colors.label else colors.label3Text)
            Text(detail, style = MaterialTheme.typography.bodySmall, color = colors.label2)
        }
        AingIcon(sf("chevron.right", AppIcon.ChevronRight), null, size = 16.dp, tint = colors.label3)
    }
}
