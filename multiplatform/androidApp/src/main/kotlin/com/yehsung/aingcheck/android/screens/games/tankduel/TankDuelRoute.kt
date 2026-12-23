// 원본: 아이폰 Sources/CheckMobileKit/Games/GamesTankDuelScreen.swift(onAppear → tankDuelScreenDidAppear · onDisappear → tankDuelScreenDidDisappear ·
//   scenePhase != .active → releaseTankDuelMoves · 판 중 뒤로 가기 숨김) @ games/tank-duel-3dev-1218 — Android
//
// 아잉 탱크 1:1 화면의 Android 껍데기(본문은 ui/games/tankduel TankDuelPhoneScreen). 셸이 Dest.TankDuel 자리에 둔다. 축구 1:1 껍데기와 같은 셋을 잇는다:
//   ① 화면 수명 → GamesStore.tankDuelScreenDidAppear/Disappear(준비 보고의 문 · 닫기는 기권이 아니다 · 끝난 판은 접는다).
//   ② ON_PAUSE · 창 초점 잃음 → 쥔 막대를 놓는다(판은 멈추지 않는다). 앱 내림(ON_STOP)의 자리 비움 보고 · 가림은 GamesStore.appDidEnterBackground 한 곳.
//   ③ 시스템 뒤로 가기 — 3-2-1 · 판 중에는 나가지 않고 기권 확인을 연다(나가는 길은 [기권] 하나). 덮개(판돈 · 기권 확인)는 먼저 닫는다.
//   ④ 탭 막대 — 판 · 결과가 있으면 숨긴다(셸 표 ShellTabBarRules 의 Dest.TankDuel 줄이 이 알림을 읽는다). 떠날 때 거짓으로 돌린다.
package com.yehsung.aingcheck.android.screens.games.tankduel

import androidx.activity.compose.BackHandler
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import com.yehsung.aingcheck.core.stores.games.GamesBusyText
import com.yehsung.aingcheck.core.stores.games.GamesStore
import com.yehsung.aingcheck.core.stores.tankduel.TankDuelStore
import com.yehsung.aingcheck.ui.games.tank.TankArt
import com.yehsung.aingcheck.ui.games.tankduel.TankDuelFacts
import com.yehsung.aingcheck.ui.games.tankduel.TankDuelPhoneScreen
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.drop

/** 아잉 탱크 1:1 화면(셸 목적지 Dest.TankDuel). 스토어가 없으면(떼어 내기 깃발 끔) 곧바로 물러난다. [art] 는 혼자 판 탱크와 같은 한 벌(AppScreens). */
@Composable
fun TankDuelRoute(
    games: GamesStore,
    art: TankArt,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
    onTabBarHidden: (Boolean) -> Unit = {},
    myUserID: String? = null,
    myCharacterID: () -> String? = { null },
) {
    val store = games.tankDuel
    if (store == null) {
        LaunchedEffect(Unit) { onBack() }
        return
    }
    val facts = remember(games, store) { tankDuelFacts(games, store, myUserID, myCharacterID) }
    TankDuelSceneLifecycle(facts)
    val playing = store.match != null
    val backTaken = playing || facts.stakeTarget != null || facts.confirmingResign
    BackHandler(enabled = backTaken) { TankDuelBackPlan.systemBack(facts, onBack) }
    LaunchedEffect(playing) { onTabBarHidden(playing) }
    DisposableEffect(games) {
        games.tankDuelScreenDidAppear()
        onDispose {
            facts.releaseMoves()
            games.tankDuelScreenDidDisappear()
            onTabBarHidden(false)
        }
    }
    TankDuelPhoneScreen(facts, art, onBack, modifier)
}

/** 게임 탭 스토어 → 화면 1:1 재료(다른 판 막기 줄 · 루비 잔액 · 대기방 · 내 얼굴). */
internal fun tankDuelFacts(games: GamesStore, store: TankDuelStore, myUserID: String?, myCharacterID: () -> String?): TankDuelFacts = TankDuelFacts(
    store = store,
    entryBlock = { GamesBusyText.entryBlock(games.tankDuelEntryBlock) },
    rubyBalance = { games.rubyBalance },
    duelRooms = games.context.duelRooms,
    messages = games.context.messagesSafety,
    myCharacterID = myCharacterID,
    myUserID = { myUserID },
)

/** 시스템 뒤로 가기 길(시험이 직접 부른다). */
object TankDuelBackPlan {
    /**
     * 먼저 덮개를 닫는다(기권 확인 · 판돈 덮개). 3-2-1 · 판 중에는 나가지 않는다 — 기권할 수 있으면 기권 확인을 열고, 아니면(내 최종 보고 뒤 ·
     * 다른 기기 판) 그대로 머문다. 준비 · 느린 연결 · 결과 · 로비는 나간다(닫기는 기권이 아니다 — 판은 흐르고 끝난 판은 접힌다).
     */
    fun systemBack(facts: TankDuelFacts, onBack: () -> Unit, live: Boolean = facts.isLive) {
        if (facts.confirmingResign) {
            facts.confirmingResign = false
            return
        }
        if (facts.stakeTarget != null) {
            facts.stakeTarget = null
            return
        }
        if (facts.store.match != null && live) {
            if (facts.store.canResign) facts.confirmingResign = true
            return
        }
        onBack()
    }
}

/** ON_PAUSE · 창 초점 잃음 → 쥔 막대를 놓는다(놓음이 안 올 수 있는 길 — 판은 멈추지 않는다). 첫 초점 값은 변화가 아니다. */
@Composable
private fun TankDuelSceneLifecycle(facts: TankDuelFacts) {
    val owner = LocalLifecycleOwner.current
    DisposableEffect(owner, facts) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_PAUSE) facts.releaseMoves()
        }
        owner.lifecycle.addObserver(observer)
        onDispose { owner.lifecycle.removeObserver(observer) }
    }
    val window = LocalWindowInfo.current
    LaunchedEffect(window, facts) {
        snapshotFlow { window.isWindowFocused }.drop(1).distinctUntilChanged().collect { focused ->
            if (!focused) facts.releaseMoves()
        }
    }
}
