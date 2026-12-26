// 원본: Sources/CheckMobileKit/Games/GamesTab.swift:48-76 @ 3bd04bd (navigationDestination — 게임 탭이 쌓는 목적지 넷)
//
// 게임 탭 첫 화면의 Android 껍데기(§8-4 — 화면 본문은 ui/games/minigame/hub). 목적지 고르기는 셸(NavGraph — 조립 K11)이 하고,
// 이 파일은 ① 게임 목적지 → 내비게이션 목적지 옮김 ② 첫 화면 Composable 을 준다. 배선은 assembly.md 대로 조정자가 NavGraph 에 잇는다.
package com.yehsung.aingcheck.android.screens.games.hub

import com.yehsung.aingcheck.core.foundation.ship.shipsBumpSoccer
import com.yehsung.aingcheck.core.foundation.ship.shipsSoloTank
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Modifier
import com.yehsung.aingcheck.android.nav.Dest
import com.yehsung.aingcheck.android.nav.GameSection
import com.yehsung.aingcheck.android.nav.LocalShellContentBottom
import com.yehsung.aingcheck.android.routing.AingMiniGame
import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.stores.games.GamesDestination
import com.yehsung.aingcheck.core.stores.games.GamesStore
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.ui.games.minigame.hub.GamesHubBoardFacts
import com.yehsung.aingcheck.ui.games.minigame.hub.GamesHubBumpSoccer
import com.yehsung.aingcheck.ui.games.minigame.hub.GamesHubGroup
import com.yehsung.aingcheck.ui.games.minigame.hub.GamesHubSanta
import com.yehsung.aingcheck.ui.games.minigame.hub.GamesHubTank
import com.yehsung.aingcheck.ui.games.minigame.hub.PhoneGamesHub
import com.yehsung.aingcheck.ui.games.minigame.hub.PhoneGamesHubGroupScreen

/** 게임 목적지 ↔ 셸 목적지. */
object GamesRoutes {
    /**
     * 게임 탭이 쌓는 목적지 → 셸 내비게이션 목적지.
     * INV-GamesTab-99042ff7 이식: **빠짐없는 when** 이다(else 가지가 없다) — 목적지를 더하면 이 함수가 컴파일을 막는다(Swift 는 iOS 빌드가 통째로 안
     *   섰고, 맥 swift build 는 그 파일을 보지 않아 그물이 빌드 스크립트 하나뿐이었다). Kotlin 은 컴파일러가 그물이다.
     * 미니게임 목적지가 셸 목적지를 못 얻으면(길건너처럼 폰 라우트 글자가 없는 종류) null — 셸은 쌓지 않는다.
     */
    fun destination(destination: GamesDestination): Any? = when (destination) {
        is GamesDestination.MiniGame -> miniGameRaw(destination.kind)?.let { Dest.MiniGame(it) }
        GamesDestination.Gomoku -> Dest.Gomoku(GameSection.LOBBY.raw)
        GamesDestination.Chess -> Dest.Chess(GameSection.LOBBY.raw)
        GamesDestination.TetrisDuel -> Dest.TetrisDuel
        GamesDestination.Rummy -> Dest.Rummy
        // 아잉 뒤집기(판 7). 카드는 스토어가 있을 때만 서므로(떼어 내기 깃발) 이 갈래는 깃발이 켜진 조립에서만 닿는다.
        GamesDestination.Reversi -> Dest.Reversi
        // 1:1 길건너(판 8). 카드는 스토어가 있을 때만 선다(떼어 내기 깃발).
        GamesDestination.CrossyDuel -> Dest.CrossyDuel
        GamesDestination.Alkkagi -> Dest.Alkkagi
        GamesDestination.Mahjong -> Dest.Mahjong
        GamesDestination.Tug -> Dest.Tug
        GamesDestination.Yut -> Dest.Yut
        // 언덕 드라이브 1:1(2026-12-06). 카드는 스토어가 있고 서버 문이 열렸을 때만 선다(규칙 5).
        GamesDestination.HillDuel -> Dest.HillDuel
        // 아잉 박치기 축구(12-06). 카드는 폰 조립만 세운다(GamesHubBumpSoccer — 데스크톱 · Windows 창엔 입구가 없다).
        GamesDestination.BumpSoccer -> if (shipsBumpSoccer()) Dest.BumpSoccer else null
        // 아잉 탱크(12-07). 카드는 폰 조립만 세운다(GamesHubTank — 데스크톱 · Windows 창엔 입구가 없다).
        GamesDestination.Tank -> if (shipsSoloTank()) Dest.Tank else null
        // 아잉 탱크 1:1(12-18). 칸은 스토어가 있고 서버 문이 열렸을 때만 선다(스위치 tank_duel 이 꺼지면 숨는다).
        GamesDestination.TankDuel -> Dest.TankDuel
    }

    /**
     * 미니게임 종류 → 라우트 글자(AingMiniGame.raw).
     * 빠짐없는 when — 종류를 더하면 여기서 멈춘다(모르는 값을 플래피로 오배달하지 않게).
     */
    fun miniGameRaw(kind: MiniGameKind): String? = when (kind) {
        MiniGameKind.timingBar -> AingMiniGame.TIMING.raw
        MiniGameKind.flappy -> AingMiniGame.FLAPPY.raw
        MiniGameKind.tetris -> AingMiniGame.TETRIS.raw
        MiniGameKind.crossy -> AingMiniGame.CROSSY.raw
        MiniGameKind.hill -> AingMiniGame.HILL.raw
    }

    /** 라우트 글자 → 미니게임 종류(모르면 null). AingMiniGame 를 빠짐없이 가른다. */
    fun miniGameKind(raw: String): MiniGameKind? = when (AingMiniGame.fromRaw(raw)) {
        AingMiniGame.TIMING -> MiniGameKind.timingBar
        AingMiniGame.FLAPPY -> MiniGameKind.flappy
        AingMiniGame.TETRIS -> MiniGameKind.tetris
        AingMiniGame.CROSSY -> MiniGameKind.crossy
        AingMiniGame.HILL -> MiniGameKind.hill
        null -> null
    }
}

/**
 * 게임 탭 첫 화면(셸이 Dest.GamesHome 자리에 둔다 — 새 디자인 게임 고르기). [open] 은 셸 내비게이션(목적지가 없으면 부르지 않는다).
 * [bumpSoccer] · [tank] = 박치기 축구 · 탱크 칸 재료(폰 조립만 넣는다 — 잠금 까닭이 앱 모델에 있다). null 이면 그 칸이 서지 않는다.
 */
@Composable
fun GamesHubRoute(
    store: GamesStore,
    facts: GamesHubBoardFacts,
    now: () -> SwiftDate,
    open: (Any) -> Unit,
    onOpenShop: () -> Unit,
    modifier: Modifier = Modifier,
    bumpSoccer: GamesHubBumpSoccer? = null,
    tank: GamesHubTank? = null,
    santa: GamesHubSanta? = null,
) {
    PhoneGamesHub(
        store = store,
        facts = facts,
        now = now,
        onOpen = { destination -> GamesRoutes.destination(destination)?.let(open) },
        onOpenGroup = { group -> open(Dest.GamesGroup(group.rawValue)) },
        onOpenShop = onOpenShop,
        modifier = modifier,
        contentBottom = LocalShellContentBottom.current,
        bumpSoccer = bumpSoccer,
        tank = tank,
        santa = santa,
    )
}

/** 무리 전체 화면(Dest.GamesGroup). 모르는 무리 글자면 뒤로. 칸 재료는 첫 화면과 같은 한 벌. */
@Composable
fun GamesHubGroupRoute(
    store: GamesStore,
    facts: GamesHubBoardFacts,
    group: String,
    now: () -> SwiftDate,
    open: (Any) -> Unit,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
    bumpSoccer: GamesHubBumpSoccer? = null,
    tank: GamesHubTank? = null,
) {
    val g = GamesHubGroup.entries.firstOrNull { it.rawValue == group }
    if (g == null) {
        LaunchedEffect(group) { onBack() }
        return
    }
    PhoneGamesHubGroupScreen(
        store = store,
        facts = facts,
        group = g,
        now = now,
        onOpen = { destination -> GamesRoutes.destination(destination)?.let(open) },
        onBack = onBack,
        modifier = modifier,
        contentBottom = LocalShellContentBottom.current,
        bumpSoccer = bumpSoccer,
        tank = tank,
    )
}
