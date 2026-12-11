// 원본: Sources/check/RummyExitFlow.swift:144 (RummyExitConfirmOverlay) · Sources/check/RummyPanel.swift:611 (RummyConfirmOverlay) @ 1a5eeca6 · 폰 배치는 ios-1017 설계서 §6
//
// 나가기 확인 — 판 중(이 기기가 쥔 판) 기권 · 방장 방 닫기. 묻는 판단과 고른 뒤의 일은 GamesRummyBackState → 스토어 confirmBack 한 곳이고 이 파일은 글자와 단추만 그린다.
// 놀던 기기 · 손님 나가기는 묻지 않으므로 여기 오지 않는다.
package com.yehsung.aingcheck.ui.games.rummy

import androidx.compose.runtime.Composable
import com.yehsung.aingcheck.core.rules.rummy.RummyCloseDecision
import com.yehsung.aingcheck.core.stores.rummy.RummyPhoneText
import com.yehsung.aingcheck.ui.components.kit.ConfirmSheet

/** [decision] = 스토어가 묻는 판단. 묻지 않는 판단이면 아무것도 그리지 않는다. */
@Composable
fun GamesRummyExitDialog(decision: RummyCloseDecision, onKeep: () -> Unit, onConfirm: () -> Unit) {
    val copy = RummyPhoneText.exit(decision) ?: return
    // 〔새 디자인 4단계 · §10 C20〕 가운데 알림창 → 아래 확인 시트(빨강 확인 · 회색 [계속하기]). 문구 · 결과 · 꼬리표 그대로.
    // 끌어 내리기 · 바깥 누름 · 뒤로 = [계속하기](옛 창의 onDismissRequest 와 같은 길 — 스토어 확인이 남지 않는다).
    ConfirmSheet(
        title = copy.title,
        message = copy.detail,
        confirmText = copy.confirm,
        cancelText = RummyPhoneText.keepPlaying,
        onConfirm = onConfirm,
        onDismiss = onKeep,
        confirmTag = GamesRummyTags.EXIT_CONFIRM,
        cancelTag = GamesRummyTags.EXIT_KEEP,
    )
}
