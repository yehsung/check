// 판 13 — 대표 요청(12-06 #72E864D8): "모바일에서 채팅창 올라왔을때 손으로 드래그 하거나 위에 채팅창 빈곳 누르면 채팅창 내려가게끔".
//
// 1:1 대화와 그룹 대화방의 **글 목록**에 다는 손짓 하나. 키보드가 올라와 있을 때
//   ① 목록을 손가락으로 **아래로** 끌면(지난 글 쪽으로 올려 읽는 손짓) 키보드를 내린다 — 끄는 손짓은 그대로 목록을 움직인다(먹지 않는다).
//      위로 끌기(새 글 쪽)는 내리지 않는다. 아이폰 1:1 의 `.scrollDismissesKeyboard(.interactively)` 와 같은 방향이다.
//   ② 목록의 **빈 곳**을 짧게 누르면 내린다. 말풍선 · 사진 · 얼굴 · 이름 · 단추처럼 스스로 누름을 받는 칸은 그 누름을 먹으므로(한 번 누름 ·
//      길게 눌러 메뉴 · 글자 고르기) 여기서 내리지 않는다 — 그 칸들의 동작이 그대로다. 길게 누른 빈 곳(길게 누르기 시간 넘김)도 내리지 않는다.
// 끌기는 목록이 실제로 움직이기 시작한 뒤(시스템 손가락 오차를 넘은 뒤)의 이동만 센다 — 누르다 살짝 떨린 것은 끌기가 아니다.
// 위로 올려 지난 글 저절로 불러오기(MessagesOlderAutoLoad)는 목록의 자리만 보므로 이 손짓과 겹치지 않는다(키보드가 내려가 목록이 길어지면 같은
// 규칙이 그대로 본다). 내리기 = 입력칸 초점 풀기 + 키보드 숨기기(초점이 남으면 안드로이드가 키보드를 다시 올릴 수 있다).
package com.yehsung.aingcheck.ui.screens.messages

import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.waitForUpOrCancellation
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.nestedscroll.NestedScrollConnection
import androidx.compose.ui.input.nestedscroll.NestedScrollSource
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.unit.dp

/** 대화 목록 손짓으로 키보드 내리기의 수치(세 기기가 같은 말로 맞출 자리). */
object ChatKeyboardDismiss {
    /** 목록이 움직이기 시작한 뒤 아래로 이만큼 끌면 내린다. */
    val DRAG_DISTANCE = 12.dp
}

/**
 * 대화 목록(LazyColumn)의 modifier 에 이어 붙일 손짓. 목록 자신에 달아야 한다 — 끌기는 목록이 보내는 중첩 스크롤로 듣고,
 * 빈 곳 누르기는 목록 안 칸들이 먹지 않은 누름만 듣는다.
 */
@Composable
fun rememberChatKeyboardDismiss(): Modifier {
    val focus = LocalFocusManager.current
    val keyboard = LocalSoftwareKeyboardController.current
    val threshold = with(LocalDensity.current) { ChatKeyboardDismiss.DRAG_DISTANCE.toPx() }
    val dismiss by rememberUpdatedState {
        keyboard?.hide()
        focus.clearFocus()
    }
    val drag = remember(threshold) { DownwardDrag(threshold) { dismiss() } }
    return remember(drag) {
        Modifier
            .pointerInput(drag) {
                awaitEachGesture {
                    awaitFirstDown(requireUnconsumed = false)
                    drag.reset()
                    // 칸이 먹은 누름(말풍선 · 사진 · 얼굴 …)과 목록을 움직인 끌기는 null 이다 — 아무도 안 받은 짧은 누름만 남는다.
                    val up = withTimeoutOrNull(viewConfiguration.longPressTimeoutMillis) { waitForUpOrCancellation() }
                    if (up != null) dismiss()
                }
            }
            .nestedScroll(drag)
    }
}

/** 목록이 보낸 사람 손 끌기 가운데 아래로 간 거리를 한 손짓 안에서 모은다(손가락을 대면 [reset]). */
private class DownwardDrag(private val threshold: Float, private val onDismiss: () -> Unit) : NestedScrollConnection {
    private var travel = 0f
    private var fired = false

    fun reset() {
        travel = 0f
        fired = false
    }

    override fun onPreScroll(available: Offset, source: NestedScrollSource): Offset {
        // 중첩 스크롤의 y 는 손가락이 움직인 쪽이다(뒤집힌 목록이어도 아래로 끌면 +).
        if (source == NestedScrollSource.UserInput && !fired) {
            travel = (travel + available.y).coerceAtLeast(0f)
            if (travel >= threshold) {
                fired = true
                onDismiss()
            }
        }
        return Offset.Zero
    }
}
