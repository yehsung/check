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
    }

    /**
     * 셸이 받은 이동 요청 → 폰 로직의 대상. 〔WP-18〕 가입 결과 알림 탭([RouteRequest.joinResult])만 글자와 다른 안쪽 대상으로 간다 — 글자는 아이폰과
     * 같은 `team/<id>`(승인) · `teams`(거절)이고, 안드로이드는 승인이면 지금 탭에서 그 그룹을 고르고([PhoneRouteTarget.GroupOnNow] — 목록이 옛것이면 다시
     * 읽는다), 거절이면 공개 그룹 찾기를 연다([PhoneRouteTarget.GroupFind]). 그 밖은 [target] 그대로(딥링크로 온 같은 글자는 그룹 상세 · 목록).
     */
    fun target(request: RouteRequest): PhoneRouteTarget {
        if (request.joinResult) {
            when (val route = request.route) {
                is AingRoute.Group -> return PhoneRouteTarget.GroupOnNow(route.teamId)
                AingRoute.Groups -> return PhoneRouteTarget.GroupFind
                else -> Unit
            }
        }
        return target(request.route)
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
        // 〔WP-18〕 가입 결과 알림의 안쪽 대상 — 글자는 그 알림이 실은 아이폰과 같은 글자(`teams` · `team/<id>`). 셸은 이 둘을 글자로 열지 않는다
        // (NavRequests: 찾기 화면 · 지금 탭 — 앱 모델은 GroupOnNow 를 라우터에 넘기지 않고 지금 탭 + 고르기로 푼다).
        PhoneRouteTarget.GroupFind -> AingRoute.Groups
        is PhoneRouteTarget.GroupOnNow -> AingRoute.safeId(target.teamID)?.let { AingRoute.Group(it) }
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
        AingMiniGame.HILL -> MiniGameKind.hill
    }

    fun miniGame(kind: MiniGameKind): AingMiniGame? = when (kind) {
        MiniGameKind.timingBar -> AingMiniGame.TIMING
        MiniGameKind.flappy -> AingMiniGame.FLAPPY
        MiniGameKind.tetris -> AingMiniGame.TETRIS
        MiniGameKind.crossy -> AingMiniGame.CROSSY
        MiniGameKind.hill -> AingMiniGame.HILL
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
        // 〔판 14 · B10〕 앞에서 받은 다른 대화 · 방의 새 글은 미리보기를 싣는다(조정자가 앱 안 배너로 — 못 띄우면 다리가 알림을 게시한다).
        is PushDecision.Hide -> content(decision.route, decision.refresh)?.let { content ->
            when {
                decision.megaphone != null && content is PhonePushContent.Message -> content.copy(megaphone = decision.megaphone)
                decision.preview != null && content is PhonePushContent.Message -> content.copy(preview = decision.preview)
                decision.preview != null && content is PhonePushContent.TeamChat -> content.copy(preview = decision.preview)
                else -> content
            }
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
        // 〔WP-18〕 그룹 셋 · 대결 여섯 — 판정이 고른 라우트에서 id 를 꺼낸다(거절 결과는 글자가 `teams` 라 그룹 id 가 없다 — 조정자는 쓰지 않는다).
        AingChannel.TEAM_CHAT -> (route as? AingRoute.TeamChat)?.let { PhonePushContent.TeamChat(it.teamId) }
        AingChannel.TEAM_JOIN_REQUEST -> (route as? AingRoute.GroupRequests)?.let { PhonePushContent.TeamJoinRequest(it.teamId) }
        AingChannel.TEAM_JOIN_RESULT -> when (route) {
            is AingRoute.Group -> PhonePushContent.TeamJoinResult(route.teamId, approved = true)
            AingRoute.Groups -> PhonePushContent.TeamJoinResult(null, approved = false)
            else -> null
        }
        AingChannel.TETRIS_INVITE, AingChannel.REVERSI_INVITE, AingChannel.CROSSY_DUEL_INVITE,
        AingChannel.ALKKAGI_INVITE, AingChannel.RUMMY_INVITE, AingChannel.MAHJONG_INVITE ->
            (route as? AingRoute.DuelInvite)?.takeIf { it.game == channel.duelGame }?.let { PhonePushContent.DuelInvite(duelGame(it.game), it.inviteId) }
    }
}
