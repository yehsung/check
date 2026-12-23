// 원본: Tests/CheckMobileKitTests/BaseRouterTests.swift @ ios-1011(988609b) — 왕복·모양 판정을 그대로 옮기고 체스 라우트를 더했다.
package com.yehsung.aingcheck.android.routing

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class AingRouteTest {
    /** 모든 라우트 값(열거마다 하나 이상 — 새 값을 더하면 아래 when 이 컴파일로 막는다). */
    private val all: List<AingRoute> = buildList {
        add(AingRoute.Now); add(AingRoute.Messages); add(AingRoute.Message("abc-123"))
        RankingsBoard.entries.forEach { add(AingRoute.Rankings(it)) }
        add(AingRoute.Games); AingMiniGame.entries.forEach { add(AingRoute.MiniGame(it)) }
        add(AingRoute.GomokuLobby); add(AingRoute.GomokuInvite("m9")); add(AingRoute.GomokuMatch(null)); add(AingRoute.GomokuMatch("m9"))
        add(AingRoute.ChessLobby); add(AingRoute.ChessInvite("c7")); add(AingRoute.ChessMatch(null)); add(AingRoute.ChessMatch("c7"))
        add(AingRoute.Me); add(AingRoute.Shop); add(AingRoute.Feedback(null)); add(AingRoute.Feedback("77")); add(AingRoute.Settings)
        // 〔판 10 · WP-13〕 그룹 · 초대 · 대결 받은 신청(대결은 여섯 게임 모두).
        add(AingRoute.GroupInvite("K7Q2M9XA")); add(AingRoute.Groups); add(AingRoute.Group(TEAM))
        add(AingRoute.TeamChat(TEAM)); add(AingRoute.GroupRequests(TEAM))
        AingDuelGame.entries.forEach { add(AingRoute.DuelInvite(it, "d-1")) }
    }

    private companion object {
        const val TEAM = "8b2f6c1e-0a4d-4c55-9b1e-3f2a7d6c5e41"
    }

    @Test
    fun everyRouteRoundTripsThroughItsUrl() {
        // 열거가 빠짐없는지: 모든 sealed 하위형이 목록에 하나 이상 있다(빠진 하위형이 있으면 왕복 시험이 그 값을 안 잰다).
        // kotlin-reflect 없이: 하위형은 전부 AingRoute 안에 선언돼 있다(Java 리플렉션의 declaredClasses).
        val declared = AingRoute::class.java.declaredClasses.filter { AingRoute::class.java.isAssignableFrom(it) }.toSet()
        assertEquals("Swift 13 + 체스 3 + 판 10 그룹·초대·대결 6", 22, declared.size)
        assertEquals(declared, all.map { it.javaClass }.toSet())
        for (route in all) {
            assertEquals("왕복 실패: $route → ${route.url}", route, AingRoute.parse(route.url))
        }
    }

    @Test
    fun knownUrlsParseLikeSwift() {
        assertEquals(AingRoute.Message("abc-123"), AingRoute.parse("aingcheck://message/abc-123"))
        assertEquals(AingRoute.GomokuInvite("m9"), AingRoute.parse("aingcheck://gomoku/invite/m9"))
        assertEquals(AingRoute.GomokuMatch("m9"), AingRoute.parse("aingcheck://gomoku/match/m9"))
        assertEquals(AingRoute.Feedback("77"), AingRoute.parse("aingcheck://feedback/77"))
        assertEquals(AingRoute.Now, AingRoute.parse("aingcheck://now"))
        assertEquals(AingRoute.Message("abc"), AingRoute.parse("aingcheck://messages/abc"))
        assertEquals(AingRoute.Rankings(RankingsBoard.LEAGUE), AingRoute.parse("aingcheck://rankings"))
        assertEquals(AingRoute.GomokuLobby, AingRoute.parse("aingcheck://gomoku"))
        assertEquals(AingRoute.Feedback(null), AingRoute.parse("aingcheck://me/feedback"))
        // 스킴·머리 대소문자, 질의·조각은 경로가 아니다.
        assertEquals(AingRoute.Shop, AingRoute.parse("AINGCHECK://ME/SHOP?x=1#y"))
        // Android 판: 체스 라우트.
        assertEquals(AingRoute.ChessInvite("c7"), AingRoute.parse("aingcheck://chess/invite/c7"))
        assertEquals(AingRoute.ChessMatch(null), AingRoute.parse("aingcheck://chess/match"))
    }

    /**
     * 〔판 10 · WP-13〕 라우트 글자(아이폰 ios-1020-restructure AingRoute `g/<코드>` + WBS WP-13 목록). URL 은 정규 글자 그대로 — 이 표가 바뀌면 아이폰 ·
     * 푸시(서버 kind → 라우트, WP-18)와 같이 바꾼다.
     */
    @Test
    fun v10RouteLettersMatchTheSharedTable() {
        val table = listOf(
            AingRoute.GroupInvite("K7Q2M9XA") to "aingcheck://g/K7Q2M9XA",
            AingRoute.Groups to "aingcheck://teams",
            AingRoute.Group("t1") to "aingcheck://team/t1",
            AingRoute.TeamChat("t1") to "aingcheck://team/t1/chat",
            AingRoute.GroupRequests("t1") to "aingcheck://team/t1/requests",
            AingRoute.DuelInvite(AingDuelGame.TETRIS, "x") to "aingcheck://tetris/invite/x",
            AingRoute.DuelInvite(AingDuelGame.REVERSI, "x") to "aingcheck://reversi/invite/x",
            AingRoute.DuelInvite(AingDuelGame.CROSSY, "x") to "aingcheck://crossy/invite/x",
            AingRoute.DuelInvite(AingDuelGame.ALKKAGI, "x") to "aingcheck://alkkagi/invite/x",
            AingRoute.DuelInvite(AingDuelGame.RUMMY, "x") to "aingcheck://rummy/invite/x",
            AingRoute.DuelInvite(AingDuelGame.MAHJONG, "x") to "aingcheck://mahjong/invite/x",
        )
        for ((route, url) in table) {
            assertEquals("$route 의 URL", url, route.url)
            assertEquals(url, route, AingRoute.parse(url))
        }
        // 탭: 초대 · 목록 · 상세 · 요청 = 지금(B안 — 지금 탭 그래프), 대화방 = 메시지, 대결 = 게임.
        assertEquals(AingTab.NOW, AingRoute.GroupInvite("A").tab)
        assertEquals(AingTab.NOW, AingRoute.Groups.tab)
        assertEquals(AingTab.NOW, AingRoute.Group("t").tab)
        assertEquals(AingTab.NOW, AingRoute.GroupRequests("t").tab)
        assertEquals(AingTab.MESSAGES, AingRoute.TeamChat("t").tab)
        assertEquals(AingTab.GAMES, AingRoute.DuelInvite(AingDuelGame.RUMMY, "r").tab)
        // 솔로 링크는 그대로 솔로다 — 대결 글자는 `games/` 밑이 아니다.
        assertEquals(AingRoute.MiniGame(AingMiniGame.TETRIS), AingRoute.parse("aingcheck://games/tetris"))
        assertEquals(AingRoute.MiniGame(AingMiniGame.CROSSY), AingRoute.parse("aingcheck://games/crossy"))
        assertEquals(AingRoute.MiniGame(AingMiniGame.HILL), AingRoute.parse("aingcheck://games/hill"))
        // 머리 · 꼬리 대소문자는 다른 라우트처럼 받는다(id 는 그대로).
        assertEquals(AingRoute.TeamChat("T1"), AingRoute.parse("AINGCHECK://TEAM/T1/CHAT"))
        assertEquals(AingRoute.DuelInvite(AingDuelGame.MAHJONG, "M-1"), AingRoute.parse("aingcheck://Mahjong/Invite/M-1"))
    }

    /**
     * 〔WP-18 검토 — 아이폰 맞춤〕 아이폰 1.0.20(ios-1020-restructure c2688c76 `AingRoute.swift` url · parse)이 쓰는 그룹 · 대결 글자와 한 글자도 다르지
     * 않다 — 아이폰 표를 그대로 옮겨 이쪽 parse → url 왕복으로 잰다(체스 `chess/invite/<판>` 은 아이폰 `.duelInvite(.chess)`, 이쪽은 판 9 부터의
     * [AingRoute.ChessInvite]). 안드로이드만의 글자(WP-18 초판의 `teams/find` · `team/<id>/now`)는 없다 — 모르는 모양이라 null.
     */
    @Test
    fun groupAndDuelLettersAreIdenticalToIphone() {
        val iphone = listOf(
            "aingcheck://g/K7Q2M9XA", "aingcheck://teams", "aingcheck://team/t-1", "aingcheck://team/t-1/chat", "aingcheck://team/t-1/requests",
            "aingcheck://chess/invite/m-1", "aingcheck://tetris/invite/m-1", "aingcheck://reversi/invite/m-1", "aingcheck://crossy/invite/m-1",
            "aingcheck://alkkagi/invite/m-1", "aingcheck://rummy/invite/m-1", "aingcheck://mahjong/invite/m-1",
        )
        for (url in iphone) {
            val route = AingRoute.parse(url)
            assertEquals("$url 가 같은 글자로 돌아온다", url, route?.url)
        }
        assertEquals(AingRoute.ChessInvite("m-1"), AingRoute.parse("aingcheck://chess/invite/m-1"))
        // 아이폰 DuelGame 일곱 = 체스 + 이쪽 대결 여섯(글자 그대로).
        assertEquals(
            listOf("chess", "tetris", "reversi", "crossy", "alkkagi", "rummy", "mahjong").toSet(),
            (AingDuelGame.entries.map { it.raw } + "chess").toSet(),
        )
        for (gone in listOf("aingcheck://teams/find", "aingcheck://team/t-1/now", "aingcheck://Teams/FIND", "aingcheck://team/T1/Now")) {
            assertNull("$gone 는 아이폰에 없는 글자다", AingRoute.parse(gone))
        }
    }

    /** 〔WP-13〕 초대 링크(App Links): `https://aing-check.vercel.app/g/<코드>` — 끝 `/` · 질의 · 조각 · 호스트 대소문자는 무시(아이폰 groupInviteUniversalLink 와 같은 표). */
    @Test
    fun inviteLinkParsesLikeIphone() {
        val want = AingRoute.GroupInvite("K7Q2M9XA")
        assertEquals(listOf("aing-check.vercel.app", "aing-check.com"), AingRoute.INVITE_HOSTS)
        for (url in listOf(
            // 판 16(#d_LCBeItklxsfC): 새 주소 aing-check.com 도 같은 판정.
            "https://aing-check.com/g/K7Q2M9XA",
            "https://AING-CHECK.COM/g/K7Q2M9XA/",
            "https://aing-check.com/g/K7Q2M9XA/?utm=kakao#top",
            "https://aing-check.com:443/g/K7Q2M9XA",
            "https://aing-check.vercel.app/g/K7Q2M9XA",
            "https://AING-CHECK.vercel.app/g/K7Q2M9XA/",
            "https://aing-check.vercel.app/g/K7Q2M9XA?utm=kakao",
            "https://aing-check.vercel.app/g/K7Q2M9XA/?utm=kakao#top",
            "HTTPS://aing-check.vercel.app/G/K7Q2M9XA",
            "https://aing-check.vercel.app:443/g/K7Q2M9XA",
            "aingcheck://g/K7Q2M9XA",
        )) assertEquals(url, want, AingRoute.parse(url))
        // 코드는 링크 글자 그대로(정규화는 조립 변환 RouteTargets 몫 — 왕복이 깨지지 않게).
        assertEquals(AingRoute.GroupInvite("k7q2-m9xa"), AingRoute.parse("https://aing-check.vercel.app/g/k7q2-m9xa"))
        assertEquals(AingRoute.GroupInvite("K7Q2M9XA"), AingRoute.parsePath("g/K7Q2M9XA"))
    }

    @Test
    fun foreignOrMalformedInviteLinksAreNull() {
        for (url in listOf(
            "http://aing-check.vercel.app/g/K7Q2M9XA", // 평문
            "https://evil.example/g/K7Q2M9XA", // 다른 호스트
            "https://aing-check.vercel.app.evil.example/g/K7Q2M9XA", // 꼬리 붙은 호스트
            "https://www.aing-check.vercel.app/g/K7Q2M9XA",
            "http://aing-check.com/g/K7Q2M9XA", // 새 주소도 평문은 아니다
            "https://www.aing-check.com/g/K7Q2M9XA", // www 는 바깥 주소로 넘기기만 한다(App Links 확인 밖)
            "https://aing-check.com.evil.example/g/K7Q2M9XA",
            "https://evil-aing-check.com/g/K7Q2M9XA",
            "https://aing-check.co/g/K7Q2M9XA",
            "https://aing-check.com/x/K7Q2M9XA",
            "https://aing-check.com/g/",
            "https://aing-check.vercel.app/g", // 코드 없음
            "https://aing-check.vercel.app/g/", // 코드 없음(끝 /)
            "https://aing-check.vercel.app/g/A/B", // 두 토막
            "https://aing-check.vercel.app/x/K7Q2M9XA", // 다른 경로
            "https://aing-check.vercel.app/team/t1", // 랜딩의 다른 경로는 앱 라우트가 아니다
            "https://aing-check.vercel.app/g/..",
            "https://aing-check.vercel.app/g/a%20b",
            "https://aing-check.vercel.app/g/" + "A".repeat(65),
            "https://aing-check.vercel.app:x/g/K7Q2M9XA", // 포트 자리가 숫자 아님
            "aingcheck://g", "aingcheck://g/a/b",
        )) assertNull(url, AingRoute.parse(url))
    }

    @Test
    fun malformedGroupAndDuelRoutesAreNull() {
        for (url in listOf(
            "aingcheck://team", "aingcheck://team/t1/members", "aingcheck://team/t1/chat/x", "aingcheck://team/../chat",
            "aingcheck://teams/t1", "aingcheck://teams/find/x", "aingcheck://team/t1/now/x", "aingcheck://team/../now",
            "aingcheck://tetris", "aingcheck://tetris/invite", "aingcheck://tetris/match/x", "aingcheck://tetris/invite/a/b",
            "aingcheck://reversi/lobby", "aingcheck://crossyduel/invite/x", "aingcheck://gomoku/invite/a%2Fb",
        )) assertNull(url, AingRoute.parse(url))
    }

    @Test
    fun demoPathsShareTheSameParser() {
        assertEquals(AingRoute.Message("p1"), AingRoute.parsePath("messages/p1"))
        assertEquals(AingRoute.GomokuLobby, AingRoute.parsePath("games/gomoku/lobby"))
        assertEquals(AingRoute.ChessMatch(null), AingRoute.parsePath("games/chess/match"))
        assertEquals(AingRoute.Feedback(null), AingRoute.parsePath("me/feedback"))
    }

    @Test
    fun malformedUrlsAreNullNotNow() {
        assertNull(AingRoute.parse("https://message/abc"))
        assertNull(AingRoute.parse("aingcheck://unknown"))
        assertNull(AingRoute.parse("aingcheck://message"))
        assertNull(AingRoute.parse("aingcheck://message/a/b"))
        assertNull(AingRoute.parse("aingcheck://message/.."))
        assertNull(AingRoute.parse("aingcheck://message/a%20b"))
        assertNull(AingRoute.parse("aingcheck://message/%2E%2E"))
        assertNull(AingRoute.parse("aingcheck://rankings/weekly"))
        assertNull(AingRoute.parse("aingcheck://message/" + "a".repeat(65)))
        assertNull(AingRoute.parse("aingcheck://gomoku/invite"))
        assertNull(AingRoute.parse("aingcheck://chess/watch/c7"))
        assertNull(AingRoute.parse("aingcheck://message/%zz"))
        assertNull(AingRoute.parse(""))
    }

    @Test
    fun idBoundaryIs64Ascii() {
        val ok = "a".repeat(64)
        assertEquals(AingRoute.Message(ok), AingRoute.parse("aingcheck://message/$ok"))
        // 퍼센트로 쓴 영문은 풀어서 본다(Swift path(percentEncoded: false) 와 같다).
        assertEquals(AingRoute.Message("A1"), AingRoute.parse("aingcheck://message/%41%31"))
        assertNull(AingRoute.safeId("가나"))
    }

    @Test
    fun tabsFollowSwiftOrder() {
        assertEquals(listOf("지금", "메시지", "순위", "게임", "나"), AingTab.entries.map { it.title })
        assertEquals(AingTab.GAMES, AingRoute.ChessInvite("x").tab)
        assertEquals(AingTab.ME, AingRoute.Settings.tab)
    }
}
