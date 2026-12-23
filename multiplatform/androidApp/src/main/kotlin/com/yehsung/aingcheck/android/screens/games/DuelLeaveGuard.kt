// 〔판 16 · 12-18 3번 · 대표 #d_hUCVFoSoK4by〕 1:1 테트리스 · 길건너 · 알까기 껍데기가 함께 쓰는 뒤로 가기 문지기.
// 판이 흐르는 동안([live])에는 시스템 뒤로 가기(가장자리 쓸기 포함)와 화면 머리의 뒤로 단추가 모두 '나가면 져요' 시트를 먼저 띄운다.
// [나가기]를 눌러야 예전처럼 떠난다. 판이 끝나거나 아직 준비 단계면 묻지 않고 그대로 떠난다.
package com.yehsung.aingcheck.android.screens.games

import androidx.activity.compose.BackHandler
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import com.yehsung.aingcheck.ui.games.duel.DuelLeaveSheet

/** 화면에 넘길 뒤로 가기(판이 흐르면 묻는다)를 돌려준다. */
@Composable
fun rememberDuelLeaveGuard(live: Boolean, onBack: () -> Unit): () -> Unit {
    var asking by rememberSaveable { mutableStateOf(false) }
    LaunchedEffect(live) { if (!live) asking = false }
    BackHandler(enabled = live && !asking) { asking = true }
    if (asking) {
        DuelLeaveSheet(
            onLeave = {
                asking = false
                onBack()
            },
            onDismiss = { asking = false },
        )
    }
    return { if (live) asking = true else onBack() }
}
