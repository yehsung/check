// 계약: server-contract.md §3-2 team_preview · team_join · team_request_cancel · §13-2 ◇39 · §13-7 (g1) · WBS WP-07 '코드 들어가기 시트'(정규화 → team_preview →
//       '그룹 <이름> · N명 · 주 N시간' → team_join · 상태 문구 · requested + [요청 거두기]) · 가정 A-27
// 〔판 10 · WP-07〕 코드로 들어가기 시트(지금 탭 그래프의 전체 화면 — 링크 · 목록 화면 코드 칸이 코드를 채워 연다). 판정 · 왕복은 [GroupJoinStore].
package com.yehsung.aingcheck.ui.screens.groups

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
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
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.groups.GroupJoinOutcome
import com.yehsung.aingcheck.core.stores.groups.GroupJoinRules
import com.yehsung.aingcheck.core.stores.groups.GroupJoinStore
import com.yehsung.aingcheck.core.stores.groups.GroupListText
import com.yehsung.aingcheck.core.wire.models.GroupJoinPolicy
import com.yehsung.aingcheck.core.wire.models.GroupPreview
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.screens.session.kit.AingButton
import com.yehsung.aingcheck.ui.screens.session.kit.AingButtonKind
import com.yehsung.aingcheck.ui.screens.session.kit.AingButtonSize
import com.yehsung.aingcheck.ui.screens.session.kit.AingCard
import com.yehsung.aingcheck.ui.screens.session.kit.GroupRow
import com.yehsung.aingcheck.ui.screens.session.kit.InlineNotice
import com.yehsung.aingcheck.ui.screens.session.kit.InsetGroup
import com.yehsung.aingcheck.ui.screens.session.kit.LoadingRow
import com.yehsung.aingcheck.ui.screens.session.kit.NoticeKind
import com.yehsung.aingcheck.ui.screens.session.kit.READABLE_WIDTH
import com.yehsung.aingcheck.ui.screens.session.kit.sf
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme

/** 결과 칸 그리기 값. [teamID] 가 있으면 [그룹 보기](들어옴 · 이미 듦). */
data class GroupJoinResultModel(val message: String, val positive: Boolean, val canCancel: Boolean, val openTeamID: String?)

object GroupJoinSheetRules {
    fun result(outcome: GroupJoinOutcome?, message: String?): GroupJoinResultModel? {
        if (outcome == null || message == null) return null
        return GroupJoinResultModel(
            message = message,
            positive = GroupJoinRules.isPositive(outcome),
            canCancel = outcome is GroupJoinOutcome.Requested && outcome.teamID != null,
            openTeamID = when (outcome) {
                is GroupJoinOutcome.Joined -> outcome.teamID
                is GroupJoinOutcome.AlreadyMember -> outcome.teamID
                else -> null
            },
        )
    }
}

@Composable
fun GroupJoinSheet(store: GroupJoinStore, onClose: () -> Unit, onOpenGroup: (String) -> Unit, modifier: Modifier = Modifier) {
    val gate by store.groups.context.serverGate.stateFlow.collectAsState()
    DisposableEffect(store, gate.groupEntriesOpen) {
        store.appear()
        onDispose { store.close() }
    }
    val code = rememberStoreField(store.code) { store.codeChanged(it) }
    GroupJoinContent(
        open = gate.groupsOpen,
        suspended = gate.isSuspended,
        code = code,
        isChecking = store.isChecking,
        preview = store.preview,
        previewFailure = store.previewFailure,
        canJoin = store.canJoin,
        isJoining = store.isJoining,
        result = GroupJoinSheetRules.result(store.outcome, store.resultMessage),
        isCancelling = store.isCancelling,
        cancelNotice = store.cancelNotice?.let { it.message to it.isError },
        showWork = store.showWork?.let { line -> GroupShowWorkModel(line.text, line.actionTitle, line.isSaving, line.failure) { line.toggle() } },
        onPreview = { store.previewNow() },
        onJoin = { store.join() },
        onCancel = { store.cancelRequest() },
        onClose = onClose,
        onOpenGroup = onOpenGroup,
        modifier = modifier,
    )
}

/** 그리기만(스냅숏이 직접 부른다). */
@Composable
fun GroupJoinContent(
    open: Boolean,
    suspended: Boolean,
    code: TextFieldState,
    isChecking: Boolean,
    preview: GroupPreview?,
    previewFailure: String?,
    canJoin: Boolean,
    isJoining: Boolean,
    result: GroupJoinResultModel?,
    isCancelling: Boolean,
    cancelNotice: Pair<String, Boolean>?,
    showWork: GroupShowWorkModel?,
    onPreview: () -> Unit,
    onJoin: () -> Unit,
    onCancel: () -> Unit,
    onClose: () -> Unit,
    onOpenGroup: (String) -> Unit,
    modifier: Modifier = Modifier,
) {
    val colors = AingTheme.colors
    Column(modifier.fillMaxSize().background(colors.background)) {
        GroupTopBar(GroupListText.joinTitle, onClose, closeIcon = true)
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(bottom = AingDimens.space8), horizontalAlignment = Alignment.CenterHorizontally) {
            Column(
                Modifier.widthIn(max = READABLE_WIDTH).fillMaxWidth().padding(horizontal = AingDimens.sideMargin),
                verticalArrangement = Arrangement.spacedBy(AingDimens.rowSpacing),
            ) {
                if (!open) {
                    GroupsClosedView()
                    return@Column
                }
                if (suspended) {
                    InlineNotice(GroupListText.suspendedEntries, NoticeKind.Warning, Modifier.testTag(GroupTags.SUSPENDED))
                    return@Column
                }
                Text(GroupListText.joinHelp, style = MaterialTheme.typography.bodySmall, color = colors.label2, modifier = Modifier.padding(horizontal = 4.dp))
                InsetGroup {
                    GroupRow(dividerInset = null) {
                        AingIcon(sf("key", AppIcon.Key), null, size = 20.dp, tint = colors.label2)
                        GroupCodeInput(code, GroupListText.codePlaceholder, GroupTags.JOIN_CODE, Modifier.weight(1f), onSubmit = onPreview)
                    }
                }
                when {
                    isChecking -> LoadingRow(GroupListText.checking)
                    preview != null -> AingCard(Modifier.testTag(GroupTags.JOIN_PREVIEW)) {
                        Text(GroupListText.previewLine(preview), style = MaterialTheme.typography.titleMedium, color = colors.label)
                        GroupListText.previewPolicy(preview)?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = colors.label2) }
                    }
                    previewFailure != null -> InlineNotice(previewFailure, NoticeKind.Error)
                }
                if (result == null || !result.positive) {
                    val approval = preview?.joinPolicy == GroupJoinPolicy.approval
                    AingButton(
                        if (approval) GroupListText.requestButton else GroupListText.joinButton, onJoin, Modifier.testTag(GroupTags.JOIN_SUBMIT),
                        size = AingButtonSize.Lg, fillsWidth = true, enabled = canJoin, isBusy = isJoining,
                    )
                }
                result?.let { r ->
                    InlineNotice(r.message, if (r.positive) NoticeKind.Info else NoticeKind.Error, Modifier.testTag(GroupTags.JOIN_RESULT))
                    if (r.canCancel) {
                        AingButton(GroupListText.cancelRequest, onCancel, Modifier.testTag(GroupTags.JOIN_CANCEL),
                            kind = AingButtonKind.Gray, size = AingButtonSize.Md, fillsWidth = true, isBusy = isCancelling)
                    }
                    showWork?.let { GroupShowWorkRow(it.text, it.actionTitle, it.isSaving, it.failure, it.onToggle) }
                    r.openTeamID?.let { id ->
                        AingButton(GroupListText.openGroup, { onOpenGroup(id) }, Modifier.testTag(GroupTags.OPEN_GROUP),
                            kind = AingButtonKind.Gray, size = AingButtonSize.Lg, fillsWidth = true)
                    }
                }
                cancelNotice?.let { (text, isError) -> InlineNotice(text, if (isError) NoticeKind.Error else NoticeKind.Info) }
            }
        }
    }
}
