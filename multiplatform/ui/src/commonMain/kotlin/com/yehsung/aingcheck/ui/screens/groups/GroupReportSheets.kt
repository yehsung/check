// 계약: server-contract.md §3-11 report_target · §13-6 J · §13-7(11-26 '신고는 차단보다 먼저') · 서버 초안 20261127100500_g1_05_social_rpc.sql(report_target)
// 맞춤: 아이폰 1.0.20 GroupReportSheet · GroupPersonSheet(ios-1020-restructure 0227aae8) · restructure-1125/r4/mobile-1126-2344/report-profile-alignment.md
//
// 〔판 10 · 다듬기 3〕 그룹 길 신고 시트 한 벌 — 그룹 이름(공개 찾기 · 순위 리그 줄) · 그룹 대화방 글 · 사람(그룹 사람별 순위 줄)이 같은 것을 쓴다.
//  · 이유는 서버가 받는 넷(1:1 신고와 같은 글자) · '기타'면 직접 적기(200자 — 1:1 과 같은 눈금, 넘치면 보내지 않고 안내 · 자르지 않는다).
//  · [andBlock] 이면 단추가 [신고하고 차단] 이고 그 위에 '신고한 뒤 차단해요 · …' — 차단은 부르는 쪽이 **신고가 받아들여진 뒤에만** 한다.
//  · 정지된 계정은 이유 · 입력 대신 제보 탭 안내(WP-17 [SuspendedReportPanel]).
// 사람 시트([GroupPersonSheet])는 단추만 세운다 — 무엇을 부를지는 부르는 쪽(순위 사람별 절)이 정한다. 차단은 1:1 확인 시트를 지나야만 나간다.
package com.yehsung.aingcheck.ui.screens.groups

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.input.TextFieldLineLimits
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.text.BlockReportText
import com.yehsung.aingcheck.core.rules.text.GroupReportRules
import com.yehsung.aingcheck.core.rules.text.GroupReportTarget
import com.yehsung.aingcheck.core.stores.groups.GroupListText
import com.yehsung.aingcheck.core.stores.groups.GroupPhotoText
import com.yehsung.aingcheck.core.rules.text.GroupReportText
import com.yehsung.aingcheck.core.wire.models.ContentReportReason
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.screens.messages.SuspendedReportPanel
import com.yehsung.aingcheck.ui.screens.session.kit.AingButton
import com.yehsung.aingcheck.ui.screens.session.kit.AingButtonKind
import com.yehsung.aingcheck.ui.screens.session.kit.AingButtonSize
import com.yehsung.aingcheck.ui.screens.session.kit.AingTextInput
import com.yehsung.aingcheck.ui.screens.session.kit.GroupRow
import com.yehsung.aingcheck.ui.screens.session.kit.InlineNotice
import com.yehsung.aingcheck.ui.screens.session.kit.InsetGroup
import com.yehsung.aingcheck.ui.screens.session.kit.NoticeKind
import com.yehsung.aingcheck.ui.screens.session.kit.SheetHeader
import com.yehsung.aingcheck.ui.screens.session.kit.sf
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme

object GroupReportTags {
    const val SHEET = "group-report-sheet"

    // 〔판 13 · 그룹 사진〕 '무엇을 신고할까요?' 고르기
    const val TARGET_SHEET = "group-report-target-sheet"
    const val TARGET_NAME = "group-report-target-name"
    const val TARGET_PHOTO = "group-report-target-photo"
    const val DETAIL = "group-report-detail"
    const val COUNTER = "group-report-counter"
    const val OVERFLOW = "group-report-overflow"
    const val AND_BLOCK_NOTE = "group-report-and-block-note"
    const val SUBMIT = "group-report-submit"
    fun reason(raw: String): String = "group-report-reason:$raw"

    const val PERSON_SHEET = "group-person-sheet"
    const val PERSON_MESSAGE = "group-person-message"
    const val PERSON_REPORT = "group-person-report"
    const val PERSON_BLOCK = "group-person-block"
    const val PERSON_REPORT_AND_BLOCK = "group-person-report-and-block"
}

/**
 * 그룹 길 신고 시트. [onSubmit] 은 고른 이유와 직접 적기 원문을 받는다 — 보낼 값(‘기타’일 때만 · 빈 글 null)은 스토어가 [GroupReportRules] 로 고른다.
 * 성공하면 부르는 쪽이 시트를 닫는다(실패면 [notice] 를 쥔 채 열려 있다 — 쓴 글이 사라지지 않게).
 */
@Composable
fun GroupReportSheet(
    title: String,
    isSending: Boolean,
    notice: String?,
    onSubmit: (ContentReportReason, String) -> Unit,
    onClose: () -> Unit,
    modifier: Modifier = Modifier,
    lede: String? = null,
    quote: String? = null,
    andBlock: Boolean = false,
    suspended: Boolean = false,
    key: String = title,
) {
    val colors = AingTheme.colors
    var reasonRaw by rememberSaveable(key) { mutableStateOf<String?>(null) }
    val reason = reasonRaw?.let { raw -> GroupReportRules.reasons.firstOrNull { it.rawValue == raw } }
    val detail = rememberTextFieldState()
    // 이유를 다시 고르면 지난 거절 한 줄은 더 이상 참이 아니다 — 다음 보내기까지 가린다(1:1 신고 시트와 같은 약속).
    var noticeMasked by remember(key) { mutableStateOf(false) }
    val detailText = detail.text.toString()
    val canSubmit = GroupReportRules.canSubmit(reason, detailText, isSending)

    fun close() {
        if (!isSending) onClose()
    }

    Column(modifier.fillMaxWidth().background(colors.surface).testTag(GroupReportTags.SHEET)) {
        SheetHeader(title, ::close, enabled = !isSending)
        Column(
            Modifier.verticalScroll(rememberScrollState()).padding(horizontal = AingDimens.sideMargin).padding(top = 8.dp, bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(AingDimens.rowSpacing),
        ) {
            if (suspended) {
                SuspendedReportPanel(onClose)
                return@Column
            }
            quote?.let {
                Text(it, style = MaterialTheme.typography.bodyMedium.copy(fontWeight = FontWeight.SemiBold), color = colors.label, maxLines = 3,
                    modifier = Modifier.padding(horizontal = 4.dp))
            }
            lede?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = colors.label2, modifier = Modifier.padding(horizontal = 4.dp)) }
            Text(BlockReportText.reportReasonHeader, style = MaterialTheme.typography.bodySmall, color = colors.label2, modifier = Modifier.padding(horizontal = 4.dp))
            InsetGroup(Modifier.background(colors.background, RoundedCornerShape(AingDimens.groupRadius))) {
                val reasons = GroupReportRules.reasons
                reasons.forEachIndexed { index, value ->
                    val isSelected = reason == value
                    GroupRow(
                        Modifier
                            .clickable(enabled = !isSending, role = Role.RadioButton) {
                                reasonRaw = value.rawValue
                                noticeMasked = true
                            }
                            .semantics { selected = isSelected }
                            .testTag(GroupReportTags.reason(value.rawValue)),
                        dividerInset = if (index == reasons.size - 1) null else AingDimens.cardPadding,
                    ) {
                        Text(GroupReportRules.label(value), style = MaterialTheme.typography.bodyLarge, color = colors.label, modifier = Modifier.weight(1f))
                        AingIcon(
                            if (isSelected) sf("checkmark.circle.fill", AppIcon.CheckCircleFill) else sf("circle", AppIcon.Circle), null,
                            size = 22.dp, tint = if (isSelected) colors.accent else colors.label3,
                        )
                    }
                }
            }
            GroupReportDetailArea(reason, detail, enabled = !isSending)
            if (andBlock) {
                Text(GroupReportText.reportAndBlockNote, style = MaterialTheme.typography.bodySmall, color = colors.label2,
                    modifier = Modifier.padding(horizontal = 4.dp).testTag(GroupReportTags.AND_BLOCK_NOTE))
            }
            if (notice != null && !noticeMasked) InlineNotice(notice, NoticeKind.Error)
            AingButton(
                when {
                    isSending -> GroupReportText.sending
                    andBlock -> GroupReportText.reportAndBlock
                    else -> GroupReportText.send
                },
                {
                    val picked = reason ?: return@AingButton
                    noticeMasked = false
                    onSubmit(picked, detail.text.toString())
                },
                Modifier.padding(top = 4.dp).testTag(GroupReportTags.SUBMIT),
                kind = AingButtonKind.Destructive, size = AingButtonSize.Lg, fillsWidth = true, enabled = canSubmit, isBusy = isSending,
            )
        }
    }
}

/**
 * 〔판 13 · 그룹 사진 CONTRACT §2-6 · §8-2-3〕 '무엇을 신고할까요?' 고르기 걸음 — [그룹 이름] · [그룹 사진] 두 줄. 같은 시트 안에서 걸음만 바뀐다
 * (부르는 쪽이 고른 [GroupReportTarget] 의 시트로 바꿔 그린다). 사진 줄 표지는 말을 숨긴다(줄 글이 이미 "그룹 사진" — CONTRACT §8-3-5).
 */
@Composable
fun GroupReportTargetSheet(name: String, photoPath: String?, onPick: (GroupReportTarget) -> Unit, onClose: () -> Unit, modifier: Modifier = Modifier) {
    val colors = AingTheme.colors
    Column(modifier.fillMaxWidth().background(colors.surface).testTag(GroupReportTags.TARGET_SHEET)) {
        SheetHeader(GroupPhotoText.reportPickTitle, onClose)
        Column(Modifier.padding(horizontal = AingDimens.sideMargin).padding(top = 8.dp, bottom = 24.dp)) {
            InsetGroup(Modifier.background(colors.background, RoundedCornerShape(AingDimens.groupRadius))) {
                GroupRow(
                    Modifier.clickable(role = Role.Button) { onPick(GroupReportTarget.Name) }.testTag(GroupReportTags.TARGET_NAME),
                ) {
                    AingIcon(AppIcon.Flag, null, size = 22.dp, tint = colors.label2)
                    Text(GroupPhotoText.reportPickName, style = MaterialTheme.typography.bodyLarge, color = colors.label, modifier = Modifier.weight(1f))
                    AingIcon(AppIcon.ChevronRight, null, size = 18.dp, tint = colors.label3)
                }
                GroupRow(
                    Modifier.clickable(role = Role.Button) { onPick(GroupReportTarget.Photo) }.testTag(GroupReportTags.TARGET_PHOTO),
                    dividerInset = null,
                ) {
                    GroupPhotoIcon(photoPath, name, 32.dp)
                    Text(GroupPhotoText.reportPickPhoto, style = MaterialTheme.typography.bodyLarge, color = colors.label, modifier = Modifier.weight(1f))
                    AingIcon(AppIcon.ChevronRight, null, size = 18.dp, tint = colors.label3)
                }
            }
        }
    }
}

/**
 * 〔판 13 · 그룹 사진〕 그룹 신고 시트 한 벌(고르기 걸음 → 이름 · 사진 시트). 공개 찾기 · 리그 · 그룹 설정 세 자리가 같이 쓴다 — 글자 · 순서가 같게.
 * [step] = `"pick"` · `team_name` · `team_photo`. 이름 시트 글자는 지금 그대로([GroupListText.reportTitle] · [GroupListText.reportBody]),
 * 사진 시트는 "그룹 사진을 신고할까요?". quote 는 두 시트 모두 그 자리의 이름 글자다.
 */
@Composable
fun GroupReportFlowSheet(
    step: String,
    teamID: String,
    quoteName: String,
    photoPath: String?,
    isSending: Boolean,
    notice: String?,
    suspended: Boolean,
    onStep: (String) -> Unit,
    onSubmit: (kind: String, ContentReportReason, String) -> Unit,
    onClose: () -> Unit,
) {
    when (val target = GroupReportTarget.ofKind(step)) {
        null -> GroupReportTargetSheet(quoteName, photoPath, onPick = { onStep(it.kind) }, onClose = onClose)
        else -> {
            val photo = target == GroupReportTarget.Photo
            GroupReportSheet(
                title = if (photo) GroupPhotoText.reportPhotoTitle else GroupListText.reportTitle,
                isSending = isSending,
                notice = notice,
                quote = "‘$quoteName’",
                lede = if (photo) GroupPhotoText.reportPhotoBody else GroupListText.reportBody,
                suspended = suspended,
                key = "${target.kind}:$teamID",
                onSubmit = { reason, detail -> onSubmit(target.kind, reason, detail) },
                onClose = onClose,
            )
        }
    }
}

/** 깃발 읽는 말: 고를 것이 둘 → "그룹 신고", 사진 하나 → "그룹 사진 신고", 이름 하나 → 지금 그대로 "그룹 이름 신고". */
fun groupReportFlagLabel(targets: List<GroupReportTarget>): String = when {
    targets.size >= 2 -> GroupPhotoText.reportFlagGroup
    targets.singleOrNull() == GroupReportTarget.Photo -> GroupPhotoText.reportFlagPhoto
    else -> GroupListText.reportName
}

/** 처음 걸음: 둘이면 고르기, 하나면 바로 그 시트. */
fun groupReportFirstStep(targets: List<GroupReportTarget>): String? = when {
    targets.isEmpty() -> null
    targets.size >= 2 -> GROUP_REPORT_PICK
    else -> targets.single().kind
}

const val GROUP_REPORT_PICK = "pick"

/**
 * '기타'를 고르면 서는 직접 적기 칸(그룹 길 신고 — 대결 시트의 group 길도 이것을 쓴다). 눈금 'n/200'(1:1 과 같은 유니코드 스칼라 셈) ·
 * 넘치면 '자세한 내용은 200자까지예요'(단추는 [GroupReportRules.canSubmit] 가 끈다 — 잘라 보내지 않는다). 다른 이유면 아무것도 그리지 않는다.
 */
@Composable
fun GroupReportDetailArea(reason: ContentReportReason?, detail: TextFieldState, enabled: Boolean, modifier: Modifier = Modifier) {
    if (!GroupReportRules.showsDetail(reason)) return
    val colors = AingTheme.colors
    val text = detail.text.toString()
    val overflow = GroupReportRules.overflowNotice(reason, text)
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        AingTextInput(
            detail, GroupReportText.detailPlaceholder,
            Modifier.fillMaxWidth().heightIn(min = 88.dp).background(colors.fill, RoundedCornerShape(AingDimens.innerRadius)).padding(12.dp),
            lineLimits = TextFieldLineLimits.MultiLine(minHeightInLines = 2, maxHeightInLines = 5),
            enabled = enabled,
            tag = GroupReportTags.DETAIL,
        )
        Text(
            GroupReportRules.counterText(text), style = MaterialTheme.typography.labelMedium,
            color = if (overflow != null) colors.danger else colors.label2, textAlign = TextAlign.End,
            modifier = Modifier.fillMaxWidth().padding(horizontal = 4.dp).testTag(GroupReportTags.COUNTER),
        )
        if (overflow != null) InlineNotice(overflow, NoticeKind.Error, Modifier.testTag(GroupReportTags.OVERFLOW))
    }
}

/**
 * 그룹 화면 사람 시트(사람별 순위 줄 — 내 줄 빼고): [메시지 보내기] · [신고] · [차단] · [신고하고 차단](아이폰 1.0.20 GroupPersonSheet).
 * 단추가 null 이면 세우지 않는다. 이 시트는 **아무것도 보내지 않는다** — 차단은 1:1 확인 시트, [신고하고 차단]은 설명이 붙은 신고 시트가 그 확인이다.
 */
@Composable
fun GroupPersonSheet(
    name: String,
    onMessage: () -> Unit,
    onReport: (() -> Unit)?,
    onBlock: (() -> Unit)?,
    onReportAndBlock: (() -> Unit)?,
    onClose: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val colors = AingTheme.colors
    Column(modifier.fillMaxWidth().background(colors.surface).testTag(GroupReportTags.PERSON_SHEET)) {
        SheetHeader(name, onClose)
        Column(
            Modifier.padding(horizontal = AingDimens.sideMargin).padding(top = 8.dp, bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(AingDimens.rowSpacing),
        ) {
            AingButton(
                GroupReportText.sendMessage, onMessage, Modifier.testTag(GroupReportTags.PERSON_MESSAGE),
                size = AingButtonSize.Lg, fillsWidth = true, icon = AppIcon.ChatBubble,
            )
            if (onReport != null || onBlock != null) {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    if (onReport != null) {
                        AingButton(
                            GroupReportText.report, onReport, Modifier.weight(1f).testTag(GroupReportTags.PERSON_REPORT),
                            kind = AingButtonKind.Gray, size = AingButtonSize.Lg, fillsWidth = true,
                        )
                    }
                    if (onBlock != null) {
                        AingButton(
                            GroupReportText.block, onBlock, Modifier.weight(1f).testTag(GroupReportTags.PERSON_BLOCK),
                            kind = AingButtonKind.Gray, size = AingButtonSize.Lg, fillsWidth = true,
                        )
                    }
                }
            }
            if (onReportAndBlock != null) {
                AingButton(
                    GroupReportText.reportAndBlock, onReportAndBlock, Modifier.testTag(GroupReportTags.PERSON_REPORT_AND_BLOCK),
                    kind = AingButtonKind.Destructive, size = AingButtonSize.Lg, fillsWidth = true,
                )
            }
        }
    }
}
