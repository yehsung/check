package com.yehsung.aingcheck.android.nav

import com.yehsung.aingcheck.android.routing.AingDuelGame
import com.yehsung.aingcheck.android.routing.AingMiniGame
import com.yehsung.aingcheck.android.routing.AingRoute
import com.yehsung.aingcheck.android.routing.AingTab
import com.yehsung.aingcheck.android.routing.RankingsBoard
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class RoutePlanTest {
    private val all: List<AingRoute> = buildList {
        add(AingRoute.Now); add(AingRoute.Messages); add(AingRoute.Message("abc-123"))
        RankingsBoard.entries.forEach { add(AingRoute.Rankings(it)) }
        add(AingRoute.Games); AingMiniGame.entries.forEach { add(AingRoute.MiniGame(it)) }
        add(AingRoute.GomokuLobby); add(AingRoute.GomokuInvite("m9")); add(AingRoute.GomokuMatch(null)); add(AingRoute.GomokuMatch("m9"))
        add(AingRoute.ChessLobby); add(AingRoute.ChessInvite("c7")); add(AingRoute.ChessMatch(null)); add(AingRoute.ChessMatch("c7"))
        add(AingRoute.Me); add(AingRoute.Shop); add(AingRoute.Feedback(null)); add(AingRoute.Feedback("77")); add(AingRoute.Settings)
        // 〔판 10 · WP-13〕
        add(AingRoute.GroupInvite("K7Q2M9XA")); add(AingRoute.Groups); add(AingRoute.Group("t1")); add(AingRoute.TeamChat("t1")); add(AingRoute.GroupRequests("t1"))
        AingDuelGame.entries.forEach { add(AingRoute.DuelInvite(it, "d1")) }
        // 〔WP-18〕 가입 결과 푸시
        add(AingRoute.GroupFind); add(AingRoute.GroupOnNow("t1"))
    }

    /**
     * 라우트를 열어 맨 위에 보이는 목적지가 다시 같은 라우트로 읽힌다(푸시 숨김 판정이 이 짝에 기댄다).
     * 〔WP-13〕 대결 받은 신청만 예외: 목적지(게임 한 화면)가 id 를 싣지 않아 null 로 읽힌다 — '그 신청을 보고 있다'로 읽어 알림을 숨기지 않게.
     * 〔WP-18〕 `team/<id>/now` 도 예외: 지금 탭 뿌리라 [AingRoute.Now] 로 읽힌다(그룹 고르기는 앱 모델 몫 — 화면 자리는 지금 탭 그대로).
     */
    @Test
    fun planTopReadsBackAsTheSameRoute() {
        // kotlin-reflect 없이: 하위형은 전부 AingRoute 안에 선언돼 있다(Java 리플렉션의 declaredClasses).
        val declared = AingRoute::class.java.declaredClasses.filter { AingRoute::class.java.isAssignableFrom(it) }.toSet()
        assertEquals("Swift 13 + 체스 3 + 판 10 그룹·초대·대결 6 + 가입 결과 2", 24, declared.size)
        assertEquals(declared, all.map { it.javaClass }.toSet())
        for (route in all) {
            val plan = RoutePlans.plan(route)
            assertEquals("$route 의 탭", route.tab, plan.tab)
            val want = when (route) {
                is AingRoute.DuelInvite -> null
                is AingRoute.GroupOnNow -> AingRoute.Now
                else -> route
            }
            assertEquals("$route 를 연 화면이 다른 라우트로 읽힌다", want, RoutePlans.routeOf(plan.top))
        }
    }

    /** 〔WP-13〕 그룹 라우트는 B안 자리에 쌓는다(WP-03 등록 그래프 그대로) · 대결 받은 신청은 그 게임 한 화면. */
    @Test
    fun v10RoutesStackWhereTheirDestinationsLive() {
        assertEquals(RoutePlan(AingTab.NOW, Dest.NowHome, listOf(Dest.GroupJoin("K7Q2M9XA"))), RoutePlans.plan(AingRoute.GroupInvite("K7Q2M9XA")))
        assertEquals(RoutePlan(AingTab.NOW, Dest.NowHome, listOf(Dest.Groups)), RoutePlans.plan(AingRoute.Groups))
        assertEquals(RoutePlan(AingTab.NOW, Dest.NowHome, listOf(Dest.GroupDetail("t1"))), RoutePlans.plan(AingRoute.Group("t1")))
        // 요청은 상세 위(뒤로 = 그 그룹 상세).
        assertEquals(
            RoutePlan(AingTab.NOW, Dest.NowHome, listOf(Dest.GroupDetail("t1"), Dest.GroupRequests("t1"))),
            RoutePlans.plan(AingRoute.GroupRequests("t1")),
        )
        assertEquals(RoutePlan(AingTab.MESSAGES, Dest.MessagesList, listOf(Dest.TeamChat("t1"))), RoutePlans.plan(AingRoute.TeamChat("t1")))
        // 〔WP-18〕 가입 거절 = 공개 그룹 찾기(지금 탭 카드가 여는 자리) · 가입 승인 = 지금 탭 뿌리(고르기는 앱 모델).
        assertEquals(RoutePlan(AingTab.NOW, Dest.NowHome, listOf(Dest.GroupFind)), RoutePlans.plan(AingRoute.GroupFind))
        assertEquals(RoutePlan(AingTab.NOW, Dest.NowHome, emptyList()), RoutePlans.plan(AingRoute.GroupOnNow("t1")))
        val duels = mapOf<AingDuelGame, Any>(
            AingDuelGame.TETRIS to Dest.TetrisDuel, AingDuelGame.REVERSI to Dest.Reversi, AingDuelGame.CROSSY to Dest.CrossyDuel,
            AingDuelGame.ALKKAGI to Dest.Alkkagi, AingDuelGame.RUMMY to Dest.Rummy, AingDuelGame.MAHJONG to Dest.Mahjong,
        )
        assertEquals(AingDuelGame.entries.toSet(), duels.keys)
        for ((game, dest) in duels) {
            assertEquals(RoutePlan(AingTab.GAMES, Dest.GamesHome, listOf(dest)), RoutePlans.plan(AingRoute.DuelInvite(game, "x")))
            assertNull("$game 로비는 라우트가 아니다", RoutePlans.routeOf(dest))
        }
    }

    @Test
    fun childrenStackOnTheTabRoot() {
        assertEquals(RoutePlan(AingTab.MESSAGES, Dest.MessagesList, listOf(Dest.Conversation("p"))), RoutePlans.plan(AingRoute.Message("p")))
        assertEquals(RoutePlan(AingTab.GAMES, Dest.GamesHome, listOf(Dest.Chess("invite", "c"))), RoutePlans.plan(AingRoute.ChessInvite("c")))
        // 순위 세그먼트는 자식이 아니라 뿌리 인자다(기본과 다르면 뿌리를 갈아 끼운다).
        assertEquals(RoutePlan(AingTab.RANKINGS, Dest.RankingsHome("tokens"), emptyList()), RoutePlans.plan(AingRoute.Rankings(RankingsBoard.TOKENS)))
        assertEquals(Dest.RankingsHome("league"), RoutePlans.defaultRoot(AingTab.RANKINGS))
    }

    /**
     * 〔판 10 · WP-03 → WP-13〕 WP-03 뼈대 때는 그룹 목적지가 모두 라우트가 아니었다. WP-13 이 글자를 더한 다섯(링크로 연 들어가기 · 목록 · 상세 · 요청 ·
     * 대화방 — 위 `v10RoutesStackWhereTheirDestinationsLive`)을 빼면 **나머지는 여전히 라우트가 아니다** — 푸시 숨김 판정(routeOf)이 null 이어야 한다
     * (엉뚱한 라우트로 읽히면 알림이 숨는다). 코드 없이 연 들어가기 · 모양이 틀린 id 도 null.
     */
    @Test
    fun groupDestinationsWithoutLettersAreStillNotRoutes() {
        assertEquals(AingRoute.GroupInvite("ABCD1234"), RoutePlans.routeOf(Dest.GroupJoin("ABCD1234")))
        assertEquals(AingRoute.TeamChat("t1"), RoutePlans.routeOf(Dest.TeamChat("t1")))
        // 〔WP-18〕 공개 그룹 찾기는 가입 거절 푸시의 글자(`teams/find`)가 됐다.
        assertEquals(AingRoute.GroupFind, RoutePlans.routeOf(Dest.GroupFind))
        val groups = listOf(
            Dest.GroupCreate, Dest.GroupJoin(), Dest.GroupJoin("AB CD"),
            Dest.GroupSettings("t1"), Dest.GroupMembers("t1"), Dest.GroupDetail("../t"), Dest.TeamChat("t 1"),
            Dest.TeamRoster(), Dest.TeamRoster("t1"), Dest.TeamGoalSheet(), Dest.TeamGoalSheet("t1"),
        )
        for (dest in groups) assertNull("$dest", RoutePlans.routeOf(dest))
        // 인자 기본값: 코드 없이 여는 들어가기 · legacy 지금 팀(null)의 명단 · 목표 시트.
        assertNull(Dest.GroupJoin().code)
        assertNull(Dest.TeamRoster().teamId)
        assertNull(Dest.TeamGoalSheet().teamId)
    }

    @Test
    fun sheetsAndUnknownSectionsAreNotRoutes() {
        assertNull(RoutePlans.routeOf(Dest.MegaphoneSheet))
        assertNull(RoutePlans.routeOf(Dest.Gomoku("watch", "m")))
        assertNull(RoutePlans.routeOf(Dest.Gomoku("invite", null)))
        assertNull(RoutePlans.routeOf(Dest.Conversation("bad id")))
        assertNull(RoutePlans.routeOf(null))
    }
}
