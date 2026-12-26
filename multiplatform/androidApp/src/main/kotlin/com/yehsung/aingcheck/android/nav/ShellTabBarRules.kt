// 원본: Sources/CheckMobileKit/Components/MobileComponentModels.swift:445-477(TabBarPolicy) · Components/SheetChrome.swift:192(.hidesTabBar(for:)) @ 3bd04bd
// 부르는 자리(iOS): MessagesTab.swift:39 · GamesGomokuMatch.swift:75·430 · GamesChessMatch.swift:375 · GamesTetrisDuelMatch.swift:360 ·
//   MeCharacterViews.swift:143 · GamesMiniGameScreen.swift:76 · MeGrassDetailView.swift:74
//
// 셸(AingShell)의 탭 막대 숨김 표 — **목적지 표가 한 자리다**. iOS 는 화면마다 `.hidesTabBar(for:)` 를 부르고, Android 는 셸이 이 표를 읽는다.
// 7차 로컬 e2e: 숨김 판정이 목적지 값 변환(CurrentDest — 푸시 숨김용)을 거쳤는데 그 변환이 테트리스 대결을 몰라 1:1 테트리스 판에서만
// 탭 막대가 보였다('판 중에 앱을 나가면 져요' 바로 아래). 이제 NavDestination.hasRoute 로 이 표를 직접 맞춘다.
package com.yehsung.aingcheck.android.nav

import com.yehsung.aingcheck.core.foundation.ship.shipsBumpSoccer
import com.yehsung.aingcheck.core.foundation.ship.shipsSoloTank
import androidx.navigation.NavDestination
import androidx.navigation.NavDestination.Companion.hasRoute
import com.yehsung.aingcheck.core.stores.rankings.TabBarPolicy
import kotlin.reflect.KClass

object ShellTabBarRules {
    /** 판 상태 — 셸이 스토어와 화면 알림에서 읽어 넘긴다. */
    data class Play(
        /** 1:1 테트리스 판을 들고 있다(GamesStore.tetris.match != null). 로비에서는 보인다(iOS 는 판 화면에만 붙였다). */
        val tetrisMatch: Boolean = false,
        /** 오목·체스·아잉 뒤집기 화면이 '판(대국·결과·로봇 화면)'이라고 알렸다(GomokuTabBarPolicy · ChessTabBarPolicy · ReversiTabBarPolicy → onTabBarHidden). 로비·관전은 거짓. 박치기 축구 연습 판도 같은 문으로 알린다. */
        val boardScreenHides: Boolean = false,
        /** 아잉 큐브 판·결과(`RummyPhase.playing`·`finished`). 로비·방에서는 보인다. */
        val rummyMatch: Boolean = false,
        /** 1:1 언덕 드라이브 판·결과(`HillDuelStore.match != null` — 화면이 로비 대신 판을 그린다). 로비에서는 보인다. */
        val hillDuelMatch: Boolean = false,
        /** 〔판 20〕 아잉 줄다리기 판·결과(연습 포함 · `TugStore.match != null`). */
        val tugMatch: Boolean = false,
        /** 〔판 20〕 1:1 알까기 판·결과(`AlkkagiOnlineStore.state != null`). 연습 판은 화면이 알린다([boardScreenHides]) · 관전은 보인다. */
        val alkkagiMatch: Boolean = false,
        /** 〔판 20〕 윷놀이 판·결과(`YutScreen.playing` · `finished`). 로비 · 방에서는 보인다. */
        val yutMatch: Boolean = false,
        /** 〔판 20〕 마작 판 화면(`GamesMahjongScreenRule.table` — 연습 포함). */
        val mahjongMatch: Boolean = false,
        /** 〔판 20〕 1:1 길건너 판·결과(로비가 아닐 때). */
        val crossyMatch: Boolean = false,
    )

    /** 표 한 줄: 목적지 · iOS 화면(없으면 Android 만의 줄) · 판 상태에 따른 숨김. */
    class Row(val route: KClass<*>, val screen: TabBarPolicy.Screen?, val hides: (Play) -> Boolean)

    val rows: List<Row> = listOfNotNull(
        Row(Dest.Conversation::class, TabBarPolicy.Screen.conversation) { true },
        // 〔판 10 · WP-03〕 그룹 대화방 — 1:1 대화와 같은 화면 꼴(아래 입력칸이 탭 막대 자리를 쓴다). iOS 표에 따로 없는 Android 줄이라 화면 칸은 비운다.
        Row(Dest.TeamChat::class, null) { true },
        Row(Dest.Gomoku::class, TabBarPolicy.Screen.gomokuMatch) { it.boardScreenHides },
        Row(Dest.Chess::class, TabBarPolicy.Screen.chessMatch) { it.boardScreenHides },
        // 판 시간이 단조 시계로 흐른다 — 탭을 잘못 눌러 나가면 안 보이는 채로 조각이 계속 떨어진다(판돈이 걸린 판).
        Row(Dest.TetrisDuel::class, TabBarPolicy.Screen.tetrisMatch) { it.tetrisMatch },
        // 차례 시간이 서버에서 흐른다 — 탭을 잘못 눌러 나가면 안 보이는 채로 시간 초과가 쌓여 3회째 기권이다.
        Row(Dest.Rummy::class, TabBarPolicy.Screen.rummyMatch) { it.rummyMatch },
        // 아잉 뒤집기 대국·결과(1:1 · 로봇 연습) — 한 수 30초가 서버에서 흐른다. 화면이 알린다(ReversiTabBarPolicy → onTabBarHidden — 로비·관전은 거짓).
        Row(Dest.Reversi::class, TabBarPolicy.Screen.reversiMatch) { it.boardScreenHides },
        // 1:1 언덕 드라이브 판·결과 — 서버 시계가 흐르고 15초 침묵이면 판돈째 진다. 탭을 잘못 눌러 나가면 안 보이는 채로 판이 간다.
        // iOS 판 화면 `GamesHillDuelMatchScreen` 이 `.hidesTabBar(for: .miniGamePlay)`(12-07 에뮬레이터 증거: 어두운 판 밑에 밝은 탭 막대가 남아
        // 아래 카드를 가렸다). 로비(판 없음)는 보인다.
        Row(Dest.HillDuel::class, TabBarPolicy.Screen.miniGamePlay) { it.hillDuelMatch },
        // 아잉 박치기 축구 연습 판(아이폰 GamesSoccerPracticeScreen `.hidesTabBar(for: .miniGamePlay)`) — 판이 프레임 시계로 흐른다.
        // 화면이 알린다(BumpSoccerRoute → onTabBarHidden: 판이 있으면 참 · 로비는 거짓).
        if (shipsBumpSoccer()) Row(Dest.BumpSoccer::class, TabBarPolicy.Screen.miniGamePlay) { it.boardScreenHides } else null,
        // 아잉 탱크 판(시작 카드 · 결과 카드는 보인다) — 판이 프레임 시계로 흐른다. 화면이 알린다(TankRoute → onTabBarHidden: 판이 돌면 참).
        if (shipsSoloTank()) Row(Dest.Tank::class, TabBarPolicy.Screen.miniGamePlay) { it.boardScreenHides } else null,
        // 아잉 탱크 1:1 판 · 결과(아이폰 `.hidesTabBar(for: .miniGamePlay)`) — 화면이 알린다(TankDuelRoute → onTabBarHidden: 판이 있으면 참 · 로비는 거짓).
        Row(Dest.TankDuel::class, TabBarPolicy.Screen.miniGamePlay) { it.boardScreenHides },
        // 〔판 20〕 아래 다섯이 표에 없어 판 도중에도 아래 탭이 남았다 — [당기기]를 빠르게 누르다 손이 내려가면 다른 탭으로 나가졌다.
        Row(Dest.Tug::class, TabBarPolicy.Screen.tugMatch) { it.tugMatch },
        Row(Dest.Alkkagi::class, TabBarPolicy.Screen.alkkagiMatch) { it.alkkagiMatch || it.boardScreenHides },
        Row(Dest.Yut::class, TabBarPolicy.Screen.yutMatch) { it.yutMatch },
        Row(Dest.Mahjong::class, TabBarPolicy.Screen.mahjongMatch) { it.mahjongMatch },
        Row(Dest.CrossyDuel::class, TabBarPolicy.Screen.miniGamePlay) { it.crossyMatch },
        Row(Dest.Shop::class, TabBarPolicy.Screen.shop) { true },
        Row(Dest.MiniGame::class, TabBarPolicy.Screen.miniGamePlay) { true },
        Row(Dest.GrassDetail::class, TabBarPolicy.Screen.grassDetail) { true },
        // Android 만: 뽑기 기계는 전체 화면 목적지다(iOS 는 fullScreenCover 라 탭 막대를 덮는다 — iOS 표에 없는 까닭).
        Row(Dest.GachaMachine::class, null) { true },
        // 〔12-21〕 산타 보스전 판 화면 — 전체 화면 가로 웹뷰(아이폰은 전체 화면 덮개라 탭 막대를 덮는다).
        Row(Dest.SantaBoss::class, null) { true },
    )

    /** [route] 목적지에서 탭 막대를 숨기는가. iOS 화면이 있는 줄은 iOS 답([TabBarPolicy.hidesTabBar])을 지나서 숨긴다. */
    fun hidesTabBar(route: KClass<*>?, play: Play): Boolean {
        val row = rows.firstOrNull { it.route == route } ?: return false
        if (!row.hides(play)) return false
        return row.screen?.let(TabBarPolicy::hidesTabBar) ?: true
    }

    /** 셸이 부르는 쪽 — 지금 백스택 꼭대기 목적지. */
    fun hidesTabBar(destination: NavDestination?, play: Play): Boolean {
        if (destination == null) return false
        val row = rows.firstOrNull { destination.hasRoute(it.route) } ?: return false
        return hidesTabBar(row.route, play)
    }

    /**
     * 〔새 디자인 C13〕 목록이 떠 있는 탭 막대 뒤로 지나가는 목적지 — 아래 여백 없이 그리고, 목록 끝 여백을 contentPadding 으로 받는다
     * (NavGraph.LocalShellContentBottom). 단계마다 화면을 옮기며 늘린다(1단계: 게임 고르기 · 무리 격자 · 2단계: 지금). 여기 없는 화면은 막대 자리만큼 비우고 그린다.
     */
    val scrollsBehind: List<KClass<*>> = listOf(Dest.GamesHome::class, Dest.GamesGroup::class, Dest.NowHome::class, Dest.MeHome::class)

    fun scrollsBehindTabBar(destination: NavDestination?): Boolean = destination != null && scrollsBehind.any { destination.hasRoute(it) }
}
