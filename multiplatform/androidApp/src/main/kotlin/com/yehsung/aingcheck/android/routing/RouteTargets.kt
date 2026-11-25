// 원본: Sources/CheckMobileShared/AingRoute.swift:37-48(미니게임 열거 짝) · Sources/CheckMobileKit/Push/PushPayload.swift:116-131(route · messagePeerID) @ 3bd04bd
// 조립(K11) 변환 한 자리: 셸의 URL 문법 값(AingRoute — W1-g)과 폰 로직(feature/phone — W2-f)의 대상 값 사이. feature/phone 은 앱 모듈을 볼 수
// 없어(의존 방향 app → feature) 두 값을 잇는 빠짐없는 when 이 여기 있다. `else ->` 를 두지 않는다 — 한쪽에 갈래가 생기면 컴파일이 막는다.
package com.yehsung.aingcheck.android.routing

import com.yehsung.aingcheck.android.push.AingChannel
import com.yehsung.aingcheck.android.push.PushDecision
import com.yehsung.aingcheck.core.net.normalizeInviteCode
import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.stores.games.GamesRouteRequest
import com.yehsung.aingcheck.core.stores.me.MeRoute
import com.yehsung.aingcheck.feature.phone.push.PhonePushContent
import com.yehsung.aingcheck.feature.phone.routing.PhoneRouteTarget
import com.yehsung.aingcheck.feature.phone.routing.PhoneTab
import com.yehsung.aingcheck.core.stores.rankings.RankingsBoard as StoreRankingsBoard

object RouteTargets {
    /** 딥링크 → 폰 로직의 대상(`PhoneAppModel.handleOpenRoute` 에 넘긴다 — 탭 스토어 규칙으로 거른 뒤 라우터 요청이 된다). */
    fun target(route: AingRoute): PhoneRouteTarget = when (route) {
        AingRoute.Now -> PhoneRouteTarget.Now
        AingRoute.Messages -> PhoneRouteTarget.Messages
        is AingRoute.Message -> PhoneRouteTarget.Message(route.peerId)
        is AingRoute.Rankings -> PhoneRouteTarget.Rankings(board(route.board))
        AingRoute.Games -> PhoneRouteTarget.Games(GamesRouteRequest.Games)
        is AingRoute.MiniGame -> PhoneRouteTarget.Games(GamesRouteRequest.MiniGame(miniGame(route.game)))
        AingRoute.GomokuLobby -> PhoneRouteTarget.Games(GamesRouteRequest.GomokuLobby)
        is AingRoute.GomokuInvite -> PhoneRouteTarget.Games(GamesRouteRequest.GomokuInvite(route.matchId))
        is AingRoute.GomokuMatch -> PhoneRouteTarget.Games(GamesRouteRequest.GomokuMatch(route.matchId))
        AingRoute.ChessLobby -> PhoneRouteTarget.ChessLobby
        is AingRoute.ChessInvite -> PhoneRouteTarget.ChessInvite(route.matchId)
        is AingRoute.ChessMatch -> PhoneRouteTarget.ChessMatch(route.matchId)
        AingRoute.Me -> PhoneRouteTarget.Me(MeRoute.Me)
        AingRoute.Shop -> PhoneRouteTarget.Me(MeRoute.Shop)
        is AingRoute.Feedback -> PhoneRouteTarget.Me(MeRoute.Feedback(route.reportId))
        AingRoute.Settings -> PhoneRouteTarget.Me(MeRoute.Settings)
        // 〔판 10 · WP-13〕 초대 코드는 여기서 한 번 정규화한다(그룹 들어가기 · 가입 초대 칸 · 판 9 합류 카드가 같은 값을 받는다 — RpcCore.normalizeInviteCode).
        is AingRoute.GroupInvite -> PhoneRouteTarget.GroupInvite(normalizeInviteCode(route.code))
        AingRoute.Groups -> PhoneRouteTarget.Groups
        is AingRoute.Group -> PhoneRouteTarget.Group(route.teamId)
        is AingRoute.GroupRequests -> PhoneRouteTarget.GroupRequests(route.teamId)
        is AingRoute.TeamChat -> PhoneRouteTarget.TeamChat(route.teamId)
        is AingRoute.DuelInvite -> PhoneRouteTarget.Games(GamesRouteRequest.DuelInvite(duelGame(route.game), route.inviteId))
        AingRoute.GroupFind -> PhoneRouteTarget.GroupFind
        is AingRoute.GroupOnNow -> PhoneRouteTarget.GroupOnNow(route.teamId)
    }

    /**
     * 폰 로직의 대상 → 셸이 그릴 라우트(NavGraph 가 `RoutePlans.plan` 으로 목적지를 쌓는다). 라우트로 나타낼 수 없는 대상
     * (게임 탭 밖 요청 · 이 빌드에 링크가 없는 미니게임)은 null — 셸은 아무것도 바꾸지 않는다.
     */
    fun route(target: PhoneRouteTarget): AingRoute? = when (target) {
        PhoneRouteTarget.Now -> AingRoute.Now
        PhoneRouteTarget.Messages -> AingRoute.Messages
        is PhoneRouteTarget.Message -> AingRoute.safeId(target.peerID)?.let { AingRoute.Message(it) }
        is PhoneRouteTarget.Rankings -> AingRoute.Rankings(board(target.board))
        is PhoneRouteTarget.Games -> when (val request = target.request) {
            GamesRouteRequest.Games -> AingRoute.Games
            is GamesRouteRequest.MiniGame -> miniGame(request.kind)?.let { AingRoute.MiniGame(it) }
            GamesRouteRequest.GomokuLobby -> AingRoute.GomokuLobby
            is GamesRouteRequest.GomokuInvite -> AingRoute.safeId(request.inviteID)?.let { AingRoute.GomokuInvite(it) }
            is GamesRouteRequest.GomokuMatch -> request.matchID?.let { id -> AingRoute.safeId(id)?.let { AingRoute.GomokuMatch(it) } } ?: AingRoute.GomokuMatch(null)
            is GamesRouteRequest.DuelInvite -> AingRoute.safeId(request.inviteID)?.let { AingRoute.DuelInvite(duelGame(request.game), it) }
            GamesRouteRequest.Other -> null
        }
        PhoneRouteTarget.ChessLobby -> AingRoute.ChessLobby
        is PhoneRouteTarget.ChessInvite -> AingRoute.safeId(target.matchID)?.let { AingRoute.ChessInvite(it) }
        is PhoneRouteTarget.ChessMatch -> target.matchID?.let { id -> AingRoute.safeId(id)?.let { AingRoute.ChessMatch(it) } } ?: AingRoute.ChessMatch(null)
        is PhoneRouteTarget.Me -> when (val route = target.route) {
            MeRoute.Me -> AingRoute.Me
            MeRoute.Shop -> AingRoute.Shop
            MeRoute.Settings -> AingRoute.Settings
            is MeRoute.Feedback -> AingRoute.Feedback(route.reportID?.let(AingRoute::safeId))
        }
        is PhoneRouteTarget.GroupInvite -> AingRoute.safeId(target.code)?.let { AingRoute.GroupInvite(it) }
        PhoneRouteTarget.Groups -> AingRoute.Groups
        is PhoneRouteTarget.Group -> AingRoute.safeId(target.teamID)?.let { AingRoute.Group(it) }
        is PhoneRouteTarget.GroupRequests -> AingRoute.safeId(target.teamID)?.let { AingRoute.GroupRequests(it) }
        is PhoneRouteTarget.TeamChat -> AingRoute.safeId(target.teamID)?.let { AingRoute.TeamChat(it) }
        PhoneRouteTarget.GroupFind -> AingRoute.GroupFind
        is PhoneRouteTarget.GroupOnNow -> AingRoute.safeId(target.teamID)?.let { AingRoute.GroupOnNow(it) }
    }

    /** 〔WP-13〕 대결 받은 신청 글자 ↔ 게임 탭 요청의 게임(빠짐없는 when 둘 — 한쪽만 넓히면 컴파일이 막는다). */
    fun duelGame(game: AingDuelGame): GamesRouteRequest.DuelGame = when (game) {
        AingDuelGame.TETRIS -> GamesRouteRequest.DuelGame.tetris
        AingDuelGame.REVERSI -> GamesRouteRequest.DuelGame.reversi
        AingDuelGame.CROSSY -> GamesRouteRequest.DuelGame.crossyDuel
        AingDuelGame.ALKKAGI -> GamesRouteRequest.DuelGame.alkkagi
        AingDuelGame.RUMMY -> GamesRouteRequest.DuelGame.rummy
        AingDuelGame.MAHJONG -> GamesRouteRequest.DuelGame.mahjong
    }

    fun duelGame(game: GamesRouteRequest.DuelGame): AingDuelGame = when (game) {
        GamesRouteRequest.DuelGame.tetris -> AingDuelGame.TETRIS
        GamesRouteRequest.DuelGame.reversi -> AingDuelGame.REVERSI
        GamesRouteRequest.DuelGame.crossyDuel -> AingDuelGame.CROSSY
        GamesRouteRequest.DuelGame.alkkagi -> AingDuelGame.ALKKAGI
        GamesRouteRequest.DuelGame.rummy -> AingDuelGame.RUMMY
        GamesRouteRequest.DuelGame.mahjong -> AingDuelGame.MAHJONG
    }

    /**
     * 딥링크 미니게임 ↔ 엔진 종류.
     * INV-AingRoute-67c8ae7d 이식: **이 열거([AingMiniGame])와 `MiniGameKind.phoneCases` 는 언제나 같이 넓힌다.** 한쪽만 넓히면 게임 탭의
     *   `routeStep` 이 모르는 값을 엉뚱한 게임으로 오배달하거나 링크가 조용히 사라진다. 빠짐없는 when 두 개가 컴파일로 막고,
     *   `RouteTargetsTest.miniGameLinksAndPhoneCasesWidenTogether` 가 두 집합이 1:1 인지 잰다.
     */
    fun miniGame(game: AingMiniGame): MiniGameKind = when (game) {
        AingMiniGame.TIMING -> MiniGameKind.timingBar
        AingMiniGame.FLAPPY -> MiniGameKind.flappy
        AingMiniGame.TETRIS -> MiniGameKind.tetris
        AingMiniGame.CROSSY -> MiniGameKind.crossy
    }

    fun miniGame(kind: MiniGameKind): AingMiniGame? = when (kind) {
        MiniGameKind.timingBar -> AingMiniGame.TIMING
        MiniGameKind.flappy -> AingMiniGame.FLAPPY
        MiniGameKind.tetris -> AingMiniGame.TETRIS
        MiniGameKind.crossy -> AingMiniGame.CROSSY
    }

    fun board(board: RankingsBoard): StoreRankingsBoard = when (board) {
        RankingsBoard.LEAGUE -> StoreRankingsBoard.league
        RankingsBoard.TOKENS -> StoreRankingsBoard.tokens
        RankingsBoard.MINIGAME -> StoreRankingsBoard.minigame
    }

    fun board(board: StoreRankingsBoard): RankingsBoard = when (board) {
        StoreRankingsBoard.league -> RankingsBoard.LEAGUE
        StoreRankingsBoard.tokens -> RankingsBoard.TOKENS
        StoreRankingsBoard.minigame -> RankingsBoard.MINIGAME
    }

    fun tab(tab: AingTab): PhoneTab = when (tab) {
        AingTab.NOW -> PhoneTab.now
        AingTab.MESSAGES -> PhoneTab.messages
        AingTab.RANKINGS -> PhoneTab.rankings
        AingTab.GAMES -> PhoneTab.games
        AingTab.ME -> PhoneTab.me
    }

    fun tab(tab: PhoneTab): AingTab = when (tab) {
        PhoneTab.now -> AingTab.NOW
        PhoneTab.messages -> AingTab.MESSAGES
        PhoneTab.rankings -> AingTab.RANKINGS
        PhoneTab.games -> AingTab.GAMES
        PhoneTab.me -> AingTab.ME
    }

    /**
     * FCM 판정(W1-g `NotificationSpecs.decide`) → 푸시 조정자가 받는 내용(`PhonePushCoordinator.didReceive`). 페이로드를 두 번 풀지 않는다 —
     * 판정이 이미 고른 라우트에서 id 를 꺼낸다. 버린 메시지(Drop)는 null.
     */
    fun content(decision: PushDecision): PhonePushContent? = when (decision) {
        is PushDecision.Post -> content(decision.spec.tap.route, decision.refresh)
        // 앞에서 받은 확성기는 표식을 실어 조정자에 넘긴다(조정자가 앱 배너로 띄운다).
        is PushDecision.Hide -> content(decision.route, decision.refresh)?.let { content ->
            if (decision.megaphone != null && content is PhonePushContent.Message) content.copy(megaphone = decision.megaphone) else content
        }
        is PushDecision.Drop -> null
    }

    /**
     * 알림을 눌러 연 확성기(셸이 증표를 확인한 요청 — [RouteIntents.parse]) → 조정자의 열기 대상(`handleResponse(…, open)` — 대화로 가지 않고
     * 그 확성기를 배너로, 24시간 예외). 확성기 탭이 아니면 null — 라우터가 화면을 연다.
     */
    fun megaphoneTapContent(request: RouteRequest): PhonePushContent? {
        val megaphone = request.megaphone ?: return null
        val route = request.route as? AingRoute.Message ?: return null
        return PhonePushContent.Message(route.peerId, megaphone)
    }

    /** 알림 [수락]으로 연 신청(셸이 증표를 확인한 라우트) → 조정자의 수락 대상. 신청 라우트가 아니면 null. */
    fun acceptContent(route: AingRoute): PhonePushContent? = when (route) {
        is AingRoute.GomokuInvite -> PhonePushContent.GomokuInvite(route.matchId)
        is AingRoute.ChessInvite -> PhonePushContent.ChessInvite(route.matchId)
        else -> null
    }

    private fun content(route: AingRoute, channel: AingChannel): PhonePushContent? = when (channel) {
        AingChannel.MESSAGE -> (route as? AingRoute.Message)?.let { PhonePushContent.Message(it.peerId) }
        AingChannel.GOMOKU_INVITE -> (route as? AingRoute.GomokuInvite)?.let { PhonePushContent.GomokuInvite(it.matchId) }
        AingChannel.CHESS_INVITE -> (route as? AingRoute.ChessInvite)?.let { PhonePushContent.ChessInvite(it.matchId) }
        AingChannel.FEEDBACK_REPLY -> (route as? AingRoute.Feedback)?.let { PhonePushContent.FeedbackReply(it.reportId) }
        // session_id 는 참고값이다 — 판정이 라우트(지금 탭)에 싣지 않으므로 여기서도 없다(조정자는 쓰지 않는다).
        AingChannel.WORK_CHECK -> PhonePushContent.WorkCheck(null)
        // 〔WP-18〕 그룹 셋 · 대결 여섯 — 판정이 고른 라우트에서 id 를 꺼낸다(거절 결과는 공개 그룹 찾기라 그룹 id 가 없다 — 조정자는 쓰지 않는다).
        AingChannel.TEAM_CHAT -> (route as? AingRoute.TeamChat)?.let { PhonePushContent.TeamChat(it.teamId) }
        AingChannel.TEAM_JOIN_REQUEST -> (route as? AingRoute.GroupRequests)?.let { PhonePushContent.TeamJoinRequest(it.teamId) }
        AingChannel.TEAM_JOIN_RESULT -> when (route) {
            is AingRoute.GroupOnNow -> PhonePushContent.TeamJoinResult(route.teamId, approved = true)
            AingRoute.GroupFind -> PhonePushContent.TeamJoinResult(null, approved = false)
            else -> null
        }
        AingChannel.TETRIS_INVITE, AingChannel.REVERSI_INVITE, AingChannel.CROSSY_DUEL_INVITE,
        AingChannel.ALKKAGI_INVITE, AingChannel.RUMMY_INVITE, AingChannel.MAHJONG_INVITE ->
            (route as? AingRoute.DuelInvite)?.takeIf { it.game == channel.duelGame }?.let { PhonePushContent.DuelInvite(duelGame(it.game), it.inviteId) }
    }
}
