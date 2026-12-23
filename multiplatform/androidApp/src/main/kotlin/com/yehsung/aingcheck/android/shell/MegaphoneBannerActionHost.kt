// 원본: 없음 — 〔판 15 · 결재 #d_UMZl7FceLmbN · #d_XUlH4NKXHOvx〕 받은 확성기 배너 ··· 에서 고른 신고 · 차단의 시트와 결과 한 줄(SPEC
// .claude/mobile-design-1207/megaphone-report-1212 §2-3 · §3-3 · §5-3). 아이폰은 MegaphoneBannerOverlay 바깥 ZStack 의 .sheet(item:) 자리.
//
// - 시트는 **카드 밖 셸 뿌리**에서 띄운다(카드 안에 달면 배너가 닫히며 시트도 사라진다). 지금 있는 신고 시트([MessagesReportSheet]) ·
//   차단 확인([MessagesBlockConfirmSheet])을 그대로 쓴다 — 지난 확성기 목록(MessagesMegaphoneFeedPage)이 감싸던 꼴 그대로. ModalPresenceMark 가
//   떠 있는 동안 다음 배너를 미룬다.
// - 결과 한 줄은 어느 탭에서든 탭 막대 위 12(C21 토스트 · 3초, 두 줄 4초). 메시지 탭 안에서 같은 글이 또 보이지 않게 스토어 문구는 가져온다(takeBlockNotice).
// - 차단이 성공하면 그 사람의 남은 배너는 코어가 뺀다(MessagesStore.onPeerBlocked → MegaphoneBannerStore.dropSender — 폰 조립).
package com.yehsung.aingcheck.android.shell

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.text.BlockReportText
import com.yehsung.aingcheck.core.stores.messages.MegaphoneBannerAction
import com.yehsung.aingcheck.core.stores.messages.MegaphoneBannerActionTarget
import com.yehsung.aingcheck.core.stores.messages.MessagesStore
import com.yehsung.aingcheck.core.stores.messages.blockPeer
import com.yehsung.aingcheck.core.stores.messages.takeBlockNotice
import com.yehsung.aingcheck.feature.phone.messages.MegaphoneBannerPhoneText
import com.yehsung.aingcheck.ui.components.ModalPresenceMark
import com.yehsung.aingcheck.ui.components.kit.Toast
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.screens.messages.MessagesBlockConfirmSheet
import com.yehsung.aingcheck.ui.screens.messages.MessagesReportSheet
import com.yehsung.aingcheck.ui.screens.messages.MessagesReportTarget
import com.yehsung.aingcheck.ui.screens.session.kit.sf
import com.yehsung.aingcheck.ui.theme.AingMotion
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.first

/** 배너 ··· 에서 고른 일의 셸 상태(시트 하나 · 결과 한 줄). 배너 오버레이가 [pick] 을 부르고, [MegaphoneBannerActionHost] 가 그린다. */
@Stable
class MegaphoneBannerActionState {
    var report: MessagesReportTarget? by mutableStateOf(null)
    var block: MegaphoneBannerActionTarget? by mutableStateOf(null)
    /** 차단 확인을 누른 뒤 결과를 기다리는 사람(이름 — 결과 한 줄에 쓴다). */
    var pendingBlock: MegaphoneBannerActionTarget? by mutableStateOf(null)
    var toast: MegaphoneBannerToast? by mutableStateOf(null)
    private var serial = 0L

    fun pick(action: MegaphoneBannerAction, target: MegaphoneBannerActionTarget) {
        when (action) {
            // 메시지 id 를 알면 '이 메시지를 신고해요' + 보이는 본문 인용(1:1 말풍선 신고와 같은 꼴) · 모르면(푸시로 막 뜸) 사람 신고.
            MegaphoneBannerAction.report -> report = MessagesReportTarget(
                peerID = target.senderID,
                peerName = target.senderName,
                messageID = target.messageID,
                messageBody = if (target.messageID != null) MegaphoneBannerPhoneText.shownBody(target.body) else null,
            )
            MegaphoneBannerAction.block -> block = target
        }
    }

    fun show(text: String, isError: Boolean) {
        serial += 1
        toast = MegaphoneBannerToast(text, isError, serial)
    }
}

data class MegaphoneBannerToast(val text: String, val isError: Boolean, val serial: Long)

object MegaphoneBannerActionTags {
    const val TOAST = "megaphoneBanner.result"
}

/** 결과 한 줄 자리 값(C21 — 두 폰 같음): 탭 막대 위 12 · 막대가 없으면 내비 인셋 위 16 · 3초(두 줄 4초). */
internal object MegaphoneBannerToastMetrics {
    val gapAboveBar = 12.dp
    val gapWithoutBar = 16.dp
    val sideMargin = 16.dp
    /** 한 줄 3초 — 두 줄로 그려지면 4초(SPEC §2-3 · 아이폰과 같은 판정). 줄 수는 글자 수가 아니라 그려진 글(onTextLayout)에서 읽는다. */
    const val ONE_LINE_MS = 3_000L
    fun showMillis(lineCount: Int): Long = if (lineCount > 1) 4_000L else ONE_LINE_MS
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun MegaphoneBannerActionHost(state: MegaphoneBannerActionState, messages: MessagesStore, tabBarShown: Boolean, modifier: Modifier = Modifier) {
    val colors = AingTheme.colors
    state.report?.let { target ->
        ModalPresenceMark()
        ModalBottomSheet(
            onDismissRequest = { if (!messages.isSendingReport) state.report = null },
            sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
            containerColor = colors.surface,
        ) {
            MessagesReportSheet(
                store = messages,
                target = target,
                onSent = {
                    state.report = null
                    // 신고 접수 한 줄은 뿌리가 그린다 — 메시지 탭 안에서 또 보이지 않게 스토어 문구를 가져온다. 함께 차단했으면 차단 성공 뒤 코어가 배너를 뺀다.
                    val (text, isError) = messages.takeBlockNotice() ?: (BlockReportText.reportSentNotice to false)
                    state.show(text, isError)
                },
                onClose = { state.report = null },
            )
        }
    }
    state.block?.let { target ->
        ModalPresenceMark()
        ModalBottomSheet(
            onDismissRequest = { state.block = null },
            sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
            containerColor = colors.surface,
        ) {
            MessagesBlockConfirmSheet(
                peerName = target.senderName,
                onConfirm = {
                    state.block = null
                    state.pendingBlock = target
                    messages.blockPeer(target.senderID)
                },
                onClose = { state.block = null },
            )
        }
    }
    // 차단은 낙관적으로 숨기고 왕복을 띄운다 — 끝나면(차단 중 표시가 풀리면) 성공 · 실패 한 줄.
    state.pendingBlock?.let { target ->
        LaunchedEffect(target) {
            snapshotFlow { messages.blockingPeerID }.first { it == null || !it.equals(target.senderID, ignoreCase = true) }
            val failed = messages.takeBlockNotice()?.takeIf { it.second }
            if (failed != null) state.show(failed.first, isError = true) else state.show(BlockReportText.blockedNotice(target.senderName), isError = false)
            state.pendingBlock = null
        }
    }
    BannerResultToast(state, tabBarShown, modifier)
}

@Composable
private fun BannerResultToast(state: MegaphoneBannerActionState, tabBarShown: Boolean, modifier: Modifier) {
    val toast = state.toast
    var shown by remember { mutableStateOf<MegaphoneBannerToast?>(null) }
    if (toast != null && toast != shown) shown = toast
    // 그려진 줄 수(어느 한 줄의 것인지 serial 로 묶는다). 3초가 지날 때 두 줄이었으면 1초 더 둔다.
    var drawnLines by remember { mutableStateOf<Pair<Long, Int>?>(null) }
    if (toast != null) {
        LaunchedEffect(toast.serial) {
            delay(MegaphoneBannerToastMetrics.ONE_LINE_MS)
            val lines = drawnLines?.takeIf { it.first == toast.serial }?.second ?: 1
            delay(MegaphoneBannerToastMetrics.showMillis(lines) - MegaphoneBannerToastMetrics.ONE_LINE_MS)
            if (state.toast?.serial == toast.serial) state.toast = null
        }
    }
    val navInset = WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()
    val bottom = if (tabBarShown) ShellTabMetrics.reserved(navInset) + MegaphoneBannerToastMetrics.gapAboveBar else navInset + MegaphoneBannerToastMetrics.gapWithoutBar
    AnimatedVisibility(
        visible = toast != null,
        modifier = modifier.padding(start = MegaphoneBannerToastMetrics.sideMargin, end = MegaphoneBannerToastMetrics.sideMargin, bottom = bottom),
        enter = fadeIn(AingMotion.fade(AingMotion.SHORT_MS)),
        exit = fadeOut(AingMotion.fade(AingMotion.SHORT_MS)),
    ) {
        val line = shown ?: return@AnimatedVisibility
        val c = AingTheme.colors
        Toast(
            line.text,
            Modifier
                .testTag(MegaphoneBannerActionTags.TOAST)
                .clickable(interactionSource = remember { MutableInteractionSource() }, indication = null) {
                    if (state.toast?.serial == line.serial) state.toast = null
                }
                .semantics { liveRegion = LiveRegionMode.Polite },
            icon = if (line.isError) sf("exclamationmark.circle", AppIcon.Warning) else sf("checkmark.circle.fill", AppIcon.CheckCircleFill),
            iconTint = if (line.isError) c.danger else c.accent,
            onTextLayout = { drawnLines = line.serial to it.lineCount },
        )
    }
}
