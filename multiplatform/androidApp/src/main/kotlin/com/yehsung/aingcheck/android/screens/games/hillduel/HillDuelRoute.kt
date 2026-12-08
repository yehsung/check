// 원본: Sources/check/CheckHillDuelWindow.swift @ bb540cd4(feat/hill-drive-1206 — 맥 1:1 언덕 창) · 안드로이드 1:1 길건너 껍데기 `CrossyDuelRoute` — Android
//
// 1:1 언덕 드라이브 화면의 Android 껍데기(본문은 ui/games/hillduel GamesHillDuelScreen). 셸이 Dest.HillDuel 자리에 둔다.
// 떼어 내기 깃발(`AppConfig.hillDuelEnabled`)이 꺼진 조립은 `games.hillDuel` 이 null — 닿아도 곧바로 물러난다. 서버 문이 닫혀 있으면(규칙 5)
// 물러나지 않고 로비가 '업데이트 필요' 한 줄을 띄우며 신청 · 수락을 잠근다(진행 중 판은 문과 무관하게 끝까지 — 문을 올렸다고 판 화면을 빼앗지 않는다).
// 이 껍데기만 아는 것 — **장면 수명**(Activity, 프로세스 수명보다 700ms 빠르다):
//  · ON_PAUSE · 창 초점 잃음(알림 창 · 전원 메뉴) → 누르던 페달을 놓고 지금 거리를 곧바로 한 번 보고(코어 sceneWillResignActive).
//  · ON_STOP → 가림 + 곧바로 보고(코어 appDidEnterBackground — 판은 멈추지 않는다: 서버 시계가 흐르고 15초 침묵이면 패).
//  · 다시 ON_START → 가림을 풀고 판 · 로비를 다시 읽는다(코어 appDidBecomeActive). 처음 붙을 때 다시 쏘는 ON_START 는 건너뛴다(화면 수명 효과가 이미 읽는다).
// 시스템 막대(12-07 결정 — 판 화면에서는 상태 표시줄 · 내비 막대 자리도 판처럼 어둡게, 아이폰 판 화면과 같은 느낌): 판 · 결과일 때 셸이 여백을 걷고
//   (ShellSystemBarRules — 판 상태 hillDuelMatch) 이 껍데기가 판 창 색을 막대 뒤까지 깐 뒤 내용에만 막대 몫 inset 을 단다 · 막대 글자는 흰색으로 쥔다.
//   로비는 밝은 화면 그대로(셸 여백 · 화면 모드 글자색).
package com.yehsung.aingcheck.android.screens.games.hillduel

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.systemBars
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import com.yehsung.aingcheck.android.screens.games.minigame.rememberDisplayRefreshHz
import com.yehsung.aingcheck.android.screens.shop.LightSystemBarIcons
import com.yehsung.aingcheck.core.stores.games.GamesStore
import com.yehsung.aingcheck.core.stores.hillduel.HillDuelStore
import com.yehsung.aingcheck.ui.games.hillduel.GamesHillDuelScreen
import com.yehsung.aingcheck.ui.games.hillduel.HillDuelPalette
import com.yehsung.aingcheck.ui.games.minigame.rememberMiniGameArt
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.drop

@Composable
fun HillDuelRoute(
    store: GamesStore,
    myUserID: String?,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val hill = store.hillDuel
    if (hill == null) {
        LaunchedEffect(Unit) { onBack() }
        return
    }
    HillDuelSceneLifecycle(store, hill)
    GamesHillDuelScreen(
        store = store,
        duel = hill,
        myUserID = myUserID,
        refreshHz = rememberDisplayRefreshHz(),
        art = rememberMiniGameArt(),
        modifier = modifier.then(hillDuelSystemBars(inMatch = hill.match != null)),
        onBack = onBack,
    )
}

/**
 * 판 · 결과일 때(로비 아님) 상태 바 · 내비 막대 자리까지 판 창 색을 깔고 내용에만 막대 몫 inset 을 단다 · 막대 글자를 흰색으로 쥔다.
 * 셸은 같은 판 상태로 여백을 걷는다(ShellSystemBarRules · 탭 막대도 숨는다) — 둘이 어긋나면 막대 몫이 두 번(내용이 내려앉음) 또는 0 번(상태 바 밑) 붙는다.
 * 글자색은 셸 Activity 가 쥔다(LightSystemBarIcons → SystemBarIconHost — 창에 직접 쓰면 구성 변경 때 덮인다). 판이 끝나 로비로 접히면 놓는다.
 */
@Composable
internal fun hillDuelSystemBars(inMatch: Boolean): Modifier {
    if (!inMatch) return Modifier
    LightSystemBarIcons(LocalView.current)
    return Modifier.background(HillDuelPalette.window).windowInsetsPadding(WindowInsets.systemBars)
}

/** Activity 수명 → 코어 세 자리. 관찰자가 스토어를 바로 부른다(값으로 넘겨 다음 합성을 기다리면 멈춘 Activity 에는 그 프레임이 안 온다). */
@Composable
private fun HillDuelSceneLifecycle(store: GamesStore, hill: HillDuelStore) {
    val owner = LocalLifecycleOwner.current
    DisposableEffect(owner, hill) {
        var wentBack = false
        val observer = LifecycleEventObserver { _, event ->
            when (event) {
                Lifecycle.Event.ON_PAUSE -> hill.sceneWillResignActive()
                Lifecycle.Event.ON_STOP -> {
                    wentBack = true
                    hill.appDidEnterBackground()
                }
                Lifecycle.Event.ON_START -> if (wentBack) {
                    wentBack = false
                    hill.appDidBecomeActive(screenVisible = store.isHillDuelScreenVisible)
                }
                else -> Unit
            }
        }
        owner.lifecycle.addObserver(observer)
        onDispose { owner.lifecycle.removeObserver(observer) }
    }
    val window = LocalWindowInfo.current
    LaunchedEffect(window, hill) {
        snapshotFlow { window.isWindowFocused }.drop(1).distinctUntilChanged().collect { focused ->
            if (!focused) hill.sceneWillResignActive()
        }
    }
}
