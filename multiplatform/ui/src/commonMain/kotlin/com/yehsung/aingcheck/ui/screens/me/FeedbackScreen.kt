// 원본: Sources/CheckMobileKit/Me/MeFeedbackView.swift @ 3bd04bd (제보 — 쓰기(종류 · 본문 1000자 · 자동 첨부 안내) + 내가 보낸 제보(상태 · 답장) · 딥링크가 가리킨 제보를 펼쳐 보인다)
//
// 판정은 스토어(W2-c MeStoreFeedback — canSendFeedback · 초안은 전송 성공에서만 비운다 · 새 답장 점)와 와이어 규칙(FeedbackComposer · FeedbackText)이다.
// 이 화면은 그리기와 펼침 상태(저장 상태 — 프로세스가 죽어도 펼친 줄이 돌아온다)만 갖는다. 본문은 사용자가 쓴 글이라 어디에도 적지 않는다.
// 글자 수를 자르지 않는다(조합 중 한글이 깨진다 — E§8). 넘친 초안은 [보내기]가 막는다.
// 〔판 14 · B15 · #d_M2r92tNfmYOb〕 제보 답장을 주고받는 이력: 서버 이어 쓰기 스위치가 꺼져 있으면 지금과 같다(답장 한 줄 · 입력 칸 없음).
// 켜지면(또는 이미 이어 쓴 글이 있으면) 답장 · 내 글을 오래된 것부터 줄로 그리고, 펼친 줄 아래에 [이어 쓰기] 칸을 둔다(판정은 FeedbackThreadRules).
package com.yehsung.aingcheck.ui.screens.me

import androidx.compose.foundation.layout.imePadding
import com.yehsung.aingcheck.ui.screens.session.kit.sf
import org.jetbrains.compose.resources.decodeToImageBitmap
import androidx.compose.runtime.remember
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.size
import androidx.compose.ui.graphics.Color
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.ui.draw.clip
import androidx.compose.ui.layout.ContentScale
import com.yehsung.aingcheck.core.stores.me.removeFeedbackShot
import com.yehsung.aingcheck.core.stores.me.feedbackShotRoom
import com.yehsung.aingcheck.core.stores.me.canEditFeedbackShots
import com.yehsung.aingcheck.core.stores.me.feedbackShotCount
import com.yehsung.aingcheck.core.stores.me.feedbackShotAttachShown
import com.yehsung.aingcheck.core.wire.models.FeedbackShotText
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material3.MaterialTheme
import com.yehsung.aingcheck.ui.components.kit.SegmentedPicker
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.me.MeLoadState
import com.yehsung.aingcheck.core.stores.me.MeStore
import com.yehsung.aingcheck.core.stores.me.MeText
import com.yehsung.aingcheck.core.stores.me.canSendFeedback
import com.yehsung.aingcheck.core.stores.me.MeFeedbackDiagnostics
import com.yehsung.aingcheck.core.stores.me.feedbackAutoAttachNotice
import com.yehsung.aingcheck.core.stores.me.feedbackDidAppear
import com.yehsung.aingcheck.core.stores.me.feedbackDidDisappear
import com.yehsung.aingcheck.core.stores.me.focusedReport
import com.yehsung.aingcheck.core.stores.me.isUnseenReply
import com.yehsung.aingcheck.core.stores.me.loadFeedback
import com.yehsung.aingcheck.core.stores.me.sendFeedback
import com.yehsung.aingcheck.core.stores.me.SuspensionAppeal
import com.yehsung.aingcheck.core.stores.me.startSuspensionAppeal
import com.yehsung.aingcheck.ui.components.kit.InlineNotice as KitInlineNotice
import com.yehsung.aingcheck.ui.components.kit.LocalSuspensionAppeal
import com.yehsung.aingcheck.ui.components.kit.NoticeTone
import com.yehsung.aingcheck.ui.components.kit.SuspensionAppealTags
import com.yehsung.aingcheck.ui.screens.session.kit.noticeLineBreak
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import com.yehsung.aingcheck.core.stores.me.canSendFollowUp
import com.yehsung.aingcheck.core.stores.me.followUpBlockLine
import com.yehsung.aingcheck.core.stores.me.followUpBodyMax
import com.yehsung.aingcheck.core.stores.me.followUpDraft
import com.yehsung.aingcheck.core.stores.me.followUpNotice
import com.yehsung.aingcheck.core.stores.me.isFollowUpComposerShown
import com.yehsung.aingcheck.core.stores.me.sendFeedbackFollowUp
import com.yehsung.aingcheck.core.stores.me.setFollowUpDraft
import com.yehsung.aingcheck.core.stores.me.shownFeedbackThread
import com.yehsung.aingcheck.core.wire.models.FeedbackLineAuthor
import com.yehsung.aingcheck.core.wire.models.FeedbackThread
import com.yehsung.aingcheck.core.wire.models.FeedbackThreadRules
import com.yehsung.aingcheck.core.wire.models.FeedbackThreadText
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.models.FeedbackComposer
import com.yehsung.aingcheck.core.wire.models.FeedbackKind
import com.yehsung.aingcheck.core.wire.models.FeedbackReport
import com.yehsung.aingcheck.core.wire.models.FeedbackText
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.screens.settingscommon.AingButton
import com.yehsung.aingcheck.ui.screens.settingscommon.AingButtonKind
import com.yehsung.aingcheck.ui.screens.settingscommon.AingCard
import com.yehsung.aingcheck.ui.screens.settingscommon.AingChipLabel
import com.yehsung.aingcheck.ui.screens.settingscommon.InlineNotice
import com.yehsung.aingcheck.ui.screens.settingscommon.LoadFailureRow
import com.yehsung.aingcheck.ui.screens.settingscommon.LoadingRow
import com.yehsung.aingcheck.ui.screens.settingscommon.NoticeKind
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenGraphemes
import com.yehsung.aingcheck.ui.screens.settingscommon.SectionTitle
import com.yehsung.aingcheck.ui.theme.AingColors
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch

object FeedbackTags {
    const val LIST = "feedback-list"
    const val EDITOR = "feedback-editor"
    const val SEND = "feedback-send"
    const val COUNTER = "feedback-counter"
    fun kind(kind: FeedbackKind) = "feedback-kind:${kind.rawValue}"
    fun row(id: String) = "feedback-row:$id"
    /** 판 9 — 화면 캡처 줄 · 고르기 · 목록 칩. */
    const val SHOTS = "feedback-shots"
    const val SHOT_PICK = "feedback-shot-pick"
    const val SHOT_CHIP = "feedback-shot-chip"
    /** 판 14 · B15 — 주고받은 줄 · 이어 쓰기 칸 · 입력 · 보내기 · 못 쓰는 까닭 한 줄. */
    fun line(id: Long) = "feedback-line:$id"
    fun followUp(reportID: String) = "feedback-follow-up:$reportID"
    const val FOLLOW_UP_EDITOR = "feedback-follow-up-editor"
    const val FOLLOW_UP_SEND = "feedback-follow-up-send"
    const val FOLLOW_UP_BLOCK = "feedback-follow-up-block"
}

/** 내 제보 목록이 비었을 때의 카드(Swift listContent 의 세 갈래). */
enum class FeedbackEmptyCard { Loading, Failed, Empty }

object FeedbackScreenRules {
    fun emptyCard(state: MeLoadState): FeedbackEmptyCard = when {
        state.isLoading && !state.hasLoaded -> FeedbackEmptyCard.Loading
        state.hasFailed && !state.hasLoaded -> FeedbackEmptyCard.Failed
        else -> FeedbackEmptyCard.Empty
    }

    /** 보냄 성공 · 답장 보냄은 안내(파랑), 그 밖은 경고(앰버). */
    fun noticeKind(notice: String): NoticeKind = if (FeedbackText.isSuccessNotice(notice)) NoticeKind.Info else NoticeKind.Warning

    /** 줄 머리 글자: 종류는 칩이 아니라 시각 앞 글자로(한 카드에 칩 셋이던 것 — w14 비평 29). */
    fun headerLine(report: FeedbackReport, now: SwiftDate): String = "${report.kind.label} · ${FeedbackText.ageText(report.createdAt, now)}"

    /** 펼쳤을 때만 버전 줄(앱 버전이 비면 없음). */
    fun versionLine(report: FeedbackReport, expanded: Boolean): String? {
        val version = report.appVersion
        if (!expanded || version.isNullOrEmpty()) return null
        return MeText.feedbackVersionLine(version, report.osVersion)
    }

    /** 목록 안 몇째 칸으로 스크롤할지(0 = 쓰기 카드 · 1 = 머리 · 2.. = 제보). 가리킨 제보가 목록에 없으면 null(목록이 오면 다시). */
    fun revealIndex(list: List<FeedbackReport>, focusedID: String?): Int? {
        if (focusedID == null) return null
        val index = list.indexOfFirst { it.id == focusedID }
        return if (index < 0) null else index + 2
    }

    /** 〔판 14 · B15〕 펼친 줄 아래 이어 쓰기 자리(칸 또는 못 쓰는 까닭 한 줄)가 있는가 — 스위치가 꺼져 있으면 없다. */
    fun hasFollowUpFooter(store: MeStore, reportID: String): Boolean =
        store.isFollowUpComposerShown(reportID) || store.followUpBlockLine(reportID) != null

    /** 〔판 14 · B15〕 접은 줄에 보일 이력 — 마지막 줄 하나(펼치면 모두). */
    fun visibleLines(thread: FeedbackThread, expanded: Boolean) = if (expanded) thread.lines else thread.lines.takeLast(1)

    /** 펼침 토글(순수 — 저장 상태는 id 목록). */
    fun toggled(expanded: List<String>, id: String): List<String> = if (id in expanded) expanded - id else expanded + id
}

/** 상태 칩 색(뜻 색 — 초록 금지): 미해결 = 앰버 · 진행 = 파랑 · 완료·보류 = 회색. */
private fun statusInk(colors: AingColors, tone: MeText.FeedbackStatusTone) = when (tone) {
    MeText.FeedbackStatusTone.pending -> colors.pending to colors.pendingTint
    MeText.FeedbackStatusTone.accent -> colors.accent to colors.accentTint
    MeText.FeedbackStatusTone.neutral -> colors.label2 to colors.fill
}

@Composable
fun FeedbackScreen(
    store: MeStore,
    scope: CoroutineScope,
    modifier: Modifier = Modifier,
    /** 시스템 사진 고르기를 여는 곳(판 9 — Android 앱 껍데기가 넣는다 · 데스크톱 Windows v1 은 null → 캡처 줄이 없다). */
    onPickShots: (() -> Unit)? = null,
) {
    val colors = AingTheme.colors
    var expanded by rememberSaveable { mutableStateOf(listOf<String>()) }
    val list = rememberLazyListState()
    DisposableEffect(store) {
        store.feedbackDidAppear()
        onDispose { store.feedbackDidDisappear() }
    }
    // 두 계기 — 목록이 새로 왔다(처음 연 화면) · 딥링크·알림이 또 가리켰다(이미 떠 있는 화면, 목록은 그대로일 수 있다).
    LaunchedEffect(store.feedbackList, store.feedbackFocusSerial) {
        val focused = store.focusedReport ?: return@LaunchedEffect
        if (focused.id !in expanded) expanded = expanded + focused.id
        FeedbackScreenRules.revealIndex(store.feedbackList, focused.id)?.let { list.animateScrollToItem(it) }
    }
    // 〔판 16 다음 · A15〕 [이의 신청](안내 줄 옆 · 이 화면 맨 위) 뒤에는 쓰기 칸으로 간다 — 맨 위로 올리고 입력에 초점(한 번 읽고 끈다).
    val appeal = LocalSuspensionAppeal.current
    val editorFocus = remember { FocusRequester() }
    LaunchedEffect(store.feedbackAppealFocusPending) {
        if (!store.feedbackAppealFocusPending) return@LaunchedEffect
        store.feedbackAppealFocusPending = false
        list.animateScrollToItem(0)
        runCatching { editorFocus.requestFocus() }
    }
    val now = store.context.clock.now()
    LazyColumn(
        modifier.fillMaxWidth().background(colors.background).imePadding().testTag(FeedbackTags.LIST),
        state = list,
        contentPadding = PaddingValues(horizontal = AingDimens.sideMargin, vertical = AingDimens.rowSpacing),
        verticalArrangement = Arrangement.spacedBy(AingDimens.rowSpacing),
    ) {
        item(key = "compose") {
            // 맨 위 한 줄은 쓰기 카드와 같은 칸에 둔다(칸 차례 0 = 쓰기 · 1 = 머리 · 2.. = 제보 — revealIndex 가 그대로 맞는다).
            Column(verticalArrangement = Arrangement.spacedBy(AingDimens.rowSpacing)) {
                if (appeal != null) {
                    KitInlineNotice(
                        SuspensionAppeal.feedbackLine, Modifier.testTag(SuspensionAppealTags.FEEDBACK_LINE),
                        tone = NoticeTone.Warning, textStyle = com.yehsung.aingcheck.ui.theme.AingType.type13.noticeLineBreak(),
                        action = SuspensionAppeal.action, onAction = { store.startSuspensionAppeal() },
                    )
                }
                ComposeCard(store, scope, onPickShots, editorFocus)
            }
        }
        item(key = "mine") { SectionTitle(FeedbackText.mineTitle, Modifier.padding(top = 8.dp)) }
        if (store.feedbackList.isEmpty()) {
            item(key = "empty") {
                AingCard {
                    when (FeedbackScreenRules.emptyCard(store.feedbackState)) {
                        FeedbackEmptyCard.Loading -> LoadingRow(FeedbackText.loading)
                        FeedbackEmptyCard.Failed -> LoadFailureRow(FeedbackText.failed, FeedbackText.retry, isRetrying = store.feedbackState.isLoading) {
                            scope.launch { store.loadFeedback() }
                        }
                        FeedbackEmptyCard.Empty -> Text(FeedbackText.mineEmpty, style = MaterialTheme.typography.bodyMedium, color = colors.label2)
                    }
                }
            }
        } else {
            store.feedbackList.forEach { report ->
                item(key = report.id) {
                    FeedbackRow(
                        report = report,
                        now = now,
                        isExpanded = report.id in expanded,
                        isFocused = store.focusedReportID == report.id,
                        isUnseenReply = store.isUnseenReply(report),
                        shotCount = store.feedbackShotCount(report.id),
                        thread = store.shownFeedbackThread(report.id),
                        footer = if (report.id in expanded && FeedbackScreenRules.hasFollowUpFooter(store, report.id)) {
                            { FollowUpFooter(store, scope, report.id) }
                        } else {
                            null
                        },
                        toggle = { expanded = FeedbackScreenRules.toggled(expanded, report.id) },
                    )
                }
            }
        }
    }
}

@Composable
private fun ComposeCard(store: MeStore, scope: CoroutineScope, onPickShots: (() -> Unit)?, editorFocus: FocusRequester) {
    val colors = AingTheme.colors
    AingCard {
        // 〔새 디자인 2단계 · C23〕 세그먼트(M3 테두리형 → 길 알약 + 고른 칸 라벤더 알약).
        SegmentedPicker(
            FeedbackKind.entries.map { it to it.label },
            selection = store.feedbackKind,
            onSelect = { store.feedbackKind = it },
            optionModifier = { Modifier.testTag(FeedbackTags.kind(it)) },
        )
        Box(
            Modifier
                .fillMaxWidth()
                .heightIn(min = 140.dp)
                .background(colors.fill, RoundedCornerShape(AingDimens.innerRadius))
                .padding(13.dp),
        ) {
            BasicTextField(
                value = store.feedbackDraft,
                onValueChange = { store.feedbackDraft = it },
                textStyle = MaterialTheme.typography.bodyLarge.copy(color = colors.label),
                cursorBrush = SolidColor(colors.accent),
                modifier = Modifier.fillMaxWidth().heightIn(min = 114.dp).focusRequester(editorFocus).testTag(FeedbackTags.EDITOR).semantics { contentDescription = "제보 내용" },
            )
            if (store.feedbackDraft.isEmpty()) Text(FeedbackText.placeholder, style = MaterialTheme.typography.bodyLarge, color = colors.label3Text)
        }
        Row(verticalAlignment = Alignment.Top, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(store.feedbackAutoAttachNotice, style = MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.Normal), color = colors.label2, modifier = Modifier.weight(1f))
            Text(
                FeedbackComposer.counterText(store.feedbackDraft, ScreenGraphemes),
                style = MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.Normal),
                color = if (FeedbackComposer.isCounterWarning(store.feedbackDraft, ScreenGraphemes)) colors.pending else colors.label2,
                modifier = Modifier.testTag(FeedbackTags.COUNTER),
            )
        }
        // 화면 캡처(판 9 · 아이폰 1.0.19 — 맥 0.3.86 과 같은 계약 · 최대 3장 · 글이 먼저 가고 그 제보에 붙는다).
        if (onPickShots != null && store.feedbackShotAttachShown) ShotsRow(store, onPickShots)
        store.feedbackNotice?.let { InlineNotice(it, FeedbackScreenRules.noticeKind(it)) }
        AingButton(
            if (store.isSendingFeedback) FeedbackText.sending else FeedbackText.sendAction,
            AingButtonKind.Filled,
            onClick = { scope.launch { store.sendFeedback() } },
            enabled = store.canSendFeedback,
            fillsWidth = true,
            icon = if (store.isSendingFeedback) null else AppIcon.SendFill,
            modifier = Modifier.testTag(FeedbackTags.SEND),
        )
    }
}

@Composable
private fun FeedbackRow(
    report: FeedbackReport,
    now: SwiftDate,
    isExpanded: Boolean,
    isFocused: Boolean,
    isUnseenReply: Boolean,
    shotCount: Int = 0,
    /** 〔판 14 · B15〕 줄 목록으로 그릴 이력(null 이면 지금처럼 답장 한 줄). */
    thread: FeedbackThread? = null,
    /** 〔판 14 · B15〕 펼친 줄 아래 이어 쓰기 자리 — 눌러 접기 영역 **밖**(입력 칸을 누르다 줄이 접히지 않게). */
    footer: (@Composable () -> Unit)? = null,
    toggle: () -> Unit,
) {
    val colors = AingTheme.colors
    val shape = RoundedCornerShape(AingDimens.groupRadius)
    val (ink, tint) = statusInk(colors, MeText.feedbackStatusTone(report.status))
    Column(
        Modifier
            .fillMaxWidth()
            .background(colors.surface, shape)
            .then(if (isFocused) Modifier.border(2.dp, colors.accent, shape) else Modifier),
    ) {
        Column(
            Modifier
                .fillMaxWidth()
                .clickable(role = Role.Button, onClick = toggle)
                .semantics { stateDescription = if (isExpanded) "눌러서 접기" else "눌러서 펼치기" }
                .padding(AingDimens.cardPadding)
                .testTag(FeedbackTags.row(report.id)),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                AingChipLabel(report.status.label, tint = ink, background = tint)
                Text(FeedbackScreenRules.headerLine(report, now), style = MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.Normal), color = colors.label2)
                // 이 제보에 붙은 화면 캡처 수(판 9 — 0 이면 칩이 없다 · 크게 보기는 맥에만).
                if (shotCount > 0) {
                    Box(Modifier.weight(1f))
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(3.dp), modifier = Modifier.testTag(FeedbackTags.SHOT_CHIP)) {
                        AingIcon(sf("photo", AppIcon.Image), contentDescription = null, size = 12.dp, tint = colors.label2)
                        Text(FeedbackShotText.chip(shotCount), style = MaterialTheme.typography.labelSmall, color = colors.label2)
                    }
                }
            }
            Text(
                // 〔판 14 · B49〕 사람 글만 — 기계가 붙인 진단 줄이 내 글처럼 보이지 않게.
                MeFeedbackDiagnostics.userText(report.body),
                style = MaterialTheme.typography.bodyMedium,
                color = colors.label,
                maxLines = if (isExpanded) Int.MAX_VALUE else 3,
                overflow = TextOverflow.Ellipsis,
            )
            FeedbackScreenRules.versionLine(report, isExpanded)?.let {
                Text(it, style = MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.Normal), color = colors.label2)
            }
            if (thread == null) {
                report.reply?.let { reply ->
                    ReplyLine(FeedbackText.replyBlockTitle, AppIcon.ReplyFill, colors.accentLine, isUnseenReply, report.adminNoteAt, reply, now, isExpanded)
                }
            } else {
                // 〔판 14 · B15〕 주고받은 줄(오래된 것부터 · 접으면 마지막 줄만). '새 답장' 표시는 마지막 운영자 줄에.
                val lastAdmin = thread.lines.lastOrNull { it.author == FeedbackLineAuthor.Admin }?.id
                if (!isExpanded && thread.lines.size > 1) {
                    Text(FeedbackThreadText.lineCount(thread.lines.size), style = MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.Normal), color = colors.label2)
                }
                for (line in FeedbackScreenRules.visibleLines(thread, isExpanded)) {
                    val mine = line.author == FeedbackLineAuthor.Reporter
                    ReplyLine(
                        title = if (mine) FeedbackThreadText.mineTitle else FeedbackThreadText.adminTitle,
                        icon = if (mine) AppIcon.PersonFill else AppIcon.ReplyFill,
                        rule = if (mine) colors.label3 else colors.accentLine,
                        isUnseen = !mine && isUnseenReply && line.id == lastAdmin,
                        at = line.createdAt,
                        text = line.body,
                        now = now,
                        isExpanded = isExpanded,
                        modifier = Modifier.testTag(FeedbackTags.line(line.id)),
                    )
                }
            }
        }
        footer?.let { slot ->
            Column(
                Modifier.fillMaxWidth().padding(start = AingDimens.cardPadding, end = AingDimens.cardPadding, bottom = AingDimens.cardPadding),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) { slot() }
        }
    }
}

/** 답장 한 줄(운영자 답 · 내가 이어 쓴 글) — 카드 안 카드(파랑 틴트 상자) 대신 왼쪽 선 하나로 가른다. */
@Composable
private fun ReplyLine(
    title: String,
    icon: AppIcon,
    rule: Color,
    isUnseen: Boolean,
    at: SwiftDate?,
    text: String,
    now: SwiftDate,
    isExpanded: Boolean,
    modifier: Modifier = Modifier,
) {
    val colors = AingTheme.colors
    Row(modifier.fillMaxWidth().height(IntrinsicSize.Min).padding(top = 2.dp)) {
        Box(Modifier.width(3.dp).fillMaxHeight().background(rule, RoundedCornerShape(2.dp)))
        Column(Modifier.padding(start = 12.dp).weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                AingIcon(icon, contentDescription = null, size = 12.dp, tint = colors.label2)
                Text(title, style = MaterialTheme.typography.labelSmall, color = colors.label2)
                if (isUnseen) AingChipLabel(MeText.feedbackReplyBadge, tint = colors.accent)
                Box(Modifier.weight(1f))
                at?.let {
                    Text(FeedbackText.ageText(it, now), style = MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.Normal), color = colors.label2)
                }
            }
            Text(text, style = MaterialTheme.typography.bodyMedium, color = colors.label, maxLines = if (isExpanded) Int.MAX_VALUE else 3, overflow = TextOverflow.Ellipsis)
        }
    }
}

/** 〔판 14 · B15〕 펼친 줄 아래: 못 쓰는 까닭 한 줄 또는 이어 쓰기 칸(글자 수 · 다시 열림 안내 · [이어 쓰기]). 보내기 실패면 글이 남는다. */
@Composable
private fun FollowUpFooter(store: MeStore, scope: CoroutineScope, reportID: String) {
    val colors = AingTheme.colors
    store.followUpBlockLine(reportID)?.let {
        Text(it, style = MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.Normal), color = colors.label2, modifier = Modifier.testTag(FeedbackTags.FOLLOW_UP_BLOCK))
    }
    if (!store.isFollowUpComposerShown(reportID)) return
    val draft = store.followUpDraft(reportID)
    val max = store.followUpBodyMax
    val sending = store.feedbackFollowUpSending == reportID.lowercase()
    Column(verticalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.testTag(FeedbackTags.followUp(reportID))) {
        Box(
            Modifier
                .fillMaxWidth()
                .heightIn(min = 72.dp)
                .background(colors.fill, RoundedCornerShape(AingDimens.innerRadius))
                .padding(13.dp),
        ) {
            BasicTextField(
                value = draft,
                onValueChange = { store.setFollowUpDraft(reportID, it) },
                textStyle = MaterialTheme.typography.bodyMedium.copy(color = colors.label),
                cursorBrush = SolidColor(colors.accent),
                modifier = Modifier.fillMaxWidth().heightIn(min = 46.dp).testTag(FeedbackTags.FOLLOW_UP_EDITOR).semantics { contentDescription = "이어 쓸 내용" },
            )
            if (draft.isEmpty()) Text(FeedbackThreadText.placeholder, style = MaterialTheme.typography.bodyMedium, color = colors.label3Text)
        }
        Row(verticalAlignment = Alignment.Top, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            val reopens = store.feedbackThreads?.thread(reportID)?.reopens == true
            Text(
                if (reopens) FeedbackThreadText.reopensHint else "",
                style = MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.Normal),
                color = colors.label2,
                modifier = Modifier.weight(1f),
            )
            Text(
                FeedbackThreadRules.counterText(draft, max),
                style = MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.Normal),
                color = if (FeedbackThreadRules.codePoints(draft) > max) colors.pending else colors.label2,
            )
        }
        store.followUpNotice(reportID)?.let { InlineNotice(it, NoticeKind.Warning) }
        AingButton(
            if (sending) FeedbackThreadText.sending else FeedbackThreadText.sendAction,
            AingButtonKind.Tinted,
            onClick = { scope.launch { store.sendFeedbackFollowUp(reportID) } },
            enabled = store.canSendFollowUp(reportID),
            fillsWidth = true,
            icon = if (sending) null else AppIcon.SendFill,
            modifier = Modifier.testTag(FeedbackTags.FOLLOW_UP_SEND),
        )
    }
}

/** 캡처 줄: 이름 · n/3 · [이미지 고르기](시스템 사진 고르기 — 권한 창 없음) · 붙인 썸네일(✕ 빼기) · 붙인 동안 늘 보이는 경고 한 줄(아이폰 1.0.19 shotsRow). */
@OptIn(org.jetbrains.compose.resources.ExperimentalResourceApi::class)
@Composable
private fun ShotsRow(store: MeStore, onPick: () -> Unit) {
    val colors = AingTheme.colors
    Column(verticalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.testTag(FeedbackTags.SHOTS)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(FeedbackShotText.rowTitle, style = MaterialTheme.typography.bodyMedium.copy(fontWeight = FontWeight.SemiBold), color = colors.label)
            Text(FeedbackShotText.attachedCount(store.feedbackShots.size), style = MaterialTheme.typography.labelSmall, color = colors.label2)
            Box(Modifier.weight(1f))
            val enabled = store.canEditFeedbackShots && store.feedbackShotRoom > 0
            Row(
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp),
                modifier = Modifier.clickable(enabled = enabled, role = Role.Button, onClick = onPick).padding(4.dp).testTag(FeedbackTags.SHOT_PICK),
            ) {
                AingIcon(sf("photo.on.rectangle", AppIcon.PhotoLibrary), contentDescription = null, size = 16.dp, tint = if (enabled) colors.accent else colors.label3Text)
                Text(FeedbackShotText.pickAction, style = MaterialTheme.typography.bodySmall.copy(fontWeight = FontWeight.SemiBold), color = if (enabled) colors.accent else colors.label3Text)
            }
        }
        if (store.feedbackShots.isEmpty() && !store.feedbackShotPreparing) {
            Text(FeedbackShotText.limitHint, style = MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.Normal), color = colors.label2)
        } else {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                for (shot in store.feedbackShots) {
                    val bitmap = remember(shot.id) { runCatching { shot.jpeg.decodeToImageBitmap() }.getOrNull() }
                    Box(Modifier.size(72.dp, 96.dp).clip(RoundedCornerShape(8.dp)).background(colors.fill)) {
                        if (bitmap != null) androidx.compose.foundation.Image(bitmap, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
                        Box(
                            Modifier.align(Alignment.TopEnd).padding(2.dp).size(26.dp).background(Color.Black.copy(alpha = 0.6f), CircleShape)
                                .clickable(enabled = !store.isSendingFeedback, role = Role.Button) { store.removeFeedbackShot(shot.id) }
                                .semantics { contentDescription = FeedbackShotText.removeAction },
                            contentAlignment = Alignment.Center,
                        ) { AingIcon(AppIcon.Close, contentDescription = null, size = 14.dp, tint = Color.White) }
                    }
                }
                if (store.feedbackShotPreparing) {
                    Box(Modifier.size(72.dp, 96.dp).semantics { contentDescription = FeedbackShotText.preparing }, contentAlignment = Alignment.Center) {
                        androidx.compose.material3.CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp)
                    }
                }
            }
            Text(FeedbackShotText.privacyWarning, style = MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.Normal), color = colors.pending)
        }
    }
}
