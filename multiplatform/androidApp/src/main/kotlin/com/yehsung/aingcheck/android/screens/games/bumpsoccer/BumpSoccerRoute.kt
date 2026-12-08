// 원본: 아이폰 Sources/CheckMobileKit/Games/GamesSoccerScreen.swift(ios-soccer-1206 944fa620) — 연습 판 `.hidesTabBar(for: .miniGamePlay)` ·
//   `scenePhase != .active → releaseSoccerButtons() · practice.pause()` · `onDisappear → bumpSoccerScreenDidDisappear()`(단추 놓기 · 정지).
//
// 아잉 박치기 축구 화면의 Android 껍데기(본문은 ui/games/bumpsoccer BumpSoccerScreen). 셸이 Dest.BumpSoccer 자리에 둔다.
// 이 껍데기가 Android 에서만 아는 셋을 잇는다:
//   ① 장면 수명 — Activity ON_PAUSE(앱 전환 · 잠금 · 다중 창) · 창 초점 잃음(알림 창 · 전원 메뉴) · 화면 떠남 → 단추 놓고 정지(돌아오면 [이어하기] → 3-2-1).
//   ② 시스템 뒤로 가기 — 판이 있으면 머리 [‹ 게임] 과 같은 길(연습을 접고 게임 탭으로 — 연습은 잃을 것이 없어 묻지 않는다). 로비는 셸 기본(쌓인 화면 내리기).
//   ③ 탭 막대 — 판이 있으면 숨긴다(셸 표 ShellTabBarRules 의 Dest.BumpSoccer 줄이 이 알림을 읽는다). 떠날 때 거짓으로 돌린다.
// 12-08 1:1(게임 탭 스토어 `games.bumpSoccer` — 떼어 내기 깃발 끔 · 스토어 없음이면 연습만):
//   · 화면 수명 → GamesStore.bumpSoccerScreenDidAppear/Disappear(준비 보고의 문 · 닫기는 기권이 아니다 · 끝난 판은 접는다).
//   · ON_PAUSE · 창 초점 잃음 → 누르던 단추를 놓는다(판은 멈추지 않는다). 앱 내림(ON_STOP)의 자리 비움 보고 · 가림은 앱 모델이 GamesStore
//     .appDidEnterBackground 한 곳에서 낸다(여기서 또 내면 away 보고가 두 번 나간다).
//   · 시스템 뒤로 가기 — 3-2-1 · 판 중에는 나가지 않고 기권 확인을 연다(아이폰 판 중 뒤로 가기 숨김 · 나가는 길은 [기권] 하나). 덮개(판돈 · 기권 확인)는 먼저 닫는다.
//   · 탭 막대 — 1:1 판 · 결과가 있어도 숨긴다.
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
import androidx.compose.runtime.remember
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerDuelStore
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerPracticeModel
import com.yehsung.aingcheck.core.stores.bumpsoccer.releaseKeys
import com.yehsung.aingcheck.core.stores.games.GamesBusyText
import com.yehsung.aingcheck.core.stores.games.GamesStore
import com.yehsung.aingcheck.ui.games.bumpsoccer.BumpSoccerArt
import com.yehsung.aingcheck.ui.games.bumpsoccer.BumpSoccerDuelFacts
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
    games: GamesStore? = null,
) {
    val duelStore = games?.bumpSoccer
    val duel = remember(games, duelStore) { if (games == null || duelStore == null) null else bumpSoccerDuelFacts(games, duelStore) }
    BumpSoccerSceneLifecycle(model, duelStore)
    val playing = model.isActive || duelStore?.match != null
    val backTaken = playing || duel?.stakeTarget != null || duel?.confirmingResign == true
    BackHandler(enabled = backTaken) { BumpSoccerBackPlan.systemBack(model, duel, onBack) }
    LaunchedEffect(playing) { onTabBarHidden(playing) }
    DisposableEffect(model, games) {
        games?.bumpSoccerScreenDidAppear()
        onDispose {
            model.sceneWillResignActive()
            games?.bumpSoccerScreenDidDisappear()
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
        duel = duel,
    )
}

/** 게임 탭 스토어 → 화면 1:1 재료(문 · 다른 판 막기 줄 · 루비 잔액). */
internal fun bumpSoccerDuelFacts(games: GamesStore, store: BumpSoccerDuelStore): BumpSoccerDuelFacts = BumpSoccerDuelFacts(
    store = store,
    entryVisible = { games.bumpSoccerEntryVisible },
    entryBlock = { GamesBusyText.entryBlock(games.bumpSoccerEntryBlock) },
    rubyBalance = { games.rubyBalance },
    // 1:1 대기방(12-08 — 다른 게임 로비와 같은 방 스토어 · 신고 길).
    duelRooms = games.context.duelRooms,
    messages = games.context.messagesSafety,
    // 〔판 14 · 그룹 게임 잠그기〕 1:1 문 잠김(하던 1:1 판이 있으면 열림 — §4-3).
    groupLock = { games.groupLock(com.yehsung.aingcheck.core.stores.games.GamesBusyGame.bumpSoccer) },
)

/** 시스템 뒤로 가기 길(시험이 직접 부른다). 판이 있으면 머리 [‹ 게임] 과 같다 — 연습을 접고 나간다. 로비에서는 BackHandler 가 꺼져 셸이 내린다. */
object BumpSoccerBackPlan {
    fun systemBack(model: BumpSoccerPracticeModel, onBack: () -> Unit) = systemBack(model, null, onBack)

    /**
     * 1:1 이 있으면 먼저 덮개를 닫는다(기권 확인 · 판돈 덮개). 3-2-1 · 판 중에는 나가지 않는다 — 기권할 수 있으면 기권 확인을 열고, 아니면(내 최종 보고 뒤 ·
     * 다른 기기 판) 그대로 머문다. 준비 · 느린 연결 · 결과는 나간다(닫기는 기권이 아니다 — 판은 흐르고 끝난 판은 접힌다).
     */
    fun systemBack(model: BumpSoccerPracticeModel, duel: BumpSoccerDuelFacts?, onBack: () -> Unit, live: Boolean = duel?.isLive == true) {
        if (duel != null) {
            if (duel.confirmingResign) {
                duel.confirmingResign = false
                return
            }
            if (duel.stakeTarget != null) {
                duel.stakeTarget = null
                return
            }
            if (duel.store.match != null) {
                if (live) {
                    if (duel.store.canResign) duel.confirmingResign = true
                    return
                }
                onBack()
                return
            }
        }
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
private fun BumpSoccerSceneLifecycle(model: BumpSoccerPracticeModel, duel: BumpSoccerDuelStore?) {
    val owner = LocalLifecycleOwner.current
    DisposableEffect(owner, model, duel) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_PAUSE) {
                model.sceneWillResignActive()
                duel?.releaseKeys()
            }
        }
        owner.lifecycle.addObserver(observer)
        onDispose { owner.lifecycle.removeObserver(observer) }
    }
    val window = LocalWindowInfo.current
    LaunchedEffect(window, model) {
        snapshotFlow { window.isWindowFocused }.drop(1).distinctUntilChanged().collect { focused ->
            if (!focused) {
                model.sceneWillResignActive()
                duel?.releaseKeys()
            }
        }
    }
}
