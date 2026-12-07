// 원본: 아이폰 Sources/CheckMobileKit/Games/GamesSoccerScreen.swift(ios-soccer-1206 944fa620) — 연습 판 `.hidesTabBar(for: .miniGamePlay)` ·
//   `scenePhase != .active → releaseSoccerButtons() · practice.pause()` · `onDisappear → bumpSoccerScreenDidDisappear()`(단추 놓기 · 정지).
//
// 아잉 박치기 축구 화면의 Android 껍데기(본문은 ui/games/bumpsoccer BumpSoccerScreen). 셸이 Dest.BumpSoccer 자리에 둔다.
// 이 껍데기가 Android 에서만 아는 셋을 잇는다:
//   ① 장면 수명 — Activity ON_PAUSE(앱 전환 · 잠금 · 다중 창) · 창 초점 잃음(알림 창 · 전원 메뉴) · 화면 떠남 → 단추 놓고 정지(돌아오면 [이어하기] → 3-2-1).
//   ② 시스템 뒤로 가기 — 판이 있으면 머리 [‹ 게임] 과 같은 길(연습을 접고 게임 탭으로 — 연습은 잃을 것이 없어 묻지 않는다). 로비는 셸 기본(쌓인 화면 내리기).
//   ③ 탭 막대 — 판이 있으면 숨긴다(셸 표 ShellTabBarRules 의 Dest.BumpSoccer 줄이 이 알림을 읽는다). 떠날 때 거짓으로 돌린다.
package com.yehsung.aingcheck.android.screens.games.bumpsoccer

import androidx.activity.compose.BackHandler
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerPracticeModel
import com.yehsung.aingcheck.ui.games.bumpsoccer.BumpSoccerArt
import com.yehsung.aingcheck.ui.games.bumpsoccer.BumpSoccerScreen
import com.yehsung.aingcheck.ui.games.minigame.rememberMiniGameArt
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.drop

/** 박치기 축구 화면(셸 목적지 Dest.BumpSoccer). [model] · [art] 는 앱에 하나(AppScreens) — 화면을 떠났다 와도 정지한 판이 남는다. */
@Composable
fun BumpSoccerRoute(
    model: BumpSoccerPracticeModel,
    art: BumpSoccerArt,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
    onTabBarHidden: (Boolean) -> Unit = {},
) {
    BumpSoccerSceneLifecycle(model)
    val playing = model.isActive
    BackHandler(enabled = playing) { BumpSoccerBackPlan.systemBack(model, onBack) }
    LaunchedEffect(playing) { onTabBarHidden(playing) }
    DisposableEffect(model) {
        onDispose {
            model.sceneWillResignActive()
            onTabBarHidden(false)
        }
    }
    BumpSoccerScreen(
        model = model,
        art = art,
        // 미니게임 공통 옆모습(없으면 판이 벡터 아잉을 그린다) — 다른 미니게임과 같은 한 벌.
        me = rememberMiniGameArt().flappySide,
        onBack = onBack,
        modifier = modifier,
    )
}

/** 시스템 뒤로 가기 길(시험이 직접 부른다). 판이 있으면 머리 [‹ 게임] 과 같다 — 연습을 접고 나간다. 로비에서는 BackHandler 가 꺼져 셸이 내린다. */
object BumpSoccerBackPlan {
    fun systemBack(model: BumpSoccerPracticeModel, onBack: () -> Unit) {
        if (!model.isActive) {
            onBack()
            return
        }
        model.quit()
        onBack()
    }
}

/**
 * ON_PAUSE(iOS .inactive — 앱 전환 · 잠금 · 다중 창) → 단추 놓고 정지. 관찰자가 모델을 바로 부른다(멈춘 Activity 엔 다음 프레임이 안 온다).
 * 창 초점도 같은 문이다(알림 창 · 전원 메뉴 · 시스템 대화상자는 Activity 를 RESUMED 로 둔 채 입력만 가져가 판이 사람 없이 흐른다 — MiniGameRoute 와 같은 셈).
 * 돌아와도 저절로 풀지 않는다 — [이어하기] → 3-2-1(아이폰과 같다). 첫 초점 값은 변화가 아니다.
 */
@Composable
private fun BumpSoccerSceneLifecycle(model: BumpSoccerPracticeModel) {
    val owner = LocalLifecycleOwner.current
    DisposableEffect(owner, model) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_PAUSE) model.sceneWillResignActive()
        }
        owner.lifecycle.addObserver(observer)
        onDispose { owner.lifecycle.removeObserver(observer) }
    }
    val window = LocalWindowInfo.current
    LaunchedEffect(window, model) {
        snapshotFlow { window.isWindowFocused }.drop(1).distinctUntilChanged().collect { focused ->
            if (!focused) model.sceneWillResignActive()
        }
    }
}
