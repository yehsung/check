// 원본: Tests/CheckMobileKitTests/AingRouteTests.swift(미니게임 열거 짝) · PushPayloadTests.swift(route) @ 3bd04bd
// 조립 변환(AingRoute ↔ PhoneRouteTarget · 판정 → 푸시 내용)의 빠짐없음과 왕복을 잰다.
package com.yehsung.aingcheck.android.routing

import com.yehsung.aingcheck.android.push.NotificationSpecs
import com.yehsung.aingcheck.android.push.PushDecision
import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.stores.games.GamesRouteRequest
import com.yehsung.aingcheck.feature.phone.push.PhonePushContent
import com.yehsung.aingcheck.feature.phone.routing.PhoneRouteTarget
import com.yehsung.aingcheck.feature.phone.routing.PhoneTab
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class RouteTargetsTest {
    private val routes: List<AingRoute> = listOf(
        AingRoute.Now, AingRoute.Messages, AingRoute.Message("p-1"),
        AingRoute.Rankings(RankingsBoard.LEAGUE), AingRoute.Rankings(RankingsBoard.TOKENS), AingRoute.Rankings(RankingsBoard.MINIGAME),
        AingRoute.Games, AingRoute.MiniGame(AingMiniGame.TIMING), AingRoute.MiniGame(AingMiniGame.FLAPPY), AingRoute.MiniGame(AingMiniGame.TETRIS),
        AingRoute.GomokuLobby, AingRoute.GomokuInvite("m-1"), AingRoute.GomokuMatch(null), AingRoute.GomokuMatch("m-2"),
        AingRoute.ChessLobby, AingRoute.ChessInvite("c-1"), AingRoute.ChessMatch(null), AingRoute.ChessMatch("c-2"),
        AingRoute.Me, AingRoute.Shop, AingRoute.Feedback(null), AingRoute.Feedback("r-1"), AingRoute.Settings,
        // 〔판 10 · WP-13〕 초대 코드는 정규화된 글자일 때 왕복한다(정규화는 target 이 한다 — 아래 시험).
        AingRoute.GroupInvite("K7Q2M9XA"), AingRoute.Groups, AingRoute.Group("t-1"), AingRoute.TeamChat("t-1"), AingRoute.GroupRequests("t-1"),
    ) + AingDuelGame.entries.map { AingRoute.DuelInvite(it, "d-1") }

    @Test
    fun everyRouteRoundTripsAndKeepsItsTab() {
        for (route in routes) {
            val target = RouteTargets.target(route)
            assertEquals("$route", route, RouteTargets.route(target))
            assertEquals("$route 의 탭", RouteTargets.tab(route.tab), target.tab)
        }
        for (tab in AingTab.entries) assertEquals(tab, RouteTargets.tab(RouteTargets.tab(tab)))
        assertNull("게임 탭 밖 요청은 셸 라우트가 없다", RouteTargets.route(PhoneRouteTarget.Games(GamesRouteRequest.Other)))
        assertEquals("길건너 링크", AingRoute.MiniGame(AingMiniGame.CROSSY), RouteTargets.route(PhoneRouteTarget.Games(GamesRouteRequest.MiniGame(MiniGameKind.crossy))))
        assertNull("모양이 틀린 id 는 라우트가 되지 않는다", RouteTargets.route(PhoneRouteTarget.Message("../x")))
        assertEquals(PhoneTab.entries.size, AingTab.entries.size)
    }

    /** 〔WP-13〕 초대 코드는 조립 변환 한 곳에서 정규화한다(대문자 · 하이픈 · 공백 뺌 — RpcCore.normalizeInviteCode). */
    @Test
    fun inviteCodeIsNormalizedOnceAtTheSeam() {
        assertEquals(PhoneRouteTarget.GroupInvite("K7Q2M9XA"), RouteTargets.target(AingRoute.parse("https://aing-check.vercel.app/g/k7q2-m9xa")!!))
        assertEquals(PhoneRouteTarget.GroupInvite("K7Q2M9XA"), RouteTargets.target(AingRoute.GroupInvite("K7Q2M9XA")))
        // 하이픈만 있는 코드는 빈 코드가 된다 — 셸 라우트가 없다(앱 모델이 지금 탭으로 접는다).
        assertEquals(PhoneRouteTarget.GroupInvite(""), RouteTargets.target(AingRoute.GroupInvite("---")))
        assertNull(RouteTargets.route(PhoneRouteTarget.GroupInvite("")))
        assertNull("모양이 틀린 그룹 id 는 라우트가 되지 않는다", RouteTargets.route(PhoneRouteTarget.TeamChat("../x")))
    }

    /** 〔WP-13〕 대결 받은 신청 글자 ↔ 게임 탭 요청 — 여섯 모두 1:1(한쪽만 넓히면 컴파일이 막고, 이 시험이 짝을 잰다). */
    @Test
    fun duelInviteGamesMapOneToOne() {
        assertEquals(AingDuelGame.entries.size, GamesRouteRequest.DuelGame.entries.size)
        assertEquals(GamesRouteRequest.DuelGame.entries.toSet(), AingDuelGame.entries.map(RouteTargets::duelGame).toSet())
        for (game in AingDuelGame.entries) assertEquals(game, RouteTargets.duelGame(RouteTargets.duelGame(game)))
        assertEquals(
            PhoneRouteTarget.Games(GamesRouteRequest.DuelInvite(GamesRouteRequest.DuelGame.crossyDuel, "c-9")),
            RouteTargets.target(AingRoute.parse("aingcheck://crossy/invite/c-9")!!),
        )
    }

    /**
     * 〔WP-18 검토 — 아이폰 맞춤〕 가입 결과 알림: 글자는 아이폰과 같은 `team/<id>` · `teams`. 알림 표식이 있는 탭만 안쪽 대상(지금 탭에서 고르기 ·
     * 공개 찾기)이 되고, 같은 글자의 딥링크는 그룹 상세 · 목록 그대로다. 표식은 다른 라우트에서 아무 일도 안 한다. 안쪽 대상의 글자는 그 알림의 글자다.
     */
    @Test
    fun joinResultTapsUseIphoneLettersAndAMarker() {
        assertEquals(PhoneRouteTarget.GroupOnNow("t-1"), RouteTargets.target(RouteRequest(AingRoute.Group("t-1"), joinResult = true)))
        assertEquals(PhoneRouteTarget.GroupFind, RouteTargets.target(RouteRequest(AingRoute.Groups, joinResult = true)))
        // 기준선: 표식 없는 같은 글자(딥링크 · 위젯)는 상세 · 목록.
        assertEquals(PhoneRouteTarget.Group("t-1"), RouteTargets.target(RouteRequest(AingRoute.Group("t-1"))))
        assertEquals(PhoneRouteTarget.Groups, RouteTargets.target(RouteRequest(AingRoute.Groups)))
        assertEquals(PhoneRouteTarget.TeamChat("t-1"), RouteTargets.target(RouteRequest(AingRoute.TeamChat("t-1"), joinResult = true)))
        // 안쪽 대상 → 알림이 실은 글자(아이폰과 같음).
        assertEquals("aingcheck://team/t-1", RouteTargets.route(PhoneRouteTarget.GroupOnNow("t-1"))?.url)
        assertEquals("aingcheck://teams", RouteTargets.route(PhoneRouteTarget.GroupFind)?.url)
        assertNull(RouteTargets.route(PhoneRouteTarget.GroupOnNow("../x")))
        // 알림 판정 → 탭 → 안쪽 대상(승인 · 거절 · approved 없음).
        fun tapTarget(data: Map<String, String>) = RouteTargets.target((NotificationSpecs.decide(data, null) as PushDecision.Post).spec.tap)
        val base = mapOf("type" to "team_join_result", "team_id" to "T-1")
        assertEquals(PhoneRouteTarget.GroupOnNow("t-1"), tapTarget(base + ("approved" to "true")))
        assertEquals(PhoneRouteTarget.GroupFind, tapTarget(base + ("approved" to "false")))
        assertEquals(PhoneRouteTarget.GroupFind, tapTarget(base))
    }

    @Test
    fun miniGameLinksAndPhoneCasesWidenTogether() {
        // INV-AingRoute-67c8ae7d: 딥링크 미니게임 열거와 MiniGameKind.phoneCases 는 1:1 — 한쪽만 넓히면 오배달·링크 소실.
        assertEquals(MiniGameKind.phoneCases.toSet(), AingMiniGame.entries.map(RouteTargets::miniGame).toSet())
        assertEquals(AingMiniGame.entries.size, MiniGameKind.phoneCases.size)
        for (kind in MiniGameKind.entries) {
            assertEquals("$kind", kind in MiniGameKind.phoneCases, RouteTargets.miniGame(kind) != null)
        }
        // 길건너 딥링크도 같이 넓혔다 — 파싱 · URL 왕복 · 오배달 없음.
        val crossy = AingRoute.parse("aingcheck://games/crossy")
        assertEquals(AingRoute.MiniGame(AingMiniGame.CROSSY), crossy)
        assertEquals(PhoneRouteTarget.Games(GamesRouteRequest.MiniGame(MiniGameKind.crossy)), RouteTargets.target(crossy!!))
        // 언덕 드라이브(2026-12-06)도 같은 자리 — `games/hill` ↔ 엔진 hill 왕복.
        val hill = AingRoute.parse("aingcheck://games/hill")
        assertEquals(AingRoute.MiniGame(AingMiniGame.HILL), hill)
        assertEquals(PhoneRouteTarget.Games(GamesRouteRequest.MiniGame(MiniGameKind.hill)), RouteTargets.target(hill!!))
        assertEquals(hill, RouteTargets.route(PhoneRouteTarget.Games(GamesRouteRequest.MiniGame(MiniGameKind.hill))))
        // 솔로 테트리스 링크(`games/tetris`)는 엔진의 솔로 테트리스다 — 1:1 대결로 가로채지 않는다(INV-MobileAppModel-14155396).
        assertEquals(PhoneRouteTarget.Games(GamesRouteRequest.MiniGame(MiniGameKind.tetris)), RouteTargets.target(AingRoute.parse("aingcheck://games/tetris")!!))
    }

    @Test
    fun decisionsBecomeCoordinatorContentWithoutParsingTwice() {
        fun content(data: Map<String, String>, viewing: AingRoute? = null) = RouteTargets.content(NotificationSpecs.decide(data, viewing))
        assertEquals(PhonePushContent.Message("p-1"), content(mapOf("type" to "message", "peer_id" to "P-1")))
        assertEquals(PhonePushContent.Message("p-1"), content(mapOf("type" to "message", "peer_id" to "p-1"), viewing = AingRoute.Message("p-1")))
        assertEquals(PhonePushContent.GomokuInvite("m-1"), content(mapOf("type" to "gomoku_invite", "match_id" to "m-1")))
        assertEquals(PhonePushContent.ChessInvite("c-1"), content(mapOf("type" to "chess_invite", "match_id" to "c-1")))
        assertEquals(PhonePushContent.FeedbackReply("r-1"), content(mapOf("type" to "feedback_reply", "report_id" to "r-1")))
        assertEquals(PhonePushContent.FeedbackReply(null), content(mapOf("type" to "feedback_reply")))
        assertEquals(PhonePushContent.WorkCheck(null), content(mapOf("type" to "work_check", "session_id" to "s-1")))
        assertNull("버린 메시지는 조정자에 가지 않는다", content(mapOf("type" to "nope_invite", "match_id" to "t-1")))
        assertNull("report_admin 은 버린다(A-18)", content(mapOf("type" to "report_admin", "report_id" to "r-1", "target_key" to "user:u", "count" to "1")))
        // 〔WP-18〕 그룹 셋 · 대결 여섯 — 판정이 고른 라우트에서 id 를 꺼낸다(보고 있는 방의 숨김도 같은 내용 — 조정자가 방을 다시 읽는다).
        assertEquals(PhonePushContent.TeamChat("t-1"), content(mapOf("type" to "team_chat", "team_id" to "T-1")))
        assertEquals(PhonePushContent.TeamChat("t-1"), content(mapOf("type" to "team_chat", "team_id" to "t-1"), viewing = AingRoute.TeamChat("t-1")))
        assertEquals(PhonePushContent.TeamJoinRequest("t-1"), content(mapOf("type" to "team_join_request", "team_id" to "t-1", "request_id" to "q-1")))
        assertEquals(PhonePushContent.TeamJoinResult("t-1", approved = true), content(mapOf("type" to "team_join_result", "team_id" to "t-1", "approved" to "true")))
        assertEquals(PhonePushContent.TeamJoinResult(null, approved = false), content(mapOf("type" to "team_join_result", "team_id" to "t-1", "approved" to "false")))
        // approved 가 없으면 거절로 본다(아이폰 flag — 알림을 버리지 않는다).
        assertEquals(PhonePushContent.TeamJoinResult(null, approved = false), content(mapOf("type" to "team_join_result", "team_id" to "t-1")))
        val duelKinds = mapOf(
            "tetris_invite" to GamesRouteRequest.DuelGame.tetris, "reversi_invite" to GamesRouteRequest.DuelGame.reversi,
            "crossy_duel_invite" to GamesRouteRequest.DuelGame.crossyDuel, "alkkagi_invite" to GamesRouteRequest.DuelGame.alkkagi,
            "rummy_invite" to GamesRouteRequest.DuelGame.rummy, "mahjong_invite" to GamesRouteRequest.DuelGame.mahjong,
        )
        for ((kind, game) in duelKinds) {
            val c = content(mapOf("type" to kind, "match_id" to "M-1"))
            assertEquals(kind, PhonePushContent.DuelInvite(game, "m-1"), c)
            assertEquals(kind, c!!.kind.rawValue)
            // 누르면 그 게임 받은 신청(게임 탭 routeStep 이 입구 막기를 본다).
            assertEquals(PhoneRouteTarget.Games(GamesRouteRequest.DuelInvite(game, "m-1")), c.target)
        }
        assertNull(RouteTargets.content(PushDecision.Drop("x")))
        assertEquals(PhonePushContent.GomokuInvite("m-1"), RouteTargets.acceptContent(AingRoute.GomokuInvite("m-1")))
        // 판 9 가 이미 게시한 체스 알림의 [수락]만 받는다(판 10 의 새 체스 알림엔 단추가 없다 — NotificationSpecWp18Test).
        assertEquals(PhonePushContent.ChessInvite("c-1"), RouteTargets.acceptContent(AingRoute.ChessInvite("c-1")))
        assertNull(RouteTargets.acceptContent(AingRoute.Message("p-1")))
        // 〔WP-18〕 대결 여섯은 [수락]이 없다(A-17) — 증표가 실린 수락 라우트가 와도 수락 대상이 되지 않는다.
        for (game in AingDuelGame.entries) assertNull(RouteTargets.acceptContent(AingRoute.DuelInvite(game, "d-1")))
    }
}
