// 〔판 16 · 12-18 3번〕 1:1 판을 나가기 전 확인 — 아래 확인 시트(빨강 [나가기] · 회색 [취소]). 아이폰도 같은 글을 시트로 묻는다.
package com.yehsung.aingcheck.ui.games.duel

import androidx.compose.runtime.Composable
import com.yehsung.aingcheck.core.stores.games.DuelLeaveText
import com.yehsung.aingcheck.ui.components.kit.ConfirmSheet

object DuelLeaveTags {
    const val LEAVE = "duel-leave-confirm"
    const val CANCEL = "duel-leave-cancel"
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
