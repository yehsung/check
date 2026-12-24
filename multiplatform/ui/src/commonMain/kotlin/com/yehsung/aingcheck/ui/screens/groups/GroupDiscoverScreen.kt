// 계약: server-contract.md §3-2 team_public_list · team_join_public · team_request_cancel · §3-11 report_target('team_name') · §13-7 (g1) ·
//       WBS WP-07 '공개 찾기'(입력 멈춤 검색 · 쪽 넘김 · 줄마다 이름 · 인원 · 주 목표 · 승인제 배지 · [들어가기] · '그룹 이름 신고') · layout-B.md · 가정 A-27
// 〔판 10 · WP-07〕 공개 그룹 찾기 화면. 판정 · 왕복은 [GroupDiscoverStore], 여기는 그리기와 신고 시트([GroupReportSheet] — 다듬기 3)만.
package com.yehsung.aingcheck.ui.screens.groups

import com.yehsung.aingcheck.core.rules.groupgames.GameBlockText
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.groups.GroupDiscoverStore
import com.yehsung.aingcheck.core.stores.groups.GroupListText
import com.yehsung.aingcheck.core.stores.groups.PublicGroupRowState
import com.yehsung.aingcheck.core.wire.models.GroupJoinPolicy
import com.yehsung.aingcheck.core.wire.models.PublicGroupItem
import com.yehsung.aingcheck.ui.components.ModalPresenceMark
import com.yehsung.aingcheck.ui.components.ReportDrafts
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.screens.session.kit.AingButton
import com.yehsung.aingcheck.ui.screens.session.kit.AingButtonKind
import com.yehsung.aingcheck.ui.screens.session.kit.AingButtonSize
import com.yehsung.aingcheck.ui.screens.session.kit.AingCard
import com.yehsung.aingcheck.ui.screens.session.kit.AingTextInput
import com.yehsung.aingcheck.ui.screens.session.kit.EmptyStateView
import com.yehsung.aingcheck.ui.screens.session.kit.GroupRow
import com.yehsung.aingcheck.ui.screens.session.kit.InlineNotice
import com.yehsung.aingcheck.ui.screens.session.kit.InsetGroup
import com.yehsung.aingcheck.ui.screens.session.kit.LoadFailureRow
import com.yehsung.aingcheck.ui.screens.session.kit.LoadingRow
import com.yehsung.aingcheck.ui.screens.session.kit.NoticeKind
import com.yehsung.aingcheck.ui.screens.session.kit.READABLE_WIDTH
import com.yehsung.aingcheck.ui.screens.session.kit.sf
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import com.yehsung.aingcheck.core.rules.text.GroupReportTarget
import kotlinx.coroutines.launch

/** 공개 목록 한 줄(그리기 값 — 순수). */
data class DiscoverRowModel(
    val teamID: String,
    val name: String,
    val detail: String,
    val approval: Boolean,
    val state: PublicGroupRowState,
    val notice: String?,
    val isCancelling: Boolean,
    /** 〔판 13 · 그룹 사진 #8〕 없거나 가렸으면 null. 자리 인자로 만드는 시험이 있어 맨 끝에 둔다. */
    val photoPath: String? = null,
    /** 〔판 13 · 그룹 사진 §6 자리 1〕 깃발이 고를 것(기본 = 지금 모양: 이름 깃발). 비었으면 깃발이 없다. */
    val reportTargets: List<GroupReportTarget> = listOf(GroupReportTarget.Name),
    /** 〔판 14 · CONTRACT-GGL §3-2〕 '○○ 게임을 막아 둔 그룹이에요' — 막힘 없음 · 꺼짐이면 null. */
    val gameBlocksLine: String? = null,
)

/** 목록 칸 상태(그리기 값). */
enum class DiscoverBody { Closed, Suspended, NotEnabled, Loading, Failed, Empty, Rows }

object GroupDiscoverRules {
    fun row(
        item: PublicGroupItem,
        state: PublicGroupRowState,
        notice: String?,
        isCancelling: Boolean,
        reportTargets: List<GroupReportTarget> = listOf(GroupReportTarget.Name),
    ): DiscoverRowModel = DiscoverRowModel(
        teamID = item.teamId,
        name = GroupListText.name(item.name, item.nameHidden),
        detail = listOfNotNull(item.memberCount?.let(GroupListText::memberCount), item.weeklyGoalHours?.let(GroupListText::goalPerWeek)).joinToString(" · "),
        approval = item.joinPolicy == GroupJoinPolicy.approval,
        state = state,
        notice = notice,
        isCancelling = isCancelling,
        photoPath = item.photoPath,
        reportTargets = reportTargets,
        gameBlocksLine = GameBlockText.preJoinLine(item.gameBlocks),
    )

    fun body(groupsOpen: Boolean, suspended: Boolean, notEnabled: Boolean, loading: Boolean, failed: Boolean, hasRows: Boolean): DiscoverBody = when {
        !groupsOpen -> DiscoverBody.Closed
        suspended -> DiscoverBody.Suspended
        notEnabled -> DiscoverBody.NotEnabled
        hasRows -> DiscoverBody.Rows
        loading -> DiscoverBody.Loading
        failed -> DiscoverBody.Failed
        else -> DiscoverBody.Empty
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun GroupDiscoverScreen(store: GroupDiscoverStore, onBack: () -> Unit, modifier: Modifier = Modifier) {
    val gate by store.groups.context.serverGate.stateFlow.collectAsState()
    DisposableEffect(store, gate.groupEntriesOpen) {
        store.appear()
        onDispose { store.close() }
    }
    val query = rememberStoreField(store.query) { store.queryChanged(it) }
    var reporting by rememberSaveable { mutableStateOf<String?>(null) }
    // 〔판 13 · 그룹 사진〕 신고 시트 걸음("pick" · team_name · team_photo).
    var reportStep by rememberSaveable { mutableStateOf<String?>(null) }
    var reportSending by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    val rows = store.items.map {
        GroupDiscoverRules.row(it, store.rowState(it), store.rowNotices[it.teamId], store.isCancelling(it.teamId), store.reportTargets(it, gate.teamPhotoOpen))
    }
    GroupDiscoverContent(
        query = query,
        body = GroupDiscoverRules.body(gate.groupsOpen, gate.isSuspended, store.notEnabled, store.isLoading, store.loadFailed, rows.isNotEmpty()),
        rows = rows,
        loadedQuery = store.loadedQuery,
        notice = store.notice,
        noticeIsError = store.noticeIsError,
        showWork = store.showWork?.let { line -> GroupShowWorkModel(line.text, line.actionTitle, line.isSaving, line.failure) { line.toggle() } },
        reportAvailable = store.reportAvailable,
        hasMore = store.hasMore,
        isLoadingMore = store.isLoadingMore,
        loadMoreFailed = store.loadMoreFailed,
        isLoading = store.isLoading,
        onBack = onBack,
        onJoin = { id -> store.items.firstOrNull { it.teamId == id }?.let { store.join(it) } },
        onCancel = { id -> store.items.firstOrNull { it.teamId == id }?.let { store.cancelRequest(it) } },
        onReport = { id ->
            store.dismissNotice()
            reportStep = groupReportFirstStep(rows.firstOrNull { it.teamID == id }?.reportTargets.orEmpty())
            reporting = id.takeIf { reportStep != null }
        },
        onMore = { store.loadMore() },
        onRetry = { store.reload() },
        modifier = modifier,
    )
    val target = reporting?.let { id -> store.items.firstOrNull { it.teamId == id } }
    val step = reportStep
    if (target != null && step != null) {
        // 〔다듬기 3〕 이유 넷 + '기타' 직접 적기(200자) 시트 — 보냈으면(ok) 닫히고 결과 한 줄은 화면에 선다 · 거절이면 시트에 그 한 줄(아이폰 1.0.20).
        ModalPresenceMark()
        ModalBottomSheet(
            onDismissRequest = { if (!reportSending) reporting = null },
            sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
            containerColor = AingTheme.colors.surface,
        ) {
            GroupReportFlowSheet(
                step = step,
                teamID = target.teamId,
                quoteName = GroupListText.name(target.name, target.nameHidden),
                photoPath = target.photoPath,
                isSending = reportSending,
                notice = store.notice?.takeIf { store.noticeIsError },
                suspended = gate.isSuspended,
                onStep = { reportStep = it },
                onSubmit = { kind, reason, detail ->
                    reportSending = true
                    scope.launch {
                        val sent = ReportDrafts.sending("$kind:${target.teamId}") { store.report(target, reason, detail, kind) }
                        reportSending = false
                        if (sent) reporting = null
                    }
                },
                onClose = { reporting = null },
            )
        }
    }
}

/** '내 근무 보이기' 줄 그리기 값. */
data class GroupShowWorkModel(val text: String, val actionTitle: String, val isSaving: Boolean, val failure: String?, val onToggle: () -> Unit)

/** 그리기만(스냅숏이 직접 부른다). */
@Composable
fun GroupDiscoverContent(
    query: TextFieldState,
    body: DiscoverBody,
    rows: List<DiscoverRowModel>,
    loadedQuery: String?,
    notice: String?,
    noticeIsError: Boolean,
    showWork: GroupShowWorkModel?,
    reportAvailable: Boolean,
    hasMore: Boolean,
    isLoadingMore: Boolean,
    loadMoreFailed: Boolean,
    isLoading: Boolean,
    onBack: () -> Unit,
    onJoin: (String) -> Unit,
    onCancel: (String) -> Unit,
    onReport: (String) -> Unit,
    onMore: () -> Unit,
    onRetry: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val colors = AingTheme.colors
    Column(modifier.fillMaxSize().background(colors.background).imePadding()) {
        GroupTopBar(GroupListText.discoverTitle, onBack)
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(bottom = AingDimens.space8), horizontalAlignment = Alignment.CenterHorizontally) {
            Column(
                Modifier.widthIn(max = READABLE_WIDTH).fillMaxWidth().padding(horizontal = AingDimens.sideMargin),
                verticalArrangement = Arrangement.spacedBy(AingDimens.rowSpacing),
            ) {
                when (body) {
                    DiscoverBody.Closed -> {
                        GroupsClosedView()
                        return@Column
                    }
                    DiscoverBody.Suspended -> {
                        InlineNotice(GroupListText.suspendedEntries, NoticeKind.Warning, Modifier.testTag(GroupTags.SUSPENDED))
                        return@Column
                    }
                    else -> Unit
                }
                InsetGroup {
                    GroupRow(dividerInset = null) {
                        AingIcon(sf("magnifyingglass", AppIcon.Search), null, size = 20.dp, tint = colors.label2)
                        AingTextInput(query, GroupListText.searchPlaceholder, Modifier.weight(1f),
                            keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search), tag = GroupTags.SEARCH)
                        if (isLoading) androidx.compose.material3.CircularProgressIndicator(Modifier.size(16.dp), strokeWidth = 2.dp)
                    }
                }
                notice?.let { InlineNotice(it, if (noticeIsError) NoticeKind.Error else NoticeKind.Info) }
                showWork?.let { GroupShowWorkRow(it.text, it.actionTitle, it.isSaving, it.failure, it.onToggle) }
                when (body) {
                    DiscoverBody.NotEnabled -> AingCard { EmptyStateView(sf("person.3", AppIcon.Groups), GroupListText.discoverNotEnabled) }
                    DiscoverBody.Loading -> AingCard { LoadingRow(GroupListText.loading) }
                    DiscoverBody.Failed -> AingCard { LoadFailureRow(GroupListText.discoverFailed, retry = onRetry) }
                    // 〔새 디자인 4단계 · §10 C19〕 비었음 = 카드 밖 가운데 빈 화면(기호 + 한 줄 15/500 label2 · 제목 줄 없음). 글 그대로.
                    DiscoverBody.Empty -> com.yehsung.aingcheck.ui.components.kit.EmptyState(
                        loadedQuery?.let(GroupListText::discoverNoMatch) ?: GroupListText.discoverEmpty, icon = sf("magnifyingglass", AppIcon.Search),
                    )
                    DiscoverBody.Rows -> {
                        InsetGroup {
                            rows.forEachIndexed { index, row ->
                                DiscoverRowView(row, isLast = index == rows.lastIndex, reportAvailable, onJoin, onCancel, onReport)
                            }
                        }
                        if (hasMore || loadMoreFailed) {
                            AingButton(
                                if (loadMoreFailed) GroupListText.retry else GroupListText.loadMore, onMore, Modifier.testTag(GroupTags.MORE),
                                kind = AingButtonKind.Gray, size = AingButtonSize.Md, fillsWidth = true, isBusy = isLoadingMore,
                            )
                        }
                    }
                    else -> Unit
                }
            }
        }
    }
}

@Composable
private fun DiscoverRowView(
    row: DiscoverRowModel,
    isLast: Boolean,
    reportAvailable: Boolean,
    onJoin: (String) -> Unit,
    onCancel: (String) -> Unit,
    onReport: (String) -> Unit,
) {
    val colors = AingTheme.colors
    // 〔판 13 · 그룹 사진 #8〕 표지 40 — 구분선은 지금처럼 글자 시작에 맞춘다. 표지 말은 숨김(옆 이름 글자 — 이름 가린 줄도 같다, §8-7-4).
    GroupRow(dividerInset = if (isLast) null else AingDimens.cardPadding + 40.dp + AingDimens.space3, minHeight = AingDimens.rowHeightTwoLine) {
        GroupPhotoIcon(row.photoPath, row.name, 40.dp)
        Column(Modifier.weight(1f).padding(vertical = 6.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            // 〔판 14 출시 전 R19〕 '승인제' 꼬리표는 이름 옆(아이폰 ggl-find 와 같은 자리) — 이름이 남은 폭만 쓰고 길면 말줄임, 꼬리표는 제 폭.
            // 인원 · 시간 줄은 잘리지 않게 다 보인다(전엔 꼬리표가 그 줄 끝에 있어 '승' 한 글자로 눌리거나 인원 글이 잘렸다).
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Text(row.name, style = MaterialTheme.typography.bodyLarge.copy(fontWeight = FontWeight.SemiBold), color = colors.label,
                    maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f, fill = false))
                if (row.approval) GroupBadge(GroupListText.approvalBadge, colors.label2)
            }
            if (row.detail.isNotEmpty()) Text(row.detail, style = MaterialTheme.typography.bodySmall, color = colors.label2)
            row.gameBlocksLine?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = colors.label2, modifier = Modifier.testTag(GroupTags.gameBlocks(row.teamID))) }
            row.notice?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = if (it == GroupListText.requested) colors.accent else colors.danger) }
        }
        Column(horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(2.dp)) {
            when (row.state) {
                PublicGroupRowState.Member -> GroupBadge(GroupListText.memberBadge, colors.working)
                PublicGroupRowState.Requested -> {
                    GroupBadge(GroupListText.waiting, colors.pending)
                    AingButton(GroupListText.cancelRequest, { onCancel(row.teamID) }, Modifier.testTag(GroupTags.cancelRequest(row.teamID)),
                        kind = AingButtonKind.Plain, size = AingButtonSize.Sm, isBusy = row.isCancelling)
                }
                PublicGroupRowState.Joinable, PublicGroupRowState.Joining -> AingButton(
                    if (row.approval) GroupListText.requestShort else GroupListText.joinButton, { onJoin(row.teamID) },
                    Modifier.testTag(GroupTags.join(row.teamID)),
                    kind = AingButtonKind.Tinted, size = AingButtonSize.Sm, isBusy = row.state == PublicGroupRowState.Joining,
                )
            }
        }
        if (reportAvailable && row.reportTargets.isNotEmpty()) {
            val flag = groupReportFlagLabel(row.reportTargets)
            IconButton(onClick = { onReport(row.teamID) }, modifier = Modifier.testTag(GroupTags.report(row.teamID)).semantics { contentDescription = flag }) {
                AingIcon(sf("flag", AppIcon.Flag), null, size = 18.dp, tint = colors.label3)
            }
        }
    }
}
