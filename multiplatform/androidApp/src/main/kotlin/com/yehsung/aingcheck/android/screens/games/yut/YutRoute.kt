// 원본: 맥 YutPanel.swift @ feat/aing-yut(9c3e0f9f) — Android
//
// 아잉 윷놀이 화면의 Android 껍데기(본문은 ui/games/yut GamesYutScreen). 셸이 Dest.Yut 자리에 둔다.
// 떼어 내기 깃발(`AppConfig.yutEnabled`)이 꺼진 조립은 `games.yut` 가 null 이다 — 입구가 서지 않으니 닿지 않지만, 닿아도 곧바로 물러난다.
// 루비를 걸지 않으므로 판돈 깃발(duelsEnabled)과 상관없이 방 · 초대 · 참가가 보인다.
package com.yehsung.aingcheck.android.screens.games.yut

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Modifier
import com.yehsung.aingcheck.android.screens.games.minigame.rememberReduceMotion
import com.yehsung.aingcheck.core.stores.games.GamesStore
import com.yehsung.aingcheck.ui.games.yut.GamesYutScreen

@Composable
fun YutRoute(
    store: GamesStore,
    myUserID: String?,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
    /** 〔판 15〕 새 판 그림(없으면 벡터). */
    art: com.yehsung.aingcheck.ui.games.yuttug.YutTugArt? = null,
) {
    val yut = store.yut
    if (yut == null) {
        LaunchedEffect(Unit) { onBack() }
        return
    }
    // '애니메이션 삭제' — 윷이 나는 구간을 건너뛰고 결과만 읽게 한다(재생기가 읽을 시간은 남긴다).
    val reduceMotion = rememberReduceMotion()
    LaunchedEffect(yut, reduceMotion) { yut.setReducesMotion(reduceMotion) }
    GamesYutScreen(store = store, yut = yut, myUserID = myUserID, modifier = modifier, onBack = onBack, art = art)
}
