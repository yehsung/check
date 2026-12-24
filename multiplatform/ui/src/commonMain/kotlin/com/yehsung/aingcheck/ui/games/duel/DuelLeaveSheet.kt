// 〔판 16 · 12-18 3번〕 1:1 판을 나가기 전 확인 — 아래 확인 시트(빨강 [나가기] · 회색 [취소]). 아이폰도 같은 글을 시트로 묻는다.
package com.yehsung.aingcheck.ui.games.duel

import com.yehsung.aingcheck.ui.components.kit.NoticeTone
import com.yehsung.aingcheck.ui.components.kit.InlineNotice
import androidx.compose.ui.unit.dp
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.Modifier
import androidx.compose.ui.Alignment
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.runtime.Composable
import com.yehsung.aingcheck.core.stores.games.DuelLeaveText
import com.yehsung.aingcheck.ui.components.kit.ConfirmSheet
import kotlinx.coroutines.delay

object DuelLeaveTags {
    const val LEAVE = "duel-leave-confirm"
    const val CANCEL = "duel-leave-cancel"
    const val RESIGN_FAILED = "duel-resign-failed"
}

@Composable
fun DuelLeaveSheet(onLeave: () -> Unit, onDismiss: () -> Unit) {
    ConfirmSheet(
        title = DuelLeaveText.title,
        message = DuelLeaveText.message,
        confirmText = DuelLeaveText.leave,
        cancelText = DuelLeaveText.cancel,
        onConfirm = onLeave,
        onDismiss = onDismiss,
        confirmTag = DuelLeaveTags.LEAVE,
        cancelTag = DuelLeaveTags.CANCEL,
    )
}

/** [기권]이 서버에 닿지 못했다는 줄이 머무는 시간. */
internal const val RESIGN_NOTICE_MS = 4_000L

/** 〔판 22〕 줄다리기 · 1:1 길건너 판 위: [기권]이 서버에 닿지 못한 까닭 한 줄. 4초 뒤 스스로 걷힌다. */
@Composable
internal fun BoxScope.ResignFailedLine(notice: String?, onClear: () -> Unit) {
    if (notice == null) return
    LaunchedEffect(Unit) {
        delay(RESIGN_NOTICE_MS)
        onClear()
    }
    InlineNotice(notice, Modifier.align(Alignment.TopCenter).padding(top = 4.dp, start = 16.dp, end = 16.dp).testTag(DuelLeaveTags.RESIGN_FAILED), tone = NoticeTone.Error)
}

/** 〔판 20〕 탱크 · 축구 1:1 판 위에 얹는 두 가지: 기권 실패 한 줄(머리 바로 아래) · '판을 나갈까요?'. 묻는 사이 판이 끝나면 물음을 걷는다. */
@Composable
internal fun BoxScope.DuelLeaveLayer(notice: String?, asking: Boolean, stillLive: Boolean, onLeave: () -> Unit, onDismiss: () -> Unit) {
    LaunchedEffect(asking, stillLive) { if (asking && !stillLive) onDismiss() }
    if (notice != null) {
        InlineNotice(notice, Modifier.align(Alignment.TopCenter).padding(top = 60.dp, start = 16.dp, end = 16.dp).testTag(DuelLeaveTags.RESIGN_FAILED), tone = NoticeTone.Error)
    }
    if (asking && stillLive) DuelLeaveSheet(onLeave, onDismiss)
}
