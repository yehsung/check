// 원본: 박치기 축구 BumpSoccerRoute(안드로이드 bec63e04) 꼴 · 설계서 tank/SPEC-v0.1.md §7.2~7.3 · §8.2(폰 정지 정책 — 앱 내림 자동 정지 · 그만두기 확정)
//
// 아잉 탱크 화면의 Android 껍데기(본문은 ui/games/tank TankPhoneScreen). 셸이 Dest.Tank 자리에 둔다. Android 에서만 아는 셋을 잇는다:
//   ① 장면 수명 — Activity ON_PAUSE(앱 전환 · 잠금 · 다중 창) · 창 초점 잃음(알림 창 · 전원 메뉴) · 화면 떠남 → 막대 놓고 정지(돌아오면 [이어하기] → 3-2-1).
//   ② 시스템 뒤로 가기 — 판이 돌면 머리 [‹ 게임] 과 같은 길(그때까지 깬 판으로 결과를 확정하고 게임 탭으로 — quittingKeepsTheScore). 아니면 셸 기본.
//   ③ 탭 막대 — 판이 돌면 숨긴다(셸 표 ShellTabBarRules 의 Dest.Tank 줄이 이 알림을 읽는다). 떠날 때 거짓으로 돌린다.
//   ④ 서버 점수 올리기(TankRoundRecorder — 앱에 하나) — 화면을 열면 남은 점수를 밀고, 판이 도는 동안 30초마다 토큰을 살피고(20분 넘으면 갈아 끼움),
//      점수가 올라가면 아래 줄 순위를 다시 받는다(허브 performSubmit 꼬리와 같은 자리).
package com.yehsung.aingcheck.android.screens.games.tank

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
import com.yehsung.aingcheck.core.stores.tank.TankBoardModel
import com.yehsung.aingcheck.core.stores.tank.TankPlayModel
import com.yehsung.aingcheck.ui.games.tank.TankArt
import com.yehsung.aingcheck.ui.games.tank.TankPhoneScreen
import com.yehsung.aingcheck.core.stores.tank.TankRoundRecorder
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.drop

/**
 * 아잉 탱크 화면(셸 목적지 Dest.Tank). [model] · [art] 는 앱에 하나(AppScreens) — 화면을 떠났다 와도 정지한 판이 남는다.
 * [board] = 아래 줄 서버 순위(minigame_board 'tank' — 셸이 미니게임 허브 문맥으로 만든다) · [myUserID] · [isPublic] 은 아이폰 미니게임 화면과 같은 몫.
 */
@Composable
fun TankRoute(
    model: TankPlayModel,
    art: TankArt,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
    onTabBarHidden: (Boolean) -> Unit = {},
    board: TankBoardModel? = null,
    recorder: TankRoundRecorder? = null,
    myUserID: String? = null,
    isPublic: Boolean = true,
) {
    TankSceneLifecycle(model)
    if (recorder != null) TankRecorderHooks(recorder, board, model.isActive)
    val playing = model.isActive
    BackHandler(enabled = playing) { TankBackPlan.systemBack(model, onBack) }
    LaunchedEffect(playing) { onTabBarHidden(playing) }
    DisposableEffect(model) {
        onDispose {
            model.sceneWillResignActive()
            onTabBarHidden(false)
        }
    }
    TankPhoneScreen(model = model, art = art, onBack = onBack, modifier = modifier, board = board, myUserID = myUserID, isPublic = isPublic)
}

/** ④ 서버 점수 올리기 고리. 첫 값은 변화가 아니다(열 때 순위는 화면이 이미 받는다). */
@Composable
private fun TankRecorderHooks(recorder: TankRoundRecorder, board: TankBoardModel?, playing: Boolean) {
    LaunchedEffect(recorder) { recorder.flush() }
    LaunchedEffect(recorder, board) {
        snapshotFlow { recorder.recordedRevision }.drop(1).distinctUntilChanged().collect { board?.refreshAfterSubmit() }
    }
    LaunchedEffect(recorder, playing) {
        while (playing) {
            delay((TankRoundRecorder.KEEPER_INTERVAL_SECONDS * 1000).toLong())
            recorder.keepFresh()
        }
    }
}

/** 시스템 뒤로 가기 길(시험이 직접 부른다). 판이 돌면 머리 [‹ 게임] 과 같다 — 그때까지 깬 판으로 결과를 확정하고 나간다. */
object TankBackPlan {
    fun systemBack(model: TankPlayModel, onBack: () -> Unit) {
        if (model.isActive) model.quit()
        onBack()
    }
}

/**
 * ON_PAUSE → 막대 놓고 정지. 관찰자가 모델을 바로 부른다(멈춘 Activity 엔 다음 프레임이 안 온다). 창 초점도 같은 문이다
 * (알림 창 · 전원 메뉴는 Activity 를 RESUMED 로 둔 채 입력만 가져가 판이 사람 없이 흐른다). 돌아와도 저절로 풀지 않는다. 첫 초점 값은 변화가 아니다.
 */
@Composable
private fun TankSceneLifecycle(model: TankPlayModel) {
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
