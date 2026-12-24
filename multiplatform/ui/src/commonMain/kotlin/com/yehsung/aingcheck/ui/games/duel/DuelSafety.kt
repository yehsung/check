// 〔판 10 · WP-05〕 대결 화면의 [신고]·[차단] 입구(SF-11) — 판 화면 · 끝난 판 · 기다리는 방 줄.
// 계약: server-contract.md §3-11 · §13-6 A·J · WBS WP-05 '신고 입구' · 가정 A-25(legacy 는 report_content 만, group 은 + report_target).
//
// 메뉴(⋯)는 **시트만 연다** — 메시지 탭 [ReportBlockMenuButton] 과 같은 약속(차단은 확인을 지나야만 나간다). 신고 시트는 메시지 탭 시트와 같은 모양 ·
// 같은 문구이고 **보내는 길만** 다르다(`submitDuelReport` — group 은 report_target('duel_match'|'duel_room'), legacy 는 report_content).
// 시트는 아래 시트(ModalBottomSheet)로 띄운다 — 목적지로 밀면 대국 화면이 컴포지션에서 빠져 폴링 · 관전이 죽는다(오목 채팅 서랍과 같은 까닭).
package com.yehsung.aingcheck.ui.games.duel

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.input.TextFieldLineLimits
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.text.BlockReportRules
import com.yehsung.aingcheck.core.rules.text.GroupReportRules
import com.yehsung.aingcheck.core.rules.text.BlockReportText
import com.yehsung.aingcheck.core.stores.games.DuelReportRoute
import com.yehsung.aingcheck.core.stores.games.DuelReportTarget
import com.yehsung.aingcheck.core.stores.games.submitDuelReport
import com.yehsung.aingcheck.core.stores.messages.MessagesStore
import com.yehsung.aingcheck.core.stores.messages.blockPeer
import com.yehsung.aingcheck.core.stores.messages.reportOpensFeedbackInstead
import com.yehsung.aingcheck.core.stores.messages.reportSheetDidDisappear
import com.yehsung.aingcheck.core.wire.models.ContentReportReason
import com.yehsung.aingcheck.ui.components.ModalPresenceMark
import com.yehsung.aingcheck.ui.components.ReportDrafts
import com.yehsung.aingcheck.ui.components.rememberReportDraft
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.screens.messages.MessagesBlockConfirmSheet
import com.yehsung.aingcheck.ui.screens.messages.ReportBlockMenuButton
import com.yehsung.aingcheck.ui.screens.messages.SuspendedReportPanel
import com.yehsung.aingcheck.ui.screens.session.kit.AingButton
import com.yehsung.aingcheck.ui.screens.session.kit.AingButtonSize
import com.yehsung.aingcheck.ui.screens.groups.GroupReportDetailArea
import com.yehsung.aingcheck.ui.screens.session.kit.AingTextInput
import com.yehsung.aingcheck.ui.screens.session.kit.GroupRow
import com.yehsung.aingcheck.ui.screens.session.kit.InlineNotice
import com.yehsung.aingcheck.ui.screens.session.kit.InsetGroup
import com.yehsung.aingcheck.ui.screens.session.kit.NoticeKind
import com.yehsung.aingcheck.ui.screens.session.kit.SheetHeader
import com.yehsung.aingcheck.ui.screens.session.kit.sf
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.launch

object DuelSafetyTags {
    const val MENU = "duel-safety-menu"
    const val REPORT_SHEET = "duel-report-sheet"
    const val BLOCK_SHEET = "duel-block-sheet"
    const val REPORT_SUBMIT = "duel-report-submit"
    const val REPORT_ALSO_BLOCK = "duel-report-also-block"
    fun reason(raw: String): String = "duel-report-reason:$raw"
}

/** 지금 띄울 신고 · 차단 대상(화면마다 하나 — 둘이 동시에 서지 않는다). */
@Stable
class DuelSafetyState {
    var report: DuelReportTarget? by mutableStateOf(null)
    var block: DuelReportTarget? by mutableStateOf(null)

    val isShowing: Boolean get() = report != null || block != null

    fun dismiss() {
        report = null
        block = null
    }
}

/** ⋯ 메뉴([신고하기] · [차단하기]) — 시트만 연다. 자기 자신 · 빈 id 는 부르는 쪽이 거른다. */
@Composable
fun DuelSafetyMenu(target: DuelReportTarget, state: DuelSafetyState, modifier: Modifier = Modifier) {
    ReportBlockMenuButton(
        onReport = { state.block = null; state.report = target },
        onBlock = { state.report = null; state.block = target },
        modifier = modifier.testTag(DuelSafetyTags.MENU),
    )
}

/**
 * 신고 · 차단 시트(머티리얼 아래 시트 — 메시지 탭 확성기 지난 글과 같은 껍데기). 어느 자리에 두어도 화면 위로 뜬다(화면 루트 덮개가 필요 없다 —
 * 대결 화면 · 로비의 '기다리는 방' 절이 같은 것을 쓴다). [messages] 가 없으면 아무것도 그리지 않는다(메뉴도 서지 않는 조립).
 * [onBlocked] 는 차단이 나간 뒤(확인을 지남 · '신고하면서 차단') 화면이 할 일 — 예: 그 판의 채팅 끄기.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun DuelSafetySheets(state: DuelSafetyState, messages: MessagesStore?, onBlocked: (String) -> Unit = {}) {
    if (messages == null) return
    val colors = AingTheme.colors
    state.report?.let { target ->
        ModalPresenceMark()
        ModalBottomSheet(
            onDismissRequest = { if (!messages.isSendingReport) state.report = null },
            sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true), containerColor = colors.surface,
        ) {
            DuelReportSheet(
                messages, target,
                onSent = { blocked ->
                    state.report = null
                    if (blocked) onBlocked(target.peerID)
                },
                onClose = { state.report = null },
            )
        }
    }
    state.block?.let { target ->
        ModalPresenceMark()
        ModalBottomSheet(
            onDismissRequest = { state.block = null },
            sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true), containerColor = colors.surface,
        ) {
            MessagesBlockConfirmSheet(
                target.peerName,
                onConfirm = {
                    state.block = null
                    messages.blockPeer(target.peerID)
                    onBlocked(target.peerID)
                },
                onClose = { state.block = null },
                modifier = Modifier.testTag(DuelSafetyTags.BLOCK_SHEET),
            )
        }
    }
}

/**
 * 대결 신고 시트 — 메시지 탭 신고 시트와 같은 모양 · 같은 문구(사유 넷 필수 · 자유 입력 선택 · [신고하면서 차단] 기본 켬 · 24시간 약속 · [신고 보내기]).
 * 보내는 문은 [submitDuelReport] 하나다(모드로 길을 가른다). 성공해야 닫힌다 — 실패하면 쓴 글을 쥔 채 이유 한 줄.
 */
@Composable
fun DuelReportSheet(
    store: MessagesStore,
    target: DuelReportTarget,
    onSent: (blocked: Boolean) -> Unit,
    onClose: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val colors = AingTheme.colors
    val key = "${target.kind}:${target.ref}:${target.peerID}"
    val draft = rememberReportDraft(key)
    var reasonRaw by draft.reason
    val reason = reasonRaw?.let { raw -> ContentReportReason.entries.firstOrNull { it.rawValue == raw } }
    val detail = draft.detail
    var alsoBlock by rememberSaveable(key) { mutableStateOf(true) }
    var noticeMasked by remember(key) { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    DisposableEffect(store) { onDispose { store.reportSheetDidDisappear() } }
    val detailText = detail.text.toString()
    // 〔다듬기 3〕 group 길(report_target)은 그룹 길 신고 한 벌 — 직접 적기는 '기타'일 때만(200자 · 넘치면 보내지 않음). legacy 는 판 9 그대로.
    val groupPath = DuelReportRoute.usesReportTarget(store.context.serverGate.stateFlow.collectAsState().value.isGroupMode)
    val canSubmit = if (groupPath) GroupReportRules.canSubmit(reason, detailText, store.isSendingReport)
    else BlockReportRules.canSubmitReport(reason != null, detailText, store.isSendingReport)

    fun close() {
        if (!store.isSendingReport) onClose()
    }

    fun submit() {
        val blocked = alsoBlock
        noticeMasked = false
        scope.launch {
            val sent = ReportDrafts.sending(key) { store.submitDuelReport(target, reason, detail.text.toString(), blocked) }
            if (sent) onSent(blocked)
        }
    }

    Column(modifier.fillMaxWidth().background(colors.surface).testTag(DuelSafetyTags.REPORT_SHEET)) {
        SheetHeader(BlockReportText.reportTitle, ::close, enabled = !store.isSendingReport)
        Column(
            Modifier.verticalScroll(rememberScrollState()).padding(horizontal = AingDimens.sideMargin).padding(top = 8.dp, bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(AingDimens.rowSpacing),
        ) {
            // 〔판 10 · WP-17〕 정지된 계정은 신고 대신 제보 탭(메시지 신고 시트와 같은 판).
            store.context.serverGate.stateFlow.collectAsState().value
            if (store.reportOpensFeedbackInstead) {
                SuspendedReportPanel(onClose)
                return@Column
            }
            Text(BlockReportText.reportLede(target.peerName), style = MaterialTheme.typography.bodyMedium, color = colors.label, modifier = Modifier.padding(horizontal = 4.dp))
            Header(BlockReportText.reportReasonHeader)
            InsetGroup(Modifier.background(colors.background, RoundedCornerShape(AingDimens.groupRadius))) {
                val reasons = ContentReportReason.entries
                reasons.forEachIndexed { index, value ->
                    val isSelected = reason == value
                    GroupRow(
                        Modifier
                            .clickable(enabled = !store.isSendingReport, role = Role.RadioButton) {
                                reasonRaw = value.rawValue
                                noticeMasked = true
                            }
                            .semantics { selected = isSelected }
                            .testTag(DuelSafetyTags.reason(value.rawValue)),
                        dividerInset = if (index == reasons.size - 1) null else AingDimens.cardPadding,
                    ) {
                        Text(value.label, style = MaterialTheme.typography.bodyLarge, color = colors.label, modifier = Modifier.weight(1f))
                        AingIcon(
                            if (isSelected) sf("checkmark.circle.fill", AppIcon.CheckCircleFill) else sf("circle", AppIcon.Circle), null,
                            size = 22.dp, tint = if (isSelected) colors.accent else colors.label3,
                        )
                    }
                }
            }
            if (groupPath) {
                GroupReportDetailArea(reason, detail, enabled = !store.isSendingReport)
            } else {
                Header(BlockReportText.reportDetailHeader)
                AingTextInput(
                    detail, BlockReportText.reportDetailPlaceholder,
                    Modifier.fillMaxWidth().heightIn(min = 110.dp).background(colors.fill, RoundedCornerShape(AingDimens.innerRadius)).padding(12.dp),
                    lineLimits = TextFieldLineLimits.MultiLine(minHeightInLines = 3, maxHeightInLines = 8),
                    enabled = !store.isSendingReport,
                )
                BlockReportRules.detailCounterText(detailText)?.let { counter ->
                    Text(counter, style = MaterialTheme.typography.labelMedium,
                        color = if (BlockReportRules.isDetailOverflowing(detailText)) colors.danger else colors.label2,
                        modifier = Modifier.fillMaxWidth().padding(horizontal = 4.dp), textAlign = androidx.compose.ui.text.style.TextAlign.End)
                }
            }
            InsetGroup(Modifier.background(colors.background, RoundedCornerShape(AingDimens.groupRadius))) {
                GroupRow(dividerInset = null, minHeight = AingDimens.rowHeightTwoLine) {
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(BlockReportText.reportAlsoBlock, style = MaterialTheme.typography.bodyLarge, color = colors.label)
                        Text(BlockReportText.reportAlsoBlockDetail, style = MaterialTheme.typography.bodySmall, color = colors.label2)
                    }
                    Switch(alsoBlock, { alsoBlock = it }, enabled = !store.isSendingReport, modifier = Modifier.testTag(DuelSafetyTags.REPORT_ALSO_BLOCK))
                }
            }
            Text(BlockReportText.reviewPromise, style = MaterialTheme.typography.bodySmall, color = colors.label2, modifier = Modifier.padding(horizontal = 4.dp))
            val notice = store.reportNotice
            if (notice != null && !noticeMasked) InlineNotice(notice, NoticeKind.Error)
            AingButton(
                if (store.isSendingReport) BlockReportText.reportSending else BlockReportText.reportSubmit, ::submit,
                Modifier.padding(top = 4.dp).testTag(DuelSafetyTags.REPORT_SUBMIT),
                size = AingButtonSize.Lg, fillsWidth = true, enabled = canSubmit, isBusy = store.isSendingReport,
            )
        }
    }
}

@Composable
private fun Header(title: String) {
    Text(title, style = MaterialTheme.typography.bodySmall, color = AingTheme.colors.label2, modifier = Modifier.padding(horizontal = 4.dp))
}

/** 화면 루트가 쓰는 짧은 판정: 이 사람을 신고 · 차단 대상으로 세울 수 있는가(빈 id · 나 · AI 판 상대는 아니다). */
fun duelSafetyTarget(peerID: String?, peerName: String?, myUserID: String?, make: (String, String) -> DuelReportTarget): DuelReportTarget? {
    val id = peerID?.lowercase()?.takeIf { it.isNotEmpty() && it != "ai" } ?: return null
    if (myUserID != null && id == myUserID.lowercase()) return null
    return make(id, peerName?.takeIf { it.isNotEmpty() } ?: com.yehsung.aingcheck.core.stores.games.GomokuPhoneText.opponentFallbackName)
}

