// 계약: server-contract.md §3-1 `set_focus_mode(p_on)` · §13-6 A(두 모드) · SF-05 · WBS WP-17 · 가정 A-08("대화 화면 집중 안내에 [끄기]")
//
// 〔판 10 · WP-17〕 내가 집중 중이라 못 보낼 때 입력줄 위(그리고 대화 목록 위)에 서는 한 줄: '집중을 끄면 보낼 수 있어요 [끄기]'. [끄기] 는 스토어
// `setMyFocusMode(false)` 하나(set_focus_mode RPC — profiles PATCH 아님). 세울지는 스토어 판정(`showsFocusOffAction` · `canToggleFocusMode`)이 정한다 —
// 함수가 없는 서버(PGRST202)면 판 7 의 "맥에서 집중을 끄면…" 한 줄로 돌아간다. 거절 · 실패면 같은 자리에 그 이유가 서고 [끄기]는 다시 누를 수 있다.
package com.yehsung.aingcheck.ui.screens.messages

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.messages.MessagesFocusText
import com.yehsung.aingcheck.core.stores.messages.MessagesStore
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.screens.session.kit.AingButton
import com.yehsung.aingcheck.ui.screens.session.kit.AingButtonKind
import com.yehsung.aingcheck.ui.screens.session.kit.AingButtonSize
import com.yehsung.aingcheck.ui.screens.session.kit.noticeLineBreak
import com.yehsung.aingcheck.ui.screens.session.kit.sf
import com.yehsung.aingcheck.ui.theme.AingTheme

object MessagesFocusOffTags {
    const val ROW = "messages-focus-off-row"
    const val BUTTON = "messages-focus-off"

    /** 〔WP-17 검토〕 지금 탭 오른쪽 위 [집중] 단추. */
    const val NOW_BUTTON = "now-focus-mode"
}

/**
 * 〔WP-17 검토〕 지금 탭 오른쪽 위 [집중] 단추(layout-B '오른쪽 위 [집중] 단추(새)' — B안이 §6 가정 A-08 보다 앞선다). 켬/끔만 — 스토어 `setMyFocusMode` 하나
 * (set_focus_mode RPC · profiles PATCH 아님). 서는 때는 설정 스위치와 같은 판정(`showsFocusModeSwitch` — 폰 조립 · 로그인 · 함수 없음(PGRST202) 아님).
 * 섰을 때 내 집중을 한 번 묻고, 값을 모르면 잠근다(지어내지 않는다) · 왕복 동안 도는 표시. 켜짐이면 채운 단추 '집중 중', 꺼짐이면 옅은 단추 '집중'.
 */
@Composable
fun MessagesFocusModeButton(store: MessagesStore, modifier: Modifier = Modifier) {
    if (!store.showsFocusModeSwitch) return
    LaunchedEffect(store) { store.focusButtonDidAppear() }
    val value = store.myFocusMode
    val on = value == true
    AingButton(
        if (on) MessagesFocusText.buttonOn else MessagesFocusText.buttonOff,
        { store.setMyFocusMode(!on) },
        modifier.testTag(MessagesFocusOffTags.NOW_BUTTON).semantics {
            stateDescription = if (on) MessagesFocusText.buttonOn else MessagesFocusText.buttonOff
        },
        kind = if (on) AingButtonKind.Filled else AingButtonKind.Tinted, size = AingButtonSize.Sm,
        enabled = value != null, isBusy = store.isSavingFocusMode, icon = sf("moon.fill", AppIcon.Info),
    )
}

/** '집중을 끄면 보낼 수 있어요 [끄기]'(실패 · 거절이면 그 이유 + [끄기]). 한 줄 높이 — 입력줄이 자라 마지막 말풍선을 덮지 않게 글은 두 줄까지. */
@Composable
fun MessagesFocusOffRow(store: MessagesStore, modifier: Modifier = Modifier) {
    val colors = AingTheme.colors
    val failed = store.focusModeNotice
    Row(
        modifier.fillMaxWidth().background(colors.pending.copy(alpha = 0.12f), RoundedCornerShape(12.dp))
            .padding(start = 12.dp, end = 4.dp, top = 2.dp, bottom = 2.dp).testTag(MessagesFocusOffTags.ROW),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        AingIcon(sf("moon.fill", AppIcon.Info), contentDescription = null, size = 16.dp, tint = if (failed != null) colors.danger else colors.pending)
        Text(
            failed ?: MessagesFocusText.offPrompt, style = MaterialTheme.typography.bodySmall.noticeLineBreak(),
            color = if (failed != null) colors.danger else colors.label, maxLines = 2, modifier = Modifier.weight(1f).padding(vertical = 8.dp),
        )
        AingButton(
            MessagesFocusText.offAction, { store.setMyFocusMode(false) }, Modifier.testTag(MessagesFocusOffTags.BUTTON),
            kind = AingButtonKind.Tinted, size = AingButtonSize.Sm, isBusy = store.isSavingFocusMode,
        )
    }
}
