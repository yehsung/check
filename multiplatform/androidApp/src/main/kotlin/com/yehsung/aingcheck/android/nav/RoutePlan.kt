// 원본: 없음 — 셸 라우트 계획(Android 판. iOS 는 탭별 NavigationStack 이 라우터 경로를 쌓는다 — W3-a 패치 01 로 메시지 탭 경로를 코어 규칙에 잇는다).
// 라우트 ↔ 목적지(순수 — JVM 시험이 닿는다). 탭마다 자기 백스택(iOS 탭별 NavigationStack, E§3): 라우트를 열면
// 그 탭으로 가서 탭 뿌리 위에 자식 목적지를 쌓는다. 빠짐없는 when — 라우트를 더하면 여기가 컴파일로 막는다(E§3 규약).
package com.yehsung.aingcheck.android.nav

import com.yehsung.aingcheck.android.routing.AingDuelGame
import com.yehsung.aingcheck.android.routing.AingMiniGame
import com.yehsung.aingcheck.android.routing.AingRoute
import com.yehsung.aingcheck.android.routing.AingTab
import com.yehsung.aingcheck.android.routing.RankingsBoard
import com.yehsung.aingcheck.android.screens.messages.MessagesRouting

/** 라우트 하나를 여는 방법: [tab] 으로 가서 뿌리를 [root] 로 두고 [children] 을 차례로 쌓는다. */
data class RoutePlan(val tab: AingTab, val root: Any, val children: List<Any>) {
    /** 맨 위에 보일 목적지. */
    val top: Any get() = children.lastOrNull() ?: root
}

object RoutePlans {
    fun graphOf(tab: AingTab): Any = when (tab) {
        AingTab.NOW -> Dest.NowGraph
        AingTab.MESSAGES -> Dest.MessagesGraph
        AingTab.RANKINGS -> Dest.RankingsGraph
        AingTab.GAMES -> Dest.GamesGraph
        AingTab.ME -> Dest.MeGraph
    }

    /** 탭 그래프의 시작 목적지(탭 막대로 처음 들어갈 때의 뿌리). */
    fun defaultRoot(tab: AingTab): Any = when (tab) {
        AingTab.NOW -> Dest.NowHome
        AingTab.MESSAGES -> Dest.MessagesList
        AingTab.RANKINGS -> Dest.RankingsHome()
        AingTab.GAMES -> Dest.GamesHome
        AingTab.ME -> Dest.MeHome
    }

    fun plan(route: AingRoute): RoutePlan = when (route) {
        AingRoute.Now -> RoutePlan(AingTab.NOW, Dest.NowHome, emptyList())
        // 메시지 탭 경로는 코어 규칙 한 곳(MessagesListRules.destinations — W3-a MessagesRouting 이 셸 라우트를 옮겨 묻는다)이 정한다.
        AingRoute.Messages, is AingRoute.Message ->
            RoutePlan(AingTab.MESSAGES, Dest.MessagesList, requireNotNull(MessagesRouting.children(route)) { "메시지 탭 라우트인데 경로가 없다: $route" })
        is AingRoute.Rankings -> RoutePlan(AingTab.RANKINGS, Dest.RankingsHome(route.board.raw), emptyList())
        AingRoute.Games -> RoutePlan(AingTab.GAMES, Dest.GamesHome, emptyList())
        is AingRoute.MiniGame -> games(Dest.MiniGame(route.game.raw))
        AingRoute.GomokuLobby -> games(Dest.Gomoku(GameSection.LOBBY.raw))
        is AingRoute.GomokuInvite -> games(Dest.Gomoku(GameSection.INVITE.raw, route.matchId))
        is AingRoute.GomokuMatch -> games(Dest.Gomoku(GameSection.MATCH.raw, route.matchId))
        AingRoute.ChessLobby -> games(Dest.Chess(GameSection.LOBBY.raw))
        is AingRoute.ChessInvite -> games(Dest.Chess(GameSection.INVITE.raw, route.matchId))
        is AingRoute.ChessMatch -> games(Dest.Chess(GameSection.MATCH.raw, route.matchId))
        AingRoute.Me -> RoutePlan(AingTab.ME, Dest.MeHome, emptyList())
        AingRoute.Shop -> me(Dest.Shop)
        is AingRoute.Feedback -> me(Dest.Feedback(route.reportId))
        AingRoute.Settings -> me(Dest.Settings)
        // 〔판 10 · WP-13〕 그룹 목적지는 B안 자리(목록 · 상세 · 요청 · 들어가기 = 지금 탭, 대화방 = 메시지 탭 — WP-03 등록 그대로). 요청은 상세 위에 쌓는다(뒤로 = 상세).
        is AingRoute.GroupInvite -> now(Dest.GroupJoin(route.code))
        AingRoute.Groups -> now(Dest.Groups)
        is AingRoute.Group -> now(Dest.GroupDetail(route.teamId))
        is AingRoute.GroupRequests -> RoutePlan(AingTab.NOW, Dest.NowHome, listOf(Dest.GroupDetail(route.teamId), Dest.GroupRequests(route.teamId)))
        is AingRoute.TeamChat -> RoutePlan(AingTab.MESSAGES, Dest.MessagesList, listOf(Dest.TeamChat(route.teamId)))
        // 대결 받은 신청: 그 게임 한 화면(입구 하나 — 받은 신청은 로비 카드). 목적지에 id 를 싣지 않는다(허브 카드로 연 것과 같은 화면).
        is AingRoute.DuelInvite -> games(duelDest(route.game))
        // 〔WP-18〕 가입 결과 푸시: 거절 = 공개 그룹 찾기(지금 탭 카드가 여는 것과 같은 자리) · 승인 = 지금 탭 뿌리(그룹 고르기는 앱 모델이 한다).
        AingRoute.GroupFind -> now(Dest.GroupFind)
        is AingRoute.GroupOnNow -> RoutePlan(AingTab.NOW, Dest.NowHome, emptyList())
    }

    /** 〔WP-13〕 대결 여섯 → 게임 탭 목적지(허브 카드 · 코어 `present` 와 같은 목적지). */
    fun duelDest(game: AingDuelGame): Any = when (game) {
        AingDuelGame.TETRIS -> Dest.TetrisDuel
        AingDuelGame.REVERSI -> Dest.Reversi
        AingDuelGame.CROSSY -> Dest.CrossyDuel
        AingDuelGame.ALKKAGI -> Dest.Alkkagi
        AingDuelGame.RUMMY -> Dest.Rummy
        AingDuelGame.MAHJONG -> Dest.Mahjong
    }

    private fun now(child: Any) = RoutePlan(AingTab.NOW, Dest.NowHome, listOf(child))
    private fun games(child: Any) = RoutePlan(AingTab.GAMES, Dest.GamesHome, listOf(child))
    private fun me(child: Any) = RoutePlan(AingTab.ME, Dest.MeHome, listOf(child))

    /**
     * 목적지 → 라우트(지금 보이는 화면 판정 — 푸시 숨김). 라우트로 나타낼 수 없는 목적지(시트·관전·순위 등)는 null.
     * `routeOf(plan(r).top) == r` 가 모든 라우트에서 성립한다(RoutePlanTest) — 〔WP-13〕 **대결 받은 신청만 빼고**: 그 목적지(게임 한 화면)는 id 를
     * 싣지 않아 '그 신청을 보고 있다'로 읽지 않는다(로비를 보는 것과 같다 — 알림이 숨지 않게 null). 〔WP-18〕 `team/<id>/now` 도 빼고: 지금 탭 뿌리라 [AingRoute.Now] 로 읽는다.
     */
    fun routeOf(dest: Any?): AingRoute? = when (dest) {
        Dest.NowHome -> AingRoute.Now
        Dest.MessagesList -> AingRoute.Messages
        is Dest.Conversation -> AingRoute.safeId(dest.peerId)?.let { AingRoute.Message(it) }
        is Dest.RankingsHome -> RankingsBoard.fromRaw(dest.board)?.let { AingRoute.Rankings(it) }
        Dest.GamesHome -> AingRoute.Games
        is Dest.MiniGame -> AingMiniGame.fromRaw(dest.game)?.let { AingRoute.MiniGame(it) }
        is Dest.Gomoku -> boardRoute(dest.section, dest.matchId, AingRoute.GomokuLobby, AingRoute::GomokuInvite, AingRoute::GomokuMatch)
        is Dest.Chess -> boardRoute(dest.section, dest.matchId, AingRoute.ChessLobby, AingRoute::ChessInvite, AingRoute::ChessMatch)
        Dest.MeHome -> AingRoute.Me
        Dest.Shop -> AingRoute.Shop
        is Dest.Feedback -> AingRoute.Feedback(dest.reportId)
        Dest.Settings -> AingRoute.Settings
        // 〔WP-13〕 코드 없이 연 들어가기 시트는 라우트가 아니다(링크로 연 것만).
        is Dest.GroupJoin -> dest.code?.let(AingRoute::safeId)?.let { AingRoute.GroupInvite(it) }
        Dest.Groups -> AingRoute.Groups
        Dest.GroupFind -> AingRoute.GroupFind
        is Dest.GroupDetail -> AingRoute.safeId(dest.teamId)?.let { AingRoute.Group(it) }
        is Dest.GroupRequests -> AingRoute.safeId(dest.teamId)?.let { AingRoute.GroupRequests(it) }
        is Dest.TeamChat -> AingRoute.safeId(dest.teamId)?.let { AingRoute.TeamChat(it) }
        else -> null
    }

    private fun boardRoute(
        section: String,
        matchId: String?,
        lobby: AingRoute,
        invite: (String) -> AingRoute,
        match: (String?) -> AingRoute,
    ): AingRoute? = when (section) {
        GameSection.LOBBY.raw -> lobby
        GameSection.INVITE.raw -> matchId?.let(invite)
        GameSection.MATCH.raw -> match(matchId)
        else -> null
    }
}
