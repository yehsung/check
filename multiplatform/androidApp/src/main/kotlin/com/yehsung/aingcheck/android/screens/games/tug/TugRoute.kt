// 원본: 아이폰 GamesTugScreen.swift(같은 갈래 · 아직 출시 전) · 맥 TugPanel.swift @ feat/aing-tug — Android
//
// 아잉 줄다리기 화면의 Android 껍데기(본문은 ui/games/tug GamesTugScreen). 셸이 Dest.Tug 자리에 둔다.
// 떼어 내기 깃발(`AppConfig.tugEnabled`)이 꺼진 조립은 `games.tug` 가 null 이다 — 입구가 서지 않으니 닿지 않지만, 닿아도 곧바로 물러난다.
// 판돈 대결 신청 · 수락 진입은 **duelsEnabled** 가 켜진 빌드에서만 보인다(연습은 언제나).
package com.yehsung.aingcheck.android.screens.games.tug

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Modifier
import com.yehsung.aingcheck.android.screens.games.minigame.rememberDisplayRefreshHz
import com.yehsung.aingcheck.core.stores.games.GamesStore
import com.yehsung.aingcheck.ui.games.tug.GamesTugScreen

@Composable
fun TugRoute(
    store: GamesStore,
    myUserID: String?,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
    /** 〔판 15〕 새 판 그림(없으면 벡터). */
    art: com.yehsung.aingcheck.ui.games.yuttug.YutTugArt? = null,
) {
    val tug = store.tug
    if (tug == null) {
        LaunchedEffect(Unit) { onBack() }
        return
    }
    GamesTugScreen(
        store = store,
        tug = tug,
        myUserID = myUserID,
        refreshHz = rememberDisplayRefreshHz(),
        modifier = modifier,
        onBack = onBack,
        art = art,
    )
}
